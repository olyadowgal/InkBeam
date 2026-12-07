import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:inkbeam/domain/imaging/dither.dart';
import 'package:inkbeam/domain/models/ink_color.dart';
import 'package:inkbeam/domain/models/screen_size.dart';

void main() {
  group('`floydSteinberg`', () {
    test('leaves pure colours unchanged', () {
      final argb = Uint32List.fromList([for (final color in InkColor.values) color.argb]);

      expect(floydSteinberg(argb, const ScreenSize(4, 1)), InkColor.values);
    });

    test('mixes mid grey', () {
      final argb = Uint32List(1024)..fillRange(0, 1024, 0xFF808080);

      final out = floydSteinberg(argb, const ScreenSize(32, 32));

      final white = out.where((color) => color == InkColor.white).length / 1024;
      final black = out.where((color) => color == InkColor.black).length / 1024;
      expect(white, inInclusiveRange(0.4, 0.6));
      expect(white + black, greaterThanOrEqualTo(0.95));
    });

    test('handles a one pixel image', () {
      expect(floydSteinberg(Uint32List(1), const ScreenSize(1, 1)), hasLength(1));
    });

    // The checksum was produced by running the Kotlin `Dither` on the same image.
    test('matches the Kotlin output', () {
      final argb = Uint32List.fromList([
        for (var y = 0; y < 48; y++)
          for (var x = 0; x < 64; x++) 0xFF000000 | ((x * 4 & 255) << 16) | ((y * 5 & 255) << 8) | (x * y & 255),
      ]);

      final out = floydSteinberg(argb, const ScreenSize(64, 48));

      expect(out.fold(0, (sum, color) => (sum * 31 + color.code) & 0x7FFFFFFF), 1616768247);
    });
  });
}
