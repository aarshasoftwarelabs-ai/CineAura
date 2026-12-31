import 'package:flutter/material.dart';

/// Ambient Cinema dark theme tokens and glassmorphism helpers for CineAura.
class CineAuraTheme {
  const CineAuraTheme._();

  static const Color obsidian = Color(0xFF090A0F);
  static const Color deepTheater = Color(0xFF040508);
  static const Color smokedCharcoal = Color(0xFF12141D);
  static const Color glassFill = Color(0xB8222530);
  static const Color glassBorder = Color(0x28FFFFFF);

  static const Color brandMorpich = Color(0xFF00697D);
  static const Color brandMorpichTint = Color(0xFF4FB8CC);

  static const Color primaryViolet = brandMorpich;
  static const Color accentAmber = brandMorpich;
  static const Color goldHighlight = brandMorpichTint;
  static const Color crimsonCurtain = Color(0xFF7F1D1D);
  static const Color successGreen = Color(0xFF22C55E);

  /// Pure solo Morpich accent (zero gradient) preserved on shared decorations.
  static const LinearGradient primaryCtaGradient = LinearGradient(
    colors: [brandMorpich, brandMorpich],
    begin: Alignment.centerLeft,
    end: Alignment.centerRight,
  );

  static ThemeData darkTheme() {
    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.dark,
      scaffoldBackgroundColor: obsidian,
      colorScheme: const ColorScheme.dark(
        primary: brandMorpich,
        secondary: brandMorpich,
        surface: smokedCharcoal,
        onPrimary: Colors.white,
        onSecondary: Colors.white,
        onSurface: Colors.white,
      ),
      appBarTheme: const AppBarTheme(
        backgroundColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
      ),
      snackBarTheme: SnackBarThemeData(
        backgroundColor: smokedCharcoal,
        contentTextStyle: const TextStyle(color: Colors.white, fontSize: 13),
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: const BorderSide(color: glassBorder),
        ),
      ),
      textTheme: const TextTheme(
        headlineMedium: TextStyle(
          fontWeight: FontWeight.w800,
          letterSpacing: -0.4,
          color: Colors.white,
        ),
        titleLarge: TextStyle(
          fontWeight: FontWeight.w700,
          letterSpacing: -0.2,
          color: Colors.white,
        ),
        bodyMedium: TextStyle(
          color: Color(0xFFD1D5DB),
          height: 1.4,
        ),
      ),
    );
  }
}
