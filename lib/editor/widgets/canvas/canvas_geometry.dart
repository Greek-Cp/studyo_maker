import 'dart:math' as math;
import 'dart:ui';

import 'canvas_models.dart';

Offset rotateOffset(Offset point, double radians) {
  final c = math.cos(radians);
  final s = math.sin(radians);
  return Offset(point.dx * c - point.dy * s, point.dx * s + point.dy * c);
}

Offset canvasPointToObjectLocal(Offset canvasPoint, CanvasObjectModel object) {
  final centered = canvasPoint - object.center;
  final unrotated = rotateOffset(centered, -object.rotation);
  return Offset(
    unrotated.dx + object.width / 2,
    unrotated.dy + object.height / 2,
  );
}

bool objectContainsCanvasPoint(CanvasObjectModel object, Offset canvasPoint) {
  if (!object.visible || object.locked) return false;
  final local = canvasPointToObjectLocal(canvasPoint, object);
  return local.dx >= 0 &&
      local.dy >= 0 &&
      local.dx <= object.width &&
      local.dy <= object.height;
}

List<Offset> objectCorners(CanvasObjectModel object) {
  final center = object.center;
  final halfW = object.width / 2;
  final halfH = object.height / 2;
  return [
    center + rotateOffset(Offset(-halfW, -halfH), object.rotation),
    center + rotateOffset(Offset(halfW, -halfH), object.rotation),
    center + rotateOffset(Offset(halfW, halfH), object.rotation),
    center + rotateOffset(Offset(-halfW, halfH), object.rotation),
  ];
}

Map<CanvasResizeHandle, Offset> objectResizeHandleCenters(
  CanvasObjectModel object,
) {
  final center = object.center;
  final halfW = object.width / 2;
  final halfH = object.height / 2;
  return {
    CanvasResizeHandle.topLeft:
        center + rotateOffset(Offset(-halfW, -halfH), object.rotation),
    CanvasResizeHandle.top:
        center + rotateOffset(Offset(0, -halfH), object.rotation),
    CanvasResizeHandle.topRight:
        center + rotateOffset(Offset(halfW, -halfH), object.rotation),
    CanvasResizeHandle.left:
        center + rotateOffset(Offset(-halfW, 0), object.rotation),
    CanvasResizeHandle.right:
        center + rotateOffset(Offset(halfW, 0), object.rotation),
    CanvasResizeHandle.bottomLeft:
        center + rotateOffset(Offset(-halfW, halfH), object.rotation),
    CanvasResizeHandle.bottom:
        center + rotateOffset(Offset(0, halfH), object.rotation),
    CanvasResizeHandle.bottomRight:
        center + rotateOffset(Offset(halfW, halfH), object.rotation),
  };
}

Offset objectRotateHandleCenter(CanvasObjectModel object, double zoom) {
  final distance = rotateHandleDistance / zoom;
  return object.center +
      rotateOffset(Offset(0, -object.height / 2 - distance), object.rotation);
}

Map<CanvasResizeHandle, Offset> artboardResizeHandleCenters(
  CanvasArtboardModel artboard,
) {
  final r = artboard.rect;
  return {
    CanvasResizeHandle.topLeft: r.topLeft,
    CanvasResizeHandle.top: Offset(r.center.dx, r.top),
    CanvasResizeHandle.topRight: r.topRight,
    CanvasResizeHandle.left: Offset(r.left, r.center.dy),
    CanvasResizeHandle.right: Offset(r.right, r.center.dy),
    CanvasResizeHandle.bottomLeft: r.bottomLeft,
    CanvasResizeHandle.bottom: Offset(r.center.dx, r.bottom),
    CanvasResizeHandle.bottomRight: r.bottomRight,
  };
}
