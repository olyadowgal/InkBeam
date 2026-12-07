import 'dart:math';

/// Keeps a scaled image of [scaledSize] covering a view of [viewSize].
double clampCrop(double offset, double scaledSize, double viewSize) =>
    offset.clamp(min(viewSize - scaledSize, 0.0), 0.0);
