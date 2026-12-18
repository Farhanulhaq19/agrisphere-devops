import 'package:android_intent_plus/android_intent.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:agrisphere/presentation/shared/i18n/app_lang.dart';
import 'package:agrisphere/presentation/shared/i18n/ur.dart';

/// Reads text aloud with the phone's own (free, offline) voice, so people who cannot read
/// can still use the app.
///  - App in Urdu  -> speaks Urdu only, with an Urdu voice. It never falls back to English.
///  - App in English -> speaks English only.
/// On Android it prefers Google's speech engine (it has Urdu; many phone brands' own engines don't).
/// If the phone has no Urdu voice, nothing is spoken and [urduMissing] shows how to install it.
class Speak {
  static final FlutterTts _tts = FlutterTts();
  static bool _ready = false;
  static String? _urduLocale; // e.g. "ur-PK", "ur-IN" or "ur"

  /// Users can switch voice off from the Help sheet.
  static final ValueNotifier<bool> on = ValueNotifier<bool>(true);

  /// How many times something could not be spoken because there is no Urdu voice yet
  /// (0 = Urdu voice works). The banner comes back on every new miss, even after it was closed.
  static final ValueNotifier<int> urduMissing = ValueNotifier<int>(0);
  static const _k = 'voice_on';

  static Future<void> load() async {
    try {
      on.value = (await SharedPreferences.getInstance()).getBool(_k) ?? true;
    } catch (_) {}
  }

  static Future<void> setOn(bool v) async {
    on.value = v;
    if (!v) await stop();
    try {
      await (await SharedPreferences.getInstance()).setBool(_k, v);
    } catch (_) {}
  }

  static Future<void> _init() async {
    if (_ready) return;
    _ready = true;
    try {
      if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
        // Google's engine supports Urdu; use it when it is on the phone
        final engines = (await _tts.getEngines as List?)?.map((e) => '$e').toList() ?? [];
        if (engines.contains('com.google.android.tts')) await _tts.setEngine('com.google.android.tts');
      }
      await _findUrdu();
      await _tts.setSpeechRate(kIsWeb ? 0.85 : 0.42); // slow and clear
      await _tts.setVolume(1.0);
      await _tts.setPitch(1.0);
      if (!kIsWeb) await _tts.awaitSpeakCompletion(false);
    } catch (_) {}
  }

  static Future<void> _findUrdu() async {
    _urduLocale = null;
    try {
      var langs = <String>[];
      // a browser loads its voices a moment after the page, so wait a little for them
      for (var i = 0; i < (kIsWeb ? 6 : 1); i++) {
        langs = ((await _tts.getLanguages) as List?)?.map((e) => '$e').toList() ?? [];
        if (langs.isNotEmpty) break;
        await Future<void>.delayed(const Duration(milliseconds: 250));
      }
      for (final want in ['ur-PK', 'ur_PK', 'ur-IN', 'ur_IN', 'ur']) {
        final hit = langs.firstWhere((l) => l.toLowerCase() == want.toLowerCase(), orElse: () => '');
        if (hit.isNotEmpty) {
          _urduLocale = hit;
          break;
        }
      }
      _urduLocale ??= langs.firstWhere((l) => l.toLowerCase().startsWith('ur'), orElse: () => '').isEmpty
          ? null
          : langs.firstWhere((l) => l.toLowerCase().startsWith('ur'));
      if (_urduLocale == null) {
        final ok = await _tts.isLanguageAvailable('ur-PK');
        if (ok == true || ok == 1) _urduLocale = 'ur-PK';
      }
    } catch (_) {}
  }

  /// Say [text] in the app's language.
  /// Urdu mode: English phrases are translated (sentence by sentence) and spoken with the Urdu
  /// voice; text that is already Urdu is spoken as it is. English mode: English only.
  static Future<void> say(String text, {bool force = false}) async {
    if (!on.value && !force) return;
    final t = text.trim();
    if (t.isEmpty) return;
    await _init();
    try {
      await _tts.stop();
      if (AppLang.isUrdu) {
        if (_urduLocale == null) await _findUrdu(); // the user may have just installed it
        final set = _urduLocale == null ? 0 : await _tts.setLanguage(_urduLocale!);
        if (set == 1 || set == true) {
          urduMissing.value = 0;
          await _tts.speak(urduText(t));
        } else {
          // no Urdu voice: say nothing rather than read an Urdu screen out in English
          _urduLocale = null;
          urduMissing.value++;
        }
        return;
      }
      final en = englishText(t);
      if (en.isEmpty) return;
      await _tts.setLanguage('en-US');
      await _tts.speak(en);
    } catch (_) {}
  }

  static final _latin = RegExp(r'[A-Za-z]');
  static final _urduLetters = RegExp(r'[\u0600-\u06FF\u0750-\u077F\u08A0-\u08FF\uFB50-\uFDFF\uFE70-\uFEFF]+');
  static final _sentence = RegExp(r'(?<=[.!?\u061F\u06D4])\s+|\s*\n+\s*');

  /// What is spoken in Urdu mode. A whole known phrase wins; otherwise every sentence is
  /// translated on its own, so one sentence with a name in it does not keep the rest in English.
  static String urduText(String s) {
    final hit = kUrdu[s] ?? kUrdu[s.trim()];
    if (hit != null) return hit;
    final whole = tr(s);
    if (!_latin.hasMatch(whole)) return whole;
    final parts = s.split(_sentence).map((p) => p.trim()).where((p) => p.isNotEmpty).toList();
    if (parts.length < 2) return whole;
    final out = <String>[];
    for (final p in parts) {
      var u = tr(p);
      if (u == p && p.endsWith('.')) u = tr(p.substring(0, p.length - 1));
      out.add(RegExp(r'[.!?\u061F\u06D4]$').hasMatch(u) ? u : '$u\u06D4');
    }
    return out.join(' ');
  }

  /// What is spoken in English mode: any Urdu letters are left out.
  static String englishText(String s) {
    final en = s.replaceAll(_urduLetters, ' ').replaceAll(RegExp(r'\s{2,}'), ' ').trim();
    return RegExp(r'[A-Za-z0-9]').hasMatch(en) ? en : '';
  }

  static Future<void> stop() async {
    try {
      await _tts.stop();
    } catch (_) {}
  }

  /// Opens the phone's text-to-speech settings so the user can install the Urdu voice.
  static Future<void> openVoiceSettings() async {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) return;
    try {
      await const AndroidIntent(action: 'com.android.settings.TTS_SETTINGS').launch();
    } catch (_) {
      try {
        await const AndroidIntent(action: 'android.settings.SETTINGS').launch();
      } catch (_) {}
    }
  }
}

/// Shows a banner (once per app start) when the app is in Urdu but the phone has no Urdu voice,
/// with a button that opens the phone's voice settings.
class UrduVoiceBanner extends StatefulWidget {
  const UrduVoiceBanner({super.key});
  @override
  State<UrduVoiceBanner> createState() => _UrduVoiceBannerState();
}

class _UrduVoiceBannerState extends State<UrduVoiceBanner> {
  int _closedAt = 0;

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<int>(
        valueListenable: Speak.urduMissing,
        builder: (_, misses, _) {
          if (misses == 0) _closedAt = 0;
          if (misses <= _closedAt || !AppLang.isUrdu) return const SizedBox.shrink();
          final android = !kIsWeb && defaultTargetPlatform == TargetPlatform.android;
          return Material(
            color: const Color(0xFFFFF7E6),
            child: SafeArea(
              top: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(14, 10, 6, 10),
                child: Row(children: [
                  const Icon(Icons.record_voice_over, color: Color(0xFFD97706), size: 30),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      android
                          ? 'اردو میں سننے کے لیے فون میں اردو آواز انسٹال کریں:\nسیٹنگز ← ٹیکسٹ ٹو اسپیچ ← گوگل ← آواز ڈیٹا ← اردو'
                          : 'اس براؤزر میں اردو آواز نہیں ہے۔ اردو میں سننے کے لیے ایپ فون پر کھولیں یا Microsoft Edge استعمال کریں۔',
                      textDirection: TextDirection.rtl,
                      style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700, height: 1.4),
                    ),
                  ),
                  if (android)
                    TextButton(onPressed: Speak.openVoiceSettings, child: const Text('کھولیں', style: TextStyle(fontSize: 16))),
                  IconButton(onPressed: () => setState(() => _closedAt = misses), icon: const Icon(Icons.close)),
                ]),
              ),
            ),
          );
        },
      );
}
