import 'dart:ui';

import '../../../models/layer_model.dart';
import '../../../models/scene_model.dart';
import 'canvas_geometry.dart';
import 'canvas_models.dart';

class HitTestEngine {
  const HitTestEngine();

  CanvasHitResult hitTest({
    required SceneModel scene,
    required CanvasArtboardModel artboard,
    required Offset worldPoint,
    required double zoom,
    required List<String> selectedObjectIds,
    required bool artboardSelected,
  }) {
    final canvasPoint = worldToCanvas(worldPoint, artboard);
    final selected = selectedObjectIds.toSet();

    for (final id in selectedObjectIds.reversed) {
      final layer = scene.layerById(id);
      if (layer == null || !layer.visible || layer.locked) continue;
      final object = CanvasObjectModel.fromLayer(layer);
      final rotateHit = _hitRotateHandle(object, canvasPoint, zoom);
      if (rotateHit != null) return rotateHit;
      final resizeHit = _hitObjectResizeHandle(object, canvasPoint, zoom);
      if (resizeHit != null) return resizeHit;
    }

    if (artboardSelected && selected.isEmpty) {
      final artboardHit = _hitArtboardResizeHandle(artboard, worldPoint, zoom);
      if (artboardHit != null) return artboardHit;
    }

    final bodyHit = hitTestObject(scene.layers, canvasPoint);
    if (bodyHit != null) {
      return CanvasHitResult(
        type: CanvasHitTargetType.object,
        objectId: bodyHit.id,
      );
    }

    if (artboard.rect.contains(worldPoint)) {
      return const CanvasHitResult(type: CanvasHitTargetType.artboard);
    }

    return const CanvasHitResult.none();
  }

  LayerModel? hitTestObject(List<LayerModel> layers, Offset canvasPoint) {
    for (final layer in layers.reversed) {
      if (!layer.visible || layer.locked) continue;
      final object = CanvasObjectModel.fromLayer(layer);
      if (objectContainsCanvasPoint(object, canvasPoint)) return layer;
    }
    return null;
  }

  Offset worldToCanvas(Offset worldPoint, CanvasArtboardModel artboard) {
    return worldPoint - artboard.origin;
  }

  CanvasHitResult? _hitObjectResizeHandle(
    CanvasObjectModel object,
    Offset canvasPoint,
    double zoom,
  ) {
    final radius = resizeHandleHitSize / zoom / 2;
    final handles = objectResizeHandleCenters(object);
    for (final entry in handles.entries) {
      if ((canvasPoint - entry.value).distance <= radius) {
        return CanvasHitResult(
          type: CanvasHitTargetType.objectResizeHandle,
          objectId: object.id,
          handle: entry.key,
        );
      }
    }
    return null;
  }

  CanvasHitResult? _hitRotateHandle(
    CanvasObjectModel object,
    Offset canvasPoint,
    double zoom,
  ) {
    final radius = rotateHandleHitSize / zoom / 2;
    final center = objectRotateHandleCenter(object, zoom);
    if ((canvasPoint - center).distance <= radius) {
      return CanvasHitResult(
        type: CanvasHitTargetType.objectRotateHandle,
        objectId: object.id,
      );
    }
    return null;
  }

  CanvasHitResult? _hitArtboardResizeHandle(
    CanvasArtboardModel artboard,
    Offset worldPoint,
    double zoom,
  ) {
    final radius = resizeHandleHitSize / zoom / 2;
    final handles = artboardResizeHandleCenters(artboard);
    for (final entry in handles.entries) {
      if ((worldPoint - entry.value).distance <= radius) {
        return CanvasHitResult(
          type: CanvasHitTargetType.artboardResizeHandle,
          handle: entry.key,
        );
      }
    }
    return null;
  }
}
