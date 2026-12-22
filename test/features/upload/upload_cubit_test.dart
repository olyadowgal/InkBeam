// mocktail needs closures in when() and verify(), even where a tear-off would do.
// ignore_for_file: unnecessary_lambdas

import 'dart:async';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:bloc_test/bloc_test.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:inkbeam/data/nfc/nfc_service.dart';
import 'package:inkbeam/data/photo_repository.dart';
import 'package:inkbeam/data/settings_repository.dart';
import 'package:inkbeam/domain/devices/eink_driver.dart';
import 'package:inkbeam/domain/devices/exceptions.dart';
import 'package:inkbeam/domain/devices/tag_connection.dart';
import 'package:inkbeam/domain/imaging/adjust.dart';
import 'package:inkbeam/domain/imaging/dither.dart';
import 'package:inkbeam/domain/imaging/test_pattern.dart';
import 'package:inkbeam/domain/models/captured_photo.dart';
import 'package:inkbeam/domain/models/device_info.dart';
import 'package:inkbeam/domain/models/ink_color.dart';
import 'package:inkbeam/domain/models/look.dart';
import 'package:inkbeam/domain/models/screen_size.dart';
import 'package:inkbeam/features/upload/cubit/upload_cubit.dart';
import 'package:mocktail/mocktail.dart';

class _MockNfc extends Mock implements NfcService {}

class _MockDriver extends Mock implements EinkDriver {}

class _MockPhotos extends Mock implements PhotoRepository {}

class _MockSettings extends Mock implements SettingsRepository {}

class _MockTag extends Mock implements NfcTag {}

class _MockImage extends Mock implements ui.Image {}

class _FakeTagConnection extends Fake implements TagConnection {}

const _size = ScreenSize(2, 2);
const _preview = [InkColor.black, InkColor.white, InkColor.yellow, InkColor.red];
final _start = DateTime(2026, 12, 7, 12);

DeviceInfo _info(ScreenSize size) => DeviceInfo(size, 'V1-600', Uint8List(4), Uint8List(25));

/// A stand-in for the driver's packing: one byte per pixel, its colour code.
Uint8List _encode(List<InkColor> pixels) => Uint8List.fromList([for (final pixel in pixels) pixel.code]);

/// What the cubit should make of a framed photo with these settings.
List<InkColor> _rendered(
  Uint32List argb,
  ScreenSize size, {
  Look look = Look.auto,
  int brightness = 0,
  int contrast = 0,
}) => floydSteinberg(adjust(argb, look: look, brightness: brightness, contrast: contrast), size);

TypeMatcher<UploadState> _status(UploadStatus status) => isA<UploadState>().having((s) => s.status, 'status', status);

Matcher _sending(double progress) => _status(UploadStatus.sending).having((s) => s.progress, 'progress', progress);

void main() {
  late _MockNfc nfc;
  late StreamController<NfcEvent> events;
  late _MockDriver driver;
  late _MockPhotos photos;
  late _MockSettings settings;
  late _MockTag tag;
  late DateTime clock;

  setUpAll(() {
    registerFallbackValue(_size);
    registerFallbackValue(Uint8List(0));
    registerFallbackValue(<InkColor>[]);
    registerFallbackValue(_FakeTagConnection());
  });

  setUp(() {
    nfc = _MockNfc();
    events = StreamController<NfcEvent>();
    when(() => nfc.events).thenAnswer((_) => events.stream);
    when(() => nfc.availability()).thenAnswer((_) async => NfcAvailability.on);
    when(() => nfc.setKeepScreenOn(any())).thenAnswer((_) async {});
  });

  setUp(() {
    driver = _MockDriver();
    when(() => driver.probe(any())).thenAnswer((_) async => _info(_size));
    when(() => driver.encode(any(), any())).thenAnswer((i) => _encode(i.positionalArguments.first as List<InkColor>));
    when(
      () => driver.send(
        any(),
        any(),
        onProgress: any(named: 'onProgress'),
        onRefreshing: any(named: 'onRefreshing'),
      ),
    ).thenAnswer((i) async {
      (i.namedArguments[#onProgress] as void Function(double))(0.5);
      (i.namedArguments[#onRefreshing] as void Function())();
    });
  });

  setUp(() {
    photos = _MockPhotos();
    when(() => photos.recoverLost()).thenAnswer((_) async => null);
  });

  setUp(() {
    settings = _MockSettings();
    when(() => settings.screenSize()).thenReturn(_size);
    when(() => settings.saveScreenSize(any())).thenAnswer((_) async {});
  });

  setUp(() {
    tag = _MockTag();
    when(() => tag.close()).thenAnswer((_) async {});
  });

  setUp(() => clock = _start);

  // Not awaited: closing a stream nobody listened to never completes.
  tearDown(() => unawaited(events.close()));

  UploadCubit build() => UploadCubit(nfc: nfc, driver: driver, photos: photos, settings: settings, now: () => clock);

  const ready = UploadState(size: _size, preview: _preview);

  Future<void> discover(NfcTag tag) async {
    events.add(TagDiscovered(tag));
    await pumpEventQueue();
  }

  void verifySent(NfcTag tag, Uint8List bytes) => verify(
    () => driver.send(
      tag,
      bytes,
      onProgress: any(named: 'onProgress'),
      onRefreshing: any(named: 'onRefreshing'),
    ),
  ).called(1);

  void verifyNothingSent() => verifyNever(
    () => driver.send(
      any(),
      any(),
      onProgress: any(named: 'onProgress'),
      onRefreshing: any(named: 'onRefreshing'),
    ),
  );

  group('`UploadCubit`', () {
    test('starts with the saved screen size', () {
      final cubit = build();
      expect(cubit.state.size, _size);
      expect(cubit.state.preview, isNull);
      expect(cubit.state.photo, isNull);
      cubit.close();
    });
  });

  group('`onScreenOpened`', () {
    for (final (availability, status) in [
      (NfcAvailability.unsupported, UploadStatus.noNfc),
      (NfcAvailability.off, UploadStatus.nfcOff),
    ]) {
      blocTest<UploadCubit, UploadState>(
        'reads the current availability: $availability shows $status',
        setUp: () => when(() => nfc.availability()).thenAnswer((_) async => availability),
        build: build,
        act: (cubit) => cubit.onScreenOpened(),
        expect: () => [_status(status)],
      );
    }

    blocTest<UploadCubit, UploadState>(
      'keeps an availability event that arrived before the current availability was read',
      setUp: () {
        final reply = Completer<NfcAvailability>();
        when(() => nfc.availability()).thenAnswer((_) => reply.future);
        addTearDown(() => reply.isCompleted ? null : reply.complete(NfcAvailability.on));
      },
      build: build,
      act: (cubit) async {
        unawaited(cubit.onScreenOpened());
        events.add(const AvailabilityChanged(NfcAvailability.off));
        await pumpEventQueue();
      },
      expect: () => [_status(UploadStatus.nfcOff)],
    );

    blocTest<UploadCubit, UploadState>(
      'stays usable when the availability cannot be read',
      setUp: () => when(() => nfc.availability()).thenAnswer((_) async => throw PlatformException(code: 'failed')),
      build: build,
      act: (cubit) => cubit.onScreenOpened(),
      expect: () => <UploadState>[],
      errors: () => isEmpty,
    );

    final lost = _MockImage();
    blocTest<UploadCubit, UploadState>(
      'shows the photo recovered after the activity was destroyed',
      setUp: () => when(() => photos.recoverLost()).thenAnswer((_) async => lost),
      build: build,
      seed: () => const UploadState(size: _size),
      act: (cubit) => cubit.onScreenOpened(),
      expect: () => [isA<UploadState>().having((s) => s.photo, 'photo', lost)],
    );

    blocTest<UploadCubit, UploadState>(
      'turns a failed recovery into `ShowPhotoError`',
      setUp: () => when(() => photos.recoverLost()).thenThrow(PlatformException(code: 'no_valid_image_uri')),
      build: build,
      act: (cubit) => cubit.onScreenOpened(),
      expect: () => [
        const UploadState(size: _size, sideEffects: [ShowPhotoError()]),
      ],
    );

    group('on resume (each availability event)', () {
      test('shows a photo recovered only then', () async {
        final cubit = build()..emit(ready);
        await cubit.onScreenOpened();
        when(() => photos.recoverLost()).thenAnswer((_) async => lost);
        events.add(const AvailabilityChanged(NfcAvailability.on));
        await pumpEventQueue();
        expect(cubit.state.photo, lost);
        expect(cubit.state.preview, isNull);
        verify(() => photos.recoverLost()).called(2);
        await cubit.close();
      });

      test('keeps the photo and preview when nothing was recovered', () async {
        final mine = _MockImage();
        final cubit = build()..emit(UploadState(size: _size, photo: mine, preview: _preview));
        await cubit.onScreenOpened();
        events.add(const AvailabilityChanged(NfcAvailability.on));
        await pumpEventQueue();
        expect(cubit.state, UploadState(size: _size, photo: mine, preview: _preview));
        verify(() => photos.recoverLost()).called(2);
        await cubit.close();
      });

      test('does not disturb a pick in progress', () async {
        final picked = Completer<ui.Image?>();
        final mine = _MockImage();
        when(() => photos.pick()).thenAnswer((_) => picked.future);
        final cubit = build();
        await cubit.onScreenOpened();
        clearInteractions(photos);
        final choosing = cubit.onChoosePhotoTapped();
        when(() => photos.recoverLost()).thenAnswer((_) async => lost);
        events.add(const AvailabilityChanged(NfcAvailability.on));
        await pumpEventQueue();
        picked.complete(mine);
        await choosing;
        expect(cubit.state.photo, mine);
        verifyNever(() => photos.recoverLost());
        await cubit.close();
      });
    });

    blocTest<UploadCubit, UploadState>(
      'listens for tags',
      build: build,
      seed: () => ready,
      act: (cubit) async {
        await cubit.onScreenOpened();
        await discover(tag);
      },
      verify: (_) => verify(() => driver.probe(tag)).called(1),
    );
  });

  group('`onChoosePhotoTapped`', () {
    final picked = _MockImage();

    blocTest<UploadCubit, UploadState>(
      'shows the picked photo and drops the old preview',
      setUp: () => when(() => photos.pick()).thenAnswer((_) async => picked),
      build: build,
      seed: () => ready,
      act: (cubit) => cubit.onChoosePhotoTapped(),
      expect: () => [UploadState(size: _size, photo: picked)],
    );

    blocTest<UploadCubit, UploadState>(
      'changes nothing when the picker is cancelled',
      setUp: () => when(() => photos.pick()).thenAnswer((_) async => null),
      build: build,
      seed: () => ready,
      act: (cubit) => cubit.onChoosePhotoTapped(),
      expect: () => <UploadState>[],
    );

    blocTest<UploadCubit, UploadState>(
      'turns a missing picker into `ShowNoPhotoPicker`',
      setUp: () => when(() => photos.pick()).thenThrow(const NoPhotoPickerException()),
      build: build,
      seed: () => ready,
      act: (cubit) => cubit.onChoosePhotoTapped(),
      expect: () => [
        const UploadState(size: _size, preview: _preview, sideEffects: [ShowNoPhotoPicker()]),
      ],
    );

    blocTest<UploadCubit, UploadState>(
      'turns a platform failure into `ShowPhotoError`',
      setUp: () => when(() => photos.pick()).thenThrow(PlatformException(code: 'already_active')),
      build: build,
      seed: () => ready,
      act: (cubit) => cubit.onChoosePhotoTapped(),
      expect: () => [
        const UploadState(size: _size, preview: _preview, sideEffects: [ShowPhotoError()]),
      ],
    );

    blocTest<UploadCubit, UploadState>(
      'turns an unreadable photo into `ShowPhotoError`',
      setUp: () => when(() => photos.pick()).thenThrow(Exception('Invalid image data')),
      build: build,
      seed: () => ready,
      act: (cubit) => cubit.onChoosePhotoTapped(),
      expect: () => [
        const UploadState(size: _size, preview: _preview, sideEffects: [ShowPhotoError()]),
      ],
    );

    test('a second tap while the picker is open is ignored', () async {
      final first = Completer<ui.Image?>();
      when(() => photos.pick()).thenAnswer((_) => first.future);
      final cubit = build()..emit(ready);
      final choosing = cubit.onChoosePhotoTapped();
      // image_picker answers a second call with already_active.
      when(() => photos.pick()).thenThrow(PlatformException(code: 'already_active'));
      await cubit.onChoosePhotoTapped();
      first.complete(picked);
      await choosing;
      expect(cubit.state, UploadState(size: _size, photo: picked));
      verify(() => photos.pick()).called(1);
      await cubit.close();
    });

    test('a tap after the pick ends opens the picker again', () async {
      when(() => photos.pick()).thenAnswer((_) async => null);
      final cubit = build();
      await cubit.onChoosePhotoTapped();
      await cubit.onChoosePhotoTapped();
      verify(() => photos.pick()).called(2);
      await cubit.close();
    });

    test('a recovered photo arriving after a newer pick does not replace it', () async {
      final recovered = Completer<ui.Image?>();
      when(() => photos.recoverLost()).thenAnswer((_) => recovered.future);
      when(() => photos.pick()).thenAnswer((_) async => picked);
      final cubit = build();
      unawaited(cubit.onScreenOpened());
      await cubit.onChoosePhotoTapped();
      recovered.complete(_MockImage());
      await pumpEventQueue();
      expect(cubit.state.photo, picked);
      await cubit.close();
    });
  });

  group('`onCameraOpened`', () {
    test('is true, and `onChoosePhotoTapped` is ignored while the camera is open', () async {
      final cubit = build();
      expect(cubit.onCameraOpened(), isTrue);
      await cubit.onChoosePhotoTapped();
      verifyNever(() => photos.pick());
      await cubit.close();
    });

    test('is false while a pick is in progress, and tags are not ignored', () async {
      final picked = Completer<ui.Image?>();
      when(() => photos.pick()).thenAnswer((_) => picked.future);
      final cubit = build()..emit(ready);
      await cubit.onScreenOpened();
      final choosing = cubit.onChoosePhotoTapped();
      expect(cubit.onCameraOpened(), isFalse);
      await discover(tag);
      expect(cubit.state.status, UploadStatus.needPhoto);
      picked.complete(null);
      await choosing;
      await cubit.close();
    });

    test('a tag discovered while the camera is open is closed and never probed', () async {
      final cubit = build()..emit(ready);
      await cubit.onScreenOpened();
      cubit.onCameraOpened();
      await discover(tag);
      events.add(const NotIsoDepDiscovered());
      await pumpEventQueue();
      verify(() => tag.close()).called(1);
      verifyZeroInteractions(driver);
      expect(cubit.state, ready);
      await cubit.close();
    });

    test('a tag still waiting for its turn is closed and never probed', () async {
      final second = _MockTag();
      when(() => second.close()).thenAnswer((_) async {});
      final probe = Completer<DeviceInfo>();
      when(() => driver.probe(tag)).thenAnswer((_) => probe.future);
      final cubit = build()..emit(ready);
      await cubit.onScreenOpened();
      await discover(tag);
      await discover(second);
      cubit.onCameraOpened();
      verify(() => second.close()).called(1);

      probe.completeError(const TagLostException());
      await pumpEventQueue();
      verifyNever(() => driver.probe(second));
      await cubit.close();
    });
  });

  group('`onCameraClosed`', () {
    const shot = CapturedPhoto('shot.jpg', mirrored: true);
    final taken = _MockImage();
    final old = _MockImage();
    final before = UploadState(size: _size, photo: old, preview: _preview);

    blocTest<UploadCubit, UploadState>(
      'shows the shot and drops the old preview',
      setUp: () => when(() => photos.load(shot)).thenAnswer((_) async => taken),
      build: build,
      seed: () => before,
      act: (cubit) {
        cubit.onCameraOpened();
        return cubit.onCameraClosed(shot);
      },
      expect: () => [UploadState(size: _size, photo: taken)],
    );

    blocTest<UploadCubit, UploadState>(
      'without a shot keeps the old photo and preview',
      build: build,
      seed: () => before,
      act: (cubit) {
        cubit.onCameraOpened();
        return cubit.onCameraClosed(null);
      },
      expect: () => <UploadState>[],
      verify: (_) => verifyZeroInteractions(photos),
    );

    blocTest<UploadCubit, UploadState>(
      'turns a failed load into `ShowPhotoError`',
      setUp: () => when(() => photos.load(shot)).thenThrow(Exception('Invalid image data')),
      build: build,
      seed: () => before,
      act: (cubit) {
        cubit.onCameraOpened();
        return cubit.onCameraClosed(shot);
      },
      expect: () => [
        UploadState(size: _size, photo: old, preview: _preview, sideEffects: const [ShowPhotoError()]),
      ],
    );

    test('a tag tapped while the shot decodes gives `needPhoto`', () async {
      final decoded = Completer<ui.Image>();
      when(() => photos.load(shot)).thenAnswer((_) => decoded.future);
      final cubit = build()..emit(before);
      await cubit.onScreenOpened();
      cubit.onCameraOpened();
      final closing = cubit.onCameraClosed(shot);
      await discover(tag);
      expect(cubit.state.status, UploadStatus.needPhoto);
      verifyNothingSent();
      verify(() => tag.close()).called(1);
      decoded.complete(taken);
      await closing;
      await cubit.close();
    });

    test('tags and the picker work again afterwards', () async {
      when(() => photos.pick()).thenAnswer((_) async => null);
      final cubit = build()..emit(before);
      await cubit.onScreenOpened();
      cubit.onCameraOpened();
      await cubit.onCameraClosed(null);
      await cubit.onChoosePhotoTapped();
      await discover(tag);
      verify(() => photos.pick()).called(1);
      verifySent(tag, _encode(_preview));
      await cubit.close();
    });
  });

  group('`onFramingStarted`', () {
    blocTest<UploadCubit, UploadState>(
      'clears the preview',
      build: build,
      seed: () => ready,
      act: (cubit) => cubit.onFramingStarted(),
      expect: () => [const UploadState(size: _size)],
    );

    test('drops a preview still being dithered', () async {
      final cubit = build();
      final framed = cubit.onFramed(Uint32List.fromList([0xFFFFFFFF, 0xFF000000, 0xFFFF0000, 0xFFFFFF00]), _size);
      cubit.onFramingStarted();
      await framed;
      expect(cubit.state.preview, isNull);
      await cubit.close();
    });
  });

  group('`onFramed`', () {
    final argb = Uint32List.fromList([0xFFFFFFFF, 0xFF101010, 0xFFFFFF00, 0xFFEE1010]);

    test('dithers the frame into the preview', () async {
      final cubit = build();
      await cubit.onFramed(argb, _size);
      expect(cubit.state.preview, _rendered(argb, _size));
      await cubit.close();
    });

    test('previews with the current look and sliders', () async {
      const settings = UploadState(size: _size, look: Look.blackAndWhite, brightness: 30, contrast: -20);
      final expected = _rendered(argb, _size, look: Look.blackAndWhite, brightness: 30, contrast: -20);
      expect(expected, isNot(_rendered(argb, _size)));
      final cubit = build()..emit(settings);
      await cubit.onFramed(argb, _size);
      expect(cubit.state.preview, expected);
      await cubit.close();
    });

    test('ignores a frame made for another size', () async {
      final cubit = build();
      await cubit.onFramed(Uint32List(9), _size);
      expect(cubit.state.preview, isNull);
      await cubit.close();
    });

    test('ignores a frame made for the same pixel count but another shape', () async {
      const wide = ScreenSize(4, 1);
      final cubit = build()..emit(const UploadState(size: wide));
      await cubit.onFramed(argb, const ScreenSize(1, 4));
      expect(cubit.state.preview, isNull);
      await cubit.onFramed(argb, wide);
      expect(cubit.state.preview, _rendered(argb, wide));
      await cubit.close();
    });

    test('only the latest frame becomes the preview', () async {
      final cubit = build();
      final first = cubit.onFramed(Uint32List.fromList([0xFF000000, 0xFF000000, 0xFF000000, 0xFF000000]), _size);
      final second = cubit.onFramed(argb, _size);
      await Future.wait([second, first]);
      expect(cubit.state.preview, _rendered(argb, _size));
      await cubit.close();
    });
  });

  group('looks and sliders', () {
    final argb = Uint32List.fromList([0xFF808080, 0xFF303030, 0xFFB0A020, 0xFF902020]);
    final auto = _rendered(argb, _size);
    final mono = _rendered(argb, _size, look: Look.blackAndWhite);
    final darker = _rendered(argb, _size, brightness: -100);

    Future<UploadCubit> framed() async {
      final cubit = build();
      await cubit.onFramed(argb, _size);
      return cubit;
    }

    /// Renderings run in other isolates, so they are waited for rather than pumped.
    Future<void> rendered(UploadCubit cubit) async {
      if (cubit.state.preview == null) await cubit.stream.firstWhere((s) => s.preview != null);
    }

    test('the settings used below give different previews', () {
      expect(mono, isNot(auto));
      expect(darker, isNot(auto));
    });

    test('defaults to `auto` with the sliders in the middle', () {
      const state = UploadState(size: _size);
      expect((state.look, state.brightness, state.contrast), (Look.auto, 0, 0));
    });

    test('choosing a look re-renders from the same pixels', () async {
      final cubit = await framed();
      cubit.onLookSelected(Look.blackAndWhite);
      expect(cubit.state.look, Look.blackAndWhite);
      expect(cubit.state.preview, isNull);
      await rendered(cubit);
      expect(cubit.state.preview, mono);
      cubit.onLookSelected(Look.auto);
      await rendered(cubit);
      expect(cubit.state.preview, auto);
      await cubit.close();
    });

    test('choosing the current look keeps the preview', () async {
      final cubit = await framed();
      cubit.onLookSelected(Look.auto);
      expect(cubit.state.preview, auto);
      await cubit.close();
    });

    test('a tap while a setting is being applied gives `preparing`', () async {
      when(() => photos.pick()).thenAnswer((_) async => _MockImage());
      final cubit = build();
      await cubit.onChoosePhotoTapped();
      await cubit.onFramed(argb, _size);
      await cubit.onScreenOpened();
      cubit.onLookSelected(Look.blackAndWhite);
      // The probe answers at once, before the rendering isolate can.
      events.add(TagDiscovered(tag));
      final attempt = await cubit.stream.firstWhere(
        (s) => s.status != UploadStatus.reading && s.status != UploadStatus.ready,
      );
      expect(attempt.status, UploadStatus.preparing);
      verifyNothingSent();
      await rendered(cubit);
      await cubit.close();
    });

    test('the last of several quick choices wins', () async {
      final cubit = await framed();
      final previews = <List<InkColor>>[];
      final subscription = cubit.stream.listen((s) {
        if (s.preview case final preview?) previews.add(preview);
      });
      cubit
        ..onLookSelected(Look.original)
        ..onLookSelected(Look.vivid)
        ..onLookSelected(Look.blackAndWhite);
      await rendered(cubit);
      // Long enough for the overtaken renderings to end too.
      await Future<void>.delayed(const Duration(milliseconds: 300));
      expect(previews, [mono]);
      expect(cubit.state.preview, mono);
      await subscription.cancel();
      await cubit.close();
    });

    test('dragging a slider drops the preview until it is released', () async {
      final cubit = await framed();
      cubit.onSliderStarted();
      expect(cubit.state.preview, isNull);
      cubit
        ..onBrightnessChanged(20)
        ..onBrightnessChanged(-100);
      expect(cubit.state.brightness, -100);
      await Future<void>.delayed(const Duration(milliseconds: 300));
      expect(cubit.state.preview, isNull);
      cubit.onSliderReleased();
      await rendered(cubit);
      expect(cubit.state.preview, darker);
      await cubit.close();
    });

    test('the contrast slider is applied too', () async {
      final cubit = await framed();
      cubit
        ..onSliderStarted()
        ..onContrastChanged(-70)
        ..onSliderReleased();
      expect(cubit.state.contrast, -70);
      await rendered(cubit);
      expect(cubit.state.preview, _rendered(argb, _size, contrast: -70));
      await cubit.close();
    });

    test('releasing an unmoved slider brings the preview back', () async {
      final cubit = await framed();
      cubit
        ..onSliderStarted()
        ..onSliderReleased();
      await rendered(cubit);
      expect(cubit.state.preview, auto);
      await cubit.close();
    });

    test('a value changed without a drag is applied at once', () async {
      final cubit = await framed();
      cubit.onBrightnessChanged(-100);
      expect(cubit.state.preview, isNull);
      await rendered(cubit);
      expect(cubit.state.preview, darker);
      await cubit.close();
    });

    test('a rendering still running when a drag starts is dropped', () async {
      final cubit = await framed();
      cubit
        ..onLookSelected(Look.blackAndWhite)
        ..onSliderStarted();
      await Future<void>.delayed(const Duration(milliseconds: 300));
      expect(cubit.state.preview, isNull);
      await cubit.close();
    });

    test('a frame or a look arriving during a drag waits for the release', () async {
      final cubit = build()..onSliderStarted();
      await cubit.onFramed(argb, _size);
      cubit.onLookSelected(Look.blackAndWhite);
      await Future<void>.delayed(const Duration(milliseconds: 300));
      expect(cubit.state.preview, isNull);
      cubit.onSliderReleased();
      await rendered(cubit);
      expect(cubit.state.preview, mono);
      await cubit.close();
    });

    test('a setting changed while the photo is being reframed does not bring the old crop back', () async {
      final cubit = await framed();
      cubit
        ..onFramingStarted()
        ..onLookSelected(Look.blackAndWhite);
      await Future<void>.delayed(const Duration(milliseconds: 300));
      expect(cubit.state.preview, isNull);
      await cubit.close();
    });

    test('a new photo resets the sliders, keeps the look and drops the old pixels', () async {
      final picked = _MockImage();
      when(() => photos.pick()).thenAnswer((_) async => picked);
      final cubit = await framed();
      cubit
        ..onLookSelected(Look.vivid)
        ..onBrightnessChanged(10)
        ..onContrastChanged(20);
      await cubit.onChoosePhotoTapped();
      expect(cubit.state, UploadState(size: _size, photo: picked, look: Look.vivid));
      cubit.onLookSelected(Look.blackAndWhite);
      await Future<void>.delayed(const Duration(milliseconds: 300));
      expect(cubit.state.preview, isNull);
      await cubit.close();
    });

    test('a new photo arriving during a drag does not leave rendering held back', () async {
      when(() => photos.pick()).thenAnswer((_) async => _MockImage());
      final cubit = build()..onSliderStarted();
      await cubit.onChoosePhotoTapped();
      await cubit.onFramed(argb, _size);
      expect(cubit.state.preview, auto);
      await cubit.close();
    });

    test('a screen size change drops the stored pixels', () async {
      when(() => driver.probe(any())).thenAnswer((_) async => _info(const ScreenSize(3, 2)));
      final cubit = await framed();
      await cubit.onScreenOpened();
      await discover(tag);
      expect(cubit.state.status, UploadStatus.sizeChanged);
      cubit.onLookSelected(Look.blackAndWhite);
      await Future<void>.delayed(const Duration(milliseconds: 300));
      expect(cubit.state.preview, isNull);
      await cubit.close();
    });

    blocTest<UploadCubit, UploadState>(
      'without a photo the settings only change the state',
      build: build,
      act: (cubit) => cubit
        ..onLookSelected(Look.vivid)
        ..onSliderStarted()
        ..onBrightnessChanged(5)
        ..onContrastChanged(-5)
        ..onSliderReleased(),
      wait: const Duration(milliseconds: 100),
      expect: () => const [
        UploadState(size: _size, look: Look.vivid),
        UploadState(size: _size, look: Look.vivid, brightness: 5),
        UploadState(size: _size, look: Look.vivid, brightness: 5, contrast: -5),
      ],
    );
  });

  group('`onTestPatternToggled`', () {
    blocTest<UploadCubit, UploadState>(
      'stores the choice',
      build: build,
      act: (cubit) => cubit.onTestPatternToggled(true),
      expect: () => [const UploadState(size: _size, sendTestPattern: true)],
    );

    blocTest<UploadCubit, UploadState>(
      'sends the test pattern without a photo',
      build: build,
      seed: () => const UploadState(size: _size, sendTestPattern: true),
      act: (cubit) async {
        await cubit.onScreenOpened();
        await discover(tag);
      },
      verify: (_) => verifySent(tag, _encode(testStripes(_size))),
    );
  });

  group('tag discovered', () {
    blocTest<UploadCubit, UploadState>(
      'success: reads, sends, refreshes, done; sends the encoded preview',
      build: build,
      seed: () => ready,
      act: (cubit) async {
        await cubit.onScreenOpened();
        await discover(tag);
      },
      expect: () => [
        _status(UploadStatus.reading).having((s) => s.progress, 'progress', 0),
        _sending(0),
        _sending(0.5),
        _status(UploadStatus.refreshing),
        _status(UploadStatus.done),
      ],
      verify: (_) {
        verify(() => driver.encode(_preview, _size)).called(1);
        verifySent(tag, _encode(_preview));
        verifyInOrder([
          () => nfc.setKeepScreenOn(true),
          () => tag.close(),
          () => nfc.setKeepScreenOn(false),
        ]);
      },
    );

    blocTest<UploadCubit, UploadState>(
      'resets the progress when a new attempt starts',
      build: build,
      seed: () => const UploadState(size: _size, preview: _preview, progress: 0.7, status: UploadStatus.noAnswer),
      act: (cubit) async {
        await cubit.onScreenOpened();
        events.add(TagDiscovered(tag));
      },
      skip: 1,
      expect: () => [
        _status(UploadStatus.reading).having((s) => s.progress, 'progress', 0),
        _sending(0),
        _sending(0.5),
        _status(UploadStatus.refreshing),
        _status(UploadStatus.done),
      ],
    );

    test('a discovery within 8 s of `done` makes no driver calls; one after 8 s does', () async {
      final cubit = build()..emit(ready);
      await cubit.onScreenOpened();
      await discover(tag);
      expect(cubit.state.status, UploadStatus.done);
      clearInteractions(driver);

      final again = _MockTag();
      when(() => again.close()).thenAnswer((_) async {});
      clock = _start.add(const Duration(milliseconds: 7999));
      await discover(again);
      verifyZeroInteractions(driver);
      verify(() => again.close()).called(1);
      expect(cubit.state.status, UploadStatus.done);

      clock = _start.add(const Duration(seconds: 8));
      await discover(again);
      verify(() => driver.probe(again)).called(1);
      await cubit.close();
    });

    test('a discovery after the clock was set back does not count as resting', () async {
      final cubit = build()..emit(ready);
      await cubit.onScreenOpened();
      await discover(tag);
      clearInteractions(driver);

      clock = _start.subtract(const Duration(hours: 1));
      await discover(tag);
      verify(() => driver.probe(tag)).called(1);
      await cubit.close();
    });

    blocTest<UploadCubit, UploadState>(
      'no photo: `needPhoto`, nothing sent',
      build: build,
      seed: () => const UploadState(size: _size),
      act: (cubit) async {
        await cubit.onScreenOpened();
        await discover(tag);
      },
      expect: () => [_status(UploadStatus.reading), _status(UploadStatus.needPhoto)],
      verify: (_) => verifyNothingSent(),
    );

    group('while a photo is being picked or decoded', () {
      late Completer<ui.Image?> picked;

      setUp(() {
        picked = Completer<ui.Image?>();
        when(() => photos.pick()).thenAnswer((_) => picked.future);
      });

      test('sends nothing: `needPhoto`, then the old preview is used again if the pick is cancelled', () async {
        final cubit = build()..emit(ready);
        await cubit.onScreenOpened();
        final choosing = cubit.onChoosePhotoTapped();
        await discover(tag);
        expect(cubit.state.status, UploadStatus.needPhoto);
        verifyNothingSent();
        verify(() => tag.close()).called(1);

        picked.complete(null);
        await choosing;
        expect(cubit.state.preview, _preview);
        clock = _start.add(const Duration(minutes: 1));
        await discover(tag);
        verifySent(tag, _encode(_preview));
        await cubit.close();
      });

      test('a failed pick makes the old preview usable again', () async {
        final cubit = build()..emit(ready);
        await cubit.onScreenOpened();
        final choosing = cubit.onChoosePhotoTapped();
        picked.completeError(Exception('Invalid image data'));
        await choosing;
        await discover(tag);
        verifySent(tag, _encode(_preview));
        await cubit.close();
      });

      test('still sends the test pattern', () async {
        final cubit = build()..emit(const UploadState(size: _size, preview: _preview, sendTestPattern: true));
        await cubit.onScreenOpened();
        unawaited(cubit.onChoosePhotoTapped());
        await discover(tag);
        verifySent(tag, _encode(testStripes(_size)));
        await cubit.close();
      });
    });

    final waiting = <String, void Function(UploadCubit cubit)>{
      'a slider is held': (cubit) => cubit.onSliderStarted(),
      'the photo is reframed': (cubit) => cubit.onFramingStarted(),
    };
    for (final MapEntry(key: name, value: arrange) in waiting.entries) {
      test('a tap while $name gives `preparing`, nothing sent', () async {
        final cubit = build()..emit(UploadState(size: _size, photo: _MockImage(), preview: _preview));
        await cubit.onScreenOpened();
        arrange(cubit);
        await discover(tag);
        expect(cubit.state.status, UploadStatus.preparing);
        verifyNothingSent();
        await cubit.close();
      });
    }

    const bigger = ScreenSize(3, 2);

    test('device size differs while the photo is being reframed: `sizeChanged`, nothing sent', () async {
      when(() => driver.probe(any())).thenAnswer((_) async => _info(bigger));
      final cubit = build()..emit(UploadState(size: _size, photo: _MockImage()));
      await cubit.onScreenOpened();
      await discover(tag);
      expect(cubit.state.status, UploadStatus.sizeChanged);
      verifyNothingSent();
      await cubit.close();
    });

    blocTest<UploadCubit, UploadState>(
      'device size differs: saves and shows the new size, clears the preview, `sizeChanged`',
      setUp: () => when(() => driver.probe(any())).thenAnswer((_) async => _info(bigger)),
      build: build,
      seed: () => ready,
      act: (cubit) async {
        await cubit.onScreenOpened();
        await discover(tag);
      },
      expect: () => [
        _status(UploadStatus.reading),
        const UploadState(size: bigger, status: UploadStatus.reading),
        const UploadState(size: bigger, status: UploadStatus.sizeChanged),
      ],
      verify: (_) {
        verify(() => settings.saveScreenSize(bigger)).called(1);
        verifyNothingSent();
      },
    );

    blocTest<UploadCubit, UploadState>(
      'a new size that cannot be saved is still used',
      setUp: () {
        when(() => driver.probe(any())).thenAnswer((_) async => _info(bigger));
        when(() => settings.saveScreenSize(any())).thenAnswer((_) async => throw Exception('disk full'));
      },
      build: build,
      seed: () => const UploadState(size: _size),
      act: (cubit) async {
        await cubit.onScreenOpened();
        await discover(tag);
      },
      expect: () => [
        _status(UploadStatus.reading),
        const UploadState(size: bigger, status: UploadStatus.reading),
        const UploadState(size: bigger, status: UploadStatus.needPhoto),
      ],
      errors: () => isEmpty,
    );

    blocTest<UploadCubit, UploadState>(
      'device size differs and there is no photo: saves the size, `needPhoto`',
      setUp: () => when(() => driver.probe(any())).thenAnswer((_) async => _info(bigger)),
      build: build,
      seed: () => const UploadState(size: _size),
      act: (cubit) async {
        await cubit.onScreenOpened();
        await discover(tag);
      },
      expect: () => [
        _status(UploadStatus.reading),
        const UploadState(size: bigger, status: UploadStatus.reading),
        const UploadState(size: bigger, status: UploadStatus.needPhoto),
      ],
      verify: (_) {
        verify(() => settings.saveScreenSize(bigger)).called(1);
        verifyNothingSent();
      },
    );

    blocTest<UploadCubit, UploadState>(
      'device size differs with the test pattern on: sends the pattern at the new size',
      setUp: () => when(() => driver.probe(any())).thenAnswer((_) async => _info(bigger)),
      build: build,
      seed: () => const UploadState(size: _size, preview: _preview, sendTestPattern: true),
      act: (cubit) async {
        await cubit.onScreenOpened();
        await discover(tag);
      },
      verify: (cubit) {
        verifySent(tag, _encode(testStripes(bigger)));
        expect(cubit.state.status, UploadStatus.done);
      },
    );

    for (final size in const [
      ScreenSize(801, 400),
      ScreenSize(400, 801),
      ScreenSize(0, 400),
      ScreenSize(400, 0),
    ]) {
      blocTest<UploadCubit, UploadState>(
        'side over 800 or under 1 (${size.width} x ${size.height}): `unexpectedSize`, size kept',
        setUp: () => when(() => driver.probe(any())).thenAnswer((_) async => _info(size)),
        build: build,
        seed: () => ready,
        act: (cubit) async {
          await cubit.onScreenOpened();
          await discover(tag);
        },
        expect: () => [
          _status(UploadStatus.reading),
          UploadState(size: _size, preview: _preview, status: UploadStatus.unexpectedSize, rejectedSize: size),
        ],
        verify: (_) {
          verifyNever(() => settings.saveScreenSize(any()));
          verifyNothingSent();
        },
      );
    }

    for (final (error, fromProbe, status) in [
      (const TagLostException(), false, UploadStatus.noAnswer),
      (const ProtocolException('The display rejected the transfer'), false, UploadStatus.noAnswer),
      (PlatformException(code: 'unexpected'), false, UploadStatus.noAnswer),
      (const TagLostException(), true, UploadStatus.noAnswer),
      (const UnsupportedTagException(false), true, UploadStatus.notSupported),
      (const UnsupportedTagException(true), true, UploadStatus.unsupportedVariant),
      (const RefreshFailedException(), false, UploadStatus.refreshFailed),
    ]) {
      blocTest<UploadCubit, UploadState>(
        '${error.runtimeType} from ${fromProbe ? '`probe`' : '`send`'}: $status',
        setUp: () {
          if (fromProbe) {
            when(() => driver.probe(any())).thenThrow(error);
          } else {
            when(
              () => driver.send(
                any(),
                any(),
                onProgress: any(named: 'onProgress'),
                onRefreshing: any(named: 'onRefreshing'),
              ),
            ).thenThrow(error);
          }
        },
        build: build,
        seed: () => ready,
        act: (cubit) async {
          await cubit.onScreenOpened();
          await discover(tag);
        },
        verify: (cubit) => expect(cubit.state.status, status),
      );
    }

    group('an `Error` instead of an `Exception`', () {
      late _MockTag second;

      setUp(() {
        second = _MockTag();
        when(() => second.close()).thenAnswer((_) async {});
      });

      Future<void> expectNoAnswerThenNextHandled(UploadCubit cubit) async {
        await discover(tag);
        expect(cubit.state.status, UploadStatus.noAnswer);
        await discover(second);
        verify(() => driver.probe(second)).called(1);
      }

      test('from `probe`: `noAnswer`, cleans up, the next discovery is handled', () async {
        when(() => driver.probe(tag)).thenThrow(StateError('driver bug'));
        final cubit = build()..emit(ready);
        await cubit.onScreenOpened();
        await expectNoAnswerThenNextHandled(cubit);
        verify(() => tag.close()).called(1);
        await cubit.close();
      });

      test('from `send`: `noAnswer`, cleans up', () async {
        when(
          () => driver.send(
            tag,
            any(),
            onProgress: any(named: 'onProgress'),
            onRefreshing: any(named: 'onRefreshing'),
          ),
        ).thenThrow(RangeError('driver bug'));
        final cubit = build()..emit(ready);
        await cubit.onScreenOpened();
        await expectNoAnswerThenNextHandled(cubit);
        verify(() => tag.close()).called(1);
        verify(() => nfc.setKeepScreenOn(false)).called(2);
        await cubit.close();
      });

      test('from keep-screen-on: the next discovery is still handled', () async {
        when(() => nfc.setKeepScreenOn(any())).thenThrow(StateError('platform bug'));
        final cubit = build()..emit(ready);
        await cubit.onScreenOpened();
        await discover(tag);
        expect(cubit.state.status, UploadStatus.done);
        clock = _start.add(const Duration(minutes: 1));
        await discover(second);
        verify(() => driver.probe(second)).called(1);
        await cubit.close();
      });

      test('from closing the tag: the next discovery is still handled', () async {
        when(() => tag.close()).thenThrow(StateError('platform bug'));
        final cubit = build()..emit(ready);
        await cubit.onScreenOpened();
        await discover(tag);
        expect(cubit.state.status, UploadStatus.done);
        clock = _start.add(const Duration(minutes: 1));
        await discover(second);
        verify(() => driver.probe(second)).called(1);
        await cubit.close();
      });
    });

    test('a non-IsoDep tag shows `notSupported`', () async {
      final cubit = build()..emit(ready);
      await cubit.onScreenOpened();
      events.add(const NotIsoDepDiscovered());
      await pumpEventQueue();
      expect(cubit.state.status, UploadStatus.notSupported);
      verifyZeroInteractions(driver);
      await cubit.close();
    });

    group('every outcome closes the tag and turns keep-screen-on off', () {
      final outcomes = <String, void Function()>{
        'done': () {},
        'needPhoto': () => when(() => driver.probe(any())).thenAnswer((_) async => _info(_size)),
        'sizeChanged': () => when(() => driver.probe(any())).thenAnswer((_) async => _info(const ScreenSize(3, 2))),
        'unexpectedSize': () =>
            when(() => driver.probe(any())).thenAnswer((_) async => _info(const ScreenSize(900, 400))),
        'notSupported': () => when(() => driver.probe(any())).thenThrow(const UnsupportedTagException(false)),
        'noAnswer': () => when(() => driver.probe(any())).thenThrow(const TagLostException()),
        'refreshFailed': () => when(
          () => driver.send(
            any(),
            any(),
            onProgress: any(named: 'onProgress'),
            onRefreshing: any(named: 'onRefreshing'),
          ),
        ).thenThrow(const RefreshFailedException()),
      };
      for (final MapEntry(key: name, value: arrange) in outcomes.entries) {
        test(name, () async {
          arrange();
          final cubit = build()..emit(name == 'needPhoto' ? const UploadState(size: _size) : ready);
          await cubit.onScreenOpened();
          await discover(tag);
          expect(cubit.state.status.name, name);
          verify(() => tag.close()).called(1);
          verify(() => nfc.setKeepScreenOn(false)).called(1);
          await cubit.close();
        });
      }
    });

    group('second discovery while the first send is pending', () {
      late _MockTag second;

      setUp(() {
        second = _MockTag();
        when(() => second.close()).thenAnswer((_) async {});
      });

      test('first then fails: the second is processed', () async {
        final firstProbe = Completer<DeviceInfo>();
        when(() => driver.probe(tag)).thenAnswer((_) => firstProbe.future);
        final cubit = build()..emit(ready);
        await cubit.onScreenOpened();
        await discover(tag);
        await discover(second);
        verifyNever(() => driver.probe(second));

        firstProbe.completeError(const TagLostException());
        await pumpEventQueue();
        verify(() => driver.probe(second)).called(1);
        verifySent(second, _encode(_preview));
        expect(cubit.state.status, UploadStatus.done);
        verify(() => tag.close()).called(1);
        verify(() => second.close()).called(1);
        await cubit.close();
      });

      test('first succeeds: the second is closed and ignored', () async {
        final firstSend = Completer<void>();
        when(
          () => driver.send(
            tag,
            any(),
            onProgress: any(named: 'onProgress'),
            onRefreshing: any(named: 'onRefreshing'),
          ),
        ).thenAnswer((_) => firstSend.future);
        final cubit = build()..emit(ready);
        await cubit.onScreenOpened();
        await discover(tag);
        await discover(second);

        firstSend.complete();
        await pumpEventQueue();
        expect(cubit.state.status, UploadStatus.done);
        verifyNever(() => driver.probe(second));
        verify(() => second.close()).called(1);
        await cubit.close();
      });

      test('a third discovery replaces the waiting second one', () async {
        final third = _MockTag();
        when(() => third.close()).thenAnswer((_) async {});
        final firstProbe = Completer<DeviceInfo>();
        when(() => driver.probe(tag)).thenAnswer((_) => firstProbe.future);
        final cubit = build()..emit(ready);
        await cubit.onScreenOpened();
        await discover(tag);
        await discover(second);
        await discover(third);
        verify(() => second.close()).called(1);

        firstProbe.completeError(const TagLostException());
        await pumpEventQueue();
        verifyNever(() => driver.probe(second));
        verify(() => driver.probe(third)).called(1);
        expect(cubit.state.status, UploadStatus.done);
        await cubit.close();
      });
    });

    test('`onFramed` during a send does not change the bytes being sent', () async {
      final send = Completer<void>();
      when(
        () => driver.send(
          any(),
          any(),
          onProgress: any(named: 'onProgress'),
          onRefreshing: any(named: 'onRefreshing'),
        ),
      ).thenAnswer((_) => send.future);
      final cubit = build()..emit(ready);
      await cubit.onScreenOpened();
      await discover(tag);
      expect(cubit.state.status, UploadStatus.sending);

      final white = Uint32List.fromList([0xFFFFFFFF, 0xFFFFFFFF, 0xFFFFFFFF, 0xFFFFFFFF]);
      await cubit.onFramed(white, _size);
      expect(cubit.state.preview, List.filled(4, InkColor.white));
      expect(cubit.state.status, UploadStatus.sending);

      send.complete();
      await pumpEventQueue();
      verifySent(tag, _encode(_preview));
      expect(cubit.state.status, UploadStatus.done);
      await cubit.close();
    });

    blocTest<UploadCubit, UploadState>(
      'tag lost after `sending` (app paused, native closed the tag): `noAnswer`',
      setUp: () =>
          when(
            () => driver.send(
              any(),
              any(),
              onProgress: any(named: 'onProgress'),
              onRefreshing: any(named: 'onRefreshing'),
            ),
          ).thenAnswer((i) async {
            (i.namedArguments[#onProgress] as void Function(double))(0.5);
            throw const TagLostException();
          }),
      build: build,
      seed: () => ready,
      act: (cubit) async {
        await cubit.onScreenOpened();
        await discover(tag);
      },
      expect: () => [
        _status(UploadStatus.reading),
        _sending(0),
        _sending(0.5),
        _status(UploadStatus.noAnswer),
      ],
      verify: (_) {
        verify(() => tag.close()).called(1);
        verify(() => nfc.setKeepScreenOn(false)).called(1);
      },
    );
  });

  group('availability changed', () {
    for (final (availability, status) in [
      (NfcAvailability.off, UploadStatus.nfcOff),
      (NfcAvailability.unsupported, UploadStatus.noNfc),
      (NfcAvailability.on, UploadStatus.ready),
    ]) {
      blocTest<UploadCubit, UploadState>(
        'while idle, $availability shows $status',
        // The current availability is still being read, so only the event changes the status.
        setUp: () => when(() => nfc.availability()).thenAnswer((_) => Completer<NfcAvailability>().future),
        build: build,
        seed: () => const UploadState(size: _size, status: UploadStatus.done),
        act: (cubit) async {
          unawaited(cubit.onScreenOpened());
          events.add(AvailabilityChanged(availability));
        },
        expect: () => [_status(status)],
      );
    }

    test('switched off during a send: unchanged until the attempt ends, then `nfcOff`', () async {
      final probe = Completer<DeviceInfo>();
      when(() => driver.probe(any())).thenAnswer((_) => probe.future);
      final cubit = build()..emit(ready);
      await cubit.onScreenOpened();
      await discover(tag);
      events.add(const AvailabilityChanged(NfcAvailability.off));
      await pumpEventQueue();
      expect(cubit.state.status, UploadStatus.reading);

      probe.completeError(const TagLostException());
      await pumpEventQueue();
      expect(cubit.state.status, UploadStatus.nfcOff);
      await cubit.close();
    });

    test('switched off and on again during a send: the outcome stays', () async {
      final probe = Completer<DeviceInfo>();
      when(() => driver.probe(any())).thenAnswer((_) => probe.future);
      final cubit = build()..emit(ready);
      await cubit.onScreenOpened();
      await discover(tag);
      events
        ..add(const AvailabilityChanged(NfcAvailability.off))
        ..add(const AvailabilityChanged(NfcAvailability.on));
      await pumpEventQueue();

      probe.complete(_info(_size));
      await pumpEventQueue();
      expect(cubit.state.status, UploadStatus.done);
      await cubit.close();
    });
  });

  group('`close`', () {
    test('a send finishing after `close` emits nothing and still cleans up', () async {
      final send = Completer<void>();
      when(
        () => driver.send(
          any(),
          any(),
          onProgress: any(named: 'onProgress'),
          onRefreshing: any(named: 'onRefreshing'),
        ),
      ).thenAnswer((_) => send.future);
      final cubit = build()..emit(ready);
      await cubit.onScreenOpened();
      await discover(tag);
      await cubit.close();

      send.complete();
      await pumpEventQueue();
      verify(() => tag.close()).called(1);
      verify(() => nfc.setKeepScreenOn(false)).called(1);
    });

    test('closes a tag still waiting for its turn', () async {
      final second = _MockTag();
      when(() => second.close()).thenAnswer((_) async {});
      final probe = Completer<DeviceInfo>();
      when(() => driver.probe(any())).thenAnswer((_) => probe.future);
      final cubit = build()..emit(ready);
      await cubit.onScreenOpened();
      await discover(tag);
      await discover(second);
      await cubit.close();
      verify(() => second.close()).called(1);

      probe.completeError(const TagLostException());
      await pumpEventQueue();
      verifyNever(() => driver.probe(second));
    });

    test('a photo arriving after `close` emits nothing', () async {
      final picked = Completer<ui.Image?>();
      when(() => photos.pick()).thenAnswer((_) => picked.future);
      final cubit = build();
      final choosing = cubit.onChoosePhotoTapped();
      await cubit.close();
      picked.complete(_MockImage());
      await choosing;
    });

    test('a failed pick after `close` emits nothing', () async {
      final picked = Completer<ui.Image?>();
      when(() => photos.pick()).thenAnswer((_) => picked.future);
      final cubit = build();
      final choosing = cubit.onChoosePhotoTapped();
      await cubit.close();
      picked.completeError(PlatformException(code: 'x'));
      await choosing;
    });

    test('a frame dithered after `close` emits nothing', () async {
      final cubit = build();
      final framed = cubit.onFramed(Uint32List(4), _size);
      await cubit.close();
      await framed;
    });
  });
}
