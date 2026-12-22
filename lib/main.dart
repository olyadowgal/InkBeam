import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker_android/image_picker_android.dart';
import 'package:image_picker_platform_interface/image_picker_platform_interface.dart';
import 'package:inkbeam/app_theme.dart';
import 'package:inkbeam/data/camera_repository.dart';
import 'package:inkbeam/data/nfc/nfc_service.dart';
import 'package:inkbeam/data/photo_repository.dart';
import 'package:inkbeam/data/settings_repository.dart';
import 'package:inkbeam/domain/devices/eink_driver.dart';
import 'package:inkbeam/domain/devices/quad_color/quad_color_driver.dart';
import 'package:inkbeam/router.dart';
import 'package:shared_preferences/shared_preferences.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // The system photo picker needs no storage permission; the plugin falls back where a phone lacks it.
  if (ImagePickerPlatform.instance case final ImagePickerAndroid picker) picker.useAndroidPhotoPicker = true;
  final settings = SettingsRepository(await SharedPreferences.getInstance());
  runApp(InkBeamApp(settings: settings));
}

class InkBeamApp extends StatefulWidget {
  const InkBeamApp({required this.settings, super.key});

  final SettingsRepository settings;

  @override
  State<InkBeamApp> createState() => _InkBeamAppState();
}

class _InkBeamAppState extends State<InkBeamApp> {
  final GoRouter _router = createRouter();

  @override
  void dispose() {
    _router.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => MultiRepositoryProvider(
    providers: [
      RepositoryProvider(create: (_) => NfcService()),
      RepositoryProvider<EinkDriver>(create: (_) => QuadColorDriver()),
      RepositoryProvider(create: (_) => PhotoRepository()),
      RepositoryProvider(create: (_) => CameraRepository()),
      RepositoryProvider.value(value: widget.settings),
    ],
    child: MaterialApp.router(title: 'InkBeam', theme: lightTheme, darkTheme: darkTheme, routerConfig: _router),
  );
}
