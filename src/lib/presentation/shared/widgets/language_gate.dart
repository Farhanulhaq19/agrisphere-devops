import 'package:flutter/material.dart';
import 'package:agrisphere/presentation/shared/widgets/farmer_photo.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:agrisphere/presentation/shared/i18n/app_lang.dart';
import 'package:agrisphere/presentation/shared/widgets/app_ui.dart';
import 'package:agrisphere/business/shared/shared_logic.dart';

/// First launch only: choose the language by tapping a big flag (no reading needed),
/// then the normal start screen opens. The choice can be changed later from the top bar.
class LanguageGate extends StatefulWidget {
  final Widget child;
  const LanguageGate({super.key, required this.child});
  @override
  State<LanguageGate> createState() => _LanguageGateState();
}

class _LanguageGateState extends State<LanguageGate> {
  static const _k = 'language_chosen';
  bool? _chosen;

  @override
  void initState() {
    super.initState();
    SharedPreferences.getInstance().then((p) {
      if (mounted) setState(() => _chosen = p.getBool(_k) ?? false);
    }).catchError((_) {
      if (mounted) setState(() => _chosen = true);
    });
  }

  Future<void> _pick(bool urdu) async {
    HapticFeedback.mediumImpact();
    await AppLang.set(urdu);
    try {
      await (await SharedPreferences.getInstance()).setBool(_k, true);
    } catch (_) {}
    if (!mounted) return;
    setState(() => _chosen = true);
    Speak.say('Welcome to AgriSphere');
  }

  Widget _option(String flag, String name, String hint, bool urdu) => Expanded(
        child: Material(
          color: Colors.white,
          borderRadius: BorderRadius.circular(24),
          elevation: 3,
          child: InkWell(
            borderRadius: BorderRadius.circular(24),
            onTap: () => _pick(urdu),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 26, horizontal: 10),
              child: Column(children: [
                Text(tr(flag), style: const TextStyle(fontSize: 64)),
                const SizedBox(height: 10),
                Text(tr(name), style: const TextStyle(fontSize: 28, fontWeight: FontWeight.w900, color: C.dark)),
                const SizedBox(height: 4),
                Text(tr(hint), textAlign: TextAlign.center, style: const TextStyle(fontSize: 13, color: C.grey)),
              ]),
            ),
          ),
        ),
      );

  @override
  Widget build(BuildContext context) {
    if (_chosen == null) return const Scaffold(backgroundColor: C.green, body: SizedBox());
    if (_chosen == true) return widget.child;
    return Scaffold(
      backgroundColor: C.green,
      body: Stack(fit: StackFit.expand, children: [
        const FarmerBackdrop(shade: 0.6),
        SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
            Image.asset('assets/img/2_mark_transparent.png', height: 110, errorBuilder: (_, _, _) => const Icon(Icons.eco, size: 90, color: Colors.white)),
            const SizedBox(height: 14),
            Text(tr('AgriSphere'), style: TextStyle(color: Colors.white, fontSize: 32, fontWeight: FontWeight.w900)),
            const SizedBox(height: 28),
            Text(tr('زبان منتخب کریں  •  Choose language'), textAlign: TextAlign.center, style: TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.w700)),
            const SizedBox(height: 18),
            Row(children: [
              _option('🇵🇰', 'اردو', 'یہاں دبائیں', true),
              const SizedBox(width: 14),
              _option('🇬🇧', 'English', 'Tap here', false),
            ]),
            const SizedBox(height: 24),
            const Icon(Icons.touch_app_rounded, color: Colors.white, size: 46),
          ]),
        ),
      ),
      ]),
    );
  }
}
