import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../../../models/scene_model.dart';
import 'canvas_geometry.dart';
import 'canvas_models.dart';

class CanvasPainter extends CustomPainter {
  const CanvasPainter({
    required this.viewport,
    required this.artboard,
    required this.isDark,
  });

  final CanvasViewportState viewport;
  final CanvasArtboardModel artboard;
  final bool isDark;

  @override
  void paint(Canvas canvas, Size size) {
    final background = Paint()
      ..color = isDark ? const Color(0xFF161616) : const Color(0xFF2B2D31);
    canvas.drawRect(Offset.zero & size, background);

    _paintGrid(canvas, size);

    final topLeft = _worldToScreen(artboard.rect.topLeft);
    final bottomRight = _worldToScreen(artboard.rect.bottomRight);
    final screenRect = Rect.fromPoints(topLeft, bottomRight);
    final shadow = Paint()
      ..color = const Color(0x66000000)
      ..maskFilter = const ui.MaskFilter.blur(ui.BlurStyle.normal, 16);
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        screenRect.shift(const Offset(0, 8)),
        const Radius.circular(2),
      ),
      shadow,
    );

    final border = Paint()
      ..color = const Color(0xFF111111).withValues(alpha: 0.25)
      ..strokeWidth = 1
      ..style = PaintingStyle.stroke;
    canvas.drawRect(screenRect, border);
  }

  void _paintGrid(Canvas canvas, Size size) {
    final zoom = viewport.zoom;
    final stepWorld = zoom < 0.45 ? 100.0 : 50.0;
    final stepScreen = stepWorld * zoom;
    if (stepScreen < 12) return;

    final paint = Paint()
      ..color = Colors.white.withValues(alpha: isDark ? 0.035 : 0.05)
      ..strokeWidth = 1;

    final worldTopLeft = _screenToWorld(Offset.zero);
    final worldBottomRight = _screenToWorld(Offset(size.width, size.height));
    final startX = (worldTopLeft.dx / stepWorld).floor() * stepWorld;
    final endX = (worldBottomRight.dx / stepWorld).ceil() * stepWorld;
    final startY = (worldTopLeft.dy / stepWorld).floor() * stepWorld;
    final endY = (worldBottomRight.dy / stepWorld).ceil() * stepWorld;

    for (var x = startX; x <= endX; x += stepWorld) {
      final sx = _worldToScreen(Offset(x, 0)).dx;
      canvas.drawLine(Offset(sx, 0), Offset(sx, size.height), paint);
    }
    for (var y = startY; y <= endY; y += stepWorld) {
      final sy = _worldToScreen(Offset(0, y)).dy;
      canvas.drawLine(Offset(0, sy), Offset(size.width, sy), paint);
    }
  }

  Offset _screenToWorld(Offset screen) {
    return (screen - viewport.pan) / viewport.zoom;
  }

  Offset _worldToScreen(Offset world) {
    return world * viewport.zoom + viewport.pan;
  }

  @override
  bool shouldRepaint(covariant CanvasPainter oldDelegate) {
    return oldDelegate.viewport != viewport ||
        oldDelegate.artboard != artboard ||
        oldDelegate.isDark != isDark;
  }
}

class OverlayPainter extends CustomPainter {
  const OverlayPainter({
    required this.viewport,
    required this.artboard,
    required this.scene,
    required this.selectedLayerIds,
    required this.artboardSelected,
  });

  final CanvasViewportState viewport;
  final CanvasArtboardModel artboard;
  final SceneModel scene;
  final List<String> selectedLayerIds;
  final bool artboardSelected;

  @override
  void paint(Canvas canvas, Size size) {
    if (artboardSelected && selectedLayerIds.isEmpty) {
      _paintArtboardSelection(canvas);
    }

    for (final id in selectedLayerIds) {
      final layer = scene.layerById(id);
      if (layer == null || !layer.visible) continue;
      final object = CanvasObjectModel.fromLayer(layer);
      _paintObjectSelection(canvas, object, showHandles: !layer.locked);
    }
  }

  void _paintArtboardSelection(Canvas canvas) {
    final rect = _worldRectToScreen(artboard.rect);
    final paint = Paint()
      ..color = const Color(0xFF8B949E)
      ..strokeWidth = 1.5
      ..style = PaintingStyle.stroke;
    canvas.drawRect(rect, paint);

    for (final entry in artboardResizeHandleCenters(artboard).entries) {
      final center = _worldToScreen(entry.value);
      _paintSquareHandle(canvas, center, const Color(0xFF8B949E));
    }
  }

  void _paintObjectSelection(
    Canvas canvas,
    CanvasObjectModel object, {
    required bool showHandles,
  }) {
    final corners = objectCorners(
      object,
    ).map((point) => _canvasToScreen(point)).toList(growable: false);
    final path = Path()..moveTo(corners.first.dx, corners.first.dy);
    for (final corner in corners.skip(1)) {
      path.lineTo(corner.dx, corner.dy);
    }
    path.close();

    final paint = Paint()
      ..color = const Color(0xFF3E8CFF)
      ..strokeWidth = 1.5
      ..style = PaintingStyle.stroke;
    canvas.drawPath(path, paint);

    if (!showHandles) return;

    final resizeHandles = objectResizeHandleCenters(object);
    for (final center in resizeHandles.values) {
      _paintSquareHandle(
        canvas,
        _canvasToScreen(center),
        const Color(0xFF3E8CFF),
      );
    }

    final top = resizeHandles[CanvasResizeHandle.top]!;
    final rotate = objectRotateHandleCenter(object, viewport.zoom);
    final topScreen = _canvasToScreen(top);
    final rotateScreen = _canvasToScreen(rotate);
    canvas.drawLine(topScreen, rotateScreen, paint);
    _paintRotateHandle(canvas, rotateScreen);
  }

  void _paintSquareHandle(Canvas canvas, Offset center, Color color) {
    final rect = Rect.fromCenter(
      center: center,
      width: resizeHandleVisualSize,
      height: resizeHandleVisualSize,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(rect, const Radius.circular(2)),
      Paint()..color = Colors.white,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(rect, const Radius.circular(2)),
      Paint()
        ..color = color
        ..strokeWidth = 1.5
        ..style = PaintingStyle.stroke,
    );
  }

  void _paintRotateHandle(Canvas canvas, Offset center) {
    canvas.drawCircle(
      center,
      rotateHandleVisualSize / 2,
      Paint()..color = const Color(0xFF3E8CFF),
    );
    canvas.drawCircle(
      center,
      rotateHandleVisualSize / 2,
      Paint()
        ..color = Colors.white
        ..strokeWidth = 2
        ..style = PaintingStyle.stroke,
    );
  }

  Rect _worldRectToScreen(Rect rect) {
    return Rect.fromPoints(
      _worldToScreen(rect.topLeft),
      _worldToScreen(rect.bottomRight),
    );
  }

  Offset _canvasToScreen(Offset canvasPoint) {
    return _worldToScreen(artboard.origin + canvasPoint);
  }

  Offset _worldToScreen(Offset world) {
    return world * viewport.zoom + viewport.pan;
  }

  @override
  bool shouldRepaint(covariant OverlayPainter oldDelegate) {
    return oldDelegate.viewport != viewport ||
        oldDelegate.artboard != artboard ||
        oldDelegate.scene != scene ||
        oldDelegate.selectedLayerIds != selectedLayerIds ||
        oldDelegate.artboardSelected != artboardSelected;
  }
}
