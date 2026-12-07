import 'dart:typed_data';

import 'package:inkbeam/domain/models/ink_color.dart';
import 'package:inkbeam/domain/models/screen_size.dart';

/// Floyd-Steinberg dithering of row-major ARGB pixels to the screen's colours.
///
/// All arithmetic is rounded to 32-bit float after each step, so the output matches the Android app bit for bit.
List<InkColor> floydSteinberg(Uint32List argb, ScreenSize size) {
  final ScreenSize(:width, :height) = size;
  if (argb.length != width * height) {
    throw ArgumentError.value(argb.length, 'argb', 'Expected ${width * height} pixels');
  }

  final r = Float32List.fromList([for (final pixel in argb) _red(pixel).toDouble()]);
  final g = Float32List.fromList([for (final pixel in argb) _green(pixel).toDouble()]);
  final b = Float32List.fromList([for (final pixel in argb) _blue(pixel).toDouble()]);
  final out = List.filled(argb.length, InkColor.white);

  for (var y = 0; y < height; y++) {
    for (var x = 0; x < width; x++) {
      final i = y * width + x;
      final color = _nearest(r[i], g[i], b[i]);
      out[i] = color;
      final er = _float(r[i] - _red(color.argb));
      final eg = _float(g[i] - _green(color.argb));
      final eb = _float(b[i] - _blue(color.argb));

      void spread(int dx, int dy, double weight) {
        final nx = x + dx;
        final ny = y + dy;
        if (nx < 0 || nx >= width || ny >= height) return;
        final n = ny * width + nx;
        // Storing into a Float32List rounds the sum.
        r[n] = (r[n] + _float(er * weight)).clamp(0, 255);
        g[n] = (g[n] + _float(eg * weight)).clamp(0, 255);
        b[n] = (b[n] + _float(eb * weight)).clamp(0, 255);
      }

      spread(1, 0, 7 / 16);
      spread(-1, 1, 3 / 16);
      spread(0, 1, 5 / 16);
      spread(1, 1, 1 / 16);
    }
  }
  return out;
}

int _red(int argb) => argb >> 16 & 0xFF;

int _green(int argb) => argb >> 8 & 0xFF;

int _blue(int argb) => argb & 0xFF;

final _scratch = Float32List(1);

double _float(double value) {
  _scratch[0] = value;
  return _scratch[0];
}

/// On a tie the first colour in enum order wins.
InkColor _nearest(double r, double g, double b) {
  var best = InkColor.black;
  var bestDistance = double.infinity;
  for (final color in InkColor.values) {
    final dr = _float(r - _red(color.argb));
    final dg = _float(g - _green(color.argb));
    final db = _float(b - _blue(color.argb));
    final distance = _float(_float(_float(dr * dr) + _float(dg * dg)) + _float(db * db));
    if (distance < bestDistance) {
      best = color;
      bestDistance = distance;
    }
  }
  return best;
}
