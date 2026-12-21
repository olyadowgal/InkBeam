// mocktail needs closures in when() and verify(), even where a tear-off would do.
// ignore_for_file: unnecessary_lambdas

import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:inkbeam/data/camera_repository.dart';
import 'package:inkbeam/domain/models/captured_photo.dart';
import 'package:inkbeam/features/camera/cubit/camera_cubit.dart';
import 'package:mocktail/mocktail.dart';

class _MockCamera extends Mock implements CameraRepository {}

void main() {
  late _MockCamera camera;
  late CameraCubit cubit;

  setUp(() {
    camera = _MockCamera();
    when(() => camera.open(front: any(named: 'front'))).thenAnswer((_) async {});
    when(() => camera.close()).thenAnswer((_) async {});
    when(() => camera.takePhoto()).thenAnswer((_) async => 'shot.jpg');
    when(() => camera.discard(any())).thenAnswer((_) async {});
    cubit = CameraCubit(camera: camera);
  });

  tearDown(() => cubit.close());

  Completer<void> holdOpen() {
    final completer = Completer<void>();
    when(() => camera.open(front: any(named: 'front'))).thenAnswer((_) => completer.future);
    return completer;
  }

  List<CapturedPhoto> taken() => [
    for (final effect in cubit.state.sideEffects)
      if (effect case PhotoTaken(:final photo)) photo,
  ];

  group('`CameraCubit`', () {
    test('starts with the back camera, starting', () {
      expect(cubit.state.status, CameraStatus.starting);
      expect(cubit.state.front, isFalse);
    });

    group('`onStarted`', () {
      test('opens the back camera and is ready', () async {
        await cubit.onStarted();

        expect(cubit.state.status, CameraStatus.ready);
        verify(() => camera.open(front: false)).called(1);
      });

      test('says when the camera is denied', () async {
        when(() => camera.open(front: any(named: 'front'))).thenThrow(const CameraDeniedException());

        await cubit.onStarted();

        expect(cubit.state.status, CameraStatus.denied);
      });

      test('says when there is no camera', () async {
        when(() => camera.open(front: any(named: 'front'))).thenThrow(const NoCameraException());

        await cubit.onStarted();

        expect(cubit.state.status, CameraStatus.unavailable);
      });

      test('is unavailable after any other failure', () async {
        when(() => camera.open(front: any(named: 'front'))).thenThrow(StateError('broken'));

        await cubit.onStarted();

        expect(cubit.state.status, CameraStatus.unavailable);
      });
    });

    group('`onSwitchTapped`', () {
      test('opens the other lens', () async {
        await cubit.onStarted();
        await cubit.onSwitchTapped();

        expect(cubit.state.front, isTrue);
        expect(cubit.state.status, CameraStatus.ready);
        verify(() => camera.open(front: true)).called(1);
      });

      test('is ignored while the camera is opening', () async {
        final open = holdOpen();
        final started = cubit.onStarted();
        await cubit.onSwitchTapped();
        open.complete();
        await started;

        expect(cubit.state.front, isFalse);
        verify(() => camera.open(front: any(named: 'front'))).called(1);
      });

      test('can leave a lens that does not exist', () async {
        await cubit.onStarted();
        when(() => camera.open(front: true)).thenThrow(const NoCameraException());
        await cubit.onSwitchTapped();
        await cubit.onSwitchTapped();

        expect(cubit.state.front, isFalse);
        expect(cubit.state.status, CameraStatus.ready);
      });
    });

    group('`onShutterTapped`', () {
      test('takes one photo for two calls', () async {
        await cubit.onStarted();

        await Future.wait([cubit.onShutterTapped(), cubit.onShutterTapped()]);

        verify(() => camera.takePhoto()).called(1);
        expect(taken(), hasLength(1));
        expect(cubit.state.status, CameraStatus.capturing);
      });

      test('gives an unmirrored photo from the back camera', () async {
        await cubit.onStarted();
        await cubit.onShutterTapped();

        expect(taken(), [const CapturedPhoto('shot.jpg', mirrored: false)]);
      });

      test('gives a mirrored photo from the front camera', () async {
        await cubit.onStarted();
        await cubit.onSwitchTapped();
        await cubit.onShutterTapped();

        expect(taken(), [const CapturedPhoto('shot.jpg', mirrored: true)]);
      });

      test('reopens the camera when the shot fails', () async {
        when(() => camera.takePhoto()).thenThrow(StateError('broken'));
        await cubit.onStarted();

        await cubit.onShutterTapped();

        expect(cubit.state.status, CameraStatus.ready);
        expect(taken(), isEmpty);
        verify(() => camera.open(front: false)).called(2);
      });

      test('discards a photo that arrives after the screen was left', () async {
        final shot = Completer<String>();
        when(() => camera.takePhoto()).thenAnswer((_) => shot.future);
        await cubit.onStarted();
        final tapped = cubit.onShutterTapped();

        await cubit.close();
        shot.complete('shot.jpg');
        await tapped;

        verify(() => camera.discard('shot.jpg')).called(1);
      });
    });

    group('`onAppPaused` and `onAppResumed`', () {
      test('closes the camera and opens it again', () async {
        await cubit.onStarted();

        cubit.onAppPaused();
        cubit.onAppPaused();
        expect(cubit.state.status, CameraStatus.starting);
        verify(() => camera.close()).called(1);

        await cubit.onAppResumed();
        expect(cubit.state.status, CameraStatus.ready);
        verify(() => camera.open(front: false)).called(2);
      });

      test('does not open on a resume without a pause', () async {
        await cubit.onStarted();
        await cubit.onAppResumed();

        verify(() => camera.open(front: any(named: 'front'))).called(1);
      });

      test('opens once when paused and resumed while opening', () async {
        final open = holdOpen();
        final started = cubit.onStarted();

        cubit.onAppPaused();
        await cubit.onAppResumed();
        open.complete();
        await started;

        expect(cubit.state.status, CameraStatus.ready);
        verify(() => camera.open(front: any(named: 'front'))).called(1);
        verifyNever(() => camera.close());
      });

      test('closes a camera that finishes opening while paused', () async {
        final open = holdOpen();
        final started = cubit.onStarted();

        cubit.onAppPaused();
        open.complete();
        await started;

        expect(cubit.state.status, CameraStatus.starting);
        verify(() => camera.close()).called(1);
      });

      test('reopens even while that close is still running', () async {
        final release = Completer<void>();
        when(() => camera.close()).thenAnswer((_) => release.future);
        final open = holdOpen();
        final started = cubit.onStarted();
        cubit.onAppPaused();
        open.complete();
        await pumpEventQueue();

        await cubit.onAppResumed();
        release.complete();
        await started;

        expect(cubit.state.status, CameraStatus.ready);
        verify(() => camera.open(front: false)).called(2);
      });

      test('does not ask again when denied while paused', () async {
        final open = holdOpen();
        final started = cubit.onStarted();
        cubit.onAppPaused();
        open.completeError(const CameraDeniedException());
        await started;

        await cubit.onAppResumed();

        expect(cubit.state.status, CameraStatus.denied);
        verify(() => camera.open(front: any(named: 'front'))).called(1);
      });

      test('tries again after leaving a denied screen, as when allowed in Settings', () async {
        when(() => camera.open(front: any(named: 'front'))).thenThrow(const CameraDeniedException());
        await cubit.onStarted();
        when(() => camera.open(front: any(named: 'front'))).thenAnswer((_) async {});

        cubit.onAppPaused();
        await cubit.onAppResumed();

        expect(cubit.state.status, CameraStatus.ready);
      });

      test('keeps a shot that was being taken when paused', () async {
        final shot = Completer<String>();
        when(() => camera.takePhoto()).thenAnswer((_) => shot.future);
        await cubit.onStarted();
        final tapped = cubit.onShutterTapped();

        cubit.onAppPaused();
        shot.complete('shot.jpg');
        await tapped;

        verify(() => camera.close()).called(1);
        expect(taken(), hasLength(1));
      });

      test('does not reopen for a shot that fails while paused', () async {
        final shot = Completer<String>();
        when(() => camera.takePhoto()).thenAnswer((_) => shot.future);
        await cubit.onStarted();
        final tapped = cubit.onShutterTapped();

        cubit.onAppPaused();
        shot.completeError(StateError('broken'));
        await tapped;

        expect(cubit.state.status, CameraStatus.starting);
        verify(() => camera.open(front: any(named: 'front'))).called(1);
      });
    });

    group('`onAppResumed` around a shot', () {
      late Completer<String> shot;
      late Future<void> tapped;

      setUp(() async {
        shot = Completer<String>();
        when(() => camera.takePhoto()).thenAnswer((_) => shot.future);
        await cubit.onStarted();
        tapped = cubit.onShutterTapped();
        cubit.onAppPaused();
      });

      test('does not reopen once the shot arrived while hidden', () async {
        shot.complete('shot.jpg');
        await tapped;

        await cubit.onAppResumed();

        verify(() => camera.open(front: any(named: 'front'))).called(1);
      });

      test('does not reopen while the shot is still on its way', () async {
        await cubit.onAppResumed();
        shot.complete('shot.jpg');
        await tapped;

        expect(taken(), hasLength(1));
        verify(() => camera.open(front: any(named: 'front'))).called(1);
      });

      test('reopens when the shot fails after the resume', () async {
        await cubit.onAppResumed();
        shot.completeError(StateError('broken'));
        await tapped;

        expect(cubit.state.status, CameraStatus.ready);
        verify(() => camera.open(front: false)).called(2);
      });

      test('reopens on resume when the shot failed while hidden', () async {
        shot.completeError(StateError('broken'));
        await tapped;

        await cubit.onAppResumed();

        expect(cubit.state.status, CameraStatus.ready);
        verify(() => camera.open(front: false)).called(2);
      });
    });

    group('`close`', () {
      test('closes the camera, also while it is opening', () async {
        final open = holdOpen();
        final started = cubit.onStarted();

        await cubit.close();
        open.complete();
        await started;

        verify(() => camera.close()).called(1);
      });
    });
  });
}
