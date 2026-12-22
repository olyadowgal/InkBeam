import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:inkbeam/arch/bloc_side_effect_handler.dart';
import 'package:inkbeam/domain/models/captured_photo.dart';
import 'package:inkbeam/domain/models/look.dart';
import 'package:inkbeam/router.dart';
import 'package:inkbeam/widgets/app_logo.dart';

import '../cubit/upload_cubit.dart';
import '../widgets/crop_view.dart';

part '../resources/upload_strings.dart';
part '../widgets/app_header.dart';
part '../widgets/filter_controls.dart';
part '../widgets/filter_slider.dart';

class UploadView extends StatelessWidget {
  const UploadView({super.key});

  @override
  Widget build(BuildContext context) => Scaffold(
    body: BlocSideEffectHandler<UploadCubit, UploadState, UploadSideEffect>(
      listener: (context, sideEffect) => ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            switch (sideEffect) {
              ShowPhotoError() => _Strings.photoError,
              ShowNoPhotoPicker() => _Strings.noPhotoPicker,
            },
          ),
        ),
      ),
      child: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: BlocBuilder<UploadCubit, UploadState>(
            builder: (context, state) {
              final cubit = context.read<UploadCubit>();
              // A short screen has no room for the header next to the picture.
              final showHeader = MediaQuery.sizeOf(context).height >= 600;
              return Column(
                children: [
                  if (showHeader) ...[
                    _AppHeader(
                      sendTestPattern: state.sendTestPattern,
                      onTestPatternToggled: cubit.onTestPatternToggled,
                    ),
                    const SizedBox(height: 12),
                  ],
                  Wrap(
                    alignment: WrapAlignment.center,
                    spacing: 8,
                    children: [
                      FilledButton(
                        onPressed: () => unawaited(cubit.onChoosePhotoTapped()),
                        child: const Text(_Strings.choosePhoto),
                      ),
                      FilledButton(
                        onPressed: () => unawaited(_takePhoto(context)),
                        child: const Text(_Strings.takePhoto),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Expanded(
                    child: CropView(
                      photo: state.photo,
                      preview: state.preview,
                      size: state.size,
                      onFramingStarted: cubit.onFramingStarted,
                      onFramed: (argb, size) => unawaited(cubit.onFramed(argb, size)),
                    ),
                  ),
                  _FilterControls(
                    state: state,
                    onLookSelected: cubit.onLookSelected,
                    onSliderStarted: cubit.onSliderStarted,
                    onBrightnessChanged: cubit.onBrightnessChanged,
                    onContrastChanged: cubit.onContrastChanged,
                    onSliderReleased: cubit.onSliderReleased,
                  ),
                  const SizedBox(height: 8),
                  SelectableText(_Strings.status(state), textAlign: TextAlign.center),
                  const SizedBox(height: 8),
                  // The refresh reports no progress.
                  LinearProgressIndicator(value: state.status == UploadStatus.refreshing ? null : state.progress),
                ],
              );
            },
          ),
        ),
      ),
    ),
  );

  /// The cubit hears of the camera closing however it is left, even if it never opened; otherwise it would
  /// keep ignoring tags.
  Future<void> _takePhoto(BuildContext context) async {
    final cubit = context.read<UploadCubit>();
    if (!cubit.onCameraOpened()) return;
    CapturedPhoto? photo;
    try {
      photo = await context.push<CapturedPhoto>(Routes.camera);
    } on Object catch (e) {
      debugPrint('Could not open the camera screen: $e');
    } finally {
      await cubit.onCameraClosed(photo);
    }
  }
}
