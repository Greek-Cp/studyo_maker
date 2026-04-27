import 'dart:ui';

import '../../../models/layer_model.dart';
import '../../../models/scene_model.dart';

const double minCanvasSize = 48;
const double minObjectSize = 8;
const double minZoom = 0.2;
const double maxZoom = 5;
const double resizeHandleVisualSize = 8;
const double resizeHandleHitSize = 22;
const double rotateHandleVisualSize = 18;
const double rotateHandleHitSize = 30;
const double rotateHandleDistance = 34;

enum CanvasObjectType { image, svg, rectangle, text }

enum CanvasSelectionKind { none, artboard, object }

enum CanvasResizeHandle {
  topLeft,
  top,
  topRight,
  left,
  right,
  bottomLeft,
  bottom,
  bottomRight,
}

extension CanvasResizeHandleX on CanvasResizeHandle {
  bool get affectsLeft =>
      this == CanvasResizeHandle.topLeft ||
      this == CanvasResizeHandle.left ||
      this == CanvasResizeHandle.bottomLeft;

  bool get affectsRight =>
      this == CanvasResizeHandle.topRight ||
      this == CanvasResizeHandle.right ||
      this == CanvasResizeHandle.bottomRight;

  bool get affectsTop =>
      this == CanvasResizeHandle.topLeft ||
      this == CanvasResizeHandle.top ||
      this == CanvasResizeHandle.topRight;

  bool get affectsBottom =>
      this == CanvasResizeHandle.bottomLeft ||
      this == CanvasResizeHandle.bottom ||
      this == CanvasResizeHandle.bottomRight;
}

enum CanvasHitTargetType {
  none,
  artboard,
  object,
  objectResizeHandle,
  objectRotateHandle,
  artboardResizeHandle,
}

enum CanvasInteractionMode {
  idle,
  panning,
  draggingObject,
  resizingObject,
  rotatingObject,
  resizingArtboard,
  marqueeSelection,
}

class CanvasViewportState {
  const CanvasViewportState({
    this.zoom = 1,
    this.pan = Offset.zero,
    this.viewportSize = Size.zero,
  });

  final double zoom;
  final Offset pan;
  final Size viewportSize;

  CanvasViewportState copyWith({
    double? zoom,
    Offset? pan,
    Size? viewportSize,
  }) {
    return CanvasViewportState(
      zoom: zoom ?? this.zoom,
      pan: pan ?? this.pan,
      viewportSize: viewportSize ?? this.viewportSize,
    );
  }
}

class CanvasArtboardModel {
  const CanvasArtboardModel({
    required this.x,
    required this.y,
    required this.width,
    required this.height,
    required this.backgroundColor,
  });

  factory CanvasArtboardModel.fromScene(SceneModel scene) {
    return CanvasArtboardModel(
      x: scene.canvasX,
      y: scene.canvasY,
      width: scene.canvasWidth,
      height: scene.canvasHeight,
      backgroundColor: scene.backgroundColor,
    );
  }

  final double x;
  final double y;
  final double width;
  final double height;
  final int backgroundColor;

  Offset get origin => Offset(x, y);
  Size get size => Size(width, height);
  Rect get rect => Rect.fromLTWH(x, y, width, height);
  Offset get center => Offset(x + width / 2, y + height / 2);

  CanvasArtboardModel copyWith({
    double? x,
    double? y,
    double? width,
    double? height,
    int? backgroundColor,
  }) {
    return CanvasArtboardModel(
      x: x ?? this.x,
      y: y ?? this.y,
      width: width ?? this.width,
      height: height ?? this.height,
      backgroundColor: backgroundColor ?? this.backgroundColor,
    );
  }
}

class CanvasObjectModel {
  const CanvasObjectModel({
    required this.id,
    required this.type,
    required this.x,
    required this.y,
    required this.width,
    required this.height,
    required this.rotation,
    required this.opacity,
    required this.visible,
    required this.locked,
  });

  factory CanvasObjectModel.fromLayer(LayerModel layer) {
    return CanvasObjectModel(
      id: layer.id,
      type: switch (layer.type) {
        LayerType.image => CanvasObjectType.image,
        LayerType.svg => CanvasObjectType.svg,
        LayerType.rectangle => CanvasObjectType.rectangle,
        LayerType.text => CanvasObjectType.text,
      },
      x: layer.x,
      y: layer.y,
      width: layer.width,
      height: layer.height,
      rotation: layer.rotation,
      opacity: layer.opacity,
      visible: layer.visible,
      locked: layer.locked,
    );
  }

  final String id;
  final CanvasObjectType type;
  final double x;
  final double y;
  final double width;
  final double height;
  final double rotation;
  final double opacity;
  final bool visible;
  final bool locked;

  Rect get rect => Rect.fromLTWH(x, y, width, height);
  Offset get center => Offset(x + width / 2, y + height / 2);

  CanvasObjectModel copyWith({
    double? x,
    double? y,
    double? width,
    double? height,
    double? rotation,
    double? opacity,
    bool? visible,
    bool? locked,
  }) {
    return CanvasObjectModel(
      id: id,
      type: type,
      x: x ?? this.x,
      y: y ?? this.y,
      width: width ?? this.width,
      height: height ?? this.height,
      rotation: rotation ?? this.rotation,
      opacity: opacity ?? this.opacity,
      visible: visible ?? this.visible,
      locked: locked ?? this.locked,
    );
  }

  LayerModel applyToLayer(LayerModel layer) {
    return layer.copyWith(
      x: x,
      y: y,
      width: width,
      height: height,
      rotation: rotation,
      opacity: opacity,
      visible: visible,
      locked: locked,
    );
  }
}

class CanvasSelectionState {
  const CanvasSelectionState({
    this.kind = CanvasSelectionKind.none,
    this.objectIds = const [],
  });

  final CanvasSelectionKind kind;
  final List<String> objectIds;

  bool get hasObjectSelection =>
      kind == CanvasSelectionKind.object && objectIds.isNotEmpty;
  bool get isArtboardSelected => kind == CanvasSelectionKind.artboard;

  CanvasSelectionState copyWith({
    CanvasSelectionKind? kind,
    List<String>? objectIds,
  }) {
    return CanvasSelectionState(
      kind: kind ?? this.kind,
      objectIds: objectIds ?? this.objectIds,
    );
  }
}

class CanvasHitResult {
  const CanvasHitResult({required this.type, this.objectId, this.handle});

  const CanvasHitResult.none()
    : type = CanvasHitTargetType.none,
      objectId = null,
      handle = null;

  final CanvasHitTargetType type;
  final String? objectId;
  final CanvasResizeHandle? handle;

  bool get isObjectHandle =>
      type == CanvasHitTargetType.objectResizeHandle ||
      type == CanvasHitTargetType.objectRotateHandle;
}

class TransformSession {
  const TransformSession({
    required this.mode,
    required this.startWorldPointer,
    required this.startCanvasPointer,
    this.objectId,
    this.handle,
    this.historyOpened = false,
  });

  final CanvasInteractionMode mode;
  final Offset startWorldPointer;
  final Offset startCanvasPointer;
  final String? objectId;
  final CanvasResizeHandle? handle;
  final bool historyOpened;

  TransformSession copyWith({bool? historyOpened}) {
    return TransformSession(
      mode: mode,
      startWorldPointer: startWorldPointer,
      startCanvasPointer: startCanvasPointer,
      objectId: objectId,
      handle: handle,
      historyOpened: historyOpened ?? this.historyOpened,
    );
  }
}
