import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image_picker/image_picker.dart';
import 'package:inkbeam/data/photo_repository.dart';
import 'package:inkbeam/domain/models/captured_photo.dart';
import 'package:mocktail/mocktail.dart';

class _MockPicker extends Mock implements ImagePicker {}

Future<Uint8List> _png(int width, int height) async {
  final recorder = ui.PictureRecorder();
  ui.Canvas(recorder).drawColor(const ui.Color(0xFF336699), ui.BlendMode.src);
  final image = await recorder.endRecording().toImage(width, height);
  final data = await image.toByteData(format: ui.ImageByteFormat.png);
  return data!.buffer.asUint8List();
}

/// A 2x1 PNG, red on the left and blue on the right.
Future<Uint8List> _redBluePng() async {
  final recorder = ui.PictureRecorder();
  ui.Canvas(recorder)
    ..drawRect(const ui.Rect.fromLTWH(0, 0, 1, 1), ui.Paint()..color = const ui.Color(0xFFFF0000))
    ..drawRect(const ui.Rect.fromLTWH(1, 0, 1, 1), ui.Paint()..color = const ui.Color(0xFF0000FF));
  final image = await recorder.endRecording().toImage(2, 1);
  final data = await image.toByteData(format: ui.ImageByteFormat.png);
  return data!.buffer.asUint8List();
}

void main() {
  late _MockPicker picker;

  setUpAll(() => registerFallbackValue(ImageSource.gallery));

  setUp(() => picker = _MockPicker());

  PhotoRepository build() => PhotoRepository(picker: picker);

  void stubPick(Future<XFile?> Function() answer) =>
      when(() => picker.pickImage(source: any(named: 'source'))).thenAnswer((_) => answer());

  group('`fitLongerSide`', () {
    test('keeps a photo that already fits', () {
      expect(fitLongerSide(2048, 1000, 2048), (2048, 1000));
    });

    test('scales the longer side down to the limit, keeping the aspect', () {
      expect(fitLongerSide(4000, 3000, 2048), (2048, 1536));
      expect(fitLongerSide(3000, 4000, 2048), (1536, 2048));
    });

    test('never returns a side under 1', () {
      expect(fitLongerSide(100000, 10, 2048), (2048, 1));
    });
  });

  group('`pick`', () {
    testWidgets('decodes the chosen photo with the longer side at most 2048', (tester) async {
      final png = await tester.runAsync(() => _png(3000, 10));
      stubPick(() async => XFile.fromData(png!));
      final image = await tester.runAsync(() => build().pick());
      expect((image!.width, image.height), (2048, 7));
      verify(() => picker.pickImage(source: ImageSource.gallery)).called(1);
    });

    test('is null when the picker is cancelled', () async {
      stubPick(() async => null);
      expect(await build().pick(), isNull);
    });

    test('throws `NoPhotoPickerException` when no app can choose photos', () async {
      stubPick(() async => throw PlatformException(code: 'ActivityNotFoundException'));
      await expectLater(build().pick(), throwsA(isA<NoPhotoPickerException>()));
    });

    test('passes on other platform failures', () async {
      stubPick(() async => throw PlatformException(code: 'already_active'));
      await expectLater(build().pick(), throwsA(isA<PlatformException>()));
    });
  });

  group('`recoverLost`', () {
    test('is null when nothing was lost', () async {
      when(() => picker.retrieveLostData()).thenAnswer((_) async => LostDataResponse.empty());
      expect(await build().recoverLost(), isNull);
    });

    testWidgets('decodes the photo chosen while the activity was destroyed', (tester) async {
      final png = await tester.runAsync(() => _png(4, 3));
      when(() => picker.retrieveLostData()).thenAnswer((_) async => LostDataResponse(file: XFile.fromData(png!)));
      final image = await tester.runAsync(() => build().recoverLost());
      expect((image!.width, image.height), (4, 3));
    });

    test('throws the lost failure', () async {
      final failure = PlatformException(code: 'no_valid_image_uri');
      when(() => picker.retrieveLostData()).thenAnswer((_) async => LostDataResponse(exception: failure));
      await expectLater(build().recoverLost(), throwsA(failure));
    });
  });

  group('`load`', () {
    const red = [255, 0, 0, 255];
    const blue = [0, 0, 255, 255];

    late Directory directory;

    setUp(() => directory = Directory.systemTemp.createTempSync('captured_photo'));

    tearDown(() => directory.deleteSync(recursive: true));

    Future<List<int>> loadPixels({required bool mirrored}) async {
      final file = File('${directory.path}/photo.png')..writeAsBytesSync(await _redBluePng());
      final image = await build().load(CapturedPhoto(file.path, mirrored: mirrored));
      expect((image.width, image.height), (2, 1));
      final data = await image.toByteData();
      return data!.buffer.asUint8List();
    }

    testWidgets('keeps the photo as captured when not mirrored', (tester) async {
      final pixels = await tester.runAsync(() => loadPixels(mirrored: false));
      expect(pixels, [...red, ...blue]);
    });

    testWidgets('flips a mirrored photo horizontally', (tester) async {
      final pixels = await tester.runAsync(() => loadPixels(mirrored: true));
      expect(pixels, [...blue, ...red]);
    });

    testWidgets('deletes the file after decoding it', (tester) async {
      await tester.runAsync(() => loadPixels(mirrored: true));
      expect(File('${directory.path}/photo.png').existsSync(), isFalse);
    });

    test('deletes the file when decoding fails', () async {
      final file = File('${directory.path}/photo.png')..writeAsBytesSync([1, 2, 3]);
      await expectLater(build().load(CapturedPhoto(file.path, mirrored: false)), throwsA(isA<Exception>()));
      expect(file.existsSync(), isFalse);
    });

    // A read-only directory keeps the file readable but not deletable.
    testWidgets('returns the photo when the file cannot be deleted', (tester) async {
      final file = File('${directory.path}/photo.png');
      addTearDown(() => Process.runSync('chmod', ['755', directory.path]));
      final image = await tester.runAsync(() async {
        file.writeAsBytesSync(await _redBluePng());
        Process.runSync('chmod', ['555', directory.path]);
        return build().load(CapturedPhoto(file.path, mirrored: false));
      });
      expect((image!.width, image.height), (2, 1));
      expect(file.existsSync(), isTrue);
    }, skip: Platform.isWindows);
  });
}
