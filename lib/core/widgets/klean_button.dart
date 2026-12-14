import 'package:flutter/material.dart';

import '../theme/app_colors.dart';
import '../theme/app_theme.dart';

/// Primary solid CTA button with optional icon, loading spinner, and
/// destructive variant. Minimum 48dp touch target.
class KleanPrimaryButton extends StatelessWidget {
  const KleanPrimaryButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
    this.isLoading = false,
    this.expand = false,
    this.destructive = false,
    this.semanticLabel,
  });

  final String label;
  final VoidCallback? onPressed;
  final IconData? icon;
  final bool isLoading;
  final bool expand;
  final bool destructive;
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) {
    final KleanColors colors = context.colors;
    final bool isEnabled = onPressed != null && !isLoading;
    final Color activeBg = destructive ? colors.danger : colors.accent;
    final Color activeFg = colors.onAccent;

    final Widget button = FilledButton(
      onPressed: isEnabled ? onPressed : null,
      style: ButtonStyle(
        minimumSize: WidgetStatePropertyAll<Size>(
          Size(expand ? double.infinity : 48, 48),
        ),
        backgroundColor: WidgetStateProperty.resolveWith<Color>(
          (Set<WidgetState> states) {
            if (states.contains(WidgetState.disabled)) {
              return isLoading
                  ? activeBg.withValues(alpha: 0.72)
                  : colors.surfaceSubtle;
            }
            return activeBg;
          },
        ),
        foregroundColor: WidgetStateProperty.resolveWith<Color>(
          (Set<WidgetState> states) {
            if (states.contains(WidgetState.disabled)) {
              return isLoading ? activeFg : colors.inkMuted;
            }
            return activeFg;
          },
        ),
      ),
      child: _ButtonContent(
        label: label,
        icon: icon,
        isLoading: isLoading,
        spinnerColor: activeFg,
      ),
    );

    return Semantics(
      button: true,
      enabled: isEnabled,
      label: semanticLabel ?? label,
      child: button,
    );
  }
}

/// Secondary hairline-bordered button with optional icon and loading spinner.
/// Minimum 48dp touch target.
class KleanSecondaryButton extends StatelessWidget {
  const KleanSecondaryButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
    this.isLoading = false,
    this.expand = false,
    this.semanticLabel,
  });

  final String label;
  final VoidCallback? onPressed;
  final IconData? icon;
  final bool isLoading;
  final bool expand;
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) {
    final KleanColors colors = context.colors;
    final bool isEnabled = onPressed != null && !isLoading;

    final Widget button = OutlinedButton(
      onPressed: isEnabled ? onPressed : null,
      style: ButtonStyle(
        minimumSize: WidgetStatePropertyAll<Size>(
          Size(expand ? double.infinity : 48, 48),
        ),
        backgroundColor: WidgetStateProperty.resolveWith<Color>(
          (Set<WidgetState> states) {
            if (states.contains(WidgetState.disabled)) {
              return isLoading ? colors.surface : colors.surfaceSubtle;
            }
            return colors.surface;
          },
        ),
        foregroundColor: WidgetStateProperty.resolveWith<Color>(
          (Set<WidgetState> states) {
            if (states.contains(WidgetState.disabled)) {
              return isLoading ? colors.inkPrimary : colors.inkMuted;
            }
            return colors.inkPrimary;
          },
        ),
        side: WidgetStateProperty.resolveWith<BorderSide>(
          (Set<WidgetState> states) {
            if (states.contains(WidgetState.disabled) && !isLoading) {
              return BorderSide(color: colors.border, width: 1);
            }
            if (states.contains(WidgetState.focused)) {
              return BorderSide(color: colors.accent, width: 1.5);
            }
            return BorderSide(color: colors.borderStrong, width: 1);
          },
        ),
      ),
      child: _ButtonContent(
        label: label,
        icon: icon,
        isLoading: isLoading,
        spinnerColor: colors.inkSecondary,
      ),
    );

    return Semantics(
      button: true,
      enabled: isEnabled,
      label: semanticLabel ?? label,
      child: button,
    );
  }
}

class _ButtonContent extends StatelessWidget {
  const _ButtonContent({
    required this.label,
    required this.icon,
    required this.isLoading,
    required this.spinnerColor,
  });

  final String label;
  final IconData? icon;
  final bool isLoading;
  final Color spinnerColor;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      mainAxisAlignment: MainAxisAlignment.center,
      children: <Widget>[
        if (isLoading) ...<Widget>[
          SizedBox(
            width: 16,
            height: 16,
            child: CircularProgressIndicator(
              strokeWidth: 2,
              valueColor: AlwaysStoppedAnimation<Color>(spinnerColor),
            ),
          ),
          const SizedBox(width: KleanSpacing.sm),
        ] else if (icon != null) ...<Widget>[
          Icon(icon, size: 18),
          const SizedBox(width: KleanSpacing.sm),
        ],
        Flexible(
          child: Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ),
      ],
    );
  }
}
