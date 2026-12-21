part of 'camera_cubit.dart';

enum CameraStatus { starting, ready, capturing, denied, unavailable }

final class CameraState extends Equatable with WithSideEffects<CameraState, CameraSideEffect> {
  final CameraStatus status;

  /// Whether the camera facing the user is chosen.
  final bool front;

  @override
  final List<CameraSideEffect> sideEffects;

  const CameraState({this.status = CameraStatus.starting, this.front = false, this.sideEffects = const []});

  @override
  List<Object?> get props => [status, front, sideEffects];

  CameraState copyWith({CameraStatus? status, bool? front, List<CameraSideEffect>? sideEffects}) => CameraState(
    status: status ?? this.status,
    front: front ?? this.front,
    sideEffects: sideEffects ?? this.sideEffects,
  );

  @override
  CameraState withSideEffects(List<CameraSideEffect> sideEffects) => copyWith(sideEffects: sideEffects);
}
