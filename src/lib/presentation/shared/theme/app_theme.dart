import 'package:flutter/material.dart';

class AppColors {
  static const Color primary = Color(0xFF2E9B52);
  static const Color dark = Color(0xFF0F5A32);
  static const Color light = Color(0xFF3DAF63);
  static const Color bg = Color(0xFFF1F5F2);
  static const Color text = Color(0xFF1B2B22);
  static const Color muted = Color(0xFF6B7C72);
  static const Color border = Color(0xFFE3EBE5);
  static const Color sun = Color(0xFFF5C342);

  static const LinearGradient headerGradient = LinearGradient(
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
    colors: [Color(0xFF0F5A32), Color(0xFF2E9B52)],
  );

  static const LinearGradient buttonGradient = LinearGradient(
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
    colors: [Color(0xFF3DAF63), Color(0xFF237A41)],
  );
}

/// Urdu script font (Noto Nastaliq Urdu, bundled in assets/fonts). English words and
/// numbers inside Urdu text fall back to the normal font.
const String kUrduFont = 'NotoNastaliqUrdu';

class AppTheme {
  /// English theme.
  static ThemeData get light => build(urdu: false);

  /// Urdu theme: Nastaliq font everywhere, with a fixed line height so the tall letters
  /// stay readable without pushing buttons, cards and the bottom bar out of shape.
  static ThemeData get urdu => build(urdu: true);

  // Nastaliq letters are tall: without a fixed height every line would take almost
  // twice the space. 1.7 keeps them clear and lines evenly spaced.
  static const double _urduLineHeight = 1.7;

  // Large, high-contrast controls: easy to see and hard to miss with a finger.
  static ThemeData build({required bool urdu}) {
    TextStyle s(double size, [FontWeight? weight]) => TextStyle(
          fontSize: size,
          fontWeight: weight,
          fontFamily: urdu ? kUrduFont : null,
          height: urdu ? _urduLineHeight : null,
          leadingDistribution: urdu ? TextLeadingDistribution.even : null,
        );
    final theme = ThemeData(
      useMaterial3: true,
      fontFamily: urdu ? kUrduFont : null,
      colorScheme: ColorScheme.fromSeed(seedColor: AppColors.primary),
      scaffoldBackgroundColor: AppColors.bg,
      primaryColor: AppColors.primary,
      materialTapTargetSize: MaterialTapTargetSize.padded,
      visualDensity: VisualDensity.standard,
      iconTheme: const IconThemeData(size: 24),
      textTheme: TextTheme(
        bodyLarge: s(16),
        bodyMedium: s(14.5),
        labelLarge: s(15, FontWeight.w700),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          minimumSize: const Size(64, 50),
          textStyle: s(15.5, FontWeight.w800),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          minimumSize: const Size(64, 48),
          textStyle: s(15, FontWeight.w700),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(minimumSize: const Size(48, 48), textStyle: s(15.5, FontWeight.w700)),
      ),
      inputDecorationTheme: InputDecorationTheme(
        contentPadding: EdgeInsets.symmetric(horizontal: 14, vertical: urdu ? 10 : 14),
        labelStyle: s(16),
        hintStyle: s(15.5),
        // Urdu labels and errors can be long: let them wrap instead of being cut with "..."
        errorMaxLines: 3,
        helperMaxLines: 3,
      ),
      chipTheme: ChipThemeData(
        labelStyle: s(14, FontWeight.w600),
        padding: EdgeInsets.symmetric(horizontal: 10, vertical: urdu ? 2 : 6),
      ),
      navigationBarTheme: NavigationBarThemeData(
        height: urdu ? 74 : 68,
        labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
        iconTheme: const WidgetStatePropertyAll(IconThemeData(size: 26)),
        labelTextStyle: WidgetStatePropertyAll(s(12.5, FontWeight.w700)),
      ),
      floatingActionButtonTheme: FloatingActionButtonThemeData(
        extendedTextStyle: s(15, FontWeight.w800),
        extendedSizeConstraints: BoxConstraints.tightFor(height: urdu ? 56 : 52),
      ),
    );
    if (!urdu) return theme;
    // Every remaining text style (titles, labels, dialogs, menus) gets the Urdu font and line height too.
    TextStyle? u(TextStyle? t) => t?.copyWith(fontFamily: kUrduFont, height: _urduLineHeight, leadingDistribution: TextLeadingDistribution.even);
    TextTheme all(TextTheme t) => TextTheme(
          displayLarge: u(t.displayLarge), displayMedium: u(t.displayMedium), displaySmall: u(t.displaySmall),
          headlineLarge: u(t.headlineLarge), headlineMedium: u(t.headlineMedium), headlineSmall: u(t.headlineSmall),
          titleLarge: u(t.titleLarge), titleMedium: u(t.titleMedium), titleSmall: u(t.titleSmall),
          bodyLarge: u(t.bodyLarge), bodyMedium: u(t.bodyMedium), bodySmall: u(t.bodySmall),
          labelLarge: u(t.labelLarge), labelMedium: u(t.labelMedium), labelSmall: u(t.labelSmall),
        );
    return theme.copyWith(textTheme: all(theme.textTheme), primaryTextTheme: all(theme.primaryTextTheme));
  }
}
