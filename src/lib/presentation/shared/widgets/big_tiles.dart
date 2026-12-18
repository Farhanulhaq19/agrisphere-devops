import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:agrisphere/presentation/shared/i18n/app_lang.dart';
import 'package:agrisphere/presentation/shared/widgets/app_ui.dart';
import 'package:agrisphere/presentation/shared/widgets/contact.dart';
import 'package:agrisphere/business/shared/shared_logic.dart';

/// Phone number for "Call for help" / WhatsApp help on every home screen.
const kHelpline = '03195082175';

class BigTile {
  final String label; // one short English phrase, translated + spoken
  final IconData icon;
  final Color color;
  final String? image; // optional picture from assets/img
  final VoidCallback onTap;
  const BigTile(this.label, this.icon, this.color, this.onTap, {this.image});
}

/// Huge picture buttons for the main jobs on a home screen: a picture, a big icon and one or two words.
/// Tap = open. The speaker in the corner (or a long press) reads the button aloud.
class BigTileGrid extends StatelessWidget {
  final List<BigTile> tiles;
  final String? title;
  const BigTileGrid({super.key, required this.tiles, this.title});

  @override
  Widget build(BuildContext context) {
    final w = MediaQuery.of(context).size.width;
    // phones: 3 small tiles per row; tablets / laptop: 4-5
    final cols = w > 900 ? 5 : (w > 600 ? 4 : 3);
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      if (title != null)
        Padding(
          padding: const EdgeInsets.only(top: 2, bottom: 6),
          child: Row(children: [
            Expanded(child: Text(tr(title!), style: const TextStyle(fontSize: 16.5, fontWeight: FontWeight.w800))),
            SpeakButton(text: '${title!}. ${tiles.map((t) => t.label).join('. ')}', dark: true),
          ]),
        ),
      GridView.count(
        crossAxisCount: cols,
        shrinkWrap: true,
        padding: EdgeInsets.zero,
        physics: const NeverScrollableScrollPhysics(),
        mainAxisSpacing: 10,
        crossAxisSpacing: 10,
        childAspectRatio: 0.86,
        children: tiles.map((t) => _Tile(t)).toList(),
      ),
    ]);
  }
}

class _Tile extends StatelessWidget {
  final BigTile t;
  const _Tile(this.t);

  @override
  Widget build(BuildContext context) => Semantics(
        button: true,
        label: tr(t.label),
        child: Material(
          color: t.color,
          borderRadius: BorderRadius.circular(18),
          clipBehavior: Clip.antiAlias,
          elevation: 2,
          shadowColor: Colors.black26,
          child: InkWell(
            onTap: () {
              HapticFeedback.selectionClick();
              t.onTap();
            },
            onLongPress: () {
              HapticFeedback.mediumImpact();
              Speak.say(t.label, force: true);
            },
            child: Stack(fit: StackFit.expand, children: [
              // the photo is the main thing people recognise
              if (t.image != null) Image.asset(t.image!, fit: BoxFit.cover, errorBuilder: (_, _, _) => const SizedBox()),
              // dark fade at the bottom so the white label is always readable
              const DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    stops: [0.35, 1],
                    colors: [Colors.transparent, Color(0xD9000000)],
                  ),
                ),
              ),
              Positioned(
                top: 6,
                left: 6,
                child: Container(
                  padding: const EdgeInsets.all(6),
                  decoration: BoxDecoration(color: t.color, shape: BoxShape.circle, border: Border.all(color: Colors.white, width: 2)),
                  child: Icon(t.icon, size: 20, color: Colors.white),
                ),
              ),
              Positioned(top: 0, right: 0, child: SpeakButton(text: t.label, small: true)),
              Positioned(
                left: 6,
                right: 6,
                bottom: 8,
                child: Text(
                  tr(t.label),
                  textAlign: TextAlign.center,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(color: Colors.white, fontSize: 13.5, fontWeight: FontWeight.w800, height: 1.15, shadows: [Shadow(blurRadius: 4)]),
                ),
              ),
            ]),
          ),
        ),
      );
}

/// Small speaker button: reads [text] aloud (works even when automatic voice is off).
class SpeakButton extends StatelessWidget {
  final String text;
  final bool dark;
  final bool small;
  const SpeakButton({super.key, required this.text, this.dark = false, this.small = false});
  @override
  Widget build(BuildContext context) => IconButton(
        tooltip: tr('Listen'),
        visualDensity: VisualDensity.compact,
        padding: small ? const EdgeInsets.all(4) : const EdgeInsets.all(8),
        constraints: small ? const BoxConstraints(minWidth: 32, minHeight: 32) : null,
        onPressed: () {
          HapticFeedback.selectionClick();
          Speak.say(text, force: true);
        },
        icon: Icon(Icons.volume_up_rounded, color: dark ? C.green : Colors.white, size: small ? 20 : 24,
            shadows: dark ? null : const [Shadow(blurRadius: 4)]),
      );
}

/// "Help" sheet: hear how to use this page, call or WhatsApp the helpline, or turn the voice on/off.
Future<void> showHelpSheet(BuildContext context, {required String howTo, VoidCallback? onAskBot}) {
  Speak.say(howTo);
  return showModalBottomSheet(
    context: context,
    backgroundColor: Colors.white,
    shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(26))),
    builder: (ctx) => SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(18, 14, 18, 14),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Container(width: 44, height: 5, decoration: BoxDecoration(color: C.line, borderRadius: BorderRadius.circular(4))),
          const SizedBox(height: 14),
          Row(children: [
            const Icon(Icons.help_rounded, color: C.green, size: 34),
            const SizedBox(width: 10),
            Expanded(child: Text(tr('Help'), style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w900))),
          ]),
          const SizedBox(height: 8),
          Text(tr(howTo), style: const TextStyle(fontSize: 16, height: 1.5)),
          const SizedBox(height: 14),
          _HelpButton(Icons.volume_up_rounded, 'Listen again', C.green, () => Speak.say(howTo, force: true)),
          _HelpButton(Icons.call_rounded, 'Call for help', const Color(0xFF2563EB), () => callPhone(ctx, kHelpline)),
          _HelpButton(Icons.chat_rounded, 'WhatsApp help', const Color(0xFF25D366),
              () => openWhatsApp(ctx, kHelpline, text: 'Assalam o Alaikum, I need help with the AgriSphere app.')),
          if (onAskBot != null)
            _HelpButton(Icons.smart_toy_outlined, 'Ask AgriChatBot', const Color(0xFF059669), () {
              Navigator.pop(ctx);
              onAskBot();
            }),
          ValueListenableBuilder<bool>(
            valueListenable: Speak.on,
            builder: (_, on, _) => SwitchListTile(
              contentPadding: EdgeInsets.zero,
              value: on,
              activeThumbColor: C.green,
              onChanged: Speak.setOn,
              secondary: Icon(on ? Icons.record_voice_over : Icons.voice_over_off, color: C.green, size: 30),
              title: Text(tr('Voice guidance'), style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
              subtitle: Text(tr('The app reads messages aloud')),
            ),
          ),
        ]),
      ),
    ),
  );
}

class _HelpButton extends StatelessWidget {
  final IconData icon;
  final String label;
  final Color color;
  final VoidCallback onTap;
  const _HelpButton(this.icon, this.label, this.color, this.onTap);
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: SizedBox(
          width: double.infinity,
          height: 58,
          child: ElevatedButton.icon(
            onPressed: onTap,
            style: ElevatedButton.styleFrom(
              backgroundColor: color,
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
              textStyle: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
            ),
            icon: Icon(icon, size: 28),
            label: Text(tr(label)),
          ),
        ),
      );
}

/// Round "?" button for a header: opens the help sheet for that screen.
class HelpButton extends StatelessWidget {
  final String howTo;
  final VoidCallback? onAskBot;
  const HelpButton({super.key, required this.howTo, this.onAskBot});
  @override
  Widget build(BuildContext context) => CircleBtn(icon: Icons.help_outline_rounded, onTap: () => showHelpSheet(context, howTo: howTo, onAskBot: onAskBot));
}
