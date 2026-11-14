import 'dart:math' as math;
import 'dart:ui';

import '../../core/settings/client_settings.dart';

/// Where the host's picture sits in the viewport, and conversions between
/// viewport positions and the protocol's 0–65535 picture coordinates.
class PictureGeometry {
  factory PictureGeometry({required Size viewport, required int width, required int height, required PictureFit fit}) {
    final scaleX = viewport.width / width;
    final scaleY = viewport.height / height;
    final scale = fit == PictureFit.cover ? math.max(scaleX, scaleY) : math.min(scaleX, scaleY);
    final size = Size(width * scale, height * scale);
    final rect = Rect.fromLTWH(
      (viewport.width - size.width) / 2,
      (viewport.height - size.height) / 2,
      size.width,
      size.height,
    );
    return PictureGeometry._(rect, width, height);
  }

  const PictureGeometry._(this.rect, this.width, this.height);

  static const int maxCoordinate = 65535;

  /// The picture in viewport coordinates; larger than the viewport when it covers it.
  final Rect rect;

  /// Stream size in pixels.
  final int width;
  final int height;

  /// Stream pixels per logical pixel of the viewport.
  double get streamPerLogical => width / rect.width;

  bool contains(Offset position) => rect.contains(position);

  /// Picture coordinates of a viewport position, clamped to the picture.
  (int, int) toPicture(Offset position) => (
    (((position.dx - rect.left) / rect.width).clamp(0.0, 1.0) * maxCoordinate).round(),
    (((position.dy - rect.top) / rect.height).clamp(0.0, 1.0) * maxCoordinate).round(),
  );

  /// Viewport position of picture coordinates.
  Offset fromPicture(int x, int y) =>
      Offset(rect.left + x / maxCoordinate * rect.width, rect.top + y / maxCoordinate * rect.height);
}
