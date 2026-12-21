part of 'upload_cubit.dart';

enum UploadStatus {
  noNfc,
  nfcOff,
  ready,
  reading,
  sending,
  refreshing,
  done,
  noAnswer,
  notSupported,
  unsupportedVariant,
  refreshFailed,
  unexpectedSize,
  needPhoto,
  sizeChanged,
  preparing,
}

final class UploadState extends Equatable with WithSideEffects<UploadState, UploadSideEffect> {
  final UploadStatus status;

  /// The screen size the crop and preview are made for: the last valid size a device reported.
  final ScreenSize size;

  /// Share of the image sent, 0 to 1.
  final double progress;

  final ui.Image? photo;

  /// Applied to the photo before dithering, as are [brightness] and [contrast].
  final Look look;

  /// -100 to 100.
  final int brightness;

  /// -100 to 100.
  final int contrast;

  /// The dithered frame for [size] that the next tap sends; null until framing and settings settle.
  final List<InkColor>? preview;

  /// The size the device reported when the status is [UploadStatus.unexpectedSize].
  final ScreenSize? rejectedSize;

  final bool sendTestPattern;

  @override
  final List<UploadSideEffect> sideEffects;

  const UploadState({
    required this.size,
    this.status = UploadStatus.ready,
    this.progress = 0,
    this.photo,
    this.look = Look.auto,
    this.brightness = 0,
    this.contrast = 0,
    this.preview,
    this.rejectedSize,
    this.sendTestPattern = false,
    this.sideEffects = const [],
  });

  @override
  List<Object?> get props => [
    status,
    size,
    progress,
    photo,
    look,
    brightness,
    contrast,
    preview,
    rejectedSize,
    sendTestPattern,
    sideEffects,
  ];

  /// Nullable fields take a function, so they can be set back to null.
  UploadState copyWith({
    UploadStatus? status,
    ScreenSize? size,
    double? progress,
    ui.Image? Function()? photo,
    Look? look,
    int? brightness,
    int? contrast,
    List<InkColor>? Function()? preview,
    ScreenSize? Function()? rejectedSize,
    bool? sendTestPattern,
    List<UploadSideEffect>? sideEffects,
  }) => UploadState(
    status: status ?? this.status,
    size: size ?? this.size,
    progress: progress ?? this.progress,
    photo: photo == null ? this.photo : photo(),
    look: look ?? this.look,
    brightness: brightness ?? this.brightness,
    contrast: contrast ?? this.contrast,
    preview: preview == null ? this.preview : preview(),
    rejectedSize: rejectedSize == null ? this.rejectedSize : rejectedSize(),
    sendTestPattern: sendTestPattern ?? this.sendTestPattern,
    sideEffects: sideEffects ?? this.sideEffects,
  );

  @override
  UploadState withSideEffects(List<UploadSideEffect> sideEffects) => copyWith(sideEffects: sideEffects);
}
