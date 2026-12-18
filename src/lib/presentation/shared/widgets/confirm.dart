import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:agrisphere/presentation/shared/i18n/app_lang.dart';
import 'package:agrisphere/presentation/shared/widgets/app_ui.dart';
import 'package:agrisphere/business/shared/shared_logic.dart';

/// Big picture + spoken summary before anything important (selling, ordering, paying, booking).
/// [lines] are (icon, text) rows already in the user's language; [spoken] is read aloud.
/// Returns true only when the user taps the big green "Yes".
Future<bool> confirmBig(
  BuildContext context, {
  required String title,
  required List<(IconData, String)> lines,
  String? image,
  String? spoken,
  String yes = 'Yes, confirm',
}) async {
  Speak.say(spoken ?? '$title. ${lines.map((l) => l.$2).join('. ')}');
  final ok = await showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.white,
    shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
    builder: (ctx) => SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Center(child: Container(width: 40, height: 4, decoration: BoxDecoration(color: C.line, borderRadius: BorderRadius.circular(2)))),
          const SizedBox(height: 12),
          if (image != null)
            ClipRRect(
              borderRadius: BorderRadius.circular(16),
              child: AspectRatio(
                aspectRatio: 16 / 8,
                child: image.startsWith('assets/')
                    ? Image.asset(image, fit: BoxFit.cover, errorBuilder: (_, _, _) => const ColoredBox(color: C.line))
                    : Image.network(image, fit: BoxFit.cover, errorBuilder: (_, _, _) => const ColoredBox(color: C.line)),
              ),
            ),
          const SizedBox(height: 12),
          Row(children: [
            Expanded(child: Text(tr(title), style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w800))),
            IconButton(
              tooltip: tr('Listen'),
              onPressed: () => Speak.say(spoken ?? '$title. ${lines.map((l) => l.$2).join('. ')}', force: true),
              icon: const Icon(Icons.volume_up_rounded, color: C.green, size: 28),
            ),
          ]),
          const SizedBox(height: 4),
          ...lines.map((l) => Padding(
                padding: const EdgeInsets.symmetric(vertical: 5),
                child: Row(children: [
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(color: C.green.withValues(alpha: 0.1), shape: BoxShape.circle),
                    child: Icon(l.$1, color: C.green, size: 22),
                  ),
                  const SizedBox(width: 12),
                  Expanded(child: Text(tr(l.$2), style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600))),
                ]),
              )),
          const SizedBox(height: 14),
          Row(children: [
            Expanded(
              child: OutlinedButton.icon(
                onPressed: () => Navigator.pop(ctx, false),
                icon: const Icon(Icons.close_rounded, color: Colors.red),
                label: Text(tr('No'), style: const TextStyle(color: Colors.red)),
                style: OutlinedButton.styleFrom(side: const BorderSide(color: Colors.red), minimumSize: const Size(0, 54)),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              flex: 2,
              child: ElevatedButton.icon(
                onPressed: () {
                  HapticFeedback.mediumImpact();
                  Navigator.pop(ctx, true);
                },
                icon: const Icon(Icons.check_rounded),
                label: Text(tr(yes)),
                style: ElevatedButton.styleFrom(backgroundColor: C.green, foregroundColor: Colors.white, minimumSize: const Size(0, 54)),
              ),
            ),
          ]),
        ]),
      ),
    ),
  );
  Speak.stop();
  return ok == true;
}
