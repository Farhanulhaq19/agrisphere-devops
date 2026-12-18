import 'package:flutter/material.dart';
import 'package:agrisphere/presentation/shared/theme/app_theme.dart';
import 'package:agrisphere/presentation/auth/screens/onboarding_screen.dart';
import 'package:agrisphere/presentation/auth/screens/role_gate_screen.dart';
import 'package:agrisphere/business/auth/auth_logic.dart';

/// First screen: if the person ticked "Remember me" and has a saved login,
/// open their home straight away. Otherwise show onboarding / login.
class StartupScreen extends StatefulWidget {
  const StartupScreen({super.key});

  @override
  State<StartupScreen> createState() => _StartupScreenState();
}

class _StartupScreenState extends State<StartupScreen> {
  @override
  void initState() {
    super.initState();
    _decide();
  }

  Future<void> _decide() async {
    Widget next = const OnboardingScreen();
    try {
      final s = await AuthLogic.api.session();
      final remember = await AuthLogic.api.remembered();
      if (s != null && remember) next = const RoleGateScreen();
    } catch (_) {}
    if (!mounted) return;
    Navigator.pushReplacement(context, MaterialPageRoute(builder: (_) => next));
  }

  @override
  Widget build(BuildContext context) {
    return const Scaffold(
      backgroundColor: AppColors.primary,
      body: Center(child: CircularProgressIndicator(color: Colors.white)),
    );
  }
}
