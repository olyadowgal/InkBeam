// mocktail needs closures in when() and verify(), even where a tear-off would do.
// ignore_for_file: unnecessary_lambdas

import 'dart:async';

import 'package:bloc_test/bloc_test.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:inkbeam/data/camera_repository.dart';
import 'package:inkbeam/domain/models/captured_photo.dart';
import 'package:inkbeam/features/camera/cubit/camera_cubit.dart';
import 'package:inkbeam/features/camera/view/camera_page.dart';
import 'package:inkbeam/features/camera/view/camera_view.dart';
import 'package:mocktail/mocktail.dart';

class _MockCubit extends MockCubit<CameraState> implements CameraCubit {}

class _MockCamera extends Mock implements CameraRepository {}

const _previewKey = Key('preview');
const _photo = CapturedPhoto('shot.jpg', mirrored: false);

void main() {
  late _MockCubit cubit;
  late _MockCamera camera;
  late List<CapturedPhoto?> popped;

  setUpAll(() => registerFallbackValue(_photo));

  setUp(() {
    cubit = _MockCubit();
    when(() => cubit.isClosed).thenReturn(false);
    when(() => cubit.onShutterTapped()).thenAnswer((_) async {});
    when(() => cubit.onSwitchTapped()).thenAnswer((_) async {});
    when(() => cubit.onAppResumed()).thenAnswer((_) async {});
    when(() => cubit.onPhotoDiscarded(any())).thenAnswer((_) async {});
  });

  setUp(() {
    camera = _MockCamera();
    when(() => camera.preview()).thenReturn(const SizedBox(key: _previewKey, width: 90, height: 160));
    when(() => camera.open(front: any(named: 'front'))).thenAnswer((_) async {});
    when(() => camera.close()).thenAnswer((_) async {});
    when(() => camera.takePhoto()).thenAnswer((_) async => 'shot.jpg');
  });

  setUp(() => popped = []);

  /// Pushes [screen] over a first route and records what it pops with.
  Future<void> push(WidgetTester tester, Widget screen) async {
    await tester.pumpWidget(
      RepositoryProvider<CameraRepository>.value(
        value: camera,
        child: MaterialApp(
          home: Builder(
            builder: (context) => TextButton(
              onPressed: () async {
                popped.add(await Navigator.of(context).push<CapturedPhoto>(MaterialPageRoute(builder: (_) => screen)));
              },
              child: const Text('go'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('go'));
    // A progress indicator never settles.
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
  }

  Future<void> pushState(WidgetTester tester, CameraState state, {Stream<CameraState>? states}) {
    whenListen(cubit, states ?? const Stream<CameraState>.empty(), initialState: state);
    return push(tester, BlocProvider<CameraCubit>.value(value: cubit, child: const CameraView()));
  }

  VoidCallback? onPressed(WidgetTester tester, String tooltip) => tester
      .widget<IconButton>(find.ancestor(of: find.byTooltip(tooltip), matching: find.byType(IconButton)))
      .onPressed;

  Future<void> leave(WidgetTester tester) async {
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
  }

  group('`CameraView`', () {
    testWidgets('shows the centre of the preview in a square, undistorted', (tester) async {
      await pushState(tester, const CameraState(status: CameraStatus.ready));

      final square = tester.getRect(find.byType(ClipRect).first);
      final preview = tester.getRect(find.byKey(_previewKey));
      expect(square.width, square.height);
      expect(preview.width, moreOrLessEquals(square.width));
      expect(preview.height / preview.width, moreOrLessEquals(160 / 90));
      expect(preview.center.dy, moreOrLessEquals(square.center.dy));
    });

    for (final status in CameraStatus.values) {
      testWidgets('enables the shutter only when ready: ${status.name}', (tester) async {
        await pushState(tester, CameraState(status: status));

        expect(onPressed(tester, 'Take photo'), status == CameraStatus.ready ? isNotNull : isNull);
      });
    }

    testWidgets('says when the camera is denied', (tester) async {
      await pushState(tester, const CameraState(status: CameraStatus.denied));

      expect(find.textContaining('Camera access is off'), findsOneWidget);
      expect(find.byKey(_previewKey), findsNothing);
    });

    testWidgets('says when there is no camera', (tester) async {
      await pushState(tester, const CameraState(status: CameraStatus.unavailable));

      expect(find.text('The camera is not available'), findsOneWidget);
    });

    testWidgets('takes a photo and switches the camera', (tester) async {
      await pushState(tester, const CameraState(status: CameraStatus.ready));
      await tester.tap(find.byTooltip('Take photo'));
      await tester.tap(find.byTooltip('Switch camera'));

      verify(() => cubit.onShutterTapped()).called(1);
      verify(() => cubit.onSwitchTapped()).called(1);
    });

    testWidgets('pops null on close', (tester) async {
      await pushState(tester, const CameraState(status: CameraStatus.ready));
      await tester.tap(find.byTooltip('Close'));
      await leave(tester);

      expect(popped, [null]);
    });

    testWidgets('pops null on system back', (tester) async {
      await pushState(tester, const CameraState(status: CameraStatus.ready));
      await tester.binding.handlePopRoute();
      await leave(tester);

      expect(popped, [null]);
    });

    testWidgets('pops the photo', (tester) async {
      when(() => camera.open(front: any(named: 'front'))).thenAnswer((_) async {});
      await push(tester, const CameraPage());
      await tester.tap(find.byTooltip('Take photo'));
      await leave(tester);

      expect(popped, [_photo]);
      expect(find.byType(CameraView), findsNothing);
    });

    testWidgets('discards a photo that arrives while the screen is closing', (tester) async {
      final shot = Completer<String>();
      when(() => camera.takePhoto()).thenAnswer((_) => shot.future);
      when(() => camera.discard(any())).thenAnswer((_) async {});
      await push(tester, const CameraPage());
      await tester.tap(find.byTooltip('Take photo'));
      await tester.pump();
      await tester.tap(find.byTooltip('Close'));
      await tester.pump();
      shot.complete('shot.jpg');
      await tester.pumpAndSettle();

      expect(popped, [null]);
      expect(find.text('go'), findsOneWidget);
      verify(() => camera.discard('shot.jpg')).called(1);
    });

    testWidgets('releases the camera while the app is hidden', (tester) async {
      await pushState(tester, const CameraState(status: CameraStatus.ready));

      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      verifyNever(() => cubit.onAppPaused());
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);

      verify(() => cubit.onAppPaused()).called(greaterThan(0));
      verify(() => cubit.onAppResumed()).called(1);
    });

    for (final (platform, locks) in [(TargetPlatform.iOS, 2), (TargetPlatform.android, 0)]) {
      testWidgets('holds the screen upright on ${platform.name} only where the app may rotate', (tester) async {
        final calls = <Object?>[];
        tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
          if (call.method == 'SystemChrome.setPreferredOrientations') calls.add(call.arguments);
          return null;
        });
        addTearDown(
          () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, null),
        );
        debugDefaultTargetPlatformOverride = platform;
        await pushState(tester, const CameraState(status: CameraStatus.ready));
        await tester.tap(find.byTooltip('Close'));
        await tester.pumpAndSettle();
        debugDefaultTargetPlatformOverride = null;

        expect(calls, hasLength(locks));
      });
    }
  });

  group('`CameraPage`', () {
    testWidgets('opens the camera once and closes it on leaving', (tester) async {
      await push(tester, const CameraPage());
      await tester.tap(find.byTooltip('Close'));
      await tester.pumpAndSettle();

      verify(() => camera.open(front: false)).called(1);
      verify(() => camera.close()).called(1);
    });
  });
}
