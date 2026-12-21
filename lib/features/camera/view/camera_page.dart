import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../cubit/camera_cubit.dart';
import 'camera_view.dart';

/// Takes one photo. Pops with a `CapturedPhoto`, or with null when left without a shot.
class CameraPage extends StatelessWidget {
  const CameraPage({super.key});

  @override
  Widget build(BuildContext context) => BlocProvider(
    create: (context) {
      final cubit = CameraCubit(camera: context.read());
      unawaited(cubit.onStarted());
      return cubit;
    },
    child: const CameraView(),
  );
}
