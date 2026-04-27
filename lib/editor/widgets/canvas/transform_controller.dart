import 'dart:math' as math;
import 'dart:ui';

import 'canvas_geometry.dart';
import 'canvas_models.dart';

class TransformController {
  const TransformController();

  CanvasObjectModel moveObject(CanvasObjectModel start, Offset deltaCanvas) {
    return start.copyWith(
      x: start.x + deltaCanvas.dx,
      y: start.y + deltaCanvas.dy,
    );
  }

  CanvasObjectModel resizeObject({
    required CanvasObjectModel start,
    required CanvasResizeHandle handle,
    required Offset startPointerCanvas,
    required Offset currentPointerCanvas,
    double minimumSize = minObjectSize,
  }) {
    final deltaCanvas = currentPointerCanvas - startPointerCanvas;
    final localDelta = rotateOffset(deltaCanvas, -start.rotation);

    var left = -start.width / 2;
    var right = start.width / 2;
    var top = -start.height / 2;
    var bottom = start.height / 2;

    if (handle.affectsLeft) left += localDelta.dx;
    if (handle.affectsRight) right += localDelta.dx;
    if (handle.affectsTop) top += localDelta.dy;
    if (handle.affectsBottom) bottom += localDelta.dy;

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

    final newWidth = math.max(minimumSize, right - left);
    final newHeight = math.max(minimumSize, bottom - top);
    final centerShiftLocal = Offset((left + right) / 2, (top + bottom) / 2);
    final newCenter =
        start.center + rotateOffset(centerShiftLocal, start.rotation);

    return start.copyWith(
      x: newCenter.dx - newWidth / 2,
      y: newCenter.dy - newHeight / 2,
      width: newWidth,
      height: newHeight,
    );
  }

  CanvasObjectModel rotateObject({
    required CanvasObjectModel start,
    required Offset startPointerCanvas,
    required Offset currentPointerCanvas,
  }) {
    final center = start.center;
    final startAngle = math.atan2(
      startPointerCanvas.dy - center.dy,
      startPointerCanvas.dx - center.dx,
    );
    final currentAngle = math.atan2(
      currentPointerCanvas.dy - center.dy,
      currentPointerCanvas.dx - center.dx,
    );
    return start.copyWith(
      rotation: _normalizeRadians(start.rotation + currentAngle - startAngle),
    );
  }

  double _normalizeRadians(double radians) {
    var value = radians;
    while (value > math.pi) {
      value -= math.pi * 2;
    }
    while (value < -math.pi) {
      value += math.pi * 2;
    }
    return value;
  }
}
