import 'package:flutter_test/flutter_test.dart';
import 'package:inkbeam/domain/imaging/crop_math.dart';

void main() {
  group('`clampCrop`', () {
    test('never leaves an empty edge', () {
      expect(clampCrop(10, 500, 300), 0);
      expect(clampCrop(-400, 500, 300), -200);
      expect(clampCrop(-50, 500, 300), -50);
    });

    test('tolerates rounding below the view size', () {
      expect(clampCrop(0, 299.999, 300), closeTo(0, 0.01));
    });
  });
}
