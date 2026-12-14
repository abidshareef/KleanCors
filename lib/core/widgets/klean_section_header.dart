import 'package:flutter/material.dart';

import '../theme/app_colors.dart';
import '../theme/app_theme.dart';

/// Editorial section header with an optional subtitle and trailing action link.
class KleanSectionHeader extends StatelessWidget {
  const KleanSectionHeader({
    super.key,
    required this.title,
    this.subtitle,
    this.actionLabel,
    this.onActionTap,
    this.actionIcon,
    this.trailing,
    this.padding = EdgeInsets.zero,
  });

  final String title;
  final String? subtitle;
  final String? actionLabel;
  final VoidCallback? onActionTap;
  final IconData? actionIcon;
  final Widget? trailing;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    final KleanColors colors = context.colors;

    return Padding(
      padding: padding,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: <Widget>[
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                Text(
                  title,
                  style: context.text.titleMedium,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                if (subtitle != null) ...<Widget>[
                  const SizedBox(height: 2),
                  Text(
                    subtitle!,
                    style: context.text.bodyMedium?.copyWith(
                      color: colors.inkSecondary,
                    ),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ],
            ),
          ),
          if (trailing != null) ...<Widget>[
            const SizedBox(width: KleanSpacing.sm),
            trailing!,
          ] else if (actionLabel != null && onActionTap != null) ...<Widget>[
            const SizedBox(width: KleanSpacing.sm),
            Semantics(
              button: true,
              label: actionLabel,
              child: InkWell(
                onTap: onActionTap,
                borderRadius: BorderRadius.circular(KleanRadii.sm),
                splashFactory: NoSplash.splashFactory,
                hoverColor: colors.accentSoft.withValues(alpha: 0.5),
                highlightColor: colors.accentSoft,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(
                    minWidth: 48,
                    minHeight: 48,
                  ),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: KleanSpacing.sm,
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: <Widget>[
                        Text(
                          actionLabel!,
                          style: context.text.labelLarge?.copyWith(
                            color: colors.accent,
                          ),
                        ),
                        if (actionIcon != null) ...<Widget>[
                          const SizedBox(width: KleanSpacing.xs),
                          Icon(
                            actionIcon,
                            size: 16,
                            color: colors.accent,
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
