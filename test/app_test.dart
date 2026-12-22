import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:inkbeam/app_theme.dart';
import 'package:inkbeam/data/settings_repository.dart';
import 'package:inkbeam/features/upload/view/upload_view.dart';
import 'package:inkbeam/main.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  const methods = MethodChannel('io.github.olyadowgal.inkbeam/nfc');
  const events = EventChannel('io.github.olyadowgal.inkbeam/nfc_events');

  setUp(() => SharedPreferences.setMockInitialValues({}));

  for (final (brightness, theme) in [(Brightness.light, lightTheme), (Brightness.dark, darkTheme)]) {
    testWidgets('starts on the upload screen with the ${brightness.name} theme of the phone', (tester) async {
      final messenger = tester.binding.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(methods, (call) async => call.method == 'state' ? 'on' : null);
      messenger.setMockStreamHandler(events, MockStreamHandler.inline(onListen: (_, _) {}));
      addTearDown(() {
        messenger.setMockMethodCallHandler(methods, null);
        messenger.setMockStreamHandler(events, null);
      });
      tester.platformDispatcher.platformBrightnessTestValue = brightness;
      addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
      final settings = SettingsRepository(await SharedPreferences.getInstance());

      await tester.pumpWidget(InkBeamApp(settings: settings));
      await tester.pumpAndSettle();

      expect(find.byType(UploadView), findsOneWidget);
      expect(find.text('InkBeam'), findsOneWidget);
      expect(find.text('Hold the display to the back of your phone'), findsOneWidget);
      expect(Theme.of(tester.element(find.byType(UploadView))).colorScheme.surface, theme.colorScheme.surface);
    });
  }
}
