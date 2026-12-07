import 'dart:typed_data';

import 'package:inkbeam/domain/models/ink_color.dart';
import 'package:inkbeam/domain/models/screen_size.dart';

/// Row-major, 4 pixels per byte, first pixel in the high bits; rows start on a new byte.
/// The 400-wide panel is wired mirrored, so its rows are sent right to left.
Uint8List packPixels(List<InkColor> pixels, ScreenSize size) {
  final ScreenSize(:width, :height) = size;
  if (pixels.length != width * height) {
    throw ArgumentError.value(pixels.length, 'pixels', 'Expected ${width * height} pixels');
  }

  final stride = (width + 3) ~/ 4;
  final out = Uint8List(stride * height);
  final mirrored = width == 400;
  for (var y = 0; y < height; y++) {
    for (var x = 0; x < width; x++) {
      final source = mirrored ? width - 1 - x : x;
      out[y * stride + x ~/ 4] |= pixels[y * width + source].code << (6 - 2 * (x % 4));
    }
  }
  return out;
}
