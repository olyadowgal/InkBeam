import 'dart:typed_data';

import 'package:inkbeam/domain/devices/tag_connection.dart';

Uint8List hex(String s) {
  final digits = s.replaceAll(' ', '');
  return Uint8List.fromList([
    for (var i = 0; i < digits.length; i += 2) int.parse(digits.substring(i, i + 2), radix: 16),
  ]);
}

/// Records APDUs and answers each with [respond].
class FakeTag implements TagConnection {
  final Uint8List Function(int index, Uint8List apdu) respond;
  final List<Uint8List> sent = [];
  final List<Duration> timeouts = [];

  /// Called on every [setTimeout], to observe when it happens.
  void Function(Duration timeout)? onSetTimeout;

  FakeTag(this.respond);

  @override
  Future<Uint8List> transceive(Uint8List apdu) async {
    sent.add(apdu);
    return respond(sent.length - 1, apdu);
  }

  @override
  Future<void> setTimeout(Duration timeout) async {
    timeouts.add(timeout);
    onSetTimeout?.call(timeout);
  }
}

/// 2 header bytes followed by a 32-byte body; the offsets in [fields] index the body.
Uint8List reply([Map<int, int> fields = const {}, int size = 32]) {
  final body = Uint8List(size);
  fields.forEach((i, v) => body[i] = v);
  return Uint8List.fromList([0x90, 0, ...body]);
}

Uint8List helloReply({int width = 240, int height = 416, String version = 'V1.0-100'}) {
  final r = reply({
    21: width >> 8,
    22: width & 0xFF,
    23: height >> 8,
    24: height & 0xFF,
    28: 1,
    29: 2,
    30: 3,
    31: 4,
  });
  r.setAll(2 + 6, version.codeUnits);
  return r;
}
