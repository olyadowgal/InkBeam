import 'package:equatable/equatable.dart';

/// A photo taken in the app, still in its file.
class CapturedPhoto extends Equatable {
  final String path;

  /// Whether the photo must be flipped horizontally to look as it did in the viewfinder.
  final bool mirrored;

  const CapturedPhoto(this.path, {required this.mirrored});

  @override
  List<Object?> get props => [path, mirrored];

  CapturedPhoto copyWith({String? path, bool? mirrored}) =>
      CapturedPhoto(path ?? this.path, mirrored: mirrored ?? this.mirrored);
}
