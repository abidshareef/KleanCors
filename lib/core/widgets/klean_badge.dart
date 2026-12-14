import 'package:flutter/material.dart';

import '../theme/app_colors.dart';
import '../theme/app_theme.dart';
import '../theme/app_typography.dart';

/// Semantic color tone for [KleanBadge].
enum KleanBadgeTone {
  neutral,
  accent,
  sage,
  amber,
  danger,
}

/// Editorial semantic pill that always pairs an icon with text (never
/// conveying meaning by color alone).
class KleanBadge extends StatelessWidget {
  const KleanBadge._({
    super.key,
    required this.label,
    required this.icon,
    required this.tone,
    this.compact = false,
    this.semanticLabel,
  });

  /// Priority indicator badge (e.g. High, Medium, Low).
  factory KleanBadge.priority({
    Key? key,
    required String label,
    KleanBadgeTone tone = KleanBadgeTone.accent,
    IconData? icon,
    bool compact = false,
    String? semanticLabel,
  }) {
    return KleanBadge._(
      key: key,
      label: label,
      icon: icon ?? Icons.flag_outlined,
      tone: tone,
      compact: compact,
      semanticLabel: semanticLabel,
    );
  }

  /// Category / course / tag indicator badge.
  factory KleanBadge.category({
    Key? key,
    required String label,
    KleanBadgeTone tone = KleanBadgeTone.neutral,
    IconData? icon,
    bool compact = false,
    String? semanticLabel,
  }) {
    return KleanBadge._(
      key: key,
      label: label,
      icon: icon ?? Icons.folder_outlined,
      tone: tone,
      compact: compact,
      semanticLabel: semanticLabel,
    );
  }

  /// Neutral metadata badge (e.g. duration, count, room).
  factory KleanBadge.neutral({
    Key? key,
    required String label,
    IconData? icon,
    bool compact = false,
    String? semanticLabel,
  }) {
    return KleanBadge._(
      key: key,
      label: label,
      icon: icon ?? Icons.label_outline,
      tone: KleanBadgeTone.neutral,
      compact: compact,
      semanticLabel: semanticLabel,
    );
  }

  /// Status badge (e.g. Completed, Upcoming, Overdue, In Progress).
  factory KleanBadge.status({
    Key? key,
    required String label,
    KleanBadgeTone tone = KleanBadgeTone.sage,
    IconData? icon,
    bool compact = false,
    String? semanticLabel,
  }) {
    return KleanBadge._(
      key: key,
      label: label,
      icon: icon ?? _defaultStatusIcon(tone),
      tone: tone,
      compact: compact,
      semanticLabel: semanticLabel,
    );
  }

  final String label;
  final IconData icon;
  final KleanBadgeTone tone;
  final bool compact;
  final String? semanticLabel;

  static IconData _defaultStatusIcon(KleanBadgeTone tone) {
    switch (tone) {
      case KleanBadgeTone.sage:
        return Icons.check_circle_outline;
      case KleanBadgeTone.amber:
        return Icons.schedule_outlined;
      case KleanBadgeTone.danger:
        return Icons.error_outline;
      case KleanBadgeTone.accent:
        return Icons.bolt_outlined;
      case KleanBadgeTone.neutral:
        return Icons.radio_button_unchecked;
    }
  }

  @override
  Widget build(BuildContext context) {
    final KleanColors colors = context.colors;
    final ({Color bg, Color fg, Color border}) palette = _resolvePalette(colors);

    final TextStyle baseStyle =
        (compact ? context.text.labelSmall : context.text.labelMedium) ??
            TextStyle(
              fontSize: compact ? 11 : 12,
              fontWeight: FontWeight.w600,
            );

    return Semantics(
      label: semanticLabel ?? label,
      child: Container(
        padding: EdgeInsets.symmetric(
          horizontal: compact ? KleanSpacing.sm : 10,
          vertical: compact ? 3 : 5,
        ),
        decoration: BoxDecoration(
          color: palette.bg,
          borderRadius: BorderRadius.circular(KleanRadii.pill),
          border: Border.all(color: palette.border, width: 1),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Icon(
              icon,
              size: compact ? 12 : 14,
              color: palette.fg,
            ),
            const SizedBox(width: 5),
            Flexible(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: baseStyle.copyWith(color: palette.fg).tabular,
              ),
            ),
          ],
        ),
      ),
    );
  }

  ({Color bg, Color fg, Color border}) _resolvePalette(KleanColors colors) {
    switch (tone) {
      case KleanBadgeTone.neutral:
        return (
          bg: colors.surfaceSubtle,
          fg: colors.inkSecondary,
          border: colors.border,
        );
      case KleanBadgeTone.accent:
        return (
          bg: colors.accentSoft,
          fg: colors.accent,
          border: colors.accent.withValues(alpha: 0.24),
        );
      case KleanBadgeTone.sage:
        return (
          bg: colors.sageSoft,
          fg: colors.sage,
          border: colors.sage.withValues(alpha: 0.24),
        );
      case KleanBadgeTone.amber:
        return (
          bg: colors.amberSoft,
          fg: colors.amber,
          border: colors.amber.withValues(alpha: 0.24),
        );
      case KleanBadgeTone.danger:
        return (
          bg: colors.dangerSoft,
          fg: colors.danger,
          border: colors.danger.withValues(alpha: 0.24),
        );
    }
  }
}
