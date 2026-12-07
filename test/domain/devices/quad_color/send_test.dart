import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:inkbeam/domain/devices/exceptions.dart';
import 'package:inkbeam/domain/devices/quad_color/chunker.dart';
import 'package:inkbeam/domain/devices/quad_color/quad_color_driver.dart';
import 'package:inkbeam/domain/models/ink_color.dart';
import 'package:inkbeam/domain/models/screen_size.dart';

import 'fake_tag.dart';

void main() {
  final image = Uint8List(200)..fillRange(0, 200, 1);
  final token = hex('01020304');

  int be16(Uint8List bytes, int at) => (bytes[at] << 8) | bytes[at + 1];

  /// Behaves like the display: asks for the packet after the last one received.
  FakeTag fakeDevice({
    String version = 'V1.0-100',
    Uint8List? refresh,
    int Function(int received, int seen)? nextAfter,
  }) {
    var dataSeen = 0;
    return FakeTag((i, apdu) {
      final p = apdu.sublist(5);
      if (i == 0) return reply();
      if (i == 1) return helloReply(version: version);
      if (p[2] == 9 && p[3] == 1) return reply({7: 1});
      if (p[2] == 9 && p[3] == 2) {
        final received = be16(p, 4);
        dataSeen++;
        return reply({7: nextAfter?.call(received, dataSeen) ?? received + 1});
      }
      if (p[2] == 5) return refresh ?? reply({2: 9, 3: 3});
      return reply();
    });
  }

  Future<void> send(
    FakeTag tag, {
    Uint8List? data,
    List<double>? progress,
    void Function()? onRefreshing,
    Future<void> Function(Duration)? delay,
  }) => QuadColorDriver(delay: delay ?? (_) async {}).send(
    tag,
    data ?? image,
    onProgress: (value) => progress?.add(value),
    onRefreshing: onRefreshing ?? () {},
  );

  List<Uint8List> payloads(FakeTag tag) => [for (final apdu in tag.sent) apdu.sublist(5)];

  List<int> dataIndexes(FakeTag tag) => [
    for (final p in payloads(tag))
      if (p[2] == 9 && p[3] == 2) be16(p, 4),
  ];

  int refreshPolls(FakeTag tag) => payloads(tag).where((p) => p[2] == 5).length;

  group('`encode`', () {
    test('packs pixels', () {
      const pixels = [InkColor.black, InkColor.white, InkColor.yellow, InkColor.red];

      expect(QuadColorDriver().encode(pixels, const ScreenSize(4, 1)), hex('1B'));
    });
  });

  group('`send`', () {
    test('sends exactly these APDUs, in this order', () async {
      final tag = fakeDevice();

      await send(tag);

      final chunks = chunkImage(image);
      expect(tag.sent, [
        [...hex('004A000020 0000000001'), ...List.filled(27, 0)],
        [...hex('004A000020 004A01'), ...List.filled(29, 0)],
        [...hex('004A000020 004A090000FF'), ...List.filled(22, 0), ...token],
        [...hex('004A000020 004A090102 0002'), ...List.filled(21, 0), ...token],
        [...hex('004A0000BC 004A0902 0001'), ...chunks[0], 0],
        [...hex('004A0000BC 004A0902 0002'), ...chunks[1], 0],
        [...hex('004A000020 004A05'), ...List.filled(25, 0), ...token],
      ]);
    });

    test('sends a full last packet one byte shorter', () async {
      final tag = fakeDevice();

      await send(tag, data: Uint8List(360)..fillRange(0, 360, 1));

      expect(tag.sent[5], [...hex('004A0000BB 004A0902 0002'), ...List.filled(181, 0)]);
    });

    test('follows the index the tag asks for', () async {
      final tag = fakeDevice(nextAfter: (received, seen) => seen == 1 ? 1 : received + 1);

      await send(tag);

      expect(dataIndexes(tag), [1, 1, 2]);
    });

    test('sends a tail packet when the firmware is above 500', () async {
      final above = fakeDevice(version: 'V1.0-501');
      await send(above);

      expect(dataIndexes(above), [1, 2, 3]);
      expect(above.sent[6], [...hex('004A0000BC 004A0902 0003'), ...List.filled(182, 0)]);

      final at = fakeDevice(version: 'V1.0-500');
      await send(at);

      expect(dataIndexes(at), [1, 2]);
    });

    // Version text as the Kotlin app reads it: 14 bytes, or 12 when the last segment is not a number.
    for (final (version, tail) in [
      ('SN3G-31-V103', false),
      ('SN3G-31-V603', true),
      ('SN3G-31-V603AB', true),
      ('SN3G-31-V6 03', true),
      ('V1.0-0x300', false),
      ('V-99999999999', false),
      ('SN3G-V999-', false),
      ('', false),
    ]) {
      test('${tail ? 'sends a' : 'sends no'} tail packet for version "$version"', () async {
        final tag = fakeDevice(version: version);

        await send(tag);

        expect(dataIndexes(tag), tail ? [1, 2, 3] : [1, 2]);
      });
    }

    test('reports progress up to one', () async {
      final progress = <double>[];

      await send(fakeDevice(), progress: progress);

      expect(progress, [0.5, 1.0]);
    });

    test('announces the refresh after the data and before refreshing', () async {
      final tag = fakeDevice();
      final seen = <(int, int)>[];

      await send(tag, onRefreshing: () => seen.add((dataIndexes(tag).length, refreshPolls(tag))));

      expect(seen, [(2, 0)]);
    });

    test('pauses 100 ms, then raises the timeout to 30 s, then polls every 150 ms', () async {
      final events = <String>[];
      var polls = 0;
      final inner = fakeDevice();
      final tag = FakeTag((i, apdu) {
        if (apdu[7] != 5) return inner.respond(i, apdu);
        events.add('poll');
        return ++polls < 3 ? reply() : reply({2: 9, 3: 3});
      })..onSetTimeout = (timeout) => events.add('timeout ${timeout.inSeconds}');

      await send(
        tag,
        onRefreshing: () => events.add('refreshing'),
        delay: (d) async => events.add('wait ${d.inMilliseconds}'),
      );

      expect(events, [
        'wait 600',
        'refreshing',
        'wait 100',
        'timeout 30',
        'poll',
        'wait 150',
        'poll',
        'wait 150',
        'poll',
      ]);
    });

    test('gives up when the tag keeps asking for the same packet', () async {
      final tag = fakeDevice(nextAfter: (_, _) => 1);

      await expectLater(send(tag), throwsA(isA<ProtocolException>()));
      expect(dataIndexes(tag), [1, 1, 1, 1]);
    });

    test('gives up when the tag asks for packet zero', () async {
      final tag = fakeDevice(nextAfter: (_, _) => 0);

      await expectLater(send(tag), throwsA(isA<ProtocolException>()));
      expect(dataIndexes(tag), [1]);
    });

    test('gives up when the transfer is rejected', () async {
      final tag = FakeTag((i, _) => i == 1 ? helloReply() : reply(const {}, i < 3 ? 32 : 7));

      await expectLater(send(tag), throwsA(isA<ProtocolException>()));
      expect(tag.sent, hasLength(4));
    });

    test('fails when the screen reports a failed refresh', () async {
      final tag = fakeDevice(refresh: reply({2: 9, 3: 3, 5: 1}));

      await expectLater(send(tag), throwsA(isA<RefreshFailedException>()));
      expect(refreshPolls(tag), 1);
    });

    test('gives up after 200 refresh polls', () async {
      final tag = fakeDevice(refresh: reply());

      await expectLater(send(tag), throwsA(isA<RefreshFailedException>()));
      expect(refreshPolls(tag), 200);
    });

    test('rethrows a lost tag unchanged at the init command, the first after the probe', () async {
      const lost = TagLostException();
      final inner = fakeDevice();
      final tag = FakeTag((i, apdu) => i == 2 ? throw lost : inner.respond(i, apdu));

      await expectLater(send(tag), throwsA(same(lost)));
      expect(tag.sent, hasLength(3));
      expect(payloads(tag).last.sublist(0, 6), hex('004A090000FF'));
    });

    test('rethrows a lost tag unchanged, mid-data', () async {
      const lost = TagLostException();
      final inner = fakeDevice();
      final tag = FakeTag((i, apdu) => i == 5 ? throw lost : inner.respond(i, apdu));

      await expectLater(send(tag), throwsA(same(lost)));
      expect(tag.sent, hasLength(6));

      final again = fakeDevice();
      await send(again);

      expect(payloads(again).first, [...hex('0000000001'), ...List.filled(27, 0)]);
    });
  });
}
