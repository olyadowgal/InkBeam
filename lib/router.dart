import 'package:go_router/go_router.dart';
import 'package:inkbeam/features/camera/view/camera_page.dart';
import 'package:inkbeam/features/upload/view/upload_page.dart';

abstract final class Routes {
  static const upload = '/';
  static const camera = '/camera';
}

GoRouter createRouter() => GoRouter(
  routes: [
    GoRoute(path: Routes.upload, builder: (_, _) => const UploadPage()),
    GoRoute(path: Routes.camera, builder: (_, _) => const CameraPage()),
  ],
);
