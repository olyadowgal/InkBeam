import 'dart:io';

import 'package:camera/camera.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

/// The user, or the phone's policy, does not let the app use the camera.
class CameraDeniedException implements Exception {
  const CameraDeniedException();
}

/// The phone has no camera on the asked side.
class NoCameraException implements Exception {
  const NoCameraException();
}

/// Holds at most one open camera. Calls run one after another in the order made, so a camera can be closed
/// while it is still opening or taking a photo.
class CameraRepository {
  /// The two platforms report denial as `CameraAccessDenied`, `...WithoutPrompt` or `...Restricted`.
  static const _deniedPrefix = 'CameraAccess';

  CameraController? _controller;
  Future<void> _last = Future.value();

  /// Releases any open camera, then opens the front or back one, upright and with the flash off.
  ///
  /// Throws [CameraDeniedException] or [NoCameraException].
  Future<void> open({required bool front}) => _inTurn(() async {
    await _release();
    final lens = front ? CameraLensDirection.front : CameraLensDirection.back;
    final description = (await availableCameras()).where((c) => c.lensDirection == lens).firstOrNull;
    if (description == null) throw const NoCameraException();
    // veryHigh is 1080p: enough for the display, and the same shape for preview and photo.
    final controller = CameraController(description, ResolutionPreset.veryHigh, enableAudio: false);
    try {
      await controller.initialize();
      await controller.lockCaptureOrientation(DeviceOrientation.portraitUp);
      await _turnFlashOff(controller);
    } on Object catch (e) {
      await _dispose(controller);
      if (e is CameraException && e.code.startsWith(_deniedPrefix)) throw const CameraDeniedException();
      rethrow;
    }
    _controller = controller;
  });

  /// The live picture at its portrait size in camera pixels, for the caller to scale; empty while closed.
  Widget preview() {
    final controller = _controller;
    final size = controller?.value.previewSize;
    if (controller == null || size == null) return const SizedBox.shrink();
    // The size is reported as the sensor lies, which is landscape.
    return SizedBox(width: size.height, height: size.width, child: CameraPreview(controller));
  }

  /// The path of the photo's file.
  Future<String> takePhoto() => _inTurn(() async {
    final controller = _controller;
    if (controller == null) throw CameraException('closed', 'No camera is open.');
    return (await controller.takePicture()).path;
  });

  Future<void> close() => _inTurn(_release);

  /// Deletes a photo nobody will use.
  Future<void> discard(String path) async {
    try {
      await File(path).delete();
    } on FileSystemException catch (e) {
      debugPrint('Could not delete the unused photo: $e');
    }
  }

  Future<T> _inTurn<T>(Future<T> Function() action) {
    final result = _last.then((_) => action());
    // A failure is the caller's to handle; it must not stop the calls after it.
    _last = result.then<void>((_) {}, onError: (Object _) {});
    return result;
  }

  Future<void> _release() async {
    final controller = _controller;
    _controller = null;
    if (controller != null) await _dispose(controller);
  }

  Future<void> _dispose(CameraController controller) async {
    try {
      await controller.dispose();
    } on Object catch (e) {
      debugPrint('Could not release the camera: $e');
    }
  }

  Future<void> _turnFlashOff(CameraController controller) async {
    try {
      await controller.setFlashMode(FlashMode.off);
    } on CameraException catch (e) {
      // A lens without a flash may refuse; it cannot flash anyway.
      debugPrint('Could not turn the flash off: $e');
    }
  }
}
