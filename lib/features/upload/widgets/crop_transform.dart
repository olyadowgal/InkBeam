import 'dart:math';
import 'dart:ui';

import 'package:equatable/equatable.dart';
import 'package:inkbeam/domain/imaging/crop_math.dart';

/// Where a photo lies under the crop window, in view coordinates. The photo always covers the window.
class CropTransform extends Equatable {
  static const _maxZoom = 8.0;

  final Size photo;
  final Size view;

  /// 1 is the smallest size that covers the view.
  final double zoom;

  /// The photo's top left corner.
  final Offset offset;

  const CropTransform._(this.photo, this.view, this.zoom, this.offset);

  /// Centred and just covering the view.
  factory CropTransform.cover({required Size photo, required Size view}) {
    final start = CropTransform._(photo, view, 1, Offset.zero);
    final scaled = start.photoRect.size;
    return CropTransform._(photo, view, 1, Offset((view.width - scaled.width) / 2, (view.height - scaled.height) / 2));
  }

  /// The part of the view's plane the whole photo takes.
  Rect get photoRect => offset & (photo * (max(view.width / photo.width, view.height / photo.height) * zoom));

  @override
  List<Object?> get props => [photo, view, zoom, offset];

  CropTransform pan(Offset delta) => _clamped(zoom, offset + delta);

  /// Zooms by [factor] keeping the point of the photo under [focal] in place.
  CropTransform pinch(double factor, Offset focal) {
    final next = (zoom * factor).clamp(1.0, _maxZoom);
    return _clamped(next, focal - (focal - offset) * (next / zoom));
  }

  /// The same crop in a view of another size and the same shape.
  CropTransform resize(Size next) => CropTransform._(photo, next, zoom, offset)._clamped(
    zoom,
    offset * (next.width / view.width),
  );

  CropTransform _clamped(double zoom, Offset offset) {
    final scaled = CropTransform._(photo, view, zoom, offset).photoRect.size;
    return CropTransform._(
      photo,
      view,
      zoom,
      Offset(clampCrop(offset.dx, scaled.width, view.width), clampCrop(offset.dy, scaled.height, view.height)),
    );
  }
}
