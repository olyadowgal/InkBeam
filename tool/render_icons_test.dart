// Renders the launcher icons and the iOS launch image from LogoPainter.
// Run by hand: flutter test tool/render_icons_test.dart
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter_test/flutter_test.dart';
import 'package:inkbeam/widgets/app_logo.dart';

const _appIcons = 'ios/Runner/Assets.xcassets/AppIcon.appiconset';
const _launchImages = 'ios/Runner/Assets.xcassets/LaunchImage.imageset';
const _androidRes = 'android/app/src/main/res';

void main() {
  test('renders the icons', () async {
    final iosIcons = Directory(_appIcons).listSync().whereType<File>().where((file) => file.path.endsWith('.png'));
    expect(iosIcons, isNotEmpty);
    for (final file in iosIcons) {
      // The App Store rejects icons with an alpha channel, so these are full squares saved as RGB.
      final size = _widthOf(file);
      final image = await _render(size, rounded: false);
      final rgba = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
      file.writeAsBytesSync(_encodeRgbPng(size, rgba!.buffer.asUint8List()));
    }

    for (final density in ['mdpi', 'hdpi', 'xhdpi', 'xxhdpi', 'xxxhdpi']) {
      final file = File('$_androidRes/mipmap-$density/ic_launcher.png');
      await _writeRounded(file, _widthOf(file));
    }

    for (final (name, size) in [('LaunchImage', 96), ('LaunchImage@2x', 192), ('LaunchImage@3x', 288)]) {
      await _writeRounded(File('$_launchImages/$name.png'), size);
    }
  });
}

Future<ui.Image> _render(int size, {required bool rounded}) {
  final recorder = ui.PictureRecorder();
  LogoPainter(rounded: rounded).paint(ui.Canvas(recorder), ui.Size.square(size.toDouble()));
  return recorder.endRecording().toImage(size, size);
}

Future<void> _writeRounded(File file, int size) async {
  final image = await _render(size, rounded: true);
  final png = await image.toByteData(format: ui.ImageByteFormat.png);
  file.writeAsBytesSync(png!.buffer.asUint8List());
}

/// The width from the IHDR chunk of a PNG.
int _widthOf(File png) => ByteData.sublistView(png.readAsBytesSync(), 16, 20).getUint32(0);

/// A square 8-bit truecolour PNG. dart:ui can only write PNGs with alpha.
Uint8List _encodeRgbPng(int size, Uint8List rgba) {
  final rows = BytesBuilder();
  for (var y = 0; y < size; y++) {
    rows.addByte(0); // no row filter
    for (var x = 0; x < size; x++) {
      final start = (y * size + x) * 4;
      rows.add(Uint8List.sublistView(rgba, start, start + 3));
    }
  }
  final header = ByteData(13)
    ..setUint32(0, size)
    ..setUint32(4, size)
    ..setUint8(8, 8) // bit depth
    ..setUint8(9, 2); // truecolour without alpha
  return (BytesBuilder()
        ..add(const [0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A])
        ..add(_chunk('IHDR', header.buffer.asUint8List()))
        ..add(_chunk('IDAT', zlib.encode(rows.takeBytes())))
        ..add(_chunk('IEND', const [])))
      .takeBytes();
}

Uint8List _chunk(String type, List<int> data) {
  final body = [...type.codeUnits, ...data];
  final chunk = ByteData(body.length + 8)
    ..setUint32(0, data.length)
    ..setUint32(body.length + 4, _crc32(body));
  return chunk.buffer.asUint8List()..setRange(4, body.length + 4, body);
}

int _crc32(List<int> bytes) {
  var crc = 0xFFFFFFFF;
  for (final byte in bytes) {
    crc ^= byte;
    for (var bit = 0; bit < 8; bit++) {
      crc = crc.isOdd ? (crc >> 1) ^ 0xEDB88320 : crc >> 1;
    }
  }
  return crc ^ 0xFFFFFFFF;
}
