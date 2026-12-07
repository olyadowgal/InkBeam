import 'dart:math';
import 'dart:typed_data';

const _size = 180;

/// Splits image bytes into packets the way the display expects.
List<Uint8List> chunkImage(Uint8List image) {
  final count = (image.length + _size - 1) ~/ _size;
  return List.generate(count, (i) {
    final from = i * _size;
    final to = min(from + _size, image.length);
    if (i < count - 1) return _withChecksum(image.sublist(from, to));
    // The display expects no image data in the last packet.
    if (to - from == _size) return Uint8List(_size);
    return _withChecksum(Uint8List(_size)..fillRange(to - from, _size, 0xFF));
  });
}

Uint8List _withChecksum(Uint8List data) =>
    Uint8List.fromList([...data, data.fold(0, (sum, byte) => sum + byte) & 0xFF]);
