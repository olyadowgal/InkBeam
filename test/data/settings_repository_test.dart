import 'package:flutter_test/flutter_test.dart';
import 'package:inkbeam/data/settings_repository.dart';
import 'package:inkbeam/domain/models/screen_size.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  Future<SettingsRepository> build(Map<String, Object> values) async {
    SharedPreferences.setMockInitialValues(values);
    return SettingsRepository(await SharedPreferences.getInstance());
  }

  group('`screenSize`', () {
    test('is 400 x 400 before any device was seen', () async {
      expect((await build({})).screenSize(), const ScreenSize(400, 400));
    });

    test('reads the saved size', () async {
      expect((await build({'width': 296, 'height': 128})).screenSize(), const ScreenSize(296, 128));
    });
  });

  group('`saveScreenSize`', () {
    test('is read back, also by a new repository', () async {
      final repository = await build({});
      await repository.saveScreenSize(const ScreenSize(296, 128));
      expect(repository.screenSize(), const ScreenSize(296, 128));
      expect(SettingsRepository(await SharedPreferences.getInstance()).screenSize(), const ScreenSize(296, 128));
    });
  });
}
