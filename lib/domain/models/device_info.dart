import 'dart:typed_data';

import 'package:equatable/equatable.dart';
import 'package:inkbeam/domain/models/screen_size.dart';

class DeviceInfo extends Equatable {
  final ScreenSize size;
  final String version;
  final Uint8List token;
  final Uint8List rawReply;

  const DeviceInfo(this.size, this.version, this.token, this.rawReply);

  @override
  List<Object?> get props => [size, version, token, rawReply];

  DeviceInfo copyWith({ScreenSize? size, String? version, Uint8List? token, Uint8List? rawReply}) =>
      DeviceInfo(size ?? this.size, version ?? this.version, token ?? this.token, rawReply ?? this.rawReply);
}
