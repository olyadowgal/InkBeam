import 'dart:io';
import 'dart:math';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:inkbeam/domain/models/captured_photo.dart';

/// No app on this phone can choose photos.
class NoPhotoPickerException implements Exception {
  const NoPhotoPickerException();
}

/// [width] and [height] scaled so the longer side is at most [maxSide], keeping the aspect.
(int, int) fitLongerSide(int width, int height, int maxSide) {
  final longer = max(width, height);
  if (longer <= maxSide) return (width, height);
  int scale(int side) => max(1, (side * maxSide / longer).round());
  return (scale(width), scale(height));
}

/// Gets a photo, chosen or captured, and decodes it small enough to hold in memory.
class PhotoRepository {
  static const _maxSide = 2048;

  final ImagePicker _picker;

  PhotoRepository({ImagePicker? picker}) : _picker = picker ?? ImagePicker();

  /// The chosen photo, or null when the user cancelled.
  ///
  /// Throws [NoPhotoPickerException] when no app can choose photos.
  Future<ui.Image?> pick() async {
    final XFile? file;
    try {
      file = await _picker.pickImage(source: ImageSource.gallery);
    } on PlatformException catch (e) {
      // image_picker passes the uncaught Android exception's class name as the code.
      if (e.code == 'ActivityNotFoundException') throw const NoPhotoPickerException();
      rethrow;
    }
    return file == null ? null : _decode(file);
  }

  /// A photo chosen while Android had destroyed the activity, or null when there is none.
  Future<ui.Image?> recoverLost() async {
    // Only Android destroys the app behind the picker.
    if (defaultTargetPlatform != TargetPlatform.android) return null;
    final lost = await _picker.retrieveLostData();
    if (lost.exception case final exception?) throw exception;
    final file = lost.file;
    return file == null ? null : _decode(file);
  }

  /// The captured photo, flipped horizontally when it is mirrored. Its file is deleted, also when it cannot be
  /// decoded.
  Future<ui.Image> load(CapturedPhoto photo) async {
    final ui.Image image;
    try {
      image = await _decode(XFile(photo.path));
    } finally {
      await _delete(photo.path);
    }
    return photo.mirrored ? _flip(image) : image;
  }

  /// Decodes upright (the engine applies EXIF orientation) with the longer side at most [_maxSide].
  Future<ui.Image> _decode(XFile file) async {
    final buffer = await ui.ImmutableBuffer.fromUint8List(await file.readAsBytes());
    final codec = await ui.instantiateImageCodecWithSize(
      buffer,
      getTargetSize: (width, height) {
        final (targetWidth, targetHeight) = fitLongerSide(width, height, _maxSide);
        return ui.TargetImageSize(width: targetWidth, height: targetHeight);
      },
    );
    try {
      return (await codec.getNextFrame()).image;
    } finally {
      codec.dispose();
    }
  }

  Future<void> _delete(String path) async {
    try {
      await File(path).delete();
    } on FileSystemException catch (e) {
      debugPrint('Could not delete the captured photo: $e');
    }
  }

  /// A horizontally flipped copy of [image], which is disposed.
  Future<ui.Image> _flip(ui.Image image) async {
    final recorder = ui.PictureRecorder();
    ui.Canvas(recorder)
      ..translate(image.width.toDouble(), 0)
      ..scale(-1, 1)
      ..drawImage(image, ui.Offset.zero, ui.Paint());
    final picture = recorder.endRecording();
    try {
      return await picture.toImage(image.width, image.height);
    } finally {
      picture.dispose();
      image.dispose();
    }
  }
}
