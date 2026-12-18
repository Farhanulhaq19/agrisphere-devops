import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:agrisphere/presentation/shared/i18n/app_lang.dart';
import 'package:agrisphere/presentation/shared/theme/app_theme.dart';
import 'package:agrisphere/presentation/shared/widgets/ux.dart';
import 'package:agrisphere/presentation/shared/widgets/language_gate.dart';
import 'package:agrisphere/services/device/speak.dart';
import 'package:agrisphere/presentation/shared/widgets/urdu_keyboard.dart';
import 'package:agrisphere/services/api/agri_api.dart';
import 'package:agrisphere/services/api/api_service.dart';
import 'package:agrisphere/presentation/auth/screens/onboarding_screen.dart';
import 'package:agrisphere/presentation/auth/screens/startup_screen.dart';
import 'package:agrisphere/presentation/farm/screens/farmer_buyer_shell.dart';

final appNavigator = GlobalKey<NavigatorState>();

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await AppLang.load();
  await AppPrefs.load();
  await Speak.load();
  await UrduKeyboard.load();
  var handling = false;
  AgriApi.onSessionExpired = () async {
    if (handling) return;
    handling = true;
    await ApiService.instance.logout();
    AgriApi.token = null;
    await AgriApi.clearCache();
    final nav = appNavigator.currentState;
    if (nav != null) {
      nav.pushAndRemoveUntil(MaterialPageRoute(builder: (_) => const OnboardingScreen()), (r) => false);
      final ctx = appNavigator.currentContext;
      if (ctx != null && ctx.mounted) {
        ScaffoldMessenger.of(ctx).showSnackBar(SnackBar(content: Text(tr('Your session expired. Please log in again.'))));
      }
    }
    handling = false;
  };
  runApp(const AgriSphereApp());
}

class AgriSphereApp extends StatelessWidget {
  const AgriSphereApp({super.key});

  @override
  Widget build(BuildContext context) {
    // Flutter's own words (date picker, copy / paste menu...) follow the app language too
    return ValueListenableBuilder<bool>(
      valueListenable: AppLang.urdu,
      builder: (context, ur, _) => MaterialApp(
      locale: Locale(ur ? 'ur' : 'en'),
      supportedLocales: const [Locale('en'), Locale('ur')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      navigatorKey: appNavigator,
      title: tr('AgriSphere'),
      debugShowCheckedModeBanner: false,
      theme: ur ? AppTheme.urdu : AppTheme.light,
      builder: (c, child) => langDirection(c, UrduKeyboardHost(child: appShell(c, child))),
      // first launch: pick the language by tapping a flag
      home: const LanguageGate(child: StartupScreen()),
      routes: {'/farmer': (_) => const FarmerBuyerShell()},
      ),
    );
  }
}
