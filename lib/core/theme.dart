import 'package:flutter/material.dart';

/// Pure-black dark theme palette for Momucoo.
class AppColors {
  static const primary = Color(0xFFE74C3C); // vibrant crimson accent
  static const primaryDark = Color(0xFFC0392B);
  static const ink = Color(0xFFFFFFFF); // primary headings / crisp white text
  static const inkSoft = Color(0xFFD1D5DB); // secondary readable text
  static const muted = Color(0xFF9CA3AF); // muted captions & labels
  static const grey = Color(0xFF6B7280);
  static const accent = Color(0xFFF87171); // soft crimson highlight
  static const accentDark = Color(0xFFDC2626);
  static const peach = Color(0xFFFCA5A5);
  static const peachBg = Color(0xFF161616); // dark surface tint
  static const cream = Color(0xFF000000); // pure black page background
  static const border = Color(0xFF262626); // subtle dark border
  static const borderAlt = Color(0xFF333333);
  static const success = Color(0xFF22C55E);
  static const successBg = Color(0xFF0B2415);
  static const warning = Color(0xFFF59E0B);
}

class AppTheme {
  static const bodyFont = 'Arial';
  static const displayFont = 'Georgia';

  static ThemeData light() {
    final base = ThemeData(
      useMaterial3: true,
      brightness: Brightness.dark,
      colorScheme: const ColorScheme.dark(
        primary: AppColors.primary,
        onPrimary: Colors.white,
        secondary: AppColors.accent,
        onSecondary: Colors.white,
        surface: Color(0xFF0D0D0D),
        onSurface: Colors.white,
        error: Color(0xFFF87171),
      ),
      scaffoldBackgroundColor: Colors.black,
      canvasColor: const Color(0xFF0A0A0A),
      fontFamily: bodyFont,
    );
    final radius = BorderRadius.circular(12);
    return base.copyWith(
      textTheme: base.textTheme
          .apply(bodyColor: AppColors.ink, displayColor: AppColors.ink)
          .copyWith(
            headlineLarge: const TextStyle(
              fontFamily: displayFont,
              fontSize: 32,
              fontWeight: FontWeight.w700,
              color: Colors.white,
            ),
            headlineMedium: const TextStyle(
              fontFamily: displayFont,
              fontSize: 24,
              fontWeight: FontWeight.w700,
              color: Colors.white,
            ),
            titleLarge: const TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.w700,
              color: Colors.white,
            ),
          ),
      appBarTheme: const AppBarTheme(
        backgroundColor: Color(0xFF0A0A0A),
        foregroundColor: Colors.white,
        elevation: 0,
        surfaceTintColor: Colors.transparent,
      ),
      drawerTheme: const DrawerThemeData(
        backgroundColor: Color(0xFF0A0A0A),
        surfaceTintColor: Colors.transparent,
      ),
      dividerTheme: const DividerThemeData(color: AppColors.border),
      listTileTheme: const ListTileThemeData(
        iconColor: Color(0xFFD1D5DB),
        textColor: Colors.white,
      ),
      chipTheme: base.chipTheme.copyWith(
        backgroundColor: const Color(0xFF161616),
        labelStyle: const TextStyle(color: Color(0xFFE5E7EB), fontSize: 12),
        side: const BorderSide(color: AppColors.border),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: AppColors.primary,
          foregroundColor: Colors.white,
          padding: const EdgeInsets.all(15),
          textStyle: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
          shape: RoundedRectangleBorder(borderRadius: radius),
          elevation: 0,
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: Colors.white,
          side: const BorderSide(color: AppColors.borderAlt),
          padding: const EdgeInsets.all(15),
          shape: RoundedRectangleBorder(borderRadius: radius),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: const Color(0xFF161616),
        hintStyle: const TextStyle(color: Color(0xFF6B7280)),
        prefixIconColor: const Color(0xFF9CA3AF),
        suffixIconColor: const Color(0xFF9CA3AF),
        border: OutlineInputBorder(
          borderRadius: radius,
          borderSide: const BorderSide(color: AppColors.borderAlt),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: radius,
          borderSide: const BorderSide(color: AppColors.borderAlt),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: radius,
          borderSide: const BorderSide(color: AppColors.primary, width: 1.5),
        ),
      ),
      cardTheme: CardThemeData(
        color: const Color(0xFF0D0D0D),
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
          side: const BorderSide(color: AppColors.border),
        ),
      ),
    );
  }
}
