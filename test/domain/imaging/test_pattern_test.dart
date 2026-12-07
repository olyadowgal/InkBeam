import 'package:flutter_test/flutter_test.dart';
import 'package:inkbeam/domain/imaging/test_pattern.dart';
import 'package:inkbeam/domain/models/ink_color.dart';
import 'package:inkbeam/domain/models/screen_size.dart';

void main() {
  group('`testStripes`', () {
    test('is asymmetric', () {
      const w = 24;
      const h = 40;

      final pixels = testStripes(const ScreenSize(w, h));

      final rows = [for (var y = 0; y < h; y++) pixels.sublist(y * w, (y + 1) * w)];
      expect(pixels, isNot([for (final row in rows) ...row.reversed]));
      expect(pixels, isNot([for (final row in rows.reversed) ...row]));
      expect(rows[0][0], InkColor.black);
      expect(rows[h - 1][0], InkColor.red);
      expect(rows[h ~/ 4][w - 1], InkColor.black);
      expect(rows[h ~/ 4][0], InkColor.white);
    });
  });
}
