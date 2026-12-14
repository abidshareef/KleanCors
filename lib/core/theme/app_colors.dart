import 'package:flutter/material.dart';

/// Semantic color tokens for the Klean Cors visual design system.
///
/// Built around natural editorial materials: warm off-white parchment in
/// light mode and deep warm obsidian charcoal in dark mode, paired with
/// muted terracotta, forest sage, warm amber, and crisp crimson accents.
@immutable
class KleanColors extends ThemeExtension<KleanColors> {
  const KleanColors({
    required this.background,
    required this.surface,
    required this.surfaceSubtle,
    required this.surfaceElevated,
    required this.inkPrimary,
    required this.inkSecondary,
    required this.inkMuted,
    required this.border,
    required this.borderStrong,
    required this.accent,
    required this.onAccent,
    required this.accentSoft,
    required this.sage,
    required this.sageSoft,
    required this.amber,
    required this.amberSoft,
    required this.danger,
    required this.dangerSoft,
  });

  final Color background;
  final Color surface;
  final Color surfaceSubtle;
  final Color surfaceElevated;
  final Color inkPrimary;
  final Color inkSecondary;
  final Color inkMuted;
  final Color border;
  final Color borderStrong;
  final Color accent;
  final Color onAccent;
  final Color accentSoft;
  final Color sage;
  final Color sageSoft;
  final Color amber;
  final Color amberSoft;
  final Color danger;
  final Color dangerSoft;

  /// Warm parchment light palette.
  static const KleanColors light = KleanColors(
    background: Color(0xFFF7F5F0),
    surface: Color(0xFFFFFFFF),
    surfaceSubtle: Color(0xFFEFECE6),
    surfaceElevated: Color(0xFFFFFFFF),
    inkPrimary: Color(0xFF18181B),
    inkSecondary: Color(0xFF52525B),
    inkMuted: Color(0xFF71717A),
    border: Color(0xFFE4DFD5),
    borderStrong: Color(0xFFCFC8BA),
    accent: Color(0xFFB4533C),
    onAccent: Color(0xFFFFFFFF),
    accentSoft: Color(0xFFF5E6E1),
    sage: Color(0xFF2F6F5E),
    sageSoft: Color(0xFFE3EFEA),
    amber: Color(0xFFA66A17),
    amberSoft: Color(0xFFF7EEDB),
    danger: Color(0xFFB42318),
    dangerSoft: Color(0xFFFBE7E5),
  );

  /// Deep warm charcoal / obsidian dark palette.
  static const KleanColors dark = KleanColors(
    background: Color(0xFF111214),
    surface: Color(0xFF191B1F),
    surfaceSubtle: Color(0xFF141619),
    surfaceElevated: Color(0xFF22252A),
    inkPrimary: Color(0xFFF3F1EC),
    inkSecondary: Color(0xFFB0B3BA),
    inkMuted: Color(0xFF7E828C),
    border: Color(0xFF2A2D34),
    borderStrong: Color(0xFF3B3F49),
    accent: Color(0xFFD9775F),
    onAccent: Color(0xFF14100E),
    accentSoft: Color(0xFF2E1E1A),
    sage: Color(0xFF52A38C),
    sageSoft: Color(0xFF182B25),
    amber: Color(0xFFD49A45),
    amberSoft: Color(0xFF2D2415),
    danger: Color(0xFFE56B63),
    dangerSoft: Color(0xFF311B1A),
  );

  @override
  KleanColors copyWith({
    Color? background,
    Color? surface,
    Color? surfaceSubtle,
    Color? surfaceElevated,
    Color? inkPrimary,
    Color? inkSecondary,
    Color? inkMuted,
    Color? border,
    Color? borderStrong,
    Color? accent,
    Color? onAccent,
    Color? accentSoft,
    Color? sage,
    Color? sageSoft,
    Color? amber,
    Color? amberSoft,
    Color? danger,
    Color? dangerSoft,
  }) {
    return KleanColors(
      background: background ?? this.background,
      surface: surface ?? this.surface,
      surfaceSubtle: surfaceSubtle ?? this.surfaceSubtle,
      surfaceElevated: surfaceElevated ?? this.surfaceElevated,
      inkPrimary: inkPrimary ?? this.inkPrimary,
      inkSecondary: inkSecondary ?? this.inkSecondary,
      inkMuted: inkMuted ?? this.inkMuted,
      border: border ?? this.border,
      borderStrong: borderStrong ?? this.borderStrong,
      accent: accent ?? this.accent,
      onAccent: onAccent ?? this.onAccent,
      accentSoft: accentSoft ?? this.accentSoft,
      sage: sage ?? this.sage,
      sageSoft: sageSoft ?? this.sageSoft,
      amber: amber ?? this.amber,
      amberSoft: amberSoft ?? this.amberSoft,
      danger: danger ?? this.danger,
      dangerSoft: dangerSoft ?? this.dangerSoft,
    );
  }

  @override
  KleanColors lerp(ThemeExtension<KleanColors>? other, double t) {
    if (other is! KleanColors) return this;
    return KleanColors(
      background: Color.lerp(background, other.background, t)!,
      surface: Color.lerp(surface, other.surface, t)!,
      surfaceSubtle: Color.lerp(surfaceSubtle, other.surfaceSubtle, t)!,
      surfaceElevated: Color.lerp(surfaceElevated, other.surfaceElevated, t)!,
      inkPrimary: Color.lerp(inkPrimary, other.inkPrimary, t)!,
      inkSecondary: Color.lerp(inkSecondary, other.inkSecondary, t)!,
      inkMuted: Color.lerp(inkMuted, other.inkMuted, t)!,
      border: Color.lerp(border, other.border, t)!,
      borderStrong: Color.lerp(borderStrong, other.borderStrong, t)!,
      accent: Color.lerp(accent, other.accent, t)!,
      onAccent: Color.lerp(onAccent, other.onAccent, t)!,
      accentSoft: Color.lerp(accentSoft, other.accentSoft, t)!,
      sage: Color.lerp(sage, other.sage, t)!,
      sageSoft: Color.lerp(sageSoft, other.sageSoft, t)!,
      amber: Color.lerp(amber, other.amber, t)!,
      amberSoft: Color.lerp(amberSoft, other.amberSoft, t)!,
      danger: Color.lerp(danger, other.danger, t)!,
      dangerSoft: Color.lerp(dangerSoft, other.dangerSoft, t)!,
    );
  }
}
