import 'dart:typed_data';

import 'package:inkbeam/domain/devices/eink_driver.dart';
import 'package:inkbeam/domain/devices/exceptions.dart';
import 'package:inkbeam/domain/devices/quad_color/chunker.dart';
import 'package:inkbeam/domain/devices/quad_color/pixel_packer.dart';
import 'package:inkbeam/domain/devices/tag_connection.dart';
import 'package:inkbeam/domain/models/device_info.dart';
import 'package:inkbeam/domain/models/ink_color.dart';
import 'package:inkbeam/domain/models/screen_size.dart';

/// The display's IsoDep protocol.
class QuadColorDriver implements EinkDriver {
  static const _powerUp = Duration(milliseconds: 600);
  static const _beforeRefresh = Duration(milliseconds: 100);
  static const _pollInterval = Duration(milliseconds: 150);
  static const _refreshTimeout = Duration(seconds: 30);
  static const _maxRepeats = 5;
  static const _maxPolls = 200;

  final Future<void> Function(Duration) _delay;

  QuadColorDriver({Future<void> Function(Duration)? delay}) : _delay = delay ?? Future<void>.delayed;

  @override
  Future<DeviceInfo> probe(TagConnection tag) async {
    await _delay(_powerUp);
    final first = await _command(tag, [0, 0, 0, 0, 1, ..._zeros(27)]);
    if (first.length < 6) throw const UnsupportedTagException(false);
    if (first[2] == 0x26 && first[3] == 0x52) throw const UnsupportedTagException(true);
    final hello = await _command(tag, [0x00, 0x4A, 0x01, ..._zeros(29)]);
    if (hello.length < 25) throw const UnsupportedTagException(false);
    return DeviceInfo(
      ScreenSize(_readBe16(hello, 21), _readBe16(hello, 23)),
      _trimControls(_ascii(hello, 14)),
      hello.sublist(hello.length - 4),
      hello,
    );
  }

  @override
  Uint8List encode(List<InkColor> pixels, ScreenSize size) => packPixels(pixels, size);

  @override
  Future<void> send(
    TagConnection tag,
    Uint8List image, {
    required void Function(double progress) onProgress,
    required void Function() onRefreshing,
  }) async {
    final info = await probe(tag);
    final token = info.token;
    await _command(tag, [0x00, 0x4A, 0x09, 0x00, 0x00, 0xFF, ..._zeros(22), ...token]);
    final chunks = chunkImage(image);
    var next = _nextIndex(
      await _command(tag, [0x00, 0x4A, 0x09, 0x01, 0x02, ..._be16(chunks.length), ..._zeros(21), ...token]),
    );
    var repeats = 0;
    while (next <= chunks.length) {
      if (next < 1) throw ProtocolException('The display asked for packet $next');
      final index = next;
      next = _nextIndex(await _command(tag, [..._dataHeader(index), ...chunks[index - 1], 0]));
      repeats = next == index ? repeats + 1 : 0;
      if (repeats >= _maxRepeats - 1) throw ProtocolException('The display keeps asking for packet $index');
      onProgress((next - 1).clamp(0, chunks.length) / chunks.length);
    }
    if (_versionNumber(info.rawReply) > 500) {
      await _command(tag, [..._dataHeader(chunks.length + 1), ..._zeros(182)]);
    }
    onRefreshing();
    await _delay(_beforeRefresh);
    await tag.setTimeout(_refreshTimeout);
    await _refresh(tag, token);
  }

  Future<void> _refresh(TagConnection tag, Uint8List token) async {
    final request = [0x00, 0x4A, 0x05, ..._zeros(25), ...token];
    for (var poll = 0; poll < _maxPolls; poll++) {
      final reply = await _command(tag, request);
      if (reply.length > 5 && reply[2] == 9 && reply[3] == 3) {
        if (reply[5] != 0) throw const RefreshFailedException();
        return;
      }
      await _delay(_pollInterval);
    }
    throw const RefreshFailedException();
  }

  /// Wraps [payload] in the device's APDU and drops the reply's first two bytes.
  Future<Uint8List> _command(TagConnection tag, List<int> payload) async {
    final reply = await tag.transceive(Uint8List.fromList([0x00, 0x4A, 0x00, 0x00, payload.length, ...payload]));
    return reply.length < 2 ? Uint8List(0) : reply.sublist(2);
  }

  Uint8List _zeros(int length) => Uint8List(length);

  List<int> _be16(int value) => [(value >> 8) & 0xFF, value & 0xFF];

  int _readBe16(Uint8List bytes, int at) => (bytes[at] << 8) | bytes[at + 1];

  List<int> _dataHeader(int index) => [0x00, 0x4A, 0x09, 0x02, ..._be16(index)];

  int _nextIndex(Uint8List reply) {
    if (reply.length < 8) throw const ProtocolException('The display rejected the transfer');
    return _readBe16(reply, 6);
  }

  /// [length] bytes of version text from the HELLO2 reply; non-ASCII bytes become U+FFFD.
  String _ascii(Uint8List hello, int length) =>
      String.fromCharCodes(hello.sublist(6, 6 + length).map((byte) => byte < 0x80 ? byte : 0xFFFD));

  /// Trims spaces and control characters, NUL included, which [String.trim] keeps.
  String _trimControls(String text) => text.replaceAll(RegExp(r'^[\x00-\x20]+|[\x00-\x20]+$'), '');

  /// Firmware number from the version text, or 0 when there is none.
  int _versionNumber(Uint8List hello) {
    String lastSegment(int length) => _ascii(hello, length).replaceAll(RegExp(r'[V\x00-\x20]'), '').split('-').last;

    final long = lastSegment(14);
    final segment = RegExp(r'^[0-9]*$').hasMatch(long) ? long : lastSegment(12);
    // Not int.tryParse alone: it also reads hex, and numbers too big for the Kotlin app's Int.
    if (!RegExp(r'^\+?[0-9]+$').hasMatch(segment)) return 0;
    final number = int.tryParse(segment) ?? 0;
    return number > 0x7FFFFFFF ? 0 : number;
  }
}
