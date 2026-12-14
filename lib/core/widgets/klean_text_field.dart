import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../theme/app_colors.dart';
import '../theme/app_theme.dart';

/// Editorial labeled text field with a crisp focus border and inline
/// validation feedback directly beneath the control.
class KleanTextField extends StatelessWidget {
  const KleanTextField({
    super.key,
    this.controller,
    this.focusNode,
    this.initialValue,
    this.label,
    this.hint,
    this.helperText,
    this.errorText,
    this.validator,
    this.onChanged,
    this.onSubmitted,
    this.onTap,
    this.keyboardType,
    this.textInputAction,
    this.inputFormatters,
    this.obscureText = false,
    this.readOnly = false,
    this.enabled = true,
    this.autofocus = false,
    this.maxLines = 1,
    this.minLines,
    this.maxLength,
    this.prefixIcon,
    this.suffixIcon,
    this.autovalidateMode,
    this.textCapitalization = TextCapitalization.sentences,
    this.semanticLabel,
  });

  final TextEditingController? controller;
  final FocusNode? focusNode;
  final String? initialValue;
  final String? label;
  final String? hint;
  final String? helperText;
  final String? errorText;
  final String? Function(String?)? validator;
  final ValueChanged<String>? onChanged;
  final ValueChanged<String>? onSubmitted;
  final VoidCallback? onTap;
  final TextInputType? keyboardType;
  final TextInputAction? textInputAction;
  final List<TextInputFormatter>? inputFormatters;
  final bool obscureText;
  final bool readOnly;
  final bool enabled;
  final bool autofocus;
  final int? maxLines;
  final int? minLines;
  final int? maxLength;
  final IconData? prefixIcon;
  final Widget? suffixIcon;
  final AutovalidateMode? autovalidateMode;
  final TextCapitalization textCapitalization;
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) {
    final KleanColors colors = context.colors;

    return Semantics(
      label: semanticLabel ?? label,
      textField: true,
      enabled: enabled,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          if (label != null) ...<Widget>[
            Text(
              label!,
              style: context.text.labelLarge?.copyWith(
                color: enabled ? colors.inkPrimary : colors.inkMuted,
              ),
            ),
            const SizedBox(height: KleanSpacing.sm),
          ],
          TextFormField(
            controller: controller,
            focusNode: focusNode,
            initialValue: initialValue,
            validator: validator,
            onChanged: onChanged,
            onFieldSubmitted: onSubmitted,
            onTap: onTap,
            keyboardType: keyboardType,
            textInputAction: textInputAction,
            inputFormatters: inputFormatters,
            obscureText: obscureText,
            readOnly: readOnly,
            enabled: enabled,
            autofocus: autofocus,
            maxLines: maxLines,
            minLines: minLines,
            maxLength: maxLength,
            autovalidateMode: autovalidateMode,
            textCapitalization: textCapitalization,
            style: context.text.bodyLarge?.copyWith(
              color: enabled ? colors.inkPrimary : colors.inkMuted,
            ),
            cursorColor: colors.accent,
            decoration: InputDecoration(
              hintText: hint,
              helperText: helperText,
              helperMaxLines: 2,
              errorText: errorText,
              errorMaxLines: 2,
              prefixIcon: prefixIcon != null
                  ? Icon(
                      prefixIcon,
                      size: 20,
                      color: enabled ? colors.inkSecondary : colors.inkMuted,
                    )
                  : null,
              suffixIcon: suffixIcon,
              fillColor: enabled ? colors.surface : colors.surfaceSubtle,
            ),
          ),
        ],
      ),
    );
  }
}
