import 'package:flutter/material.dart';

/// Warm charcoal palette with a single saffron accent.
/// Kept deliberately small so every screen reads as one system.
abstract final class AppColors {
  static const background = Color(0xFF0E0E11);
  static const surface = Color(0xFF17171B);
  static const surfaceRaised = Color(0xFF212127);
  static const hairline = Color(0xFF2B2B32);
  static const ivory = Color(0xFFF2EDE4);
  static const muted = Color(0xFF928E86);
  static const faint = Color(0xFF5E5C57);
  static const saffron = Color(0xFFE9A13B);
  static const live = Color(0xFFE5484D);

  /// Logo plates: broadcaster logos are designed for light backgrounds,
  /// so they sit on a warm off-white plate rather than on the dark surface.
  static const plate = Color(0xFFD2CCC2);
  static const plateFocused = Color(0xFFF6F2EB);
}

abstract final class AppFonts {
  static const display = 'BarlowSemiCondensed';
  static const body = 'Barlow';
}

abstract final class AppText {
  static const eyebrow = TextStyle(
    fontFamily: AppFonts.display,
    fontWeight: FontWeight.w600,
    fontSize: 14,
    letterSpacing: 2.4,
    color: AppColors.saffron,
  );

  static const caption = TextStyle(
    fontFamily: AppFonts.body,
    fontWeight: FontWeight.w500,
    fontSize: 14,
    color: AppColors.muted,
  );
}

/// The whole UI is laid out on a fixed 1280-wide canvas and scaled to the
/// projector's real resolution, so it looks identical at 720p, 1080p or 4K
/// regardless of the density the device reports.
const double kDesignWidth = 1280;

ThemeData buildAppTheme() {
  return ThemeData(
    useMaterial3: true,
    brightness: Brightness.dark,
    scaffoldBackgroundColor: AppColors.background,
    fontFamily: AppFonts.body,
    colorScheme: const ColorScheme.dark(
      primary: AppColors.saffron,
      surface: AppColors.surface,
      onSurface: AppColors.ivory,
    ),
    splashFactory: NoSplash.splashFactory,
    highlightColor: Colors.transparent,
    focusColor: Colors.transparent,
    hoverColor: Colors.transparent,
    progressIndicatorTheme: const ProgressIndicatorThemeData(
      color: AppColors.saffron,
      linearTrackColor: AppColors.hairline,
    ),
  );
}
