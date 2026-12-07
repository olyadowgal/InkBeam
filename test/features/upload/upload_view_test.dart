// mocktail needs closures in when() and verify(), even where a tear-off would do.
// ignore_for_file: unnecessary_lambdas

import 'package:bloc_test/bloc_test.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:inkbeam/data/nfc/nfc_service.dart';
import 'package:inkbeam/data/photo_repository.dart';
import 'package:inkbeam/data/settings_repository.dart';
import 'package:inkbeam/domain/devices/eink_driver.dart';
import 'package:inkbeam/domain/models/screen_size.dart';
import 'package:inkbeam/features/upload/cubit/upload_cubit.dart';
import 'package:inkbeam/features/upload/view/upload_page.dart';
import 'package:inkbeam/features/upload/view/upload_view.dart';
import 'package:mocktail/mocktail.dart';

class _MockCubit extends MockCubit<UploadState> implements UploadCubit {}

class _MockNfc extends Mock implements NfcService {}

class _MockDriver extends Mock implements EinkDriver {}

class _MockPhotos extends Mock implements PhotoRepository {}

class _MockSettings extends Mock implements SettingsRepository {}

const _size = ScreenSize(400, 300);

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
};

void main() {
  late _MockCubit cubit;
  late _MockNfc nfc;
  late _MockPhotos photos;
  late _MockSettings settings;

  setUp(() {
    cubit = _MockCubit();
    when(() => cubit.isClosed).thenReturn(false);
    when(() => cubit.onChoosePhotoTapped()).thenAnswer((_) async {});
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
