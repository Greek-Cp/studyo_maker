import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../models/layer_model.dart';
import '../../../models/scene_model.dart';
import '../../../state/editor_state.dart';
import 'artboard_controller.dart';
import 'canvas_interaction_controller.dart';
import 'canvas_models.dart';
import 'hit_test_engine.dart';
import 'selection_controller.dart';
import 'transform_controller.dart';
import 'viewport_controller.dart';

class CanvasGestureLayer extends StatefulWidget {
  const CanvasGestureLayer({
    super.key,
    required this.editorState,
    required this.displayScene,
    required this.notifier,
    required this.viewport,
    required this.interaction,
    required this.artboard,
    required this.artboardSelected,
    required this.onSelectionChanged,
    required this.editingEnabled,
    required this.onFocusRequested,
  });

  final EditorState editorState;
  final SceneModel displayScene;
  final EditorNotifier notifier;
  final CanvasViewportController viewport;
  final CanvasInteractionController interaction;
  final CanvasArtboardModel artboard;
  final bool artboardSelected;
  final ValueChanged<CanvasSelectionState> onSelectionChanged;
  final bool editingEnabled;
  final VoidCallback onFocusRequested;

  @override
  State<CanvasGestureLayer> createState() => _CanvasGestureLayerState();
}

class _CanvasGestureLayerState extends State<CanvasGestureLayer> {
  static const _selection = SelectionController();
  static const _hitTest = HitTestEngine();
  static const _transform = TransformController();
  static const _artboardController = ArtboardController();

  MouseCursor _cursor = SystemMouseCursors.basic;
  int? _activePointer;
  Offset? _lastPanScreen;
  Map<String, ({double x, double y})>? _startPositions;
  Map<String, LayerModel>? _startLayerSnapshots;
  CanvasObjectModel? _startObject;
  CanvasArtboardModel? _startArtboard;
  double? _panZoomBaseZoom;

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      cursor: _cursor,
      child: Listener(
        behavior: HitTestBehavior.opaque,
        onPointerDown: _handlePointerDown,
        onPointerMove: _handlePointerMove,
        onPointerUp: _handlePointerUp,
        onPointerCancel: _handlePointerCancel,
        onPointerHover: _handlePointerHover,
        onPointerSignal: _handlePointerSignal,
        onPointerPanZoomStart: (_) {
          _panZoomBaseZoom = widget.viewport.zoom;
        },
        onPointerPanZoomUpdate: (event) {
          final base = _panZoomBaseZoom ?? widget.viewport.zoom;
          if (event.scale != 1) {
            widget.viewport.zoomAtPoint(
              event.localPosition,
              base * event.scale,
            );
          }
          if (event.panDelta != Offset.zero) {
            widget.viewport.panViewport(event.panDelta);
          }
        },
        onPointerPanZoomEnd: (_) {
          _panZoomBaseZoom = null;
        },
        child: const SizedBox.expand(),
      ),
    );
  }

  void _handlePointerDown(PointerDownEvent event) {
    if (_activePointer != null) return;
    widget.onFocusRequested();
    _activePointer = event.pointer;

    final screen = event.localPosition;
    final world = widget.viewport.screenToWorld(screen);
    final canvas = widget.viewport.worldToCanvas(world, widget.artboard);

    if (_shouldPan(event)) {
      widget.interaction.begin(
        TransformSession(
          mode: CanvasInteractionMode.panning,
          startWorldPointer: world,
          startCanvasPointer: canvas,
        ),
      );
      _lastPanScreen = screen;
      _setCursor(SystemMouseCursors.grabbing);
      return;
    }

    if (!widget.editingEnabled) return;

    final hit = _hitTest.hitTest(
      scene: widget.displayScene,
      artboard: widget.artboard,
      worldPoint: world,
      zoom: widget.viewport.zoom,
      selectedObjectIds: widget.editorState.selectedLayerIds,
      artboardSelected: widget.artboardSelected,
    );

    switch (hit.type) {
      case CanvasHitTargetType.objectResizeHandle:
        _beginObjectResize(hit, world, canvas);
        break;
      case CanvasHitTargetType.objectRotateHandle:
        _beginObjectRotate(hit, world, canvas);
        break;
      case CanvasHitTargetType.artboardResizeHandle:
        _beginArtboardResize(hit, world, canvas);
        break;
      case CanvasHitTargetType.object:
        _beginObjectDrag(hit.objectId!, world, canvas);
        break;
      case CanvasHitTargetType.artboard:
        widget.onSelectionChanged(_selection.selectArtboard(widget.notifier));
        widget.interaction.end();
        break;
      case CanvasHitTargetType.none:
        widget.onSelectionChanged(_selection.clear(widget.notifier));
        widget.interaction.end();
        break;
    }

    _updateCursorForHit(hit);
  }

  void _handlePointerMove(PointerMoveEvent event) {
    if (_activePointer != event.pointer) return;
    final session = widget.interaction.session;
    if (session == null) return;

    final screen = event.localPosition;
    final world = widget.viewport.screenToWorld(screen);
    final canvas = widget.viewport.worldToCanvas(world, widget.artboard);

    switch (session.mode) {
      case CanvasInteractionMode.panning:
        final last = _lastPanScreen;
        if (last != null) {
          widget.viewport.panViewport(screen - last);
        }
        _lastPanScreen = screen;
        break;
      case CanvasInteractionMode.draggingObject:
        final starts = _startPositions;
        if (starts == null) return;
        final delta = canvas - session.startCanvasPointer;
        if (!_ensureLiveEdit(delta)) return;
        widget.notifier.liveMoveLayers(starts, delta.dx, delta.dy);
        _updateLiveAutoKeyframes();
        break;
      case CanvasInteractionMode.resizingObject:
        final start = _startObject;
        final handle = session.handle;
        if (start == null || handle == null) return;
        final delta = canvas - session.startCanvasPointer;
        if (!_ensureLiveEdit(delta)) return;
        final next = _transform.resizeObject(
          start: start,
          handle: handle,
          startPointerCanvas: session.startCanvasPointer,
          currentPointerCanvas: canvas,
        );
        widget.notifier.liveUpdateLayer(
          start.id,
          (layer) => next.applyToLayer(layer),
        );
        _updateLiveAutoKeyframes();
        break;
      case CanvasInteractionMode.rotatingObject:
        final start = _startObject;
        if (start == null) return;
        final delta = canvas - session.startCanvasPointer;
        if (!_ensureLiveEdit(delta)) return;
        final next = _transform.rotateObject(
          start: start,
          startPointerCanvas: session.startCanvasPointer,
          currentPointerCanvas: canvas,
        );
        widget.notifier.liveUpdateLayer(
          start.id,
          (layer) => next.applyToLayer(layer),
        );
        _updateLiveAutoKeyframes();
        break;
      case CanvasInteractionMode.resizingArtboard:
        final start = _startArtboard;
        final handle = session.handle;
        if (start == null || handle == null) return;
        final delta = world - session.startWorldPointer;
        if (!_ensureLiveEdit(delta)) return;
        final next = _artboardController.resizeArtboard(
          start: start,
          handle: handle,
          startPointerWorld: session.startWorldPointer,
          currentPointerWorld: world,
        );
        widget.notifier.liveUpdateSceneMeta(
          canvasX: next.x,
          canvasY: next.y,
          canvasWidth: next.width,
          canvasHeight: next.height,
        );
        break;
      case CanvasInteractionMode.idle:
      case CanvasInteractionMode.marqueeSelection:
        break;
    }
  }

  void _handlePointerUp(PointerUpEvent event) {
    if (_activePointer != event.pointer) return;
    _resetInteraction();
  }

  void _handlePointerCancel(PointerCancelEvent event) {
    if (_activePointer != event.pointer) return;
    _resetInteraction();
  }

  void _handlePointerHover(PointerHoverEvent event) {
    if (!widget.interaction.isIdle || !widget.editingEnabled) return;
    final world = widget.viewport.screenToWorld(event.localPosition);
    final hit = _hitTest.hitTest(
      scene: widget.displayScene,
      artboard: widget.artboard,
      worldPoint: world,
      zoom: widget.viewport.zoom,
      selectedObjectIds: widget.editorState.selectedLayerIds,
      artboardSelected: widget.artboardSelected,
    );
    _updateCursorForHit(hit);
  }

  void _handlePointerSignal(PointerSignalEvent signal) {
    if (signal is! PointerScrollEvent) return;
    final isZoomModifier =
        HardwareKeyboard.instance.isControlPressed ||
        HardwareKeyboard.instance.isMetaPressed;
    if (isZoomModifier) {
      final factor = (1 - signal.scrollDelta.dy * 0.0015).clamp(0.7, 1.3);
      widget.viewport.zoomByFactor(signal.localPosition, factor.toDouble());
    } else {
      widget.viewport.panViewport(-signal.scrollDelta);
    }
  }

  void _beginObjectResize(CanvasHitResult hit, Offset world, Offset canvas) {
    final layer = widget.displayScene.layerById(hit.objectId!);
    if (layer == null || layer.locked || !layer.visible) return;
    _startObject = CanvasObjectModel.fromLayer(layer);
    _startLayerSnapshots = {layer.id: layer};
    widget.interaction.begin(
      TransformSession(
        mode: CanvasInteractionMode.resizingObject,
        objectId: layer.id,
        handle: hit.handle,
        startWorldPointer: world,
        startCanvasPointer: canvas,
      ),
    );
  }

  void _beginObjectRotate(CanvasHitResult hit, Offset world, Offset canvas) {
    final layer = widget.displayScene.layerById(hit.objectId!);
    if (layer == null || layer.locked || !layer.visible) return;
    _startObject = CanvasObjectModel.fromLayer(layer);
    _startLayerSnapshots = {layer.id: layer};
    widget.interaction.begin(
      TransformSession(
        mode: CanvasInteractionMode.rotatingObject,
        objectId: layer.id,
        startWorldPointer: world,
        startCanvasPointer: canvas,
      ),
    );
  }

  void _beginArtboardResize(CanvasHitResult hit, Offset world, Offset canvas) {
    _startArtboard = widget.artboard;
    widget.interaction.begin(
      TransformSession(
        mode: CanvasInteractionMode.resizingArtboard,
        handle: hit.handle,
        startWorldPointer: world,
        startCanvasPointer: canvas,
      ),
    );
  }

  void _beginObjectDrag(String objectId, Offset world, Offset canvas) {
    final shift = HardwareKeyboard.instance.isShiftPressed;
    final wasSelected = widget.editorState.isLayerSelected(objectId);
    final CanvasSelectionState selection;
    if (!shift && wasSelected) {
      selection = CanvasSelectionState(
        kind: CanvasSelectionKind.object,
        objectIds: widget.editorState.selectedLayerIds,
      );
    } else {
      selection = _selection.selectObject(
        notifier: widget.notifier,
        objectId: objectId,
        toggle: shift,
        currentObjectIds: widget.editorState.selectedLayerIds,
      );
    }
    widget.onSelectionChanged(selection);

    if (shift && wasSelected) {
      widget.interaction.end();
      return;
    }

    final selected = selection.objectIds.toSet();
    final movingLayers = widget.displayScene.layers.where(
      (layer) => selected.contains(layer.id) && layer.visible && !layer.locked,
    );
    _startPositions = {
      for (final layer in movingLayers) layer.id: (x: layer.x, y: layer.y),
    };
    _startLayerSnapshots = {for (final layer in movingLayers) layer.id: layer};
    if (_startPositions!.isEmpty) {
      _startLayerSnapshots = null;
      widget.interaction.end();
      return;
    }

    widget.interaction.begin(
      TransformSession(
        mode: CanvasInteractionMode.draggingObject,
        objectId: objectId,
        startWorldPointer: world,
        startCanvasPointer: canvas,
      ),
    );
  }

  bool _ensureLiveEdit(Offset delta) {
    if (delta.distance <= 0.01) return false;
    final session = widget.interaction.session;
    if (session == null) return false;
    if (!session.historyOpened) {
      widget.notifier.beginLiveEdit();
      widget.interaction.markHistoryOpened();
    }
    return true;
  }

  bool _shouldPan(PointerDownEvent event) {
    final buttons = event.buttons;
    final spacePressed = HardwareKeyboard.instance.logicalKeysPressed.contains(
      LogicalKeyboardKey.space,
    );
    return (buttons & kMiddleMouseButton) != 0 ||
        (buttons & kSecondaryButton) != 0 ||
        ((buttons & kPrimaryButton) != 0 && spacePressed);
  }

  void _resetInteraction() {
    final session = widget.interaction.session;
    final snapshots = _startLayerSnapshots;
    if (session != null &&
        session.historyOpened &&
        snapshots != null &&
        _isObjectTransform(session.mode)) {
      widget.notifier.commitCanvasAutoKeyframes(snapshots);
    }
    _activePointer = null;
    _lastPanScreen = null;
    _startPositions = null;
    _startLayerSnapshots = null;
    _startObject = null;
    _startArtboard = null;
    widget.interaction.end();
    _setCursor(SystemMouseCursors.basic);
  }

  void _updateLiveAutoKeyframes() {
    final snapshots = _startLayerSnapshots;
    if (snapshots == null) return;
    widget.notifier.commitCanvasAutoKeyframes(snapshots);
  }

  bool _isObjectTransform(CanvasInteractionMode mode) {
    return mode == CanvasInteractionMode.draggingObject ||
        mode == CanvasInteractionMode.resizingObject ||
        mode == CanvasInteractionMode.rotatingObject;
  }

  void _updateCursorForHit(CanvasHitResult hit) {
    _setCursor(switch (hit.type) {
      CanvasHitTargetType.object => SystemMouseCursors.move,
      CanvasHitTargetType.objectRotateHandle => SystemMouseCursors.grab,
      CanvasHitTargetType.objectResizeHandle => _cursorForHandle(hit.handle),
      CanvasHitTargetType.artboardResizeHandle => _cursorForHandle(hit.handle),
      CanvasHitTargetType.artboard => SystemMouseCursors.basic,
      CanvasHitTargetType.none => SystemMouseCursors.basic,
    });
  }

  MouseCursor _cursorForHandle(CanvasResizeHandle? handle) {
    return switch (handle) {
      CanvasResizeHandle.left ||
      CanvasResizeHandle.right => SystemMouseCursors.resizeLeftRight,
      CanvasResizeHandle.top ||
      CanvasResizeHandle.bottom => SystemMouseCursors.resizeUpDown,
      CanvasResizeHandle.topLeft || CanvasResizeHandle.bottomRight =>
        SystemMouseCursors.resizeUpLeftDownRight,
      CanvasResizeHandle.topRight ||
      CanvasResizeHandle.bottomLeft => SystemMouseCursors.resizeUpRightDownLeft,
      null => SystemMouseCursors.basic,
    };
  }

  void _setCursor(MouseCursor cursor) {
    if (_cursor == cursor) return;
    setState(() {
      _cursor = cursor;
    });
  }
}
