import 'package:flutter_test/flutter_test.dart';
import 'package:inkbeam/domain/devices/exceptions.dart';
import 'package:inkbeam/domain/devices/quad_color/quad_color_driver.dart';
import 'package:inkbeam/domain/models/screen_size.dart';

import 'fake_tag.dart';

void main() {
  final driver = QuadColorDriver(delay: (_) async {});

  FakeTag fakeDevice(String version) => FakeTag((i, _) => i == 0 ? reply() : helloReply(version: version));

  Matcher unsupported({required bool otherVariant}) => throwsA(
    isA<UnsupportedTagException>().having((e) => e.otherVariant, 'otherVariant', otherVariant),
  );

  group('`probe`', () {
    test('sends HELLO1 then HELLO2', () async {
      final tag = fakeDevice('V1.0-100');

      await driver.probe(tag);

      expect(tag.sent, [
        [...hex('004A000020 0000000001'), ...List.filled(27, 0)],
        [...hex('004A000020 004A01'), ...List.filled(29, 0)],
      ]);
    });

    // The display has no battery: it needs 600 ms to power up before talking.
    test('waits for the chip to power up', () async {
      var waited = Duration.zero;
      Duration? waitedAtFirstCommand;
      final tag = FakeTag((i, _) {
        waitedAtFirstCommand ??= waited;
        return i == 0 ? reply() : helloReply();
      });

      await QuadColorDriver(delay: (d) async => waited += d).probe(tag);

      expect(waitedAtFirstCommand, const Duration(milliseconds: 600));
    });

    test('reads size, token and raw reply', () async {
      final info = await driver.probe(fakeDevice('V1.0-100'));

      expect(info.size, const ScreenSize(240, 416));
      expect(info.token, hex('01020304'));
      expect(info.rawReply, helloReply().sublist(2));
    });

    test('reads the version text, trimming spaces and control bytes', () async {
      expect((await driver.probe(fakeDevice(' SN3G-31-V103 '))).version, 'SN3G-31-V103');
    });

    test('rejects the other variant after one command', () async {
      final tag = FakeTag((_, _) => reply({2: 0x26, 3: 0x52}));

      await expectLater(driver.probe(tag), unsupported(otherVariant: true));
      expect(tag.sent, hasLength(1));
    });

    test('rejects a short first reply', () async {
      final tag = FakeTag((_, _) => hex('6A82'));

      await expectLater(driver.probe(tag), unsupported(otherVariant: false));
      expect(tag.sent, hasLength(1));
    });

    test('rejects an empty first reply', () async {
      await expectLater(driver.probe(FakeTag((_, _) => hex(''))), unsupported(otherVariant: false));
    });

    test('rejects a short second reply', () async {
      final tag = FakeTag((i, _) => i == 0 ? reply() : reply(const {}, 24));

      await expectLater(driver.probe(tag), unsupported(otherVariant: false));
    });
  });
}
