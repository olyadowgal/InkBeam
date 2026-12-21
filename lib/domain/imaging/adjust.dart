import 'dart:math';
import 'dart:typed_data';

import 'package:inkbeam/domain/models/look.dart';

const _minLevelSpan = 32;

/// Narrower ranges are stretched as if this wide, so neither an unevenly lit blank page turns partly black nor a dark
/// frame turns into bright noise.
const _minStretchSpan = 96;
const _gamma = 0.8;

/// Applies [look] and then the sliders to row-major ARGB pixels, returning a new list. Alpha is kept.
///
/// [brightness] and [contrast] range from -100 to 100.
Uint32List adjust(Uint32List argb, {required Look look, int brightness = 0, int contrast = 0}) {
  final tone = _toneTable(argb, look);
  final saturation = switch (look) {
    Look.auto => 1.2,
    Look.original => 1.0,
    Look.vivid => 1.5,
    Look.blackAndWhite => 0.0,
  };
  final factor = (1 + contrast / 100) * (look == Look.vivid ? 1.2 : 1.0);
  final out = Uint32List(argb.length);

  int finish(double value) => _clamp(_clamp((value - 128) * factor + 128) + brightness).round();

  for (var i = 0; i < argb.length; i++) {
    final pixel = argb[i];
    var r = tone[pixel >> 16 & 0xFF];
    var g = tone[pixel >> 8 & 0xFF];
    var b = tone[pixel & 0xFF];
    if (saturation != 1.0) {
      final luminance = _luminance(r, g, b);
      r = _clamp(luminance + (r - luminance) * saturation);
      g = _clamp(luminance + (g - luminance) * saturation);
      b = _clamp(luminance + (b - luminance) * saturation);
    }
    out[i] = pixel & 0xFF000000 | finish(r) << 16 | finish(g) << 8 | finish(b);
  }
  return out;
}

/// The levels and gamma result for each channel value. `Look.original` keeps the values.
Float64List _toneTable(Uint32List argb, Look look) {
  final table = Float64List.fromList([for (var c = 0; c < 256; c++) c.toDouble()]);
  if (look == Look.original) return table;

  final histogram = Uint32List(256);
  for (final pixel in argb) {
    histogram[_luminance(
      (pixel >> 16 & 0xFF).toDouble(),
      (pixel >> 8 & 0xFF).toDouble(),
      (pixel & 0xFF).toDouble(),
    ).round()]++;
  }
  final lo = _percentile(histogram, argb.length, 0.01);
  final hi = _percentile(histogram, argb.length, 0.99);
  final stretch = hi - lo >= _minLevelSpan;
  final span = max(hi - lo, _minStretchSpan);
  // Not below zero, which would lift black to grey.
  final low = max(0, hi - span);

  for (var c = 0; c < 256; c++) {
    final level = stretch ? _clamp((c - low) * 255 / span) : c.toDouble();
    table[c] = _clamp(255.0 * pow(level / 255, _gamma));
  }
  return table;
}

/// The nearest-rank percentile of the [count] values in [histogram].
int _percentile(Uint32List histogram, int count, double fraction) {
  final rank = ((count - 1) * fraction).round();
  var seen = 0;
  for (var value = 0; value < histogram.length; value++) {
    seen += histogram[value];
    if (seen > rank) return value;
  }
  return 0;
}

double _luminance(double r, double g, double b) => 0.299 * r + 0.587 * g + 0.114 * b;

double _clamp(double value) => value < 0 ? 0 : (value > 255 ? 255 : value);
