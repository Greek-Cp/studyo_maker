import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import 'canvas_models.dart';
import 'coordinate_transformer.dart';

class CanvasViewportController extends ChangeNotifier {
  CanvasViewportController({
    CanvasViewportState initialState = const CanvasViewportState(),
  }) : _state = initialState;

  CanvasViewportState _state;

  CanvasViewportState get state => _state;
  double get zoom => _state.zoom;
  Offset get pan => _state.pan;

  CoordinateTransformer get transformer => CoordinateTransformer(_state);

  Offset screenToWorld(Offset screen) => transformer.screenToWorld(screen);
  Offset worldToScreen(Offset world) => transformer.worldToScreen(world);
  Offset worldToCanvas(Offset world, CanvasArtboardModel artboard) =>
      transformer.worldToCanvas(world, artboard);
  Offset canvasToWorld(Offset canvas, CanvasArtboardModel artboard) =>
      transformer.canvasToWorld(canvas, artboard);
  Offset globalToWorld(BuildContext context, Offset global) =>
      transformer.globalToWorld(context, global);
  Offset localToWorld(Offset local) => transformer.localToWorld(local);

  void updateViewportSize(Size size) {
    if (_state.viewportSize == size) return;
    _state = _state.copyWith(viewportSize: size);
    notifyListeners();
  }

  void setZoom(double zoom) {
    final next = zoom.clamp(minZoom, maxZoom).toDouble();
    if (next == _state.zoom) return;
    _state = _state.copyWith(zoom: next);
    notifyListeners();
  }

  void setPan(Offset pan) {
    if (pan == _state.pan) return;
    _state = _state.copyWith(pan: pan);
    notifyListeners();
  }

  void panViewport(Offset delta) {
    if (delta == Offset.zero) return;
    setPan(_state.pan + delta);
  }

  void zoomAtPoint(Offset screenPoint, double nextZoom) {
    final oldZoom = _state.zoom;
    final zoom = nextZoom.clamp(minZoom, maxZoom).toDouble();
    if (zoom == oldZoom) return;

    final worldUnderPointer = screenToWorld(screenPoint);
    final nextPan = screenPoint - worldUnderPointer * zoom;
    _state = _state.copyWith(zoom: zoom, pan: nextPan);
    notifyListeners();
  }

  void zoomByFactor(Offset screenPoint, double factor) {
    zoomAtPoint(screenPoint, _state.zoom * factor);
  }

  void centerOnArtboard(CanvasArtboardModel artboard) {
    final viewport = _state.viewportSize;
    if (viewport == Size.zero) return;
    final nextPan = Offset(
      viewport.width / 2 - artboard.center.dx * _state.zoom,
      viewport.height / 2 - artboard.center.dy * _state.zoom,
    );
    setPan(nextPan);
  }

  void fitArtboard(
    CanvasArtboardModel artboard, {
    EdgeInsets padding = const EdgeInsets.fromLTRB(32, 32, 32, 68),
    double maxFitZoom = 1.0,
  }) {
    final viewport = _state.viewportSize;
    if (viewport == Size.zero || artboard.width <= 0 || artboard.height <= 0) {
      return;
    }
    final availableWidth = math.max(1.0, viewport.width - padding.horizontal);
    final availableHeight = math.max(1.0, viewport.height - padding.vertical);
    final scaleX = availableWidth / artboard.width;
    final scaleY = availableHeight / artboard.height;
    final nextZoom = math
        .min(scaleX, scaleY)
        .clamp(minZoom, math.min(maxZoom, maxFitZoom))
        .toDouble();
    final centerX = padding.left + availableWidth / 2;
    final centerY = padding.top + availableHeight / 2;
    final nextPan = Offset(
      centerX - artboard.center.dx * nextZoom,
      centerY - artboard.center.dy * nextZoom,
    );
    if (nextZoom == _state.zoom && nextPan == _state.pan) return;
    _state = _state.copyWith(zoom: nextZoom, pan: nextPan);
    notifyListeners();
  }
}
