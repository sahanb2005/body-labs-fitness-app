import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

class AppColors {
  static const Color voidBlack = Color(0xFF050608);
  static const Color carbonSurface = Color(0xFF0E1117);
  static const Color obsidianCard = Color(0xFF151922);
  static const Color obsidianElevated = Color(0xFF1C212E);
  static const Color glassBorder = Color(0xFF272E3F);

  static const Color crimson = Color(0xFFFF2424);
  static const Color crimsonGlow = Color(0xFFFF4040);
  static const Color crimsonDark = Color(0xFFB80F1A);

  static const Color white = Color(0xFFFFFFFF);
  static const Color silver = Color(0xFF9BA3B4);
  static const Color slate = Color(0xFF5D6678);

  static const Color emerald = Color(0xFF00E676);
  static const Color amber = Color(0xFFFFB300);
  static const Color cyan = Color(0xFF00D4FF);
}

class AppTheme {
  static TextStyle display({
    double size = 22,
    FontWeight weight = FontWeight.w700,
    Color color = AppColors.white,
    double letterSpacing = 1.2,
  }) {
    return GoogleFonts.orbitron(
      fontSize: size,
      fontWeight: weight,
      color: color,
      letterSpacing: letterSpacing,
    );
  }

  static TextStyle mono({
    double size = 14,
    FontWeight weight = FontWeight.w600,
    Color color = AppColors.white,
    double letterSpacing = 0.6,
  }) {
    return GoogleFonts.jetBrainsMono(
      fontSize: size,
      fontWeight: weight,
      color: color,
      letterSpacing: letterSpacing,
    );
  }

  static TextStyle body({
    double size = 14,
    FontWeight weight = FontWeight.w500,
    Color color = AppColors.white,
    double? height,
  }) {
    return GoogleFonts.plusJakartaSans(
      fontSize: size,
      fontWeight: weight,
      color: color,
      height: height,
    );
  }

  static ThemeData darkTheme() {
    final base = ThemeData.dark(useMaterial3: true);
    return base.copyWith(
      scaffoldBackgroundColor: AppColors.voidBlack,
      brightness: Brightness.dark,
      colorScheme: const ColorScheme.dark(
        primary: AppColors.crimson,
        secondary: AppColors.cyan,
        surface: AppColors.carbonSurface,
        error: AppColors.crimson,
        onPrimary: AppColors.white,
        onSecondary: AppColors.voidBlack,
        onSurface: AppColors.white,
      ),
      textTheme: GoogleFonts.plusJakartaSansTextTheme(base.textTheme).apply(
        bodyColor: AppColors.white,
        displayColor: AppColors.white,
      ),
      appBarTheme: AppBarTheme(
        backgroundColor: Colors.transparent,
        elevation: 0,
        centerTitle: false,
        titleTextStyle: display(size: 16, letterSpacing: 1.4),
        iconTheme: const IconThemeData(color: AppColors.white),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: AppColors.carbonSurface.withValues(alpha: 0.9),
        floatingLabelBehavior: FloatingLabelBehavior.always,
        labelStyle: body(color: AppColors.silver, size: 13),
        hintStyle: body(color: AppColors.slate, size: 13),
        prefixIconColor: AppColors.silver,
        suffixIconColor: AppColors.silver,
        contentPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: const BorderSide(color: AppColors.glassBorder),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: const BorderSide(color: AppColors.glassBorder),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: const BorderSide(color: AppColors.crimson, width: 1.6),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: const BorderSide(color: AppColors.amber),
        ),
      ),
      bottomSheetTheme: const BottomSheetThemeData(
        backgroundColor: AppColors.carbonSurface,
        modalBackgroundColor: AppColors.carbonSurface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
        ),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: AppColors.carbonSurface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(24),
          side: const BorderSide(color: AppColors.glassBorder),
        ),
      ),
      snackBarTheme: SnackBarThemeData(
        backgroundColor: AppColors.obsidianElevated,
        contentTextStyle: body(color: AppColors.white, size: 13),
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: const BorderSide(color: AppColors.glassBorder),
        ),
      ),
    );
  }
}
