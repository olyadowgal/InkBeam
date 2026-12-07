import 'package:flutter_test/flutter_test.dart';
import 'package:inkbeam/domain/devices/quad_color/pixel_packer.dart';
import 'package:inkbeam/domain/models/ink_color.dart';
import 'package:inkbeam/domain/models/screen_size.dart';

void main() {
  group('`packPixels`', () {
    test('packs the first pixel in the high bits', () {
      const row = [InkColor.black, InkColor.white, InkColor.yellow, InkColor.red];

      expect(packPixels(row, const ScreenSize(4, 1)), [0x1B]);
    });

    test('pads rows to a byte', () {
      final white = List.filled(10, InkColor.white);

      expect(packPixels(white, const ScreenSize(5, 2)), [0x55, 0x40, 0x55, 0x40]);
    });

    // Seen on a real 400x400 display: unmirrored rows show up flipped left to right.
    test('sends each row of a 400 wide screen right to left', () {
      final pixels = List.filled(800, InkColor.white);
      pixels[0] = InkColor.red;
      pixels[400 + 399] = InkColor.yellow;

      final out = packPixels(pixels, const ScreenSize(400, 2));

      expect(out[99], 0x57);
      expect(out[100], 0x95);
      expect(out[0], 0x55);
    });
  });
}
