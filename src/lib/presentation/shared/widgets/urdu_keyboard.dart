import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:agrisphere/presentation/shared/i18n/app_lang.dart';

/// Built-in Urdu keyboard.
///
/// Phones often have only an English keyboard, so when the app is in Urdu every text box
/// opens this Urdu keyboard instead. It works with every text field in the app without
/// changing them: it types into whichever field has focus.
/// "ABC" switches back to the phone's own keyboard (remembered), and the small
/// "اردو" button above the phone keyboard switches back again.
class UrduKeyboard {
  static final ValueNotifier<bool> on = ValueNotifier<bool>(true);
  static const _k = 'urdu_keyboard';

  static Future<void> load() async {
    try {
      on.value = (await SharedPreferences.getInstance()).getBool(_k) ?? true;
    } catch (_) {}
  }

  static Future<void> set(bool v) async {
    on.value = v;
    try {
      await (await SharedPreferences.getInstance()).setBool(_k, v);
    } catch (_) {}
  }
}

class UrduKeyboardHost extends StatefulWidget {
  final Widget child;
  const UrduKeyboardHost({super.key, required this.child});
  @override
  State<UrduKeyboardHost> createState() => _UrduKeyboardHostState();
}

class _UrduKeyboardHostState extends State<UrduKeyboardHost> {
  EditableTextState? _field;
  Timer? _hideTimer;

  @override
  void initState() {
    super.initState();
    FocusManager.instance.addListener(_onFocus);
    UrduKeyboard.on.addListener(_onFocus);
    AppLang.urdu.addListener(_onFocus);
  }

  @override
  void dispose() {
    FocusManager.instance.removeListener(_onFocus);
    UrduKeyboard.on.removeListener(_onFocus);
    AppLang.urdu.removeListener(_onFocus);
    _hideTimer?.cancel();
    super.dispose();
  }

  /// The text field that has focus, if it is one where Urdu letters make sense.
  EditableTextState? _textField() {
    final ctx = FocusManager.instance.primaryFocus?.context;
    if (ctx == null || !ctx.mounted) return null;
    final st = ctx.findAncestorStateOfType<EditableTextState>();
    if (st == null || !st.mounted) return null;
    final w = st.widget;
    if (w.readOnly || w.obscureText) return null;
    final t = w.keyboardType.index;
    const textLike = {0, 1, 8, 9}; // text, multiline, name, street address
    if (!textLike.contains(t)) return null; // numbers, phone, email, url keep the phone keyboard
    return st;
  }

  bool get _active => AppLang.isUrdu && UrduKeyboard.on.value && _field != null;

  void _onFocus() {
    final f = AppLang.isUrdu ? _textField() : null;
    if (f != _field && mounted) setState(() => _field = f);
    if (_active) {
      _hideSystemKeyboard();
      // keep the field in view above our keyboard
      WidgetsBinding.instance.addPostFrameCallback((_) {
        final c = _field?.context;
        if (c != null && c.mounted) {
          Scrollable.ensureVisible(c, alignment: 0.4, duration: const Duration(milliseconds: 200));
        }
      });
    }
  }

  void _hideSystemKeyboard() {
    if (kIsWeb) return;
    _hideTimer?.cancel();
    void hide() => SystemChannels.textInput.invokeMethod('TextInput.hide');
    hide();
    _hideTimer = Timer(const Duration(milliseconds: 120), () {
      hide();
      _hideTimer = Timer(const Duration(milliseconds: 250), hide);
    });
  }

  void _type(String s) {
    final st = _field;
    if (st == null || !st.mounted) return;
    HapticFeedback.selectionClick();
    final v = st.textEditingValue;
    final sel = v.selection.isValid ? v.selection : TextSelection.collapsed(offset: v.text.length);
    final max = st.widget.maxLines;
    if (s == '\n' && max == 1) {
      st.performAction(st.widget.textInputAction ?? TextInputAction.done);
      return;
    }
    final text = v.text.replaceRange(sel.start, sel.end, s);
    st.userUpdateTextEditingValue(
      TextEditingValue(text: text, selection: TextSelection.collapsed(offset: sel.start + s.length)),
      SelectionChangedCause.keyboard,
    );
  }

  void _backspace() {
    final st = _field;
    if (st == null || !st.mounted) return;
    HapticFeedback.selectionClick();
    final v = st.textEditingValue;
    final sel = v.selection.isValid ? v.selection : TextSelection.collapsed(offset: v.text.length);
    if (sel.isCollapsed && sel.start == 0) return;
    final start = sel.isCollapsed ? sel.start - 1 : sel.start;
    final text = v.text.replaceRange(start, sel.end, '');
    st.userUpdateTextEditingValue(
      TextEditingValue(text: text, selection: TextSelection.collapsed(offset: start)),
      SelectionChangedCause.keyboard,
    );
  }

  /// ✓ = what the phone keyboard's "done / search" key does (runs the search, submits), then close.
  void _close() {
    final st = _field;
    if (st != null && st.mounted) {
      st.performAction(st.widget.textInputAction ?? TextInputAction.done);
    }
    FocusManager.instance.primaryFocus?.unfocus();
  }

  void _useSystem() {
    UrduKeyboard.set(false);
    if (!kIsWeb) SystemChannels.textInput.invokeMethod('TextInput.show');
  }

  @override
  Widget build(BuildContext context) {
    // a field is focused, the app is in Urdu but the phone keyboard is in use:
    // offer a small button to bring the Urdu keyboard back
    final offer = AppLang.isUrdu && !UrduKeyboard.on.value && _field != null;
    return Column(
      children: [
        Expanded(
          child: Listener(
            behavior: HitTestBehavior.translucent,
            // tapping a field asks the phone keyboard to open again: hide it while ours is up
            onPointerUp: (_) {
              if (_active) _hideSystemKeyboard();
            },
            child: Stack(
              children: [
                widget.child,
                if (offer)
                  Positioned(
                    left: 12,
                    bottom: MediaQuery.of(context).viewInsets.bottom + 8,
                    child: Material(
                      color: const Color(0xFF14532D),
                      borderRadius: BorderRadius.circular(20),
                      elevation: 4,
                      child: InkWell(
                        borderRadius: BorderRadius.circular(20),
                        onTap: () => UrduKeyboard.set(true),
                        child: const Padding(
                          padding: EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                          child: Row(mainAxisSize: MainAxisSize.min, children: [
                            Icon(Icons.keyboard, color: Colors.white, size: 18),
                            SizedBox(width: 6),
                            Text('اردو کی بورڈ', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w700)),
                          ]),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
        if (_active)
          // counts as part of the text field, so tapping a key does not close the field
          TextFieldTapRegion(
            child: _Keys(
            onKey: _type,
            onBack: _backspace,
            onClose: _close,
            onAbc: _useSystem,
            multiline: (_field?.widget.maxLines ?? 1) != 1,
          ),
          ),
      ],
    );
  }
}

class _Keys extends StatelessWidget {
  final ValueChanged<String> onKey;
  final VoidCallback onBack, onClose, onAbc;
  final bool multiline;
  const _Keys({required this.onKey, required this.onBack, required this.onClose, required this.onAbc, required this.multiline});

  static const _rows = [
    ['1', '2', '3', '4', '5', '6', '7', '8', '9', '0'],
    ['ا', 'ب', 'پ', 'ت', 'ٹ', 'ث', 'ج', 'چ', 'ح', 'خ'],
    ['د', 'ڈ', 'ذ', 'ر', 'ڑ', 'ز', 'ژ', 'س', 'ش', 'ص'],
    ['ض', 'ط', 'ظ', 'ع', 'غ', 'ف', 'ق', 'ک', 'گ', 'ل'],
    ['م', 'ن', 'ں', 'و', 'ہ', 'ھ', 'ء', 'ی', 'ے', 'آ'],
  ];

  @override
  Widget build(BuildContext context) {
    final bottom = MediaQuery.of(context).padding.bottom;
    Widget key(String label, {VoidCallback? onTap, int flex = 1, Color? bg, Color fg = const Color(0xFF111827), IconData? icon, double size = 21}) {
      return Expanded(
        flex: flex,
        child: Padding(
          padding: const EdgeInsets.all(2.5),
          child: Material(
            color: bg ?? Colors.white,
            borderRadius: BorderRadius.circular(8),
            elevation: 0.6,
            child: InkWell(
              borderRadius: BorderRadius.circular(8),
              onTap: onTap ?? () => onKey(label),
              child: SizedBox(
                height: 44,
                child: Center(
                  child: icon != null
                      ? Icon(icon, color: fg, size: 22)
                      : Text(label, style: TextStyle(fontSize: size, color: fg, fontWeight: FontWeight.w600)),
                ),
              ),
            ),
          ),
        ),
      );
    }

    const green = Color(0xFF16A34A);
    const grey = Color(0xFFD1D5DB);
    return Material(
      color: const Color(0xFFE5E7EB),
      child: Directionality(
        textDirection: TextDirection.rtl,
        child: Padding(
          padding: EdgeInsets.fromLTRB(3, 4, 3, 4 + bottom),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (var i = 0; i < _rows.length; i++)
                Row(children: [for (final k in _rows[i]) key(k, size: i == 0 ? 18 : 21)]),
              Row(children: [
                key('ABC', onTap: onAbc, flex: 2, bg: grey, size: 15),
                key('،', flex: 1),
                key('خالی جگہ', onTap: () => onKey(' '), flex: 4, size: 14, fg: const Color(0xFF6B7280)),
                key('۔', flex: 1),
                key('', onTap: onBack, flex: 2, bg: grey, icon: Icons.backspace_outlined),
                multiline
                    ? key('', onTap: () => onKey('\n'), flex: 2, bg: grey, icon: Icons.keyboard_return)
                    : key('', onTap: onClose, flex: 2, bg: green, fg: Colors.white, icon: Icons.check),
              ]),
            ],
          ),
        ),
      ),
    );
  }
}
