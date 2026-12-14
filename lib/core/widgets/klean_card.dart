import 'package:flutter/material.dart';

import '../theme/app_colors.dart';
import '../theme/app_theme.dart';

/// Restrained surface card with a crisp 1px hairline border and optional
/// interactive feedback.
class KleanCard extends StatelessWidget {
  const KleanCard({
    super.key,
    required this.child,
    this.onTap,
    this.onLongPress,
    this.padding = const EdgeInsets.all(KleanSpacing.lg),
    this.margin,
    this.backgroundColor,
    this.borderColor,
    this.borderRadius = KleanRadii.lg,
    this.elevated = false,
    this.semanticLabel,
  });

  final Widget child;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;
  final EdgeInsetsGeometry padding;
  final EdgeInsetsGeometry? margin;
  final Color? backgroundColor;
  final Color? borderColor;
  final double borderRadius;
  final bool elevated;
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) {
    final KleanColors colors = context.colors;
    final bool interactive = onTap != null || onLongPress != null;

    final Color resolvedBackground = backgroundColor ??
        (elevated ? colors.surfaceElevated : colors.surface);
    final Color resolvedBorder = borderColor ?? colors.border;
    final BorderRadius radius = BorderRadius.circular(borderRadius);

    Widget content = Padding(
      padding: padding,
      child: child,
    );

    if (interactive) {
      content = ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 48),
        child: InkWell(
          onTap: onTap,
          onLongPress: onLongPress,
          borderRadius: radius,
          splashFactory: NoSplash.splashFactory,
          hoverColor: colors.surfaceSubtle.withValues(alpha: 0.6),
          highlightColor: colors.surfaceSubtle.withValues(alpha: 0.85),
          child: content,
        ),
      );
    }

    Widget card = Material(
      color: resolvedBackground,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: radius,
        side: BorderSide(color: resolvedBorder, width: 1),
      ),
      child: content,
    );

    if (semanticLabel != null || interactive) {
      card = Semantics(
        button: interactive,
        enabled: interactive,
        label: semanticLabel,
        child: card,
      );
    }

    if (margin != null) {
      card = Padding(padding: margin!, child: card);
    }

    return card;
  }
}
