import 'dart:async';

import 'package:equatable/equatable.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:inkbeam/arch/side_effect.dart';
import 'package:inkbeam/data/camera_repository.dart';
import 'package:inkbeam/domain/models/captured_photo.dart';

part 'camera_side_effect.dart';
part 'camera_state.dart';

/// Keeps the camera open while the screen is in front and takes one photo.
class CameraCubit extends Cubit<CameraState> {
  final CameraRepository _camera;

  bool _opening = false;
  bool _paused = false;

  /// The refusal arrived while paused, so it was the permission question that paused the app: asking again on
  /// resume would loop.
  bool _deniedWhilePaused = false;

  CameraCubit({required CameraRepository camera}) : _camera = camera, super(const CameraState());

  Future<void> onStarted() => _open();

  Future<void> onSwitchTapped() async {
    if (state.status != CameraStatus.ready && state.status != CameraStatus.unavailable) return;
    _update((s) => s.copyWith(front: !s.front));
    await _open();
  }

  /// The status stays [CameraStatus.capturing] after a shot, so there is only one.
  Future<void> onShutterTapped() async {
    if (state.status != CameraStatus.ready) return;
    final mirrored = state.front;
    _update((s) => s.copyWith(status: CameraStatus.capturing));
    try {
      final path = await _camera.takePhoto();
      if (isClosed) {
        await _camera.discard(path);
      } else {
        _update((s) => s + PhotoTaken(CapturedPhoto(path, mirrored: mirrored)));
      }
    } on Object catch (e) {
      debugPrint('Could not take the photo: $e');
      if (isClosed) return;
      if (_paused) {
        _update((s) => s.copyWith(status: CameraStatus.starting));
      } else {
        await _open();
      }
    }
  }

  /// A photo arrived after the screen started to close.
  Future<void> onPhotoDiscarded(CapturedPhoto photo) => _camera.discard(photo.path);

  /// Releases the camera for other apps. A camera still opening is released when it has opened.
  void onAppPaused() {
    if (_paused) return;
    _paused = true;
    if (_opening) return;
    if (state.status == CameraStatus.ready) _update((s) => s.copyWith(status: CameraStatus.starting));
    unawaited(_camera.close());
  }

  Future<void> onAppResumed() async {
    if (!_paused) return;
    _paused = false;
    if (_deniedWhilePaused) {
      _deniedWhilePaused = false;
      return;
    }
    // A shot taken closes the screen, and one still on its way reopens the camera itself if it fails.
    if (state.status == CameraStatus.capturing) return;
    await _open();
  }

  @override
  Future<void> close() async {
    unawaited(_camera.close());
    return super.close();
  }

  Future<void> _open() async {
    if (_opening) return;
    _opening = true;
    _update((s) => s.copyWith(status: CameraStatus.starting));
    try {
      await _camera.open(front: state.front);
      // After [close] the repository releases the camera, as it was told to after this open.
      if (isClosed) return;
      if (_paused) {
        // Not awaited: a resume during the release must find this open finished.
        unawaited(_camera.close());
      } else {
        _update((s) => s.copyWith(status: CameraStatus.ready));
      }
    } on CameraDeniedException {
      _deniedWhilePaused = _paused;
      _update((s) => s.copyWith(status: CameraStatus.denied));
    } on Object catch (e) {
      debugPrint('Could not open the camera: $e');
      _update((s) => s.copyWith(status: CameraStatus.unavailable));
    } finally {
      _opening = false;
    }
  }

  /// Work started before [close] may finish after it; its results are dropped.
  void _update(CameraState Function(CameraState state) change) {
    if (!isClosed) emit(change(state));
  }
}
