import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:inkbeam/features/upload/widgets/crop_transform.dart';

const _view = Size(100, 100);

/// Twice as wide as the view once it covers it.
CropTransform _wide() => CropTransform.cover(photo: const Size(400, 200), view: _view);

void _expectCovering(CropTransform transform) {
  final rect = transform.photoRect;
  expect(rect.left, lessThanOrEqualTo(0));
  expect(rect.top, lessThanOrEqualTo(0));
  expect(rect.right, greaterThanOrEqualTo(_view.width));
  expect(rect.bottom, greaterThanOrEqualTo(_view.height));
}

void main() {
  group('`cover`', () {
    test('starts centred and covering', () {
      expect(_wide().zoom, 1);
      expect(_wide().photoRect, const Rect.fromLTWH(-50, 0, 200, 100));
    });
  });

  group('`pan`', () {
    test('moves the photo', () {
      expect(_wide().pan(const Offset(10, 0)).offset, const Offset(-40, 0));
    });

    test('never exposes an empty edge', () {
      expect(_wide().pan(const Offset(500, 500)).offset, Offset.zero);
      expect(_wide().pan(const Offset(-500, -500)).offset, const Offset(-100, 0));
    });
  });

  group('`pinch`', () {
    test('keeps the focal point', () {
      const focal = Offset(30, 70);
      final before = _wide();
      final after = before.pinch(2, focal);

      Offset inPhoto(CropTransform t) => (focal - t.offset) / t.photoRect.width;

      expect(after.zoom, 2);
      expect(inPhoto(after), inPhoto(before));
    });

    test('caps zoom at 8', () {
      expect(_wide().pinch(100, Offset.zero).zoom, 8);
      expect(_wide().pinch(4, Offset.zero).pinch(4, Offset.zero).zoom, 8);
    });

    test('does not zoom out beyond covering', () {
      final transform = _wide().pinch(0.1, Offset.zero);

      expect(transform.zoom, 1);
      _expectCovering(transform);
    });

    test('never exposes an empty edge when zooming out', () {
      final transform = _wide().pinch(4, Offset.zero).pan(const Offset(-900, -900)).pinch(0.3, Offset.zero);

      _expectCovering(transform);
    });
  });

  group('`resize`', () {
    test('keeps the same part of the photo in a view of another size', () {
      final transform = _wide().pinch(2, const Offset(30, 70));
      final resized = transform.resize(const Size(50, 50));

      expect(resized.zoom, transform.zoom);
      expect(resized.offset, transform.offset / 2);
      expect(resized.photoRect.size, transform.photoRect.size / 2);
    });
  });
}
