import 'package:inkbeam/domain/models/ink_color.dart';
import 'package:inkbeam/domain/models/screen_size.dart';

/// Bands black, white, yellow, red from the top, with a black square top-right of the white one.
List<InkColor> testStripes(ScreenSize size) {
  final ScreenSize(:width, :height) = size;
  final square = width ~/ 6;
  final bandTop = (height + 3) ~/ 4;
  return List.generate(width * height, (i) {
    final x = i % width;
    final y = i ~/ width;
    final band = y * 4 ~/ height;
    return band == 1 && x >= width - square && y < bandTop + square ? InkColor.black : InkColor.values[band];
  });
}
