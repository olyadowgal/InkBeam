part of 'camera_cubit.dart';

sealed class CameraSideEffect extends Equatable implements SideEffect {
  const CameraSideEffect();

  @override
  List<Object?> get props => [];
}

/// The shot is ready; the screen closes with it.
final class PhotoTaken extends CameraSideEffect {
  final CapturedPhoto photo;

  const PhotoTaken(this.photo);

  @override
  List<Object?> get props => [photo];
}
