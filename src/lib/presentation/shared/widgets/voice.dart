import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:speech_to_text/speech_to_text.dart';
import 'package:agrisphere/presentation/shared/i18n/app_lang.dart';
import 'package:agrisphere/presentation/shared/widgets/app_ui.dart';
import 'package:agrisphere/presentation/shared/widgets/crops.dart';

/// Shared microphone: speak in English or Urdu, get the words back.
class _Mic {
  static final SpeechToText stt = SpeechToText();
  static bool ready = false;
  static Future<bool> init(VoidCallback onStop) async {
    try {
      ready = ready ||
          await stt.initialize(onStatus: (s) {
            if (s == 'done' || s == 'notListening') onStop();
          }, onError: (_) => onStop());
    } catch (_) {
      ready = false;
    }
    return ready;
  }
}

/// Round mic button. [onText] gets the words while speaking; [onDone] gets the final words.
class MicButton extends StatefulWidget {
  final ValueChanged<String>? onText;
  final ValueChanged<String>? onDone;
  final String tooltip;
  final bool filled;
  const MicButton({super.key, this.onText, this.onDone, this.tooltip = 'Speak', this.filled = false});
  @override
  State<MicButton> createState() => _MicButtonState();
}

class _MicButtonState extends State<MicButton> with SingleTickerProviderStateMixin {
  bool _listening = false;
  late final AnimationController _pulse = AnimationController(vsync: this, duration: const Duration(milliseconds: 700));

  @override
  void dispose() {
    if (_listening) _Mic.stt.stop();
    _pulse.dispose();
    super.dispose();
  }

  Future<void> _toggle() async {
    HapticFeedback.selectionClick();
    if (_listening) {
      await _Mic.stt.stop();
      _stopped();
      return;
    }
    final ok = await _Mic.init(_stopped);
    if (!mounted) return;
    if (!ok) {
      snack(context, 'Voice is not available on this phone', error: true);
      return;
    }
    setState(() => _listening = true);
    _pulse.repeat(reverse: true);
    snack(context, AppLang.isUrdu ? 'بولیں...' : 'Listening... speak now');
    await _Mic.stt.listen(
      listenOptions: SpeechListenOptions(
        localeId: AppLang.isUrdu ? 'ur_PK' : 'en_US',
        listenFor: const Duration(seconds: 10),
        pauseFor: const Duration(seconds: 3),
      ),
      onResult: (r) {
        if (r.recognizedWords.isNotEmpty) widget.onText?.call(r.recognizedWords);
        if (r.finalResult) {
          if (r.recognizedWords.isNotEmpty) widget.onDone?.call(r.recognizedWords);
          _stopped();
        }
      },
    );
  }

  void _stopped() {
    if (!mounted || !_listening) return;
    _pulse.stop();
    setState(() => _listening = false);
  }

  @override
  Widget build(BuildContext context) {
    final icon = AnimatedBuilder(
      animation: _pulse,
      builder: (_, _) => Transform.scale(
        scale: _listening ? 1 + _pulse.value * 0.25 : 1,
        child: Icon(_listening ? Icons.mic : Icons.mic_none,
            color: widget.filled ? Colors.white : (_listening ? Colors.red : C.green), size: widget.filled ? 26 : 24),
      ),
    );
    if (!widget.filled) return IconButton(tooltip: tr(widget.tooltip), onPressed: _toggle, icon: icon);
    return Tooltip(
      message: tr(widget.tooltip),
      child: Material(
        color: _listening ? Colors.red : C.green,
        shape: const CircleBorder(),
        child: InkWell(customBorder: const CircleBorder(), onTap: _toggle, child: Padding(padding: const EdgeInsets.all(10), child: icon)),
      ),
    );
  }
}

/// Mic for search bars. Urdu crop / machine words are turned into English search words ("آلو" -> "potato").
class VoiceSearchButton extends StatelessWidget {
  final ValueChanged<String> onResult;
  const VoiceSearchButton({super.key, required this.onResult});
  @override
  Widget build(BuildContext context) => MicButton(
        tooltip: tr('Search by voice'),
        onDone: (w) => onResult(spokenToSearch(w)),
      );
}

/// Mic for number fields: say "پانچ سو" or "500" (or "10 من" = 400 kg) and the number is filled in.
class VoiceNumberButton extends StatelessWidget {
  final TextEditingController controller;
  final VoidCallback? onChanged;
  const VoiceNumberButton({super.key, required this.controller, this.onChanged});
  @override
  Widget build(BuildContext context) => MicButton(
        tooltip: tr('Say the number'),
        onDone: (w) {
          final n = parseSpokenNumber(w);
          if (n == null) {
            snack(context, AppLang.isUrdu ? 'نمبر سمجھ نہیں آیا، دوبارہ بولیں' : 'Could not hear a number, try again', error: true);
            return;
          }
          controller.text = n == n.roundToDouble() ? '${n.round()}' : '$n';
          onChanged?.call();
        },
      );
}
