import 'package:flutter/material.dart';

import '../theme/app_colors.dart';
import '../theme/app_theme.dart';
import 'klean_button.dart';

/// Calm, intentional empty state with a framed icon, editorial copy, and an
/// optional call-to-action button.
class KleanEmptyState extends StatelessWidget {
  const KleanEmptyState({
    super.key,
    required this.icon,
    required this.title,
    required this.subtitle,
    this.actionLabel,
    this.onAction,
    this.actionIcon,
    this.secondaryAction = false,
    this.padding = const EdgeInsets.symmetric(
      horizontal: KleanSpacing.xl,
      vertical: KleanSpacing.xxl,
    ),
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final String? actionLabel;
  final VoidCallback? onAction;
  final IconData? actionIcon;
  final bool secondaryAction;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    final KleanColors colors = context.colors;

    return Center(
      child: Padding(
        padding: padding,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 320),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Container(
                width: 56,
                height: 56,
                decoration: BoxDecoration(
                  color: colors.surfaceSubtle,
                  borderRadius: BorderRadius.circular(KleanRadii.lg),
                  border: Border.all(color: colors.border, width: 1),
                ),
                alignment: Alignment.center,
                child: Icon(
                  icon,
                  size: 26,
                  color: colors.inkSecondary,
                ),
              ),
              const SizedBox(height: KleanSpacing.lg),
              Text(
                title,
                textAlign: TextAlign.center,
                style: context.text.titleLarge,
              ),
              const SizedBox(height: KleanSpacing.sm),
              Text(
                subtitle,
                textAlign: TextAlign.center,
                style: context.text.bodyMedium?.copyWith(
                  color: colors.inkSecondary,
                ),
              ),
              if (actionLabel != null && onAction != null) ...<Widget>[
                const SizedBox(height: KleanSpacing.xl),
                if (secondaryAction)
                  KleanSecondaryButton(
                    label: actionLabel!,
                    onPressed: onAction,
                    icon: actionIcon,
                  )
                else
                  KleanPrimaryButton(
                    label: actionLabel!,
                    onPressed: onAction,
                    icon: actionIcon,
                  ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
