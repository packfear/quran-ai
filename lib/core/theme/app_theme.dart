import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

class AppColors {
  static bool _isDark = true;

  static bool get isDark => _isDark;

  static void syncBrightness(Brightness brightness) {
    _isDark = brightness == Brightness.dark;
  }

  static Color get background =>
      _isDark ? const Color(0xFF0E1411) : const Color(0xFFF6F2E9);
  static Color get surface =>
      _isDark ? const Color(0xFF16201B) : const Color(0xFFFCF9F2);
  static Color get surfaceElevated =>
      _isDark ? const Color(0xFF1C2922) : const Color(0xFFF0EADF);
  static Color get border =>
      _isDark ? const Color(0xFF24342B) : const Color(0xFFE0D9C8);

  static Color get heroEmerald =>
      _isDark ? const Color(0xFF13402E) : const Color(0xFFE1EFE7);
  static Color get heroEmeraldLight =>
      _isDark ? const Color(0xFF1A523B) : const Color(0xFFCDE5D8);

  static Color get mint =>
      _isDark ? const Color(0xFF8ED8B5) : const Color(0xFF1B5E43);
  static Color get mintDim =>
      _isDark ? const Color(0xFF234736) : const Color(0xFFDCEEE5);
  static Color get gold =>
      _isDark ? const Color(0xFFE2B96F) : const Color(0xFFA8741F);
  static Color get goldDim =>
      _isDark ? const Color(0xFF2B281E) : const Color(0xFFF5EBD6);
  static Color get warningYellow =>
      _isDark ? const Color(0xFFFFD54F) : const Color(0xFFC78B10);
  static Color get warningYellowDim =>
      _isDark ? const Color(0xFF332B14) : const Color(0xFFFAF0D6);
  static Color get error =>
      _isDark ? const Color(0xFFE57373) : const Color(0xFFC63E3E);
  static Color get errorDim =>
      _isDark ? const Color(0xFF2D1E1E) : const Color(0xFFF9E2E2);

  static Color get textPrimary =>
      _isDark ? const Color(0xFFF0F2ED) : const Color(0xFF1D2621);
  static Color get textSecondary =>
      _isDark ? const Color(0xFF9BA8A1) : const Color(0xFF5A6860);
  static Color get textMuted =>
      _isDark ? const Color(0xFF6B7871) : const Color(0xFF849189);
  static Color get ctaLight =>
      _isDark ? const Color(0xFFF1F5F2) : const Color(0xFF1B5E43);
}

class AppTheme {
  static ThemeData darkTheme() {
    AppColors.syncBrightness(Brightness.dark);
    return _buildTheme(Brightness.dark);
  }

  static ThemeData lightTheme() {
    AppColors.syncBrightness(Brightness.light);
    return _buildTheme(Brightness.light);
  }

  static ThemeData _buildTheme(Brightness brightness) {
    final isDark = brightness == Brightness.dark;
    final baseTheme =
        isDark ? ThemeData.dark() : ThemeData.light();
    final baseTextTheme = GoogleFonts.cairoTextTheme(baseTheme.textTheme);

    final bg = isDark ? const Color(0xFF0E1411) : const Color(0xFFF6F2E9);
    final surface = isDark ? const Color(0xFF16201B) : const Color(0xFFFCF9F2);
    final border = isDark ? const Color(0xFF24342B) : const Color(0xFFE0D9C8);
    final mint = isDark ? const Color(0xFF8ED8B5) : const Color(0xFF1B5E43);
    final gold = isDark ? const Color(0xFFE2B96F) : const Color(0xFFA8741F);
    final error = isDark ? const Color(0xFFE57373) : const Color(0xFFC63E3E);
    final textPrimary =
        isDark ? const Color(0xFFF0F2ED) : const Color(0xFF1D2621);
    final textMuted =
        isDark ? const Color(0xFF6B7871) : const Color(0xFF849189);

    return ThemeData(
      useMaterial3: true,
      brightness: brightness,
      scaffoldBackgroundColor: bg,
      colorScheme: ColorScheme(
        brightness: brightness,
        primary: mint,
        onPrimary: bg,
        secondary: gold,
        onSecondary: bg,
        error: error,
        onError: bg,
        surface: surface,
        onSurface: textPrimary,
      ),
      textTheme: baseTextTheme.apply(
        bodyColor: textPrimary,
        displayColor: textPrimary,
      ),
      appBarTheme: AppBarTheme(
        backgroundColor: bg,
        elevation: 0,
        centerTitle: false,
        titleTextStyle: GoogleFonts.cairo(
          color: textPrimary,
          fontSize: 20,
          fontWeight: FontWeight.w700,
        ),
        iconTheme: IconThemeData(color: textPrimary),
      ),
      cardTheme: CardThemeData(
        color: surface,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
          side: BorderSide(color: border, width: 1),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: surface,
        hintStyle: TextStyle(color: textMuted),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(18),
          borderSide: BorderSide(color: border),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(18),
          borderSide: BorderSide(color: border),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(18),
          borderSide: BorderSide(color: mint),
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
