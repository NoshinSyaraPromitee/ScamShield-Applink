import 'package:flutter/material.dart';
import 'package:scamshield/core/theme/app_colors.dart';

abstract final class AppTheme {
  static const fontFamily = 'Kalpurush';
  static const fontFallback = ['Noto Sans Bengali', 'Roboto'];

  /// Built from the current look (AppColors.use). The bright look is a little
  /// more compact; the classic look keeps the large sizes for older readers.
  static ThemeData light() {
    final bright = AppColors.isBright;
    final k = bright ? 0.9 : 1.0;
    final buttonHeight = bright ? 60.0 : 68.0;
    final corner = bright ? 18.0 : 20.0;

    final scheme = ColorScheme.fromSeed(
      seedColor: AppColors.neel,
      primary: AppColors.neel,
      onPrimary: Colors.white,
      surface: AppColors.paper,
      onSurface: AppColors.ink,
      error: AppColors.danger,
    );
    final base = ThemeData(
      useMaterial3: true,
      colorScheme: scheme,
      scaffoldBackgroundColor: AppColors.chalk,
    );

    // Kalpurush (bundled in assets/fonts) for Bangla and English.
    TextStyle hind(double size, FontWeight weight, {double height = 1.3, Color? color}) => TextStyle(
          fontFamily: fontFamily,
          fontFamilyFallback: fontFallback,
          fontSize: (size * k).roundToDouble(),
          fontWeight: weight,
          height: height,
          color: color ?? AppColors.ink,
        );

    final text = base.textTheme
        .apply(fontFamily: fontFamily, bodyColor: AppColors.ink, displayColor: AppColors.ink)
        .copyWith(
          displaySmall: hind(34, FontWeight.w700, height: 1.2),
          headlineMedium: hind(28, FontWeight.w700, height: 1.25),
          titleLarge: hind(24, FontWeight.w700),
          titleMedium: hind(20, FontWeight.w600),
          bodyLarge: hind(20, FontWeight.w500, height: 1.45),
          bodyMedium: hind(18, FontWeight.w400, height: 1.45),
          bodySmall: hind(16, FontWeight.w400, height: 1.4, color: AppColors.muted),
          labelLarge: hind(20, FontWeight.w700),
        );

    final rounded = RoundedRectangleBorder(borderRadius: BorderRadius.circular(corner));
    OutlineInputBorder field(Color color, double width) => OutlineInputBorder(
          borderRadius: BorderRadius.circular(corner),
          borderSide: BorderSide(color: color, width: width),
        );

    return base.copyWith(
      textTheme: text,
      iconTheme: IconThemeData(size: 30, color: AppColors.ink),
      appBarTheme: AppBarTheme(
        backgroundColor: AppColors.chalk,
        foregroundColor: AppColors.ink,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        toolbarHeight: bright ? 68 : 76,
        titleTextStyle: text.titleLarge,
        iconTheme: IconThemeData(size: 32, color: AppColors.ink),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          minimumSize: Size.fromHeight(buttonHeight),
          textStyle: text.labelLarge,
          shape: rounded,
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          minimumSize: Size.fromHeight(buttonHeight),
          textStyle: text.labelLarge,
          shape: rounded,
          side: BorderSide(color: AppColors.neel, width: 2),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: AppColors.paper,
        contentPadding: const EdgeInsets.all(20),
        hintStyle: text.bodyLarge?.copyWith(color: AppColors.muted),
        border: field(AppColors.line, 2),
        enabledBorder: field(AppColors.line, 2),
        focusedBorder: field(AppColors.neel, 3),
        errorBorder: field(AppColors.danger, 2),
        focusedErrorBorder: field(AppColors.danger, 3),
        errorStyle: text.bodySmall?.copyWith(color: AppColors.danger),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: AppColors.neelDeep,
        contentTextStyle: text.bodyLarge?.copyWith(color: Colors.white),
      ),
    );
  }
}