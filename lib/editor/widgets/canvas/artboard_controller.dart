import 'dart:math' as math;
import 'dart:ui';

import 'canvas_models.dart';

class ArtboardController {
  const ArtboardController();

  CanvasArtboardModel resizeArtboard({
    required CanvasArtboardModel start,
    required CanvasResizeHandle handle,
    required Offset startPointerWorld,
    required Offset currentPointerWorld,
    double minimumSize = minCanvasSize,
  }) {
    final delta = currentPointerWorld - startPointerWorld;

    var left = start.x;
    var right = start.x + start.width;
    var top = start.y;
    var bottom = start.y + start.height;

    if (handle.affectsLeft) left += delta.dx;
    if (handle.affectsRight) right += delta.dx;
    if (handle.affectsTop) top += delta.dy;
    if (handle.affectsBottom) bottom += delta.dy;

    if (right - left < minimumSize) {
      if (handle.affectsLeft) {
        left = right - minimumSize;
      } else {
        right = left + minimumSize;
      }
    }
    if (bottom - top < minimumSize) {
      if (handle.affectsTop) {
        top = bottom - minimumSize;
      } else {
        bottom = top + minimumSize;
      }
    }

    return start.copyWith(
      x: left,
      y: top,
      width: math.max(minimumSize, right - left),
      height: math.max(minimumSize, bottom - top),
    );
  }
}
