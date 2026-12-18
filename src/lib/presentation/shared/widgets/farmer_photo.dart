import 'dart:math';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// Full-screen farmer photo for the first screens. A random photo from assets/photos/farmer_* (or assets/img/farmers/)
/// is chosen once per app start (drop more .jpg/.png files there to add photos - no code change).
/// A green shade on top keeps white text readable.
class FarmerBackdrop extends StatefulWidget {
  final double shade; // 0..1, how strong the green overlay is
  const FarmerBackdrop({super.key, this.shade = 0.5});
  @override
  State<FarmerBackdrop> createState() => _FarmerBackdropState();
}

class _FarmerBackdropState extends State<FarmerBackdrop> {
  static String? _picked; // same photo on every first screen during one app start
  static const _fallback = ['assets/photos/farmer_1.jpg', 'assets/photos/farmer_2.jpg', 'assets/photos/farmer_3.jpg', 'assets/photos/farmer_4.jpg'];
  String? _photo = _picked;

  @override
  void initState() {
    super.initState();
    if (_picked == null) _pick();
  }

  Future<void> _pick() async {
    var list = _fallback;
    try {
      final manifest = await AssetManifest.loadFromAssetBundle(rootBundle);
      final found = manifest.listAssets().where((a) => (a.startsWith('assets/photos/farmer_') || a.startsWith('assets/img/farmers/')) && RegExp(r'\.(png|jpe?g|webp)$', caseSensitive: false).hasMatch(a)).toList();
      if (found.isNotEmpty) list = found;
    } catch (_) {}
    _picked = list[Random().nextInt(list.length)];
    if (mounted) setState(() => _photo = _picked);
  }

  @override
  Widget build(BuildContext context) => Stack(fit: StackFit.expand, children: [
        if (_photo != null)
          AnimatedOpacity(
            opacity: 1,
            duration: const Duration(milliseconds: 400),
            child: Image.asset(_photo!, fit: BoxFit.cover, errorBuilder: (_, _, _) => const SizedBox()),
          ),
        DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [
                const Color(0xFF0F5A32).withValues(alpha: widget.shade * 0.55),
                const Color(0xFF0F5A32).withValues(alpha: widget.shade),
                const Color(0xFF0F5A32).withValues(alpha: (widget.shade + 0.2).clamp(0, 1)),
              ],
            ),
          ),
        ),
      ]);
}
