import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

class AppColors {
  static const background = Color(0xFF0E1411);
  static const surface = Color(0xFF16201B);
  static const surfaceElevated = Color(0xFF1C2922);
  static const border = Color(0xFF24342B);

  static const heroEmerald = Color(0xFF13402E);
  static const heroEmeraldLight = Color(0xFF1A523B);

  static const mint = Color(0xFF8ED8B5);
  static const mintDim = Color(0xFF234736);
  static const gold = Color(0xFFE2B96F);
  static const goldDim = Color(0xFF2B281E);
  static const warningYellow = Color(0xFFFFD54F);
  static const warningYellowDim = Color(0xFF332B14);
  static const error = Color(0xFFE57373);
  static const errorDim = Color(0xFF2D1E1E);

  static const textPrimary = Color(0xFFF3F6F4);
  static const textSecondary = Color(0xFF9BA8A1);
  static const textMuted = Color(0xFF6B7871);
  static const ctaLight = Color(0xFFF1F5F2);
}

class AppTheme {
  static ThemeData darkTheme() {
    final baseTextTheme = GoogleFonts.cairoTextTheme(ThemeData.dark().textTheme);

    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.dark,
      scaffoldBackgroundColor: AppColors.background,
      colorScheme: const ColorScheme.dark(
        primary: AppColors.mint,
        secondary: AppColors.gold,
        surface: AppColors.surface,
        error: AppColors.error,
        onPrimary: AppColors.background,
        onSurface: AppColors.textPrimary,
      ),
      textTheme: baseTextTheme.apply(
        bodyColor: AppColors.textPrimary,
        displayColor: AppColors.textPrimary,
      ),
      appBarTheme: AppBarTheme(
        backgroundColor: AppColors.background,
        elevation: 0,
        centerTitle: false,
        titleTextStyle: GoogleFonts.cairo(
          color: AppColors.textPrimary,
          fontSize: 20,
          fontWeight: FontWeight.w700,
        ),
        iconTheme: const IconThemeData(color: AppColors.textPrimary),
      ),
      cardTheme: CardThemeData(
        color: AppColors.surface,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
          side: const BorderSide(color: AppColors.border, width: 1),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: AppColors.surface,
        hintStyle: const TextStyle(color: AppColors.textMuted),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(18),
          borderSide: const BorderSide(color: AppColors.border),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(18),
          borderSide: const BorderSide(color: AppColors.border),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(18),
          borderSide: const BorderSide(color: AppColors.mint),
        ),
      ),
    );
  }

  static String? _quranFontFamily;

  static TextStyle quranTextStyle({double fontSize = 24, Color? color}) {
    _quranFontFamily ??= GoogleFonts.amiriQuran().fontFamily;
    return TextStyle(
      fontFamily: _quranFontFamily,
      fontSize: fontSize,
      height: 2.0,
      color: color ?? AppColors.textPrimary,
    );
  }
}
