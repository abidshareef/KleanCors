import 'package:flutter/material.dart';

import 'app_colors.dart';
import 'app_typography.dart';

/// 4/8dp spacing rhythm tokens for Klean Cors.
abstract final class KleanSpacing {
  static const double xs = 4;
  static const double sm = 8;
  static const double md = 12;
  static const double lg = 16;
  static const double xl = 24;
  static const double xxl = 32;
}

/// Border radius tokens for surfaces and controls.
abstract final class KleanRadii {
  static const double sm = 8;
  static const double md = 12;
  static const double lg = 16;
  static const double sheet = 20;
  static const double pill = 999;
}

/// Application themes for light (warm parchment) and dark (warm obsidian).
abstract final class AppTheme {
  static ThemeData get light => _buildTheme(
        brightness: Brightness.light,
        colors: KleanColors.light,
      );

  static ThemeData get dark => _buildTheme(
        brightness: Brightness.dark,
        colors: KleanColors.dark,
      );

  static ThemeData _buildTheme({
    required Brightness brightness,
    required KleanColors colors,
  }) {
    final TextTheme textTheme = buildTextTheme(colors);

    final ColorScheme colorScheme = ColorScheme(
      brightness: brightness,
      primary: colors.accent,
      onPrimary: colors.onAccent,
      primaryContainer: colors.accentSoft,
      onPrimaryContainer: colors.accent,
      secondary: colors.sage,
      onSecondary: colors.onAccent,
      secondaryContainer: colors.sageSoft,
      onSecondaryContainer: colors.sage,
      tertiary: colors.amber,
      onTertiary: colors.onAccent,
      tertiaryContainer: colors.amberSoft,
      onTertiaryContainer: colors.amber,
      error: colors.danger,
      onError: colors.onAccent,
      errorContainer: colors.dangerSoft,
      onErrorContainer: colors.danger,
      surface: colors.surface,
      onSurface: colors.inkPrimary,
      onSurfaceVariant: colors.inkSecondary,
      surfaceContainerLowest: colors.background,
      surfaceContainerLow: colors.surfaceSubtle,
      surfaceContainer: colors.surface,
      surfaceContainerHigh: colors.surfaceElevated,
      outline: colors.border,
      outlineVariant: colors.borderStrong,
      shadow: Colors.black,
      scrim: Colors.black,
    );

    final BorderRadius controlRadius = BorderRadius.circular(KleanRadii.md);
    final BorderRadius cardRadius = BorderRadius.circular(KleanRadii.lg);

    return ThemeData(
      useMaterial3: true,
      brightness: brightness,
      colorScheme: colorScheme,
      scaffoldBackgroundColor: colors.background,
      textTheme: textTheme,
      splashFactory: NoSplash.splashFactory,
      highlightColor: colors.surfaceSubtle.withValues(alpha: 0.7),
      hoverColor: colors.surfaceSubtle.withValues(alpha: 0.5),
      focusColor: colors.accentSoft.withValues(alpha: 0.5),
      dividerColor: colors.border,
      extensions: <ThemeExtension<dynamic>>[colors],
      appBarTheme: AppBarTheme(
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        backgroundColor: colors.background,
        foregroundColor: colors.inkPrimary,
        surfaceTintColor: Colors.transparent,
        titleTextStyle: textTheme.titleLarge,
        iconTheme: IconThemeData(color: colors.inkPrimary, size: 22),
      ),
      cardTheme: CardThemeData(
        elevation: 0,
        margin: EdgeInsets.zero,
        color: colors.surface,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: cardRadius,
          side: BorderSide(color: colors.border, width: 1),
        ),
      ),
      dividerTheme: DividerThemeData(
        color: colors.border,
        thickness: 1,
        space: 1,
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: colors.surface,
        isDense: false,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: KleanSpacing.lg,
          vertical: 14,
        ),
        hintStyle: textTheme.bodyMedium?.copyWith(color: colors.inkMuted),
        labelStyle: textTheme.bodyMedium?.copyWith(color: colors.inkSecondary),
        floatingLabelStyle: textTheme.labelMedium?.copyWith(
          color: colors.accent,
        ),
        helperStyle: textTheme.labelSmall?.copyWith(color: colors.inkSecondary),
        errorStyle: textTheme.labelSmall?.copyWith(color: colors.danger),
        prefixIconColor: colors.inkSecondary,
        suffixIconColor: colors.inkSecondary,
        border: OutlineInputBorder(
          borderRadius: controlRadius,
          borderSide: BorderSide(color: colors.border, width: 1),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: controlRadius,
          borderSide: BorderSide(color: colors.border, width: 1),
        ),
        disabledBorder: OutlineInputBorder(
          borderRadius: controlRadius,
          borderSide: BorderSide(
            color: colors.border.withValues(alpha: 0.6),
            width: 1,
          ),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: controlRadius,
          borderSide: BorderSide(color: colors.accent, width: 1.5),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: controlRadius,
          borderSide: BorderSide(color: colors.danger, width: 1),
        ),
        focusedErrorBorder: OutlineInputBorder(
          borderRadius: controlRadius,
          borderSide: BorderSide(color: colors.danger, width: 1.5),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: ButtonStyle(
          minimumSize: const WidgetStatePropertyAll<Size>(Size(48, 48)),
          padding: const WidgetStatePropertyAll<EdgeInsetsGeometry>(
            EdgeInsets.symmetric(
              horizontal: KleanSpacing.xl,
              vertical: KleanSpacing.md,
            ),
          ),
          elevation: const WidgetStatePropertyAll<double>(0),
          splashFactory: NoSplash.splashFactory,
          shape: WidgetStatePropertyAll<OutlinedBorder>(
            RoundedRectangleBorder(borderRadius: controlRadius),
          ),
          textStyle: WidgetStatePropertyAll<TextStyle?>(textTheme.labelLarge),
          backgroundColor: WidgetStateProperty.resolveWith<Color>(
            (Set<WidgetState> states) {
              if (states.contains(WidgetState.disabled)) {
                return colors.surfaceSubtle;
              }
              return colors.accent;
            },
          ),
          foregroundColor: WidgetStateProperty.resolveWith<Color>(
            (Set<WidgetState> states) {
              if (states.contains(WidgetState.disabled)) {
                return colors.inkMuted;
              }
              return colors.onAccent;
            },
          ),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: ButtonStyle(
          minimumSize: const WidgetStatePropertyAll<Size>(Size(48, 48)),
          padding: const WidgetStatePropertyAll<EdgeInsetsGeometry>(
            EdgeInsets.symmetric(
              horizontal: KleanSpacing.xl,
              vertical: KleanSpacing.md,
            ),
          ),
          elevation: const WidgetStatePropertyAll<double>(0),
          splashFactory: NoSplash.splashFactory,
          shape: WidgetStatePropertyAll<OutlinedBorder>(
            RoundedRectangleBorder(borderRadius: controlRadius),
          ),
          textStyle: WidgetStatePropertyAll<TextStyle?>(textTheme.labelLarge),
          backgroundColor: WidgetStateProperty.resolveWith<Color>(
            (Set<WidgetState> states) {
              if (states.contains(WidgetState.disabled)) {
                return colors.surfaceSubtle;
              }
              return colors.surface;
            },
          ),
          foregroundColor: WidgetStateProperty.resolveWith<Color>(
            (Set<WidgetState> states) {
              if (states.contains(WidgetState.disabled)) {
                return colors.inkMuted;
              }
              return colors.inkPrimary;
            },
          ),
          side: WidgetStateProperty.resolveWith<BorderSide>(
            (Set<WidgetState> states) {
              if (states.contains(WidgetState.disabled)) {
                return BorderSide(color: colors.border, width: 1);
              }
              if (states.contains(WidgetState.focused)) {
                return BorderSide(color: colors.accent, width: 1.5);
              }
              return BorderSide(color: colors.borderStrong, width: 1);
            },
          ),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: ButtonStyle(
          minimumSize: const WidgetStatePropertyAll<Size>(Size(48, 48)),
          padding: const WidgetStatePropertyAll<EdgeInsetsGeometry>(
            EdgeInsets.symmetric(
              horizontal: KleanSpacing.md,
              vertical: KleanSpacing.sm,
            ),
          ),
          splashFactory: NoSplash.splashFactory,
          shape: WidgetStatePropertyAll<OutlinedBorder>(
            RoundedRectangleBorder(borderRadius: controlRadius),
          ),
          textStyle: WidgetStatePropertyAll<TextStyle?>(textTheme.labelLarge),
          foregroundColor: WidgetStateProperty.resolveWith<Color>(
            (Set<WidgetState> states) {
              if (states.contains(WidgetState.disabled)) {
                return colors.inkMuted;
              }
              return colors.accent;
            },
          ),
        ),
      ),
      iconButtonTheme: IconButtonThemeData(
        style: ButtonStyle(
          minimumSize: const WidgetStatePropertyAll<Size>(Size(48, 48)),
          splashFactory: NoSplash.splashFactory,
          foregroundColor: WidgetStateProperty.resolveWith<Color>(
            (Set<WidgetState> states) {
              if (states.contains(WidgetState.disabled)) {
                return colors.inkMuted;
              }
              return colors.inkPrimary;
            },
          ),
        ),
      ),
      navigationBarTheme: NavigationBarThemeData(
        height: 68,
        elevation: 0,
        backgroundColor: colors.surface,
        surfaceTintColor: Colors.transparent,
        indicatorColor: colors.accentSoft,
        indicatorShape: RoundedRectangleBorder(borderRadius: controlRadius),
        labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
        iconTheme: WidgetStateProperty.resolveWith<IconThemeData>(
          (Set<WidgetState> states) {
            final bool selected = states.contains(WidgetState.selected);
            return IconThemeData(
              size: 22,
              color: selected ? colors.accent : colors.inkSecondary,
            );
          },
        ),
        labelTextStyle: WidgetStateProperty.resolveWith<TextStyle?>(
          (Set<WidgetState> states) {
            final bool selected = states.contains(WidgetState.selected);
            return textTheme.labelMedium?.copyWith(
              fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
              color: selected ? colors.accent : colors.inkSecondary,
            );
          },
        ),
      ),
      chipTheme: ChipThemeData(
        elevation: 0,
        pressElevation: 0,
        backgroundColor: colors.surfaceSubtle,
        selectedColor: colors.accentSoft,
        disabledColor: colors.surfaceSubtle,
        deleteIconColor: colors.inkSecondary,
        checkmarkColor: colors.accent,
        padding: const EdgeInsets.symmetric(
          horizontal: KleanSpacing.sm,
          vertical: KleanSpacing.xs,
        ),
        labelPadding: const EdgeInsets.symmetric(horizontal: KleanSpacing.xs),
        labelStyle: textTheme.labelMedium?.copyWith(color: colors.inkPrimary),
        secondaryLabelStyle: textTheme.labelMedium?.copyWith(
          color: colors.accent,
        ),
        side: BorderSide(color: colors.border, width: 1),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(KleanRadii.sm + 2),
        ),
      ),
      dialogTheme: DialogThemeData(
        elevation: 0,
        backgroundColor: colors.surfaceElevated,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: cardRadius,
          side: BorderSide(color: colors.border, width: 1),
        ),
        titleTextStyle: textTheme.titleLarge,
        contentTextStyle: textTheme.bodyMedium,
      ),
      bottomSheetTheme: BottomSheetThemeData(
        elevation: 0,
        backgroundColor: colors.surfaceElevated,
        surfaceTintColor: Colors.transparent,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(
            top: Radius.circular(KleanRadii.sheet),
          ),
        ),
      ),
      snackBarTheme: SnackBarThemeData(
        elevation: 0,
        behavior: SnackBarBehavior.floating,
        backgroundColor: colors.inkPrimary,
        contentTextStyle: textTheme.bodyMedium?.copyWith(
          color: colors.background,
        ),
        actionTextColor: colors.accent,
        shape: RoundedRectangleBorder(borderRadius: controlRadius),
      ),
      checkboxTheme: CheckboxThemeData(
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(KleanRadii.sm - 2),
        ),
        side: BorderSide(color: colors.borderStrong, width: 1.5),
        fillColor: WidgetStateProperty.resolveWith<Color?>(
          (Set<WidgetState> states) {
            if (states.contains(WidgetState.selected)) {
              return colors.sage;
            }
            return Colors.transparent;
          },
        ),
        checkColor: WidgetStatePropertyAll<Color>(colors.onAccent),
      ),
    );
  }
}

/// Ergonomic access to semantic [KleanColors] and [TextTheme] from any
/// [BuildContext].
extension KleanThemeX on BuildContext {
  KleanColors get colors =>
      Theme.of(this).extension<KleanColors>() ?? KleanColors.light;

  TextTheme get text => Theme.of(this).textTheme;

  bool get isDarkMode => Theme.of(this).brightness == Brightness.dark;
}
