import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../cubit/upload_cubit.dart';
import 'upload_view.dart';

class UploadPage extends StatelessWidget {
  const UploadPage({super.key});

  @override
  Widget build(BuildContext context) => BlocProvider(
    create: (context) {
      final cubit = UploadCubit(
        nfc: context.read(),
        driver: context.read(),
        photos: context.read(),
        settings: context.read(),
      );
      unawaited(cubit.onScreenOpened());
      return cubit;
    },
    child: const UploadView(),
  );
}
