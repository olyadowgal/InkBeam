part of 'upload_cubit.dart';

sealed class UploadSideEffect extends Equatable implements SideEffect {
  const UploadSideEffect();

  @override
  List<Object?> get props => [];
}

/// The chosen photo could not be opened.
final class ShowPhotoError extends UploadSideEffect {
  const ShowPhotoError();
}

/// No app on this phone can choose photos.
final class ShowNoPhotoPicker extends UploadSideEffect {
  const ShowNoPhotoPicker();
}
