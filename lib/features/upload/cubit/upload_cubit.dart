import 'dart:async';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:equatable/equatable.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:inkbeam/arch/side_effect.dart';
import 'package:inkbeam/data/nfc/nfc_service.dart';
import 'package:inkbeam/data/photo_repository.dart';
import 'package:inkbeam/data/settings_repository.dart';
import 'package:inkbeam/domain/devices/eink_driver.dart';
import 'package:inkbeam/domain/devices/exceptions.dart';
import 'package:inkbeam/domain/imaging/adjust.dart';
import 'package:inkbeam/domain/imaging/dither.dart';
import 'package:inkbeam/domain/imaging/test_pattern.dart';
import 'package:inkbeam/domain/models/captured_photo.dart';
import 'package:inkbeam/domain/models/ink_color.dart';
import 'package:inkbeam/domain/models/look.dart';
import 'package:inkbeam/domain/models/screen_size.dart';

part 'upload_side_effect.dart';
part 'upload_state.dart';

/// Chooses, frames and adjusts the photo, and sends it to each device tapped against the phone.
class UploadCubit extends Cubit<UploadState> {
  static const _maxSide = 800;
  static const _resendPause = Duration(seconds: 8);

  final NfcService _nfc;
  final EinkDriver _driver;
  final PhotoRepository _photos;
  final SettingsRepository _settings;
  final DateTime Function() _now;

  StreamSubscription<NfcEvent>? _events;

  /// The newest discovery waiting for the running attempt to end. Android reports a held tag only once, so it
  /// must not be dropped.
  NfcEvent? _waiting;
  bool _busy = false;

  /// True from the tap until the chosen or captured photo is decoded, or choosing is cancelled or fails.
  bool _picking = false;
  bool _cameraOpen = false;
  bool _availabilitySeen = false;

  /// The newest availability reported while an attempt was running, shown once it ends if NFC was switched off.
  NfcAvailability? _availabilityDuringAttempt;
  DateTime? _doneAt;

  /// The last framed photo at [UploadState.size], unadjusted, so a new setting can be applied to it. Null while the
  /// framing changes.
  Uint32List? _pixels;

  /// True while a slider is dragged; nothing is rendered until it is released.
  bool _sliding = false;

  /// Bumped whenever a preview being rendered or a photo being loaded goes stale.
  int _framing = 0;
  int _choosing = 0;

  UploadCubit({
    required NfcService nfc,
    required EinkDriver driver,
    required PhotoRepository photos,
    required SettingsRepository settings,
    DateTime Function()? now,
  }) : _nfc = nfc,
       _driver = driver,
       _photos = photos,
       _settings = settings,
       _now = now ?? DateTime.now,
       super(UploadState(size: settings.screenSize()));

  /// Starts listening for tags. Also reads the current NFC state, because the platform drops events sent before
  /// anyone listens, and shows a photo chosen while Android had destroyed the app.
  Future<void> onScreenOpened() async {
    _events ??= _nfc.events.listen(_onNfcEvent, onError: (Object e) => debugPrint('NFC events failed: $e'));
    await Future.wait([_readAvailability(), _recoverPhoto()]);
  }

  /// Ignored while the picker is open: image_picker would answer a second call with an error and drop the first
  /// result.
  Future<void> onChoosePhotoTapped() async {
    if (_picking) return;
    _picking = true;
    try {
      await _loadPhoto(_photos.pick);
    } finally {
      _picking = false;
    }
  }

  /// False while a photo is being picked or decoded; the camera must not be opened then. Tags are ignored until
  /// [onCameraClosed].
  bool onCameraOpened() {
    if (_picking) return false;
    _picking = true;
    _cameraOpen = true;
    _dropWaiting();
    return true;
  }

  /// [photo] is null when the camera was left without a shot.
  Future<void> onCameraClosed(CapturedPhoto? photo) async {
    if (!_cameraOpen) return;
    _cameraOpen = false;
    try {
      if (photo != null) await _loadPhoto(() => _photos.load(photo));
    } finally {
      _picking = false;
    }
  }

  void onFramingStarted() {
    _pixels = null;
    _dropPreview();
  }

  /// [argb] is the framed photo at [framedFor] resolution, row-major. A frame made for another size is dropped,
  /// even one with the same pixel count such as 300 x 400 for 400 x 300.
  Future<void> onFramed(Uint32List argb, ScreenSize framedFor) async {
    final size = state.size;
    if (framedFor != size || argb.length != size.width * size.height) return;
    _pixels = argb;
    await _render();
  }

  void onLookSelected(Look look) {
    if (look == state.look) return;
    _change((s) => s.copyWith(look: look, preview: () => null));
  }

  void onSliderStarted() {
    _sliding = true;
    _dropPreview();
  }

  void onBrightnessChanged(int brightness) {
    if (brightness == state.brightness) return;
    _change((s) => s.copyWith(brightness: brightness, preview: () => null));
  }

  void onContrastChanged(int contrast) {
    if (contrast == state.contrast) return;
    _change((s) => s.copyWith(contrast: contrast, preview: () => null));
  }

  void onSliderReleased() {
    _sliding = false;
    unawaited(_render());
  }

  void onTestPatternToggled(bool on) => _update((s) => s.copyWith(sendTestPattern: on));

  @override
  Future<void> close() async {
    await _events?.cancel();
    _dropWaiting();
    return super.close();
  }

  /// [change] must drop the preview in the same step, so no state pairs a new setting with the old preview.
  void _change(UploadState Function(UploadState state) change) {
    _update(change);
    unawaited(_render());
  }

  void _dropPreview() {
    _framing++;
    _update((s) => s.copyWith(preview: () => null));
  }

  /// Adjusts and dithers the framed photo off the UI thread. The old preview is dropped at once, so a tap meanwhile
  /// cannot send it.
  Future<void> _render() async {
    _dropPreview();
    final pixels = _pixels;
    if (pixels == null || _sliding) return;
    final framing = _framing;
    final UploadState(:size, :look, :brightness, :contrast) = state;
    final preview = await compute(_renderPreview, (pixels, size, look, brightness, contrast));
    if (framing == _framing) _update((s) => s.copyWith(preview: () => preview));
  }

  Future<void> _readAvailability() async {
    try {
      final availability = await _nfc.availability();
      // An event that arrived meanwhile is newer.
      if (!_availabilitySeen) _showAvailability(availability);
    } on Exception catch (e) {
      debugPrint('Could not read the NFC state: $e');
    }
  }

  /// Also run on every resume, because the plugin may save the photo only after the screen opened. Skipped while
  /// the picker is open, and changes nothing unless a photo is actually recovered.
  Future<void> _recoverPhoto() async {
    if (_picking) return;
    await _loadPhoto(_photos.recoverLost, startsChoosing: false);
  }

  /// [startsChoosing] makes a photo still on its way from an earlier load stale at once; otherwise only an
  /// arriving photo does.
  Future<void> _loadPhoto(Future<ui.Image?> Function() load, {bool startsChoosing = true}) async {
    final choosing = startsChoosing ? ++_choosing : _choosing;
    try {
      final photo = await load();
      if (photo == null || choosing != _choosing) return;
      _choosing++;
      _framing++;
      _pixels = null;
      _sliding = false;
      _update((s) => s.copyWith(photo: () => photo, preview: () => null, brightness: 0, contrast: 0));
    } on NoPhotoPickerException {
      _update((s) => s + const ShowNoPhotoPicker());
    } on Exception catch (e) {
      debugPrint('Could not open the photo: $e');
      _update((s) => s + const ShowPhotoError());
    }
  }

  void _onNfcEvent(NfcEvent event) {
    switch (event) {
      case AvailabilityChanged(:final value):
        _availabilitySeen = true;
        _showAvailability(value);
        // The platform sends one on every resume, including the return from the photo picker.
        unawaited(_recoverPhoto());
      case TagDiscovered(:final tag) when _cameraOpen:
        unawaited(_closeTag(tag));
      case NotIsoDepDiscovered() when _cameraOpen:
        break;
      case TagDiscovered() || NotIsoDepDiscovered():
        _dropWaiting();
        _waiting = event;
        if (!_busy) unawaited(_handleDiscoveries());
    }
  }

  void _dropWaiting() {
    if (_waiting case TagDiscovered(:final tag)) unawaited(_closeTag(tag));
    _waiting = null;
  }

  /// While an attempt runs its status stays on screen; NFC being switched off makes the attempt fail anyway, and
  /// is shown when it ends.
  void _showAvailability(NfcAvailability availability) {
    if (_busy) {
      _availabilityDuringAttempt = availability;
      return;
    }
    final status = switch (availability) {
      NfcAvailability.unsupported => UploadStatus.noNfc,
      NfcAvailability.off => UploadStatus.nfcOff,
      NfcAvailability.on => UploadStatus.ready,
    };
    _update((s) => s.copyWith(status: status));
  }

  /// Handles one discovery at a time, as Android's reader callback does.
  Future<void> _handleDiscoveries() async {
    _busy = true;
    try {
      for (var discovery = _waiting; discovery != null && !isClosed; discovery = _waiting) {
        _waiting = null;
        await _handleDiscovery(discovery);
        if (_availabilityDuringAttempt == NfcAvailability.off) _update((s) => s.copyWith(status: UploadStatus.nfcOff));
        _availabilityDuringAttempt = null;
      }
    } finally {
      _busy = false;
    }
  }

  Future<void> _handleDiscovery(NfcEvent discovery) async {
    // A device still lying on the phone can be rediscovered; do not send it all again.
    final doneAt = _doneAt;
    final elapsed = doneAt == null ? null : _now().difference(doneAt);
    // A wall clock set back makes the time negative; that is not a recent send.
    final resting = elapsed != null && !elapsed.isNegative && elapsed < _resendPause;
    switch (discovery) {
      case TagDiscovered(:final tag) when resting:
        await _closeTag(tag);
      case TagDiscovered(:final tag):
        await _upload(tag);
      case NotIsoDepDiscovered() when !resting:
        _update((s) => s.copyWith(status: UploadStatus.notSupported));
      case _:
    }
  }

  Future<void> _upload(NfcTag tag) async {
    // Shown on every tap, so a repeated failure does not look like a frozen screen.
    _update((s) => s.copyWith(status: UploadStatus.reading, progress: 0, rejectedSize: () => null));
    try {
      final device = (await _driver.probe(tag)).size;
      if (!_fits(device)) {
        _update((s) => s.copyWith(status: UploadStatus.unexpectedSize, rejectedSize: () => device));
        return;
      }
      final preview = state.preview;
      final changed = device != state.size;
      if (changed) {
        _framing++;
        _pixels = null;
        unawaited(_saveScreenSize(device));
        _update((s) => s.copyWith(size: device, preview: () => null));
      }

      final Uint8List bytes;
      if (state.sendTestPattern) {
        bytes = _driver.encode(testStripes(device), device);
      } else if (_picking || (preview == null && state.photo == null)) {
        // While a new photo is on its way the old preview is not what the user wants sent.
        _update((s) => s.copyWith(status: UploadStatus.needPhoto));
        return;
      } else if (changed) {
        _update((s) => s.copyWith(status: UploadStatus.sizeChanged));
        return;
      } else if (preview == null) {
        _update((s) => s.copyWith(status: UploadStatus.preparing));
        return;
      } else {
        // Encoded now, so a photo or crop changed during the send cannot change what is sent.
        bytes = _driver.encode(preview, device);
      }

      await _setKeepScreenOn(true);
      _update((s) => s.copyWith(status: UploadStatus.sending, progress: 0));
      await _driver.send(
        tag,
        bytes,
        onProgress: (progress) => _update((s) => s.copyWith(progress: progress)),
        // The screen is powered by the phone, so it still needs holding.
        onRefreshing: () => _update((s) => s.copyWith(status: UploadStatus.refreshing)),
      );
      _doneAt = _now();
      _update((s) => s.copyWith(status: UploadStatus.done));
    } on UnsupportedTagException catch (e) {
      _update((s) => s.copyWith(status: e.otherVariant ? UploadStatus.unsupportedVariant : UploadStatus.notSupported));
    } on RefreshFailedException {
      _update((s) => s.copyWith(status: UploadStatus.refreshFailed));
    } on TagLostException {
      _update((s) => s.copyWith(status: UploadStatus.noAnswer));
    } on Object catch (e, stack) {
      // ProtocolException, platform failures the bridge did not map to a lost tag, and bugs: an Error must not
      // leave the status stuck or stop the discoveries after it.
      debugPrint('Transfer failed: $e\n$stack');
      _update((s) => s.copyWith(status: UploadStatus.noAnswer));
    } finally {
      await _closeTag(tag);
      await _setKeepScreenOn(false);
    }
  }

  bool _fits(ScreenSize size) =>
      size.width >= 1 && size.width <= _maxSide && size.height >= 1 && size.height <= _maxSide;

  Future<void> _saveScreenSize(ScreenSize size) async {
    try {
      await _settings.saveScreenSize(size);
    } on Object catch (e) {
      debugPrint('Could not save the screen size: $e');
    }
  }

  Future<void> _closeTag(NfcTag tag) async {
    try {
      await tag.close();
    } on Object catch (e) {
      debugPrint('Could not close the tag: $e');
    }
  }

  Future<void> _setKeepScreenOn(bool on) async {
    try {
      await _nfc.setKeepScreenOn(on);
    } on Object catch (e) {
      debugPrint('Could not set keep-screen-on: $e');
    }
  }

  /// Work started before [close] may finish after it; its results are dropped.
  void _update(UploadState Function(UploadState state) change) {
    if (!isClosed) emit(change(state));
  }
}

List<InkColor> _renderPreview((Uint32List, ScreenSize, Look, int, int) frame) {
  final (argb, size, look, brightness, contrast) = frame;
  return floydSteinberg(adjust(argb, look: look, brightness: brightness, contrast: contrast), size);
}
