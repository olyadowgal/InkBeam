import 'dart:async';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:inkbeam/domain/models/ink_color.dart';
import 'package:inkbeam/domain/models/screen_size.dart';

import 'crop_transform.dart';

/// A window with the screen's aspect ratio. Drag and pinch to frame the photo; [onFramed] fires when the
/// framing settles, and [preview] is drawn in place of the photo. When [preview] becomes null for the same photo,
/// size and framing, the last one stays on screen until the next arrives.
class CropView extends StatefulWidget {
  const CropView({
    required this.size,
    required this.onFramingStarted,
    required this.onFramed,
    this.photo,
    this.preview,
    super.key,
  });

  final ui.Image? photo;

  /// The dithered frame, [size] pixels, row-major.
  final List<InkColor>? preview;

  final ScreenSize size;
  final VoidCallback onFramingStarted;

  /// The framed part of the photo as ARGB pixels, row-major, and the screen size it was rendered for.
  final void Function(Uint32List argb, ScreenSize size) onFramed;

  @override
  State<CropView> createState() => _CropViewState();
}

class _CropViewState extends State<CropView> {
  final Set<int> _pointers = {};

  /// Null until laid out, and again whenever the photo or the screen size changes.
  CropTransform? _transform;
  ui.Image? _previewImage;

  /// Bumped whenever a preview still being decoded goes stale.
  int _decoding = 0;
  double _lastScale = 1;

  /// Bumped whenever a frame still being rendered goes stale.
  int _generation = 0;

  @override
  void initState() {
    super.initState();
    _decodePreview();
  }

  @override
  void didUpdateWidget(CropView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.photo != oldWidget.photo || widget.size != oldWidget.size) {
      _generation++;
      _transform = null;
      _dropPreviewImage();
    }
    if (!identical(widget.preview, oldWidget.preview)) _decodePreview();
  }

  @override
  void dispose() {
    _previewImage?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Center(
    child: AspectRatio(
      aspectRatio: widget.size.width / widget.size.height,
      child: LayoutBuilder(
        builder: (context, constraints) {
          _layOut(constraints.biggest);
          return Listener(
            onPointerDown: _onPointerDown,
            onPointerUp: _onPointerEnd,
            onPointerCancel: _onPointerEnd,
            child: GestureDetector(
              onScaleStart: (_) => _lastScale = 1,
              onScaleUpdate: _onScaleUpdate,
              child: ColoredBox(
                color: Theme.of(context).colorScheme.surfaceContainerHighest,
                child: ClipRect(
                  child: CustomPaint(
                    painter: _CropPainter(widget.photo, _transform, _previewImage),
                    child: const SizedBox.expand(),
                  ),
                ),
              ),
            ),
          );
        },
      ),
    ),
  );

  void _layOut(Size view) {
    final photo = widget.photo;
    if (photo == null || view.isEmpty) return;
    final transform = _transform;
    if (transform == null) {
      _transform = CropTransform.cover(photo: Size(photo.width.toDouble(), photo.height.toDouble()), view: view);
      WidgetsBinding.instance.addPostFrameCallback((_) => unawaited(_frame()));
    } else if (transform.view != view) {
      // A longer status line can shrink the window; the crop stays as the user set it.
      _transform = transform.resize(view);
    }
  }

  void _onPointerDown(PointerDownEvent event) {
    if (widget.photo == null) return;
    final starting = _pointers.isEmpty;
    _pointers.add(event.pointer);
    if (!starting) return;
    _generation++;
    setState(_dropPreviewImage);
    widget.onFramingStarted();
  }

  void _onPointerEnd(PointerEvent event) {
    if (_pointers.remove(event.pointer)) unawaited(_frame());
  }

  void _onScaleUpdate(ScaleUpdateDetails details) {
    final transform = _transform;
    if (transform == null) return;
    final factor = details.scale / _lastScale;
    _lastScale = details.scale;
    setState(() {
      _transform = details.pointerCount == 1
          ? transform.pan(details.focalPointDelta)
          : transform.pinch(factor, details.localFocalPoint);
    });
  }

  /// Renders the crop at screen resolution on white and reports it, unless it has gone stale meanwhile.
  Future<void> _frame() async {
    final photo = widget.photo;
    final transform = _transform;
    // A finger still down will end the framing itself.
    if (!mounted || photo == null || transform == null || _pointers.isNotEmpty) return;
    final generation = ++_generation;
    final size = widget.size;
    final ScreenSize(:width, :height) = size;

    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder)..drawColor(Color(InkColor.white.argb), BlendMode.src);
    canvas.scale(width / transform.view.width, height / transform.view.height);
    _drawPhoto(canvas, photo, transform);
    final picture = recorder.endRecording();
    final image = await picture.toImage(width, height);
    picture.dispose();
    final data = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
    image.dispose();

    if (data == null || !mounted || generation != _generation) return;
    widget.onFramed(_toArgb(data), size);
  }

  void _dropPreviewImage() {
    _decoding++;
    _previewImage?.dispose();
    _previewImage = null;
  }

  void _decodePreview() {
    final preview = widget.preview;
    final ScreenSize(:width, :height) = widget.size;
    if (preview == null || preview.length != width * height) return;
    final rgba = Uint8List(preview.length * 4);
    for (var i = 0; i < preview.length; i++) {
      final argb = preview[i].argb;
      rgba[i * 4] = argb >> 16 & 0xFF;
      rgba[i * 4 + 1] = argb >> 8 & 0xFF;
      rgba[i * 4 + 2] = argb & 0xFF;
      rgba[i * 4 + 3] = argb >> 24 & 0xFF;
    }
    final decoding = ++_decoding;
    ui.decodeImageFromPixels(rgba, width, height, ui.PixelFormat.rgba8888, (image) {
      if (!mounted || decoding != _decoding || !identical(preview, widget.preview)) {
        image.dispose();
        return;
      }
      setState(() {
        _previewImage?.dispose();
        _previewImage = image;
      });
    });
  }
}

class _CropPainter extends CustomPainter {
  const _CropPainter(this.photo, this.transform, this.preview);

  final ui.Image? photo;
  final CropTransform? transform;
  final ui.Image? preview;

  @override
  void paint(Canvas canvas, Size size) {
    if (preview case final preview?) {
      // Unfiltered, so the dithered pixels stay crisp.
      canvas.drawImageRect(preview, _whole(preview), Offset.zero & size, Paint()..filterQuality = FilterQuality.none);
    } else if ((photo, transform) case (final photo?, final transform?)) {
      _drawPhoto(canvas, photo, transform);
    }
  }

  @override
  bool shouldRepaint(_CropPainter oldDelegate) =>
      photo != oldDelegate.photo || transform != oldDelegate.transform || preview != oldDelegate.preview;
}

Rect _whole(ui.Image image) => Rect.fromLTWH(0, 0, image.width.toDouble(), image.height.toDouble());

void _drawPhoto(Canvas canvas, ui.Image photo, CropTransform transform) =>
    canvas.drawImageRect(photo, _whole(photo), transform.photoRect, Paint()..filterQuality = FilterQuality.low);

Uint32List _toArgb(ByteData rgba) => Uint32List.fromList([
  for (var i = 0; i < rgba.lengthInBytes; i += 4)
    // RGBA to ARGB: the alpha byte moves from the bottom to the top.
    (rgba.getUint32(i) >> 8) | (rgba.getUint8(i + 3) << 24),
]);
