import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:inkbeam/domain/devices/quad_color/chunker.dart';

void main() {
  group('`chunkImage`', () {
    final input = Uint8List(200)..fillRange(0, 200, 1);

    test('appends a checksum', () {
      expect(chunkImage(input).first, [...List.filled(180, 1), 0xB4]);
    });

    test('pads a short last packet without image data', () {
      final chunks = chunkImage(input);

      expect(chunks, hasLength(2));
      expect(chunks[1], [...List.filled(20, 0), ...List.filled(160, 0xFF), 0x60]);
    });

    test('sends 180 zeros, no checksum, for a full last packet', () {
      final chunks = chunkImage(Uint8List(360)..fillRange(0, 360, 1));

      expect(chunks[1], List.filled(180, 0));
    });
  });
}
