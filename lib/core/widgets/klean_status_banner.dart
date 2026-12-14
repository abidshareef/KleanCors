import 'package:flutter/material.dart';

import '../theme/app_colors.dart';
import '../theme/app_theme.dart';

/// Severity levels for [KleanStatusBanner].
enum KleanBannerSeverity {
  info,
  success,
  warning,
  error,
}

/// Inline status banner with icon, optional title, message, and optional
/// action or dismiss controls.
class KleanStatusBanner extends StatelessWidget {
  const KleanStatusBanner({
    super.key,
    required this.message,
    this.title,
    this.severity = KleanBannerSeverity.info,
    this.icon,
    this.actionLabel,
    this.onAction,
    this.onDismiss,
  });

  final String message;
  final String? title;
  final KleanBannerSeverity severity;
  final IconData? icon;
  final String? actionLabel;
  final VoidCallback? onAction;
  final VoidCallback? onDismiss;

  @override
  Widget build(BuildContext context) {
    final KleanColors colors = context.colors;
    final ({
      Color bg,
      Color border,
      Color accent,
      IconData defaultIcon,
    }) config = _resolveConfig(colors);

    return Semantics(
      liveRegion: severity == KleanBannerSeverity.error,
      child: Container(
        padding: const EdgeInsets.only(
          left: KleanSpacing.lg,
          top: KleanSpacing.md,
          bottom: KleanSpacing.md,
          right: KleanSpacing.sm,
        ),
        decoration: BoxDecoration(
          color: config.bg,
          borderRadius: BorderRadius.circular(KleanRadii.md),
          border: Border.all(color: config.border, width: 1),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Padding(
              padding: const EdgeInsets.only(top: 2),
              child: Icon(
                icon ?? config.defaultIcon,
                size: 20,
                color: config.accent,
              ),
            ),
            const SizedBox(width: KleanSpacing.md),
            Expanded(
              child: Padding(
                padding: EdgeInsets.only(
                  right: onDismiss == null ? KleanSpacing.sm : 0,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    if (title != null) ...<Widget>[
                      Text(
                        title!,
                        style: context.text.titleSmall?.copyWith(
                          color: colors.inkPrimary,
                        ),
                      ),
                      const SizedBox(height: 2),
                    ],
                    Text(
                      message,
                      style: context.text.bodyMedium?.copyWith(
                        color: colors.inkPrimary,
                      ),
                    ),
                    if (actionLabel != null && onAction != null) ...<Widget>[
                      const SizedBox(height: KleanSpacing.xs),
                      Semantics(
                        button: true,
                        label: actionLabel,
                        child: InkWell(
                          onTap: onAction,
                          borderRadius: BorderRadius.circular(KleanRadii.sm),
                          splashFactory: NoSplash.splashFactory,
                          child: ConstrainedBox(
                            constraints: const BoxConstraints(
                              minWidth: 48,
                              minHeight: 48,
                            ),
                            child: Align(
                              alignment: Alignment.centerLeft,
                              widthFactor: 1,
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                  vertical: KleanSpacing.xs,
                                ),
                                child: Text(
                                  actionLabel!,
                                  style: context.text.labelLarge?.copyWith(
                                    color: config.accent,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
            if (onDismiss != null)
              IconButton(
                onPressed: onDismiss,
                tooltip: 'Dismiss',
                icon: Icon(
                  Icons.close,
                  size: 18,
                  color: colors.inkSecondary,
                ),
                constraints: const BoxConstraints(
                  minWidth: 48,
                  minHeight: 48,
                ),
              ),
          ],
        ),
      ),
    );
  }

  ({Color bg, Color border, Color accent, IconData defaultIcon}) _resolveConfig(
    KleanColors colors,
  ) {
    switch (severity) {
      case KleanBannerSeverity.info:
        return (
          bg: colors.surfaceSubtle,
          border: colors.border,
          accent: colors.inkPrimary,
          defaultIcon: Icons.info_outline,
        );
      case KleanBannerSeverity.success:
        return (
          bg: colors.sageSoft,
          border: colors.sage.withValues(alpha: 0.28),
          accent: colors.sage,
          defaultIcon: Icons.check_circle_outline,
        );
      case KleanBannerSeverity.warning:
        return (
          bg: colors.amberSoft,
          border: colors.amber.withValues(alpha: 0.28),
          accent: colors.amber,
          defaultIcon: Icons.warning_amber_outlined,
        );
      case KleanBannerSeverity.error:
        return (
          bg: colors.dangerSoft,
          border: colors.danger.withValues(alpha: 0.28),
          accent: colors.danger,
          defaultIcon: Icons.error_outline,
        );
    }
  }
}
