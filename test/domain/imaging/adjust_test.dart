import 'dart:math';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:inkbeam/domain/imaging/adjust.dart';
import 'package:inkbeam/domain/models/look.dart';

int _argb(int r, int g, int b, [int a = 0xFF]) => a << 24 | r << 16 | g << 8 | b;

int _grey(int value) => _argb(value, value, value);

List<int> _channels(int argb) => [argb >> 16 & 0xFF, argb >> 8 & 0xFF, argb & 0xFF];

/// Difference between the strongest and the weakest channel.
int _chroma(int argb) => _channels(argb).reduce(max) - _channels(argb).reduce(min);

void main() {
  final ramp = Uint32List.fromList([for (var v = 80; v <= 150; v++) _grey(v)]);
  final colours = Uint32List.fromList([
    _argb(200, 100, 50),
    _argb(40, 90, 160),
    _argb(20, 20, 20),
    _argb(230, 230, 230),
  ]);

  group('`adjust`', () {
    test('keeps the pixels for `Look.original` without sliders', () {
      final input = Uint32List.fromList([...colours, _argb(1, 2, 3, 0x40)]);

      expect(adjust(input, look: Look.original), input);
    });

    test('returns a new list and leaves the input alone', () {
      final input = Uint32List.fromList(colours);

      final output = adjust(input, look: Look.vivid, brightness: 10, contrast: 10);

      expect(output, isNot(same(input)));
      expect(input, colours);
    });

    test('keeps alpha', () {
      final input = Uint32List.fromList([_argb(10, 120, 240, 0x40)]);

      for (final look in Look.values) {
        expect(adjust(input, look: look, brightness: 20, contrast: 20).single >> 24, 0x40);
      }
    });

    test('stretches a narrow grey ramp by the minimum span only under `Look.auto`', () {
      final output = adjust(ramp, look: Look.auto);

      // 255 * (((80 - 53) * 255 / 96) / 255) ^ 0.8 = 92.4
      expect(output.first, _grey(92));
      expect(output.last, _grey(255));
    });

    test('keeps the darkest pixel of a light ramp light under `Look.auto`', () {
      final input = Uint32List.fromList([for (var v = 180; v <= 230; v++) _grey(v)]);

      final output = adjust(input, look: Look.auto);

      expect(_channels(output.first).first, greaterThan(100));
      expect(output.last, _grey(255));
    });

    test('stretches a ramp wider than the minimum span to the full range', () {
      final input = Uint32List.fromList([for (var v = 60; v <= 180; v++) _grey(v)]);

      final output = adjust(input, look: Look.auto);

      expect(output.first, _grey(0));
      expect(output.last, _grey(255));
    });

    test('keeps a dark noisy image dark under `Look.auto`', () {
      final input = Uint32List.fromList([for (var v = 0; v <= 40; v++) _grey(v)]);

      final output = adjust(input, look: Look.auto);

      expect(output.first, _grey(0));
      expect(_channels(output.last).first, lessThan(150));
    });

    test('ignores outliers beyond the 1st and 99th percentiles', () {
      final input = Uint32List.fromList([
        _grey(0),
        for (var i = 0; i < 100; i++) _grey(50),
        for (var i = 0; i < 100; i++) _grey(200),
        _grey(255),
      ]);

      final output = adjust(input, look: Look.auto);

      expect(output[1], _grey(0));
      expect(output[101], _grey(255));
    });

    test('brightens with gamma but does not stretch a flat grey image', () {
      final input = Uint32List.fromList(List.filled(16, _grey(100)));

      // 255 * (100 / 255) ^ 0.8 = 120.6
      expect(adjust(input, look: Look.auto), everyElement(_grey(121)));
    });

    test('gives equal channels under `Look.blackAndWhite`', () {
      for (final pixel in adjust(colours, look: Look.blackAndWhite)) {
        expect(_chroma(pixel), 0);
      }
    });

    test('is more saturated under `Look.vivid` than under `Look.auto`', () {
      final auto = adjust(colours, look: Look.auto);
      final vivid = adjust(colours, look: Look.vivid);

      expect(_chroma(vivid[0]), greaterThan(_chroma(auto[0])));
      expect(_chroma(vivid[1]), greaterThan(_chroma(auto[1])));
    });

    test('raises the pixels for brightness 100 and lowers them for -100', () {
      final input = Uint32List.fromList([_argb(50, 120, 200)]);

      expect(adjust(input, look: Look.original, brightness: 100).single, _argb(150, 220, 255));
      expect(adjust(input, look: Look.original, brightness: -100).single, _argb(0, 20, 100));
    });

    test('gives 128 everywhere for contrast -100', () {
      for (final look in Look.values) {
        expect(adjust(colours, look: look, contrast: -100), everyElement(_grey(128)));
      }
    });

    test('doubles the distance from 128 for contrast 100', () {
      final input = Uint32List.fromList([_argb(100, 128, 160)]);

      expect(adjust(input, look: Look.original, contrast: 100).single, _argb(72, 128, 192));
    });
  });
}
