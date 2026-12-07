import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:inkbeam/arch/bloc_side_effect_handler.dart';

import '../cubit/upload_cubit.dart';
import '../widgets/crop_view.dart';

part '../resources/upload_strings.dart';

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
              return Column(
                children: [
                  FilledButton(
                    onPressed: () => unawaited(cubit.onChoosePhotoTapped()),
                    child: const Text(_Strings.choosePhoto),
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
                  const SizedBox(height: 8),
                  SelectableText(_Strings.status(state), textAlign: TextAlign.center),
                  const SizedBox(height: 8),
                  // The refresh reports no progress.
                  LinearProgressIndicator(value: state.status == UploadStatus.refreshing ? null : state.progress),
                  if (kDebugMode)
                    CheckboxListTile(
                      title: const Text(_Strings.sendTestPattern),
                      value: state.sendTestPattern,
                      onChanged: (on) => cubit.onTestPatternToggled(on ?? false),
                      controlAffinity: ListTileControlAffinity.leading,
                    ),
                ],
              );
            },
          ),
        ),
      ),
    ),
  );
}
