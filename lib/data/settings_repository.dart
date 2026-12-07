import 'package:inkbeam/domain/models/screen_size.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Remembers the screen size of the last device seen, so the crop has the right shape before the next tap.
class SettingsRepository {
  static const _width = 'width';
  static const _height = 'height';
  static const _defaultSide = 400;

  final SharedPreferences _prefs;

  const SettingsRepository(this._prefs);

  ScreenSize screenSize() => ScreenSize(_prefs.getInt(_width) ?? _defaultSide, _prefs.getInt(_height) ?? _defaultSide);

  Future<void> saveScreenSize(ScreenSize size) async {
    await _prefs.setInt(_width, size.width);
    await _prefs.setInt(_height, size.height);
  }
}
