import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:inkbeam/data/nfc/nfc_service.dart';
import 'package:inkbeam/domain/devices/exceptions.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const methods = MethodChannel('io.github.olyadowgal.inkbeam/nfc');
  const events = EventChannel('io.github.olyadowgal.inkbeam/nfc_events');

  late List<MethodCall> calls;
  late List<Object?> nativeEvents;
  Object? reply;
  String? errorCode;

  setUp(() {
    calls = [];
    reply = null;
    errorCode = null;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(methods, (call) async {
      calls.add(call);
      if (errorCode case final code?) throw PlatformException(code: code);
      return reply;
    });
  });

  setUp(() {
    nativeEvents = [];
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockStreamHandler(
      events,
      MockStreamHandler.inline(
        onListen: (_, sink) {
          nativeEvents.forEach(sink.success);
          sink.endOfStream();
        },
      ),
    );
  });

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
      ..setMockMethodCallHandler(methods, null)
      ..setMockStreamHandler(events, null);
  });

  Future<NfcTag> discover([int tagId = 7]) async {
    nativeEvents = [
      {'type': 'tag', 'tagId': tagId},
    ];
    final event = await NfcService().events.first;
    return switch (event) {
      TagDiscovered(:final tag) => tag,
      _ => fail('Expected TagDiscovered, got $event'),
    };
  }

  group('`availability`', () {
    for (final (name, value) in [
      ('unsupported', NfcAvailability.unsupported),
      ('off', NfcAvailability.off),
      ('on', NfcAvailability.on),
    ]) {
      test('maps $name', () async {
        reply = name;

        expect(await NfcService().availability(), value);
        expect(calls.single.method, 'state');
      });
    }
  });

  group('`events`', () {
    test('maps each event map and skips unknown ones', () async {
      nativeEvents = [
        {'type': 'tag', 'tagId': 1},
        {'type': 'availability', 'value': 'off'},
        {'type': 'something else'},
        {'type': 'availability', 'value': 'on'},
        {'type': 'notIsoDep'},
      ];

      expect(
        await NfcService().events.toList(),
        [
          isA<TagDiscovered>(),
          isA<AvailabilityChanged>().having((e) => e.value, 'value', NfcAvailability.off),
          isA<AvailabilityChanged>().having((e) => e.value, 'value', NfcAvailability.on),
          isA<NotIsoDepDiscovered>(),
        ],
      );
    });

    test('is one broadcast stream', () {
      final service = NfcService();

      expect(service.events, same(service.events));
      expect(service.events.isBroadcast, isTrue);
    });
  });

  group('`setKeepScreenOn`', () {
    test('passes the flag', () async {
      await NfcService().setKeepScreenOn(true);

      expect(calls.single.method, 'keepScreenOn');
      expect(calls.single.arguments, {'on': true});
    });
  });

  group('`NfcTag.transceive`', () {
    test('passes `tagId` and bytes and returns the reply', () async {
      final tag = await discover(7);
      reply = Uint8List.fromList([0x90, 0x00]);

      final result = await tag.transceive(Uint8List.fromList([1, 2, 3]));

      expect(result, [0x90, 0x00]);
      expect(calls.single.method, 'transceive');
      expect(calls.single.arguments, {
        'tagId': 7,
        'apdu': [1, 2, 3],
      });
    });

    for (final code in ['tag_lost', 'no_tag']) {
      test('turns $code into `TagLostException`', () async {
        final tag = await discover();
        errorCode = code;

        await expectLater(tag.transceive(Uint8List(0)), throwsA(isA<TagLostException>()));
      });
    }

    test('rethrows other errors', () async {
      final tag = await discover();
      errorCode = 'boom';

      await expectLater(tag.transceive(Uint8List(0)), throwsA(isA<PlatformException>()));
    });
  });

  group('`NfcTag.setTimeout`', () {
    test('passes `tagId` and milliseconds', () async {
      final tag = await discover(3);

      await tag.setTimeout(const Duration(seconds: 30));

      expect(calls.single.method, 'setTimeout');
      expect(calls.single.arguments, {'tagId': 3, 'milliseconds': 30000});
    });

    for (final code in ['tag_lost', 'no_tag']) {
      test('turns $code into `TagLostException`', () async {
        final tag = await discover();
        errorCode = code;

        await expectLater(tag.setTimeout(Duration.zero), throwsA(isA<TagLostException>()));
      });
    }
  });

  group('`NfcTag.close`', () {
    test('passes `tagId`', () async {
      final tag = await discover(4);

      await tag.close();

      expect(calls.single.method, 'close');
      expect(calls.single.arguments, {'tagId': 4});
    });

    for (final code in ['tag_lost', 'no_tag']) {
      test('ignores a tag that is already gone ($code)', () async {
        final tag = await discover();
        errorCode = code;

        await expectLater(tag.close(), completes);
      });
    }

    test('rethrows other errors', () async {
      final tag = await discover();
      errorCode = 'boom';

      await expectLater(tag.close(), throwsA(isA<PlatformException>()));
    });
  });
}
