import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:inkbeam/arch/bloc_side_effect_handler.dart';
import 'package:inkbeam/data/camera_repository.dart';

import '../cubit/camera_cubit.dart';

part '../resources/camera_strings.dart';
part '../widgets/camera_message.dart';

class CameraView extends StatefulWidget {
  const CameraView({super.key});

  @override
  State<CameraView> createState() => _CameraViewState();
}

class _CameraViewState extends State<CameraView> {
  late final AppLifecycleListener _lifecycle;

  /// The Android activity is portrait in the manifest; elsewhere the screen is held upright here, so the
  /// viewfinder matches the photo.
  final bool _holdsUpright = defaultTargetPlatform == TargetPlatform.iOS;

  @override
  void initState() {
    super.initState();
    // Only hidden and paused: the permission question merely makes the app inactive.
    _lifecycle = AppLifecycleListener(
      onHide: () => context.read<CameraCubit>().onAppPaused(),
      onResume: () => unawaited(context.read<CameraCubit>().onAppResumed()),
    );
    if (_holdsUpright) unawaited(SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]));
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    // Empty gives the orientations back to the platform's settings.
    if (_holdsUpright) unawaited(SystemChrome.setPreferredOrientations([]));
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    body: BlocSideEffectHandler<CameraCubit, CameraState, CameraSideEffect>(
      listener: (context, sideEffect) {
        switch (sideEffect) {
          case PhotoTaken(:final photo):
            // Closed or backed out of while the shot was on its way: popping now would leave the screen below.
            if (ModalRoute.of(context)?.isCurrent ?? false) {
              Navigator.of(context).pop(photo);
            } else {
              unawaited(context.read<CameraCubit>().onPhotoDiscarded(photo));
            }
        }
      },
      child: SafeArea(
        child: BlocBuilder<CameraCubit, CameraState>(
          builder: (context, state) {
            final cubit = context.read<CameraCubit>();
            final canSwitch = state.status == CameraStatus.ready || state.status == CameraStatus.unavailable;
            return Column(
              children: [
                Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: IconButton(
                    tooltip: _Strings.close,
                    icon: const Icon(Icons.close),
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                ),
                Expanded(
                  child: Center(
                    child: AspectRatio(
                      aspectRatio: 1,
                      child: switch (state.status) {
                        CameraStatus.starting => const Center(child: CircularProgressIndicator()),
                        // The centre of the picture, as the photo is cropped later.
                        CameraStatus.ready || CameraStatus.capturing => ClipRect(
                          child: FittedBox(fit: BoxFit.cover, child: context.read<CameraRepository>().preview()),
                        ),
                        CameraStatus.denied => const _Message(_Strings.denied),
                        CameraStatus.unavailable => const _Message(_Strings.unavailable),
                      },
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.all(16),
                  child: Row(
                    children: [
                      const Spacer(),
                      IconButton.filled(
                        tooltip: _Strings.takePhoto,
                        iconSize: 48,
                        icon: const Icon(Icons.photo_camera),
                        onPressed: state.status == CameraStatus.ready ? () => unawaited(cubit.onShutterTapped()) : null,
                      ),
                      Expanded(
                        child: Center(
                          child: IconButton(
                            tooltip: _Strings.switchCamera,
                            icon: const Icon(Icons.cameraswitch),
                            onPressed: canSwitch ? () => unawaited(cubit.onSwitchTapped()) : null,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            );
          },
        ),
      ),
    ),
  );
}
