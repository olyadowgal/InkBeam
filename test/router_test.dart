// mocktail needs closures in when() and verify(), even where a tear-off would do.
// ignore_for_file: unnecessary_lambdas

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:inkbeam/data/camera_repository.dart';
import 'package:inkbeam/data/nfc/nfc_service.dart';
import 'package:inkbeam/data/photo_repository.dart';
import 'package:inkbeam/data/settings_repository.dart';
import 'package:inkbeam/domain/devices/eink_driver.dart';
import 'package:inkbeam/domain/models/screen_size.dart';
import 'package:inkbeam/features/camera/view/camera_view.dart';
import 'package:inkbeam/features/upload/view/upload_view.dart';
import 'package:inkbeam/router.dart';
import 'package:mocktail/mocktail.dart';

class _MockNfc extends Mock implements NfcService {}

class _MockDriver extends Mock implements EinkDriver {}

class _MockPhotos extends Mock implements PhotoRepository {}

class _MockSettings extends Mock implements SettingsRepository {}

class _MockCamera extends Mock implements CameraRepository {}

void main() {
  late _MockNfc nfc;
  late _MockPhotos photos;
  late _MockSettings settings;
  late _MockCamera camera;

  setUp(() {
    nfc = _MockNfc();
    when(() => nfc.events).thenAnswer((_) => const Stream.empty());
    when(() => nfc.availability()).thenAnswer((_) async => NfcAvailability.on);
  });

  setUp(() {
    photos = _MockPhotos();
    when(() => photos.recoverLost()).thenAnswer((_) async => null);
    when(() => photos.pick()).thenAnswer((_) async => null);
  });

  setUp(() {
    settings = _MockSettings();
    when(() => settings.screenSize()).thenReturn(const ScreenSize(400, 300));
  });

  setUp(() {
    camera = _MockCamera();
    when(() => camera.open(front: any(named: 'front'))).thenAnswer((_) async {});
    when(() => camera.close()).thenAnswer((_) async {});
    when(() => camera.preview()).thenReturn(const SizedBox(width: 90, height: 160));
  });

  group('`createRouter`', () {
    testWidgets('goes to the camera and back, and the picker works again', (tester) async {
      final router = createRouter();
      addTearDown(router.dispose);
      await tester.pumpWidget(
        MultiRepositoryProvider(
          providers: [
            RepositoryProvider<NfcService>.value(value: nfc),
            RepositoryProvider<EinkDriver>(create: (_) => _MockDriver()),
            RepositoryProvider<PhotoRepository>.value(value: photos),
            RepositoryProvider<SettingsRepository>.value(value: settings),
            RepositoryProvider<CameraRepository>.value(value: camera),
          ],
          child: MaterialApp.router(routerConfig: router),
        ),
      );
      await tester.tap(find.text('Take photo'));
      await tester.pumpAndSettle();
      expect(find.byType(CameraView), findsOneWidget);

      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.byType(CameraView), findsNothing);
      expect(find.byType(UploadView), findsOneWidget);
      verify(() => camera.close()).called(1);

      await tester.tap(find.text('Choose photo'));
      await tester.pump();
      verify(() => photos.pick()).called(1);
    });
  });
}
