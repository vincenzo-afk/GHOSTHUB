import 'package:flutter/material.dart';

/// The app's strictly black and white look.
abstract final class AppTheme {
  static final ThemeData light = _build(_lightScheme);
  static final ThemeData dark = _build(_darkScheme);

  static const _lightScheme = ColorScheme(
    brightness: Brightness.light,
    primary: Colors.black,
    onPrimary: Colors.white,
    primaryContainer: Color(0xFFE6E6E6),
    onPrimaryContainer: Colors.black,
    secondary: Color(0xFF333333),
    onSecondary: Colors.white,
    secondaryContainer: Color(0xFFE6E6E6),
    onSecondaryContainer: Colors.black,
    tertiary: Color(0xFF333333),
    onTertiary: Colors.white,
    error: Colors.black,
    onError: Colors.white,
    errorContainer: Color(0xFFE6E6E6),
    onErrorContainer: Colors.black,
    surface: Colors.white,
    onSurface: Colors.black,
    onSurfaceVariant: Color(0xFF595959),
    surfaceDim: Color(0xFFE0E0E0),
    surfaceBright: Colors.white,
    surfaceContainerLowest: Colors.white,
    surfaceContainerLow: Color(0xFFF7F7F7),
    surfaceContainer: Color(0xFFF2F2F2),
    surfaceContainerHigh: Color(0xFFEDEDED),
    surfaceContainerHighest: Color(0xFFE6E6E6),
    outline: Color(0xFF767676),
    outlineVariant: Color(0xFFD9D9D9),
    inverseSurface: Colors.black,
    onInverseSurface: Colors.white,
    inversePrimary: Colors.white,
    surfaceTint: Colors.transparent,
  );

  static const _darkScheme = ColorScheme(
    brightness: Brightness.dark,
    primary: Colors.white,
    onPrimary: Colors.black,
    primaryContainer: Color(0xFF2B2B2B),
    onPrimaryContainer: Colors.white,
    secondary: Color(0xFFD0D0D0),
    onSecondary: Colors.black,
    secondaryContainer: Color(0xFF2B2B2B),
    onSecondaryContainer: Colors.white,
    tertiary: Color(0xFFD0D0D0),
    onTertiary: Colors.black,
    error: Colors.white,
    onError: Colors.black,
    errorContainer: Color(0xFF2B2B2B),
    onErrorContainer: Colors.white,
    surface: Colors.black,
    onSurface: Colors.white,
    onSurfaceVariant: Color(0xFFB0B0B0),
    surfaceDim: Colors.black,
    surfaceBright: Color(0xFF2B2B2B),
    surfaceContainerLowest: Colors.black,
    surfaceContainerLow: Color(0xFF0F0F0F),
    surfaceContainer: Color(0xFF161616),
    surfaceContainerHigh: Color(0xFF1F1F1F),
    surfaceContainerHighest: Color(0xFF2B2B2B),
    outline: Color(0xFF8C8C8C),
    outlineVariant: Color(0xFF333333),
    inverseSurface: Colors.white,
    onInverseSurface: Colors.black,
    inversePrimary: Colors.black,
    surfaceTint: Colors.transparent,
  );

  static ThemeData _build(ColorScheme scheme) {
    final shape = RoundedRectangleBorder(borderRadius: BorderRadius.circular(12));
    const buttonPadding = EdgeInsets.symmetric(horizontal: 20, vertical: 14);
    final base = ThemeData(colorScheme: scheme);
    return base.copyWith(
      scaffoldBackgroundColor: scheme.surface,
      splashFactory: InkSparkle.splashFactory,
      appBarTheme: AppBarTheme(
        backgroundColor: scheme.surface,
        foregroundColor: scheme.onSurface,
        scrolledUnderElevation: 0,
        centerTitle: false,
        titleTextStyle: base.textTheme.titleLarge
            ?.copyWith(color: scheme.onSurface, fontWeight: FontWeight.w700),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: scheme.surface,
        indicatorColor: scheme.primary,
        height: 68,
        iconTheme: WidgetStateProperty.resolveWith(
          (states) => IconThemeData(
            color: states.contains(WidgetState.selected)
                ? scheme.onPrimary
                : scheme.onSurfaceVariant,
          ),
        ),
      ),
      dividerTheme: DividerThemeData(
        color: scheme.outlineVariant,
        space: 1,
        thickness: 1,
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(shape: shape, padding: buttonPadding),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          shape: shape,
          padding: buttonPadding,
          side: BorderSide(color: scheme.outline),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: scheme.surfaceContainer,
        isDense: true,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide.none,
        ),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        shape: shape,
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: scheme.surfaceContainerLow,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: BorderSide(color: scheme.outlineVariant),
        ),
      ),
    );
  }
}
