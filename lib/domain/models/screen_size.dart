import 'package:equatable/equatable.dart';

class ScreenSize extends Equatable {
  final int width;
  final int height;

  const ScreenSize(this.width, this.height);

  @override
  List<Object?> get props => [width, height];

  ScreenSize copyWith({int? width, int? height}) => ScreenSize(width ?? this.width, height ?? this.height);
}
