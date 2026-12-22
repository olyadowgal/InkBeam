import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:inkbeam/widgets/app_logo.dart';

void main() {
  /// The colour at each of [points], given on the 40-unit grid, when the logo is painted 80 pixels wide.
  Future<List<Color>> paint(LogoPainter painter, List<Offset> points) async {
    final recorder = ui.PictureRecorder();
    painter.paint(Canvas(recorder), const Size.square(80));
    final image = await recorder.endRecording().toImage(80, 80);
    final bytes = (await image.toByteData())!;
    return [
      for (final point in points)
        () {
          final offset = ((point.dy * 2).toInt() * 80 + (point.dx * 2).toInt()) * 4;
          final rgba = bytes.getUint32(offset);
          return Color((rgba >> 8) | ((rgba & 0xFF) << 24));
        }(),
    ];
  }

  group('`LogoPainter`', () {
    test('paints four ink squares on a dark tile', () async {
      final colors = await paint(const LogoPainter(), const [
        Offset(13, 13),
        Offset(26, 13),
        Offset(13, 26),
        Offset(26, 26),
        Offset(20, 20),
        Offset.zero,
      ]);

      expect(colors, const [
        Color(0xFFFFFFFF),
        Color(0xFFF2C200),
        Color(0xFFD32F2F),
        Color(0xFF777777),
        Color(0xFF1B1B1B),
        Color(0x00000000),
      ]);
    });

    test('fills the corners when not rounded', () async {
      final colors = await paint(const LogoPainter(rounded: false), const [Offset.zero, Offset(39.5, 39.5)]);

      expect(colors, const [Color(0xFF1B1B1B), Color(0xFF1B1B1B)]);
    });
  });

  testWidgets('`AppLogo` is as large as asked', (tester) async {
    await tester.pumpWidget(const Center(child: AppLogo(size: 50)));

    expect(tester.getSize(find.byType(AppLogo)), const Size.square(50));
  });
}
