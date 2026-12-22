// mocktail needs closures in when() and verify(), even where a tear-off would do.
// ignore_for_file: unnecessary_lambdas

import 'dart:async';
import 'dart:typed_data';

import 'package:bloc_test/bloc_test.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:inkbeam/app_theme.dart';
import 'package:inkbeam/data/nfc/nfc_service.dart';
import 'package:inkbeam/data/photo_repository.dart';
import 'package:inkbeam/data/settings_repository.dart';
import 'package:inkbeam/domain/devices/eink_driver.dart';
import 'package:inkbeam/domain/models/captured_photo.dart';
import 'package:inkbeam/domain/models/look.dart';
import 'package:inkbeam/domain/models/screen_size.dart';
import 'package:inkbeam/features/upload/cubit/upload_cubit.dart';
import 'package:inkbeam/features/upload/view/upload_page.dart';
import 'package:inkbeam/features/upload/view/upload_view.dart';
import 'package:inkbeam/features/upload/widgets/crop_view.dart';
import 'package:inkbeam/router.dart';
import 'package:inkbeam/widgets/app_logo.dart';
import 'package:mocktail/mocktail.dart';

class _MockCubit extends MockCubit<UploadState> implements UploadCubit {}

class _MockNfc extends Mock implements NfcService {}

class _MockDriver extends Mock implements EinkDriver {}

class _MockPhotos extends Mock implements PhotoRepository {}

class _MockSettings extends Mock implements SettingsRepository {}

const _size = ScreenSize(400, 300);
const _photo = CapturedPhoto('shot.jpg', mirrored: false);

const _messages = {
  UploadStatus.noNfc: 'This phone has no NFC',
  UploadStatus.nfcOff: 'NFC is off. Turn it on in Settings.',
  UploadStatus.ready: 'Hold the display to the back of your phone',
  UploadStatus.reading: 'Reading the display, hold still...',
  UploadStatus.sending: 'Sending, keep holding...',
  UploadStatus.refreshing: 'Updating the screen, keep holding...',
  UploadStatus.done: 'Done, you can move the phone away',
  UploadStatus.noAnswer: 'No answer yet. Keep holding and slide the display slightly.',
  UploadStatus.notSupported: 'Not a supported display',
  UploadStatus.unsupportedVariant: 'This display variant is not supported',
  UploadStatus.refreshFailed: 'The screen did not refresh. Tap again.',
  UploadStatus.unexpectedSize: 'Unexpected screen size 900 x 20',
  UploadStatus.needPhoto: 'Found a display (400 x 300). Choose a photo, then tap.',
  UploadStatus.sizeChanged: 'Screen is 400 x 300. Check the crop and tap again.',
  UploadStatus.preparing: 'Still preparing the picture. Tap again.',
};

void main() {
  late _MockCubit cubit;
  late _MockNfc nfc;
  late _MockPhotos photos;
  late _MockSettings settings;

  setUpAll(() {
    registerFallbackValue(_photo);
    registerFallbackValue(_size);
    registerFallbackValue(Uint32List(0));
  });

  setUp(() {
    cubit = _MockCubit();
    when(() => cubit.isClosed).thenReturn(false);
    when(() => cubit.onChoosePhotoTapped()).thenAnswer((_) async {});
    when(() => cubit.onCameraOpened()).thenReturn(true);
    when(() => cubit.onCameraClosed(any())).thenAnswer((_) async {});
    when(() => cubit.onFramed(any(), any())).thenAnswer((_) async {});
  });

  setUp(() {
    nfc = _MockNfc();
    when(() => nfc.events).thenAnswer((_) => const Stream.empty());
    when(() => nfc.availability()).thenAnswer((_) async => NfcAvailability.on);
  });

  setUp(() {
    photos = _MockPhotos();
    when(() => photos.recoverLost()).thenAnswer((_) async => null);
  });

  setUp(() {
    settings = _MockSettings();
    when(() => settings.screenSize()).thenReturn(_size);
  });

  Future<void> pumpView(WidgetTester tester, UploadCubit cubit) => tester.pumpWidget(
    MaterialApp(
      home: BlocProvider<UploadCubit>.value(value: cubit, child: const UploadView()),
    ),
  );

  Future<void> pumpState(WidgetTester tester, UploadState state) {
    whenListen(cubit, const Stream<UploadState>.empty(), initialState: state);
    return pumpView(tester, cubit);
  }

  UploadCubit realCubit() => UploadCubit(nfc: nfc, driver: _MockDriver(), photos: photos, settings: settings);

  /// The view over a stand-in for the camera screen, which pops [_photo] from its button.
  Future<void> pumpWithCameraRoute(WidgetTester tester) {
    whenListen(cubit, const Stream<UploadState>.empty(), initialState: const UploadState(size: _size));
    final router = GoRouter(
      routes: [
        GoRoute(
          path: Routes.upload,
          builder: (_, _) => BlocProvider<UploadCubit>.value(value: cubit, child: const UploadView()),
        ),
        GoRoute(
          path: Routes.camera,
          builder: (context, _) => TextButton(onPressed: () => context.pop(_photo), child: const Text('shoot')),
        ),
      ],
    );
    addTearDown(router.dispose);
    return tester.pumpWidget(MaterialApp.router(routerConfig: router));
  }

  double? progress(WidgetTester tester) =>
      tester.widget<LinearProgressIndicator>(find.byType(LinearProgressIndicator)).value;

  group('`UploadView`', () {
    for (final status in UploadStatus.values) {
      testWidgets('shows the message for `${status.name}`', (tester) async {
        await pumpState(
          tester,
          UploadState(size: _size, status: status, rejectedSize: const ScreenSize(900, 20)),
        );

        expect(find.text(_messages[status] ?? ''), findsOneWidget);
      });
    }

    testWidgets('shows the share sent', (tester) async {
      await pumpState(tester, const UploadState(size: _size, status: UploadStatus.sending, progress: 0.4));

      expect(progress(tester), 0.4);
    });

    testWidgets('shows indeterminate progress while the screen refreshes', (tester) async {
      await pumpState(tester, const UploadState(size: _size, status: UploadStatus.refreshing, progress: 1));

      expect(progress(tester), isNull);
    });

    testWidgets('asks for a photo', (tester) async {
      await pumpState(tester, const UploadState(size: _size));
      await tester.tap(find.text('Choose photo'));

      verify(() => cubit.onChoosePhotoTapped()).called(1);
    });

    testWidgets('opens the camera and passes the shot to the cubit', (tester) async {
      await pumpWithCameraRoute(tester);
      await tester.tap(find.text('Take photo'));
      await tester.pumpAndSettle();
      verifyNever(() => cubit.onCameraClosed(any()));

      await tester.tap(find.text('shoot'));
      await tester.pumpAndSettle();

      verify(() => cubit.onCameraClosed(_photo)).called(1);
    });

    testWidgets('tells the cubit when the camera is left with system back', (tester) async {
      await pumpWithCameraRoute(tester);
      await tester.tap(find.text('Take photo'));
      await tester.pumpAndSettle();

      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();

      verify(() => cubit.onCameraClosed(null)).called(1);
    });

    testWidgets('does not open the camera while the cubit refuses', (tester) async {
      when(() => cubit.onCameraOpened()).thenReturn(false);
      await pumpWithCameraRoute(tester);
      await tester.tap(find.text('Take photo'));
      await tester.pumpAndSettle();

      expect(find.text('shoot'), findsNothing);
      verifyNever(() => cubit.onCameraClosed(any()));
    });

    testWidgets('tells the cubit when the camera cannot be opened', (tester) async {
      await pumpState(tester, const UploadState(size: _size));
      // There is no router to push onto here.
      await tester.tap(find.text('Take photo'));
      await tester.pump();

      verify(() => cubit.onCameraClosed(null)).called(1);
    });

    testWidgets('offers the test pattern in debug builds', (tester) async {
      await pumpState(tester, const UploadState(size: _size));
      await tester.tap(find.text('Send test pattern'));

      verify(() => cubit.onTestPatternToggled(true)).called(1);
    });

    testWidgets('says when the photo could not be opened', (tester) async {
      when(() => photos.pick()).thenThrow(const FormatException());
      final cubit = realCubit();
      addTearDown(cubit.close);
      await pumpView(tester, cubit);
      await tester.tap(find.text('Choose photo'));
      await tester.pump();

      expect(find.text('Could not open that photo'), findsOneWidget);
    });

    testWidgets('says when no app can choose photos', (tester) async {
      when(() => photos.pick()).thenThrow(const NoPhotoPickerException());
      final cubit = realCubit();
      addTearDown(cubit.close);
      await pumpView(tester, cubit);
      await tester.tap(find.text('Choose photo'));
      await tester.pump();

      expect(find.text('No app on this phone can choose photos'), findsOneWidget);
    });

    group('header', () {
      testWidgets('shows the logo and the app name at the top left, above the buttons', (tester) async {
        await pumpState(tester, const UploadState(size: _size));

        final middle = tester.getSize(find.byType(UploadView)).width / 2;
        final buttonTop = tester.getTopLeft(find.widgetWithText(FilledButton, 'Choose photo')).dy;
        for (final part in [find.byType(AppLogo), find.text('InkBeam')]) {
          expect(part, findsOneWidget);
          expect(tester.getTopLeft(part).dy, lessThan(buttonTop));
          expect(tester.getBottomRight(part).dx, lessThan(middle));
        }
      });

      void useSurface(WidgetTester tester, Size size) {
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
      }

      testWidgets('puts the test pattern checkbox at the right of the header', (tester) async {
        useSurface(tester, const Size(360, 640));
        await pumpState(tester, const UploadState(size: _size));

        final checkbox = find.byType(CheckboxListTile);
        expect(checkbox, findsOneWidget);
        expect(tester.getTopLeft(checkbox).dx, greaterThanOrEqualTo(tester.getBottomRight(find.text('InkBeam')).dx));
        expect(tester.getCenter(checkbox).dy, closeTo(tester.getCenter(find.byType(AppLogo)).dy, 1));
      });

      testWidgets('does not overflow sideways on a narrow screen with very large text', (tester) async {
        // Tall enough that only horizontal overflow can happen.
        useSurface(tester, const Size(320, 3000));
        tester.platformDispatcher.textScaleFactorTestValue = 3.1;
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        await pumpState(tester, const UploadState(size: _size));

        expect(tester.takeException(), isNull);
        expect(find.byType(CheckboxListTile), findsOneWidget);
      });

      testWidgets('is left out, with the checkbox, on a short screen', (tester) async {
        useSurface(tester, const Size(320, 568));
        await pumpState(tester, const UploadState(size: _size));

        expect(find.byType(AppLogo), findsNothing);
        expect(find.text('InkBeam'), findsNothing);
        expect(find.byType(CheckboxListTile), findsNothing);
      });

      for (final size in const [Size(320, 568), Size(360, 640)]) {
        for (final (name, theme) in [('light', lightTheme), ('dark', darkTheme)]) {
          testWidgets('fits ${size.width} x ${size.height} with large text in the $name theme', (tester) async {
            useSurface(tester, size);
            tester.platformDispatcher.textScaleFactorTestValue = 1.3;
            addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
            whenListen(cubit, const Stream<UploadState>.empty(), initialState: const UploadState(size: _size));

            await tester.pumpWidget(
              MaterialApp(
                theme: theme,
                home: BlocProvider<UploadCubit>.value(value: cubit, child: const UploadView()),
              ),
            );

            expect(tester.takeException(), isNull);
          });
        }
      }
    });

    group('filters', () {
      const looks = {
        Look.auto: 'Auto',
        Look.original: 'Original',
        Look.vivid: 'Vivid',
        Look.blackAndWhite: 'B&W',
      };

      ChoiceChip chip(WidgetTester tester, String label) =>
          tester.widget<ChoiceChip>(find.widgetWithText(ChoiceChip, label));

      Finder slider(int index) => find.byType(Slider).at(index);

      /// A state with a photo, which enables the controls.
      Future<UploadState> withPhoto(
        WidgetTester tester, {
        Look look = Look.auto,
        int brightness = 0,
        int contrast = 0,
      }) async {
        final photo = await tester.runAsync(() => createTestImage(width: 4, height: 4));
        return UploadState(size: _size, photo: photo, look: look, brightness: brightness, contrast: contrast);
      }

      testWidgets('selects the current look and sets the sliders', (tester) async {
        await pumpState(tester, await withPhoto(tester, look: Look.vivid, brightness: -40, contrast: 70));

        for (final MapEntry(:key, :value) in looks.entries) {
          expect(chip(tester, value).selected, key == Look.vivid, reason: value);
        }
        expect(tester.widget<Slider>(slider(0)).value, -40);
        expect(tester.widget<Slider>(slider(1)).value, 70);
        expect(find.text('Brightness'), findsOneWidget);
        expect(find.text('Contrast'), findsOneWidget);
      });

      for (final MapEntry(:key, :value) in looks.entries) {
        testWidgets('asks for the look `${key.name}`', (tester) async {
          await pumpState(tester, await withPhoto(tester, look: key == Look.auto ? Look.vivid : Look.auto));
          await tester.tap(find.text(value));

          verify(() => cubit.onLookSelected(key)).called(1);
        });
      }

      for (final (index, name) in const [(0, 'brightness'), (1, 'contrast')]) {
        testWidgets('reports a drag of the $name slider from start to release', (tester) async {
          await pumpState(tester, await withPhoto(tester));
          final gesture = await tester.startGesture(tester.getCenter(slider(index)));
          await gesture.moveBy(const Offset(40, 0));
          await gesture.moveBy(const Offset(40, 0));

          verify(() => cubit.onSliderStarted()).called(1);
          verifyNever(() => cubit.onSliderReleased());

          await gesture.up();
          await tester.pumpAndSettle();

          final values = verify(
            () => index == 0 ? cubit.onBrightnessChanged(captureAny()) : cubit.onContrastChanged(captureAny()),
          ).captured;
          expect(values.last, isPositive);
          verify(() => cubit.onSliderReleased()).called(1);
        });
      }

      testWidgets('releases a tapped slider', (tester) async {
        await pumpState(tester, await withPhoto(tester));
        await tester.tap(slider(0));
        await tester.pumpAndSettle();

        verify(() => cubit.onSliderStarted()).called(1);
        verify(() => cubit.onSliderReleased()).called(1);
      });

      testWidgets('releases a cancelled drag', (tester) async {
        await pumpState(tester, await withPhoto(tester));
        final gesture = await tester.startGesture(tester.getCenter(slider(0)));
        await gesture.moveBy(const Offset(40, 0));
        await gesture.cancel();
        await tester.pumpAndSettle();

        verify(() => cubit.onSliderStarted()).called(1);
        verify(() => cubit.onSliderReleased()).called(1);
      });

      testWidgets('releases a slider disabled mid-drag, once', (tester) async {
        final enabled = await withPhoto(tester);
        final states = StreamController<UploadState>();
        addTearDown(states.close);
        whenListen(cubit, states.stream, initialState: enabled);
        await pumpView(tester, cubit);
        final gesture = await tester.startGesture(tester.getCenter(slider(0)));
        await gesture.moveBy(const Offset(40, 0));

        states.add(const UploadState(size: _size));
        await tester.pump();
        await tester.pump();

        verify(() => cubit.onSliderReleased()).called(1);

        await gesture.up();
        await tester.pumpAndSettle();

        verifyNever(() => cubit.onSliderReleased());
      });

      testWidgets('releases a slider removed mid-drag', (tester) async {
        await pumpState(tester, await withPhoto(tester));
        final gesture = await tester.startGesture(tester.getCenter(slider(0)));
        await gesture.moveBy(const Offset(40, 0));

        await tester.pumpWidget(const SizedBox());

        verify(() => cubit.onSliderReleased()).called(1);
        await gesture.up();
      });

      testWidgets('are disabled without a photo', (tester) async {
        await pumpState(tester, const UploadState(size: _size));

        for (final label in looks.values) {
          expect(chip(tester, label).onSelected, isNull, reason: label);
        }
        expect(tester.widgetList<Slider>(find.byType(Slider)).map((s) => s.onChanged), [null, null]);
      });

      for (final status in [UploadStatus.ready, UploadStatus.noAnswer, UploadStatus.needPhoto]) {
        testWidgets('fit a small screen with large text while `${status.name}`', (tester) async {
          tester.view.physicalSize = const Size(360, 640);
          tester.view.devicePixelRatio = 1;
          tester.platformDispatcher.textScaleFactorTestValue = 1.3;
          addTearDown(tester.view.reset);
          addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

          await pumpState(tester, (await withPhoto(tester)).copyWith(status: status));

          expect(tester.takeException(), isNull);
          expect(tester.getSize(find.byType(CropView)).height, greaterThan(100));
        });
      }
    });
  });

  group('`UploadPage`', () {
    testWidgets('opens the screen exactly once', (tester) async {
      Widget app() => MultiRepositoryProvider(
        providers: [
          RepositoryProvider<NfcService>.value(value: nfc),
          RepositoryProvider<EinkDriver>(create: (_) => _MockDriver()),
          RepositoryProvider<PhotoRepository>.value(value: photos),
          RepositoryProvider<SettingsRepository>.value(value: settings),
        ],
        child: const MaterialApp(home: UploadPage()),
      );
      await tester.pumpWidget(app());
      await tester.pumpWidget(app());
      await tester.pump();

      verify(() => nfc.availability()).called(1);
      verify(() => photos.recoverLost()).called(1);
    });
  });
}
