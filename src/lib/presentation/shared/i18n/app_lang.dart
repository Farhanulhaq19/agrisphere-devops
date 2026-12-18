import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:agrisphere/presentation/shared/i18n/ur.dart';
import 'package:agrisphere/presentation/shared/i18n/ur_patterns.dart';
import 'package:agrisphere/presentation/shared/i18n/ur_words.dart';

/// Tiny built-in translator (English <-> Urdu). No extra packages needed.
///
/// Usage: `Text(tr('Add machine'))`. If a phrase is missing from [kUrdu]
/// the English text is shown, so nothing ever breaks.
class AppLang {
  static final ValueNotifier<bool> urdu = ValueNotifier<bool>(false);
  static bool get isUrdu => urdu.value;
  static const _key = 'app_lang_urdu';

  static Future<void> load() async {
    try {
      final p = await SharedPreferences.getInstance();
      urdu.value = p.getBool(_key) ?? false;
    } catch (_) {}
  }

  static Future<void> set(bool ur) async {
    if (urdu.value == ur) return;
    urdu.value = ur;
    try {
      final p = await SharedPreferences.getInstance();
      await p.setBool(_key, ur);
    } catch (_) {}
    // Rebuild every screen that is currently open.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      void mark(Element e) {
        e.markNeedsBuild();
        e.visitChildren(mark);
      }

      final root = WidgetsBinding.instance.rootElement;
      if (root != null) mark(root);
    });
    WidgetsBinding.instance.scheduleFrame();
  }

  static Future<void> toggle() => set(!urdu.value);
}

/// Keeps numbers with units ("12 °C", "0319 5082175", "2–5 °C") reading left to right
/// inside Urdu text; without it they come out as "C° 12" or "5082175 0319".
String ltr(String s) => AppLang.urdu.value ? '\u2066$s\u2069' : s;

/// Translate [en] when the app is in Urdu mode.
///
/// 1. Whole phrase found in [kUrdu] -> use it.
/// 2. A server message with names or numbers inside ([kUrduPatterns]) -> Urdu word order.
/// 3. Otherwise translate it piece by piece:
///    the longest known phrase at each word wins, unknown words stay as they are.
String tr(String en) {
  if (!AppLang.urdu.value) return en;
  final hit = kUrdu[en] ?? kUrdu[en.trim()];
  if (hit != null) return hit;
  if (!_latin.hasMatch(en)) return en;
  final cached = _cache[en];
  if (cached != null) return cached;
  final out = _pattern(en.trim()) ?? _pieces(en);
  if (_cache.length > 4000) _cache.clear();
  _cache[en] = out;
  return out;
}

final _latin = RegExp(r'[A-Za-z]');
final _word = RegExp(r"[A-Za-z][A-Za-z']*");
final Map<String, String> _cache = {};
Map<String, String>? _lowerMap;

Map<String, String> get _lower {
  final m = _lowerMap;
  if (m != null) return m;
  final b = <String, String>{};
  kUrduWords.forEach((k, v) => b[k.toLowerCase()] = v);
  kUrdu.forEach((k, v) => b.putIfAbsent(k.toLowerCase().trim(), () => v));
  return _lowerMap = b;
}

final _slot = RegExp(r'\{(\d)\}');
final _break = RegExp(r'[.!?]\s');

/// A server message in Urdu word order. A last full stop is tried without it first
/// ("... rent Massey Ferguson 385." -> the name, then the verb, then "۔").
String? _pattern(String s) {
  if (s.endsWith('.') && !s.endsWith('..')) {
    final r = _patternOnce(s.substring(0, s.length - 1));
    if (r != null) return '$r\u06D4';
  }
  return _patternOnce(s);
}

String? _patternOnce(String s) {
  for (final (re, ur) in kUrduPatterns) {
    final m = re.firstMatch(s);
    if (m == null) continue;
    // a part never runs over the end of a sentence (spoken text joins several sentences)
    var ok = true;
    for (var g = 1; g <= m.groupCount; g++) {
      if (_break.hasMatch(m.group(g) ?? '')) ok = false;
    }
    if (!ok) continue;
    return ur.replaceAllMapped(_slot, (x) => tr((m.group(int.parse(x.group(1)!)) ?? '').trim()));
  }
  return null;
}

String? _look(String p) => kUrdu[p] ?? _lower[p.toLowerCase()];

String _pieces(String s) {
  final ws = _word.allMatches(s).toList();
  if (ws.isEmpty) return s;
  final b = StringBuffer();
  var last = 0, i = 0;
  while (i < ws.length) {
    String? rep;
    var end = i;
    final maxN = ws.length - i < 12 ? ws.length - i : 12;
    for (var n = maxN; n >= 1; n--) {
      final r = _look(s.substring(ws[i].start, ws[i + n - 1].end));
      if (r != null) {
        rep = r;
        end = i + n - 1;
        break;
      }
    }
    if (rep != null) {
      b.write(s.substring(last, ws[i].start));
      b.write(rep);
      last = ws[end].end;
      i = end + 1;
    } else {
      i++;
    }
  }
  b.write(s.substring(last));
  // Long free text (chat, AI answers, descriptions) that is still mostly English reads worse
  // half-translated than in English, so keep the original then.
  if (ws.length >= 6) {
    final left = _word.allMatches(b.toString()).length;
    if (left * 2 > ws.length) return s;
  }
  // collapse doubled spaces left by words that translate to nothing (e.g. "the")
  return b.toString().replaceAll(RegExp(r' {2,}'), ' ');
}

/// Wraps the whole app so it flips to right-to-left in Urdu.
Widget langDirection(BuildContext context, Widget? child) {
  return ValueListenableBuilder<bool>(
    valueListenable: AppLang.urdu,
    builder: (context, ur, _) => Directionality(
      textDirection: ur ? TextDirection.rtl : TextDirection.ltr,
      child: child ?? const SizedBox.shrink(),
    ),
  );
}
