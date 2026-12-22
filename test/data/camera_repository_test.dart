// mocktail needs closures in when() and verify(), even where a tear-off would do.
// ignore_for_file: unnecessary_lambdas

import 'dart:async';
import 'dart:io';

import 'package:camera_platform_interface/camera_platform_interface.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:inkbeam/data/camera_repository.dart';
import 'package:mocktail/mocktail.dart';
import 'package:plugin_platform_interface/plugin_platform_interface.dart';

class _MockPlatform extends Mock with MockPlatformInterfaceMixin implements CameraPlatform {}

const _back = CameraDescription(name: 'b', lensDirection: CameraLensDirection.back, sensorOrientation: 90);
const _front = CameraDescription(name: 'f', lensDirection: CameraLensDirection.front, sensorOrientation: 270);

void main() {
  late _MockPlatform platform;
  late CameraRepository repository;
  late List<String> log;
  late int created;

  setUpAll(() {
    registerFallbackValue(_back);
    registerFallbackValue(const MediaSettings());
    registerFallbackValue(DeviceOrientation.portraitUp);
    registerFallbackValue(FlashMode.off);
    registerFallbackValue(ImageFormatGroup.unknown);
  });

  setUp(() {
    log = [];
    created = 0;
    platform = _MockPlatform();
    CameraPlatform.instance = platform;
    when(() => platform.availableCameras()).thenAnswer((_) async => [_back, _front]);
    when(() => platform.createCameraWithSettings(any(), any())).thenAnswer((invocation) async {
      final description = invocation.positionalArguments.first;
      if (description is CameraDescription) log.add('create ${description.name}');
      return ++created;
    });
    when(
      () => platform.initializeCamera(any(), imageFormatGroup: any(named: 'imageFormatGroup')),
    ).thenAnswer((_) async {});
    when(() => platform.onCameraInitialized(any())).thenAnswer(
      (invocation) => Stream.value(
        const CameraInitializedEvent(1, 1920, 1080, ExposureMode.auto, false, FocusMode.auto, false),
      ),
    );
    when(() => platform.onCameraError(any())).thenAnswer((_) => StreamController<CameraErrorEvent>().stream);
    when(() => platform.onDeviceOrientationChanged()).thenAnswer((_) => const Stream.empty());
    when(() => platform.lockCaptureOrientation(any(), any())).thenAnswer((_) async {});
    when(() => platform.setFlashMode(any(), any())).thenAnswer((_) async {});
    when(() => platform.takePicture(any())).thenAnswer((_) async {
      log.add('take');
      return XFile('/tmp/shot.jpg');
    });
    when(() => platform.dispose(any())).thenAnswer((invocation) async {
      log.add('dispose ${invocation.positionalArguments.first}');
    });
    repository = CameraRepository();
  });

  group('`CameraRepository`', () {
    group('`open`', () {
      test('opens the back camera without audio, with flash off and upright capture', () async {
        await repository.open(front: false);

        final settings = verify(() => platform.createCameraWithSettings(_back, captureAny())).captured.single;
        expect(settings, isA<MediaSettings>().having((s) => s.enableAudio, 'enableAudio', isFalse));
        verify(() => platform.lockCaptureOrientation(1, DeviceOrientation.portraitUp)).called(1);
        verify(() => platform.setFlashMode(1, FlashMode.off)).called(1);
      });

      test('releases the open camera before opening the other', () async {
        await repository.open(front: false);
        await repository.open(front: true);

        expect(log, ['create b', 'dispose 1', 'create f']);
      });

      test('never holds two cameras when called again before it finished', () async {
        await Future.wait([repository.open(front: false), repository.open(front: false)]);

        expect(log, ['create b', 'dispose 1', 'create b']);
      });

      for (final code in ['CameraAccessDenied', 'CameraAccessDeniedWithoutPrompt', 'CameraAccessRestricted']) {
        test('throws `CameraDeniedException` for $code', () async {
          when(() => platform.createCameraWithSettings(any(), any())).thenThrow(CameraException(code, ''));

          await expectLater(repository.open(front: false), throwsA(isA<CameraDeniedException>()));
        });
      }

      test('releases the half-made camera after any failure', () async {
        when(() => platform.lockCaptureOrientation(any(), any())).thenThrow(StateError('broken'));

        await expectLater(repository.open(front: false), throwsStateError);

        expect(log, ['create b', 'dispose 1']);
      });

      test('throws `NoCameraException` when there is no such lens', () async {
        when(() => platform.availableCameras()).thenAnswer((_) async => [_back]);

        await expectLater(repository.open(front: true), throwsA(isA<NoCameraException>()));
      });

      test('still works after a failed open', () async {
        when(() => platform.availableCameras()).thenAnswer((_) async => [_back]);
        await expectLater(repository.open(front: true), throwsA(isA<NoCameraException>()));

        await repository.open(front: false);

        expect(log, ['create b']);
      });
    });

    group('`preview`', () {
      test('is empty while closed', () {
        expect(repository.preview(), isA<SizedBox>().having((b) => b.child, 'child', isNull));
      });

      test('has the portrait size of the camera picture', () async {
        await repository.open(front: false);

        expect(
          repository.preview(),
          isA<SizedBox>().having((b) => b.width, 'width', 1080).having((b) => b.height, 'height', 1920),
        );
      });
    });

    group('`takePhoto`', () {
      test('returns the file path', () async {
        await repository.open(front: false);

        expect(await repository.takePhoto(), '/tmp/shot.jpg');
      });

      test('throws when no camera is open, and later calls still run', () async {
        await expectLater(repository.takePhoto(), throwsA(isA<CameraException>()));
        await repository.open(front: false);

        expect(await repository.takePhoto(), '/tmp/shot.jpg');
      });

      test('finishes before a following `close` releases the camera', () async {
        final shot = Completer<XFile>();
        when(() => platform.takePicture(any())).thenAnswer((_) => shot.future);
        await repository.open(front: false);

        final path = repository.takePhoto();
        final closed = repository.close();
        await pumpEventQueue();
        expect(log, ['create b']);

        shot.complete(XFile('/tmp/shot.jpg'));
        expect(await path, '/tmp/shot.jpg');
        await closed;
        expect(log, ['create b', 'dispose 1']);
      });
    });

    group('`close`', () {
      test('releases a camera that is still opening', () async {
        final open = repository.open(front: false);
        await repository.close();
        await open;

        expect(log, ['create b', 'dispose 1']);
      });

      test('completes even if the camera cannot be released', () async {
        when(() => platform.dispose(any())).thenAnswer((_) async => throw CameraException('busy', 'no'));
        await repository.open(front: false);

        await expectLater(repository.close(), completes);
      });

      test('does nothing when no camera is open', () async {
        await repository.close();

        expect(log, isEmpty);
      });
    });

    group('`discard`', () {
      test('completes when the file is already gone', () async {
        await expectLater(repository.discard('${Directory.systemTemp.path}/inkbeam-missing.jpg'), completes);
      });

      test('deletes the file', () async {
        final directory = await Directory.systemTemp.createTemp();
        addTearDown(() => directory.delete(recursive: true));
        final file = await File('${directory.path}/shot.jpg').create();

        await repository.discard(file.path);

        expect(file.existsSync(), isFalse);
      });
    });
  });
}
