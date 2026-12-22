import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:inkbeam/app_theme.dart';

void main() {
  void check(
    String name,
    ThemeData theme, {
    required Brightness brightness,
    required Color background,
    required Color ink,
    required Color onInk,
  }) {
    test('the $name theme uses its paper and ink colours', () {
      expect(theme.brightness, brightness);
      expect(theme.colorScheme.brightness, brightness);
      expect(theme.colorScheme.surface, background);
      expect(theme.scaffoldBackgroundColor, background);
      expect(theme.colorScheme.onSurface, ink);
      expect(theme.colorScheme.onSurfaceVariant, ink);
      expect(theme.colorScheme.primary, ink);
      expect(theme.colorScheme.secondaryContainer, ink);
      expect(theme.colorScheme.onPrimary, onInk);
      expect(theme.colorScheme.onSecondaryContainer, onInk);
    });

    test('the $name theme keeps track colours apart from the ink', () {
      expect(theme.progressIndicatorTheme.linearTrackColor, isNot(theme.colorScheme.primary));
      expect(theme.sliderTheme.inactiveTrackColor, isNot(theme.colorScheme.primary));
    });
  }

  check(
    'light',
    lightTheme,
    brightness: Brightness.light,
    background: const Color(0xFFF7F4EC),
    ink: const Color(0xFF1B1B1B),
    onInk: const Color(0xFFFFFFFF),
  );
  check(
    'dark',
    darkTheme,
    brightness: Brightness.dark,
    background: const Color(0xFF121212),
    ink: const Color(0xFFF1EEE6),
    onInk: const Color(0xFF121212),
  );
}
