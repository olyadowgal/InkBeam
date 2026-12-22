import 'package:flutter/material.dart';

final ThemeData lightTheme = _theme(
  Brightness.light,
  background: const Color(0xFFF7F4EC),
  ink: const Color(0xFF1B1B1B),
  onInk: const Color(0xFFFFFFFF),
);

final ThemeData darkTheme = _theme(
  Brightness.dark,
  background: const Color(0xFF121212),
  ink: const Color(0xFFF1EEE6),
  onInk: const Color(0xFF121212),
);

ThemeData _theme(Brightness brightness, {required Color background, required Color ink, required Color onInk}) {
  final colors =
      ColorScheme.fromSeed(
        seedColor: ink,
        brightness: brightness,
        dynamicSchemeVariant: DynamicSchemeVariant.monochrome,
      ).copyWith(
        surface: background,
        onSurface: ink,
        onSurfaceVariant: ink,
        primary: ink,
        onPrimary: onInk,
        secondaryContainer: ink,
        onSecondaryContainer: onInk,
      );
  return ThemeData(
    colorScheme: colors,
    scaffoldBackgroundColor: background,
    // Without their own colour the empty part of a track is as dark as the filled part.
    progressIndicatorTheme: ProgressIndicatorThemeData(linearTrackColor: colors.surfaceContainerHighest),
    sliderTheme: SliderThemeData(inactiveTrackColor: colors.surfaceContainerHighest),
  );
}
