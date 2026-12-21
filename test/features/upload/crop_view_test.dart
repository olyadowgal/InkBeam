import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:inkbeam/domain/models/ink_color.dart';
import 'package:inkbeam/domain/models/screen_size.dart';
import 'package:inkbeam/features/upload/widgets/crop_view.dart';

/// Left half red, right half blue.
Future<ui.Image> _photo(WidgetTester tester) async {
  final recorder = ui.PictureRecorder();
  Canvas(recorder)
    ..drawRect(const Rect.fromLTWH(0, 0, 100, 100), Paint()..color = const Color(0xFFFF0000))
    ..drawRect(const Rect.fromLTWH(100, 0, 100, 100), Paint()..color = const Color(0xFF0000FF));
  final picture = recorder.endRecording();
  final image = await tester.runAsync(() => picture.toImage(200, 100));
  return image ?? (throw StateError('no image'));
}

/// Lets the engine finish rendering, which does not happen in the fake time of a widget test.
Future<void> _render(WidgetTester tester) async {
  // Rendering takes two engine round trips; each needs real time and then a pump to continue.
  for (var i = 0; i < 3; i++) {
    await tester.pump();
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
  }
  await tester.pump();
}

void main() {
  late List<Uint32List> framed;
  late List<ScreenSize> framedSizes;
  late int started;

  setUp(() {
    framed = [];
    framedSizes = [];
    started = 0;
  });

  Future<void> pump(
    WidgetTester tester, {
    ui.Image? photo,
    List<InkColor>? preview,
    ScreenSize size = const ScreenSize(4, 4),
    double side = 200,
  }) => tester.pumpWidget(
    MaterialApp(
      home: Center(
        child: SizedBox.square(
          dimension: side,
          child: CropView(
            photo: photo,
            preview: preview,
            size: size,
            onFramingStarted: () => started++,
            onFramed: (argb, size) {
              framed.add(argb);
              framedSizes.add(size);
            },
          ),
        ),
      ),
    ),
  );

  testWidgets('frames nothing without a photo', (tester) async {
    await pump(tester);
    await _render(tester);
    await tester.drag(find.byType(CropView), const Offset(50, 0), warnIfMissed: false);
    await _render(tester);

    expect(framed, isEmpty);
    expect(started, 0);
  });

  testWidgets('frames the centre of a new photo at screen resolution, as ARGB', (tester) async {
    await pump(tester, photo: await _photo(tester));
    await _render(tester);

    expect(framed, hasLength(1));
    expect(framed.single, hasLength(16));
    expect(framed.single.sublist(0, 4), [0xFFFF0000, 0xFFFF0000, 0xFF0000FF, 0xFF0000FF]);
  });

  testWidgets('reports the start of a gesture and frames where it ends', (tester) async {
    await pump(tester, photo: await _photo(tester));
    await _render(tester);
    final gesture = await tester.startGesture(tester.getCenter(find.byType(CropView)));

    expect(started, 1);

    await gesture.moveBy(const Offset(50, 0));
    await gesture.moveBy(const Offset(500, 0));
    await _render(tester);

    expect(framed, hasLength(1));

    await gesture.up();
    await _render(tester);

    expect(framed, hasLength(2));
    expect(framed.last, everyElement(0xFFFF0000));
  });

  testWidgets('frames only once both fingers of a pinch are lifted', (tester) async {
    await pump(tester, photo: await _photo(tester));
    await _render(tester);
    final centre = tester.getCenter(find.byType(CropView));
    final left = await tester.startGesture(centre - const Offset(20, 0), pointer: 1);
    final right = await tester.startGesture(centre + const Offset(20, 0), pointer: 2);
    await left.moveBy(const Offset(-40, 0));
    await right.moveBy(const Offset(40, 0));
    await left.up();
    await _render(tester);

    expect(framed, hasLength(1));

    await right.up();
    await _render(tester);

    expect(started, 1);
    expect(framed, hasLength(2));
  });

  testWidgets('frames again when the screen size changes', (tester) async {
    final photo = await _photo(tester);
    await pump(tester, photo: photo);
    await _render(tester);
    await pump(tester, photo: photo, size: const ScreenSize(8, 4));
    await _render(tester);

    expect(framed.map((f) => f.length), [16, 32]);
    expect(framedSizes, const [ScreenSize(4, 4), ScreenSize(8, 4)]);
  });

  testWidgets('starts centred again for a new photo', (tester) async {
    await pump(tester, photo: await _photo(tester));
    await _render(tester);
    await tester.drag(find.byType(CropView), const Offset(500, 0));
    await _render(tester);
    await pump(tester, photo: await _photo(tester));
    await _render(tester);

    expect(framed, hasLength(3));
    expect(framed.last, framed.first);
  });

  testWidgets('keeps the framing without framing again when only the view is resized', (tester) async {
    final photo = await _photo(tester);
    await pump(tester, photo: photo);
    await _render(tester);
    await pump(tester, photo: photo, side: 100);
    await _render(tester);

    expect(framed, hasLength(1));
  });

  testWidgets('discards a render that finishes after the screen size changed', (tester) async {
    final photo = await _photo(tester);
    await pump(tester, photo: photo);
    // Rendering has started but cannot finish before the next runAsync.
    await tester.pump();
    await pump(tester, photo: photo, size: const ScreenSize(8, 4));
    await _render(tester);

    expect(framed.map((f) => f.length), [32]);
  });

  testWidgets('discards a render that finishes after a gesture started', (tester) async {
    await pump(tester, photo: await _photo(tester));
    await tester.pump();
    final gesture = await tester.startGesture(tester.getCenter(find.byType(CropView)));
    await _render(tester);

    expect(framed, isEmpty);

    await gesture.up();
    await _render(tester);

    expect(framed, hasLength(1));
  });

  testWidgets('draws the preview in place of the photo', (tester) async {
    final photo = await _photo(tester);
    await pump(tester, photo: photo, size: const ScreenSize(2, 2));
    await _render(tester);
    await pump(
      tester,
      photo: photo,
      size: const ScreenSize(2, 2),
      preview: List.filled(4, InkColor.yellow),
    );
    await _render(tester);

    expect(
      find.byType(CustomPaint).last,
      paints..drawImageRect(source: const Rect.fromLTWH(0, 0, 2, 2), destination: const Rect.fromLTWH(0, 0, 200, 200)),
    );
  });

  group('keeping the last preview on screen', () {
    const size = ScreenSize(2, 2);

    PaintPattern draws(double width, double height) =>
        paints..drawImageRect(source: Rect.fromLTWH(0, 0, width, height));

    final painted = find.descendant(of: find.byType(CropView), matching: find.byType(CustomPaint));

    Future<ui.Image> pumpPreview(WidgetTester tester) async {
      final photo = await _photo(tester);
      await pump(tester, photo: photo, size: size);
      await _render(tester);
      await pump(tester, photo: photo, size: size, preview: List.filled(4, InkColor.yellow));
      await _render(tester);
      return photo;
    }

    testWidgets('keeps it while a new one is rendered, and frames nothing again', (tester) async {
      final photo = await pumpPreview(tester);
      await pump(tester, photo: photo, size: size);
      await _render(tester);

      expect(painted, draws(2, 2));
      expect(framed, hasLength(1));
    });

    testWidgets('drops it for a new photo', (tester) async {
      await pumpPreview(tester);
      await pump(tester, photo: await _photo(tester), size: size);
      await _render(tester);

      expect(painted, draws(200, 100));
    });

    testWidgets('drops it for a new screen size', (tester) async {
      final photo = await pumpPreview(tester);
      await pump(tester, photo: photo, size: const ScreenSize(4, 4));
      await _render(tester);

      expect(painted, draws(200, 100));
    });

    testWidgets('drops it when a finger starts reframing', (tester) async {
      final photo = await pumpPreview(tester);
      final gesture = await tester.startGesture(tester.getCenter(find.byType(CropView)));
      await pump(tester, photo: photo, size: size);
      await _render(tester);

      expect(painted, draws(200, 100));

      await gesture.up();
      await _render(tester);
    });
  });
}
