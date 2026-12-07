import 'dart:typed_data';

import 'package:inkbeam/domain/devices/tag_connection.dart';
import 'package:inkbeam/domain/models/device_info.dart';
import 'package:inkbeam/domain/models/ink_color.dart';
import 'package:inkbeam/domain/models/screen_size.dart';

abstract interface class EinkDriver {
  /// Read-only: what is this device?
  Future<DeviceInfo> probe(TagConnection tag);

  /// Turns dithered colours into the bytes this device expects.
  Uint8List encode(List<InkColor> pixels, ScreenSize size);

  Future<void> send(
    TagConnection tag,
    Uint8List image, {
    required void Function(double progress) onProgress,
    required void Function() onRefreshing,
  });
}
