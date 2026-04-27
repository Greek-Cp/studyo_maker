import 'package:flutter/widgets.dart';

import 'canvas_models.dart';

class CoordinateTransformer {
  const CoordinateTransformer(this.viewport);

  final CanvasViewportState viewport;

  Offset screenToWorld(Offset screen) {
    return (screen - viewport.pan) / viewport.zoom;
  }

  Offset worldToScreen(Offset world) {
    return world * viewport.zoom + viewport.pan;
  }

  Offset worldToCanvas(Offset world, CanvasArtboardModel artboard) {
    return world - artboard.origin;
  }

  Offset canvasToWorld(Offset canvas, CanvasArtboardModel artboard) {
    return artboard.origin + canvas;
  }

  Offset localToWorld(Offset local) {
    return screenToWorld(local);
  }

  Offset globalToWorld(BuildContext context, Offset global) {
    final box = context.findRenderObject() as RenderBox;
    return localToWorld(box.globalToLocal(global));
  }
}
