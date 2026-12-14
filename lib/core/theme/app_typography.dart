import 'package:flutter/material.dart';

import 'app_colors.dart';

/// Editorial typography scale for Klean Cors.
///
/// Prioritizes generous line heights, clear hierarchy, and tabular numerals
/// for schedules, durations, counts, and timestamps.
TextTheme buildTextTheme(KleanColors colors) {
  return TextTheme(
    displaySmall: TextStyle(
      fontSize: 32,
      fontWeight: FontWeight.w600,
      height: 1.15,
      letterSpacing: -0.6,
      color: colors.inkPrimary,
    ),
    headlineMedium: TextStyle(
      fontSize: 26,
      fontWeight: FontWeight.w600,
      height: 1.2,
      letterSpacing: -0.45,
      color: colors.inkPrimary,
    ),
    headlineSmall: TextStyle(
      fontSize: 22,
      fontWeight: FontWeight.w600,
      height: 1.25,
      letterSpacing: -0.3,
      color: colors.inkPrimary,
    ),
    titleLarge: TextStyle(
      fontSize: 18,
      fontWeight: FontWeight.w600,
      height: 1.3,
      letterSpacing: -0.2,
      color: colors.inkPrimary,
    ),
    titleMedium: TextStyle(
      fontSize: 16,
      fontWeight: FontWeight.w600,
      height: 1.35,
      letterSpacing: -0.1,
      color: colors.inkPrimary,
    ),
    titleSmall: TextStyle(
      fontSize: 14,
      fontWeight: FontWeight.w600,
      height: 1.35,
      letterSpacing: 0.0,
      color: colors.inkPrimary,
    ),
    bodyLarge: TextStyle(
      fontSize: 16,
      fontWeight: FontWeight.w400,
      height: 1.5,
      letterSpacing: 0.0,
      color: colors.inkPrimary,
    ),
    bodyMedium: TextStyle(
      fontSize: 14,
      fontWeight: FontWeight.w400,
      height: 1.5,
      letterSpacing: 0.0,
      color: colors.inkSecondary,
    ),
    labelLarge: TextStyle(
      fontSize: 14,
      fontWeight: FontWeight.w600,
      height: 1.25,
      letterSpacing: 0.1,
      color: colors.inkPrimary,
    ),
    labelMedium: TextStyle(
      fontSize: 12,
      fontWeight: FontWeight.w600,
      height: 1.25,
      letterSpacing: 0.2,
      color: colors.inkSecondary,
    ),
    labelSmall: TextStyle(
      fontSize: 11,
      fontWeight: FontWeight.w500,
      height: 1.2,
      letterSpacing: 0.25,
      color: colors.inkMuted,
    ),
  );
}

/// Applies `FontFeature.tabularFigures()` to [base] for aligned times,
/// counts, and durations.
TextStyle tabular(TextStyle base) {
  return base.copyWith(
    fontFeatures: const <FontFeature>[FontFeature.tabularFigures()],
  );
}

/// Convenience typography extensions for applying tabular numerals inline.
extension KleanTextStyleX on TextStyle {
  /// Returns a copy of this style with tabular figure metrics enabled.
  TextStyle get tabular => copyWith(
        fontFeatures: const <FontFeature>[FontFeature.tabularFigures()],
      );
}
