import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/legacy.dart';

import '../../../models/asset_model.dart';
import '../../../models/layer_model.dart';
import '../../../models/scene_model.dart';
import '../../../renderer/scene_renderer.dart';
import '../../../state/editor_state.dart';

/// Viewport zoom state kept across rebuilds.
final canvasZoomProvider = StateProvider<double>((_) => 1.0);

/// Interactive scene canvas used in edit mode. Swaps to [SceneRenderer]
/// preview when the user toggles preview mode.
class EditorCanvas extends ConsumerStatefulWidget {
  const EditorCanvas({super.key});

  @override
  ConsumerState<EditorCanvas> createState() => _EditorCanvasState();
}

class _EditorCanvasState extends ConsumerState<EditorCanvas> {
  final FocusNode _focus = FocusNode();
  final ScrollController _hScroll = ScrollController();
  final ScrollController _vScroll = ScrollController();
  final GlobalKey _canvasKey = GlobalKey();
  double? _pinchBaseScale;

  @override
  void dispose() {
    _focus.dispose();
    _hScroll.dispose();
    _vScroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(editorProvider);
    final scene = state.scene;
    final scale = ref.watch(canvasZoomProvider);
    final workspaceSize = _workspaceSize(state, scene);

    return DragTarget<AssetEntry>(
      onAcceptWithDetails: (details) {
        final entry = details.data;
        final notifier = ref.read(editorProvider.notifier);
        final currentScale = ref.read(canvasZoomProvider);

        // Compute drop position in canvas-local coordinates.
        final canvasRO =
            _canvasKey.currentContext?.findRenderObject() as RenderBox?;
        double x = 40, y = 40;
        if (canvasRO != null) {
          final local = canvasRO.globalToLocal(details.offset);
          final maxX = math.max(0.0, scene.canvasWidth - 200);
          final maxY = math.max(0.0, scene.canvasHeight - 200);
          // Center the 200x200 layer on the drop point.
          x = (local.dx / currentScale - 100).clamp(0.0, maxX).toDouble();
          y = (local.dy / currentScale - 100).clamp(0.0, maxY).toDouble();
        }

        if (entry.type == AssetType.image) {
          notifier.addImageLayer(
            assetPath: entry.assetPath,
            displayName: entry.displayName,
            x: x,
            y: y,
          );
        } else {
          notifier.addSvgLayer(
            assetPath: entry.assetPath,
            displayName: entry.displayName,
            x: x,
            y: y,
          );
        }
      },
      builder: (context, candidateData, rejectedData) {
        return Container(
          color: Theme.of(context).brightness == Brightness.dark
              ? const Color(0xFF161616)
              : const Color(0xFF2B2D31),
          foregroundDecoration: candidateData.isNotEmpty
              ? BoxDecoration(
                  border: Border.all(
                    color: Theme.of(context).colorScheme.primary,
                    width: 2,
                  ),
                )
              : null,
          child: Stack(
            children: [
              Positioned.fill(
                child: Focus(
                  focusNode: _focus,
                  autofocus: true,
                  onKeyEvent: (node, event) => _handleKey(event),
                  child: Listener(
                    onPointerSignal: (signal) {
                      if (signal is PointerScrollEvent) {
                        final isZoomModifier =
                            HardwareKeyboard.instance.isControlPressed ||
                            HardwareKeyboard.instance.isMetaPressed;
                        if (isZoomModifier) {
                          final delta = -signal.scrollDelta.dy * 0.0015;
                          final newScale = (scale * (1 + delta))
                              .clamp(0.2, 5.0)
                              .toDouble();
                          ref.read(canvasZoomProvider.notifier).state =
                              newScale;
                        }
                      }
                    },
                    // macOS trackpad gestures (two-finger swipe + pinch) send
                    // PointerPanZoom* events. `scale` controls zoom; `panDelta`
                    // gives pan so we can scroll the canvas view.
                    onPointerPanZoomStart: (_) {
                      _pinchBaseScale = ref.read(canvasZoomProvider);
                    },
                    onPointerPanZoomUpdate: (e) {
                      final base = _pinchBaseScale ?? scale;
                      if (e.scale != 1.0) {
                        final v = (base * e.scale).clamp(0.2, 5.0).toDouble();
                        ref.read(canvasZoomProvider.notifier).state = v;
                      }
                      final dx = e.panDelta.dx;
                      final dy = e.panDelta.dy;
                      if (dx != 0 && _hScroll.hasClients) {
                        final pos = _hScroll.position;
                        final next = (pos.pixels - dx).clamp(
                          pos.minScrollExtent,
                          pos.maxScrollExtent,
                        );
                        _hScroll.jumpTo(next);
                      }
                      if (dy != 0 && _vScroll.hasClients) {
                        final pos = _vScroll.position;
                        final next = (pos.pixels - dy).clamp(
                          pos.minScrollExtent,
                          pos.maxScrollExtent,
                        );
                        _vScroll.jumpTo(next);
                      }
                    },
                    onPointerPanZoomEnd: (_) {
                      _pinchBaseScale = null;
                    },
                    child: GestureDetector(
                      behavior: HitTestBehavior.translucent,
                      onTap: () {
                        _focus.requestFocus();
                        ref.read(editorProvider.notifier).selectLayer(null);
                      },
                      child: Scrollbar(
                        controller: _vScroll,
                        thumbVisibility: true,
                        child: SingleChildScrollView(
                          controller: _vScroll,
                          scrollDirection: Axis.vertical,
                          child: Scrollbar(
                            controller: _hScroll,
                            thumbVisibility: true,
                            notificationPredicate: (n) => n.depth == 1,
                            child: SingleChildScrollView(
                              controller: _hScroll,
                              scrollDirection: Axis.horizontal,
                              child: Padding(
                                padding: const EdgeInsets.all(80),
                                child: Transform.scale(
                                  scale: scale,
                                  alignment: Alignment.topLeft,
                                  child: SizedBox(
                                    key: _canvasKey,
                                    width: workspaceSize.width,
                                    height: workspaceSize.height,
                                    child: _buildCanvasBody(state, scene),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              Positioned(right: 12, bottom: 12, child: _ZoomControls()),
            ],
          ),
        );
      },
    );
  }

  Size _workspaceSize(EditorState state, SceneModel scene) {
    if (state.previewMode) {
      return Size(scene.canvasWidth, scene.canvasHeight);
    }

    const margin = 80.0;
    var width = scene.canvasWidth + margin;
    var height = scene.canvasHeight + margin;
    for (final layer in scene.layers) {
      if (!layer.visible) continue;
      width = math.max(width, layer.x + layer.width + margin);
      height = math.max(height, layer.y + layer.height + margin);
    }
    return Size(width, height);
  }

  Widget _buildCanvasBody(EditorState state, SceneModel scene) {
    if (state.previewMode) {
      return SizedBox(
        width: scene.canvasWidth,
        height: scene.canvasHeight,
        child: Material(
          elevation: 4,
          child: SceneRenderer(
            scene: scene,
            resolver: SceneAssetResolver(projectRoot: state.projectRoot),
            interactive: true,
          ),
        ),
      );
    }

    final showCanvasHandles = state.selectedLayerIds.isEmpty;
    final selectedLayers = state.selectedLayers
        .where((layer) => layer.visible)
        .toList();
    return Stack(
      clipBehavior: Clip.none,
      children: [
        Positioned(
          left: 0,
          top: 0,
          width: scene.canvasWidth,
          height: scene.canvasHeight,
          child: Material(
            elevation: 4,
            child: IgnorePointer(
              child: SceneRenderer(
                scene: scene,
                resolver: SceneAssetResolver(projectRoot: state.projectRoot),
                playAllAutoPlay: false,
              ),
            ),
          ),
        ),
        for (final layer in scene.layers)
          if (layer.visible && !layer.locked)
            _LayerHitbox(key: ValueKey('hit-${layer.id}'), layer: layer),
        for (final layer in selectedLayers)
          _SelectionBorder(
            key: ValueKey('sel-border-${layer.id}'),
            layer: layer,
          ),
        if (state.selectedLayer != null && state.selectedLayer!.visible)
          _SelectionHandlesLayer(
            key: ValueKey('sel-handles-${state.selectedLayer!.id}'),
            layer: state.selectedLayer!,
          ),
        if (showCanvasHandles) _CanvasResizeHandles(scene: scene),
      ],
    );
  }

  KeyEventResult _handleKey(KeyEvent event) {
    if (event is! KeyDownEvent && event is! KeyRepeatEvent) {
      return KeyEventResult.ignored;
    }
    final state = ref.read(editorProvider);
    final notifier = ref.read(editorProvider.notifier);
    final hasSelection = state.selectedLayerIds.isNotEmpty;

    final meta =
        HardwareKeyboard.instance.isMetaPressed ||
        HardwareKeyboard.instance.isControlPressed;
    if (meta && event.logicalKey == LogicalKeyboardKey.keyZ) {
      if (HardwareKeyboard.instance.isShiftPressed) {
        notifier.redo();
      } else {
        notifier.undo();
      }
      return KeyEventResult.handled;
    }
    if (meta && event.logicalKey == LogicalKeyboardKey.keyD && hasSelection) {
      notifier.duplicateSelectedLayers();
      return KeyEventResult.handled;
    }
    if (meta && event.logicalKey == LogicalKeyboardKey.digit0) {
      ref.read(canvasZoomProvider.notifier).state = 1.0;
      return KeyEventResult.handled;
    }
    if (meta && event.logicalKey == LogicalKeyboardKey.equal) {
      final cur = ref.read(canvasZoomProvider);
      ref.read(canvasZoomProvider.notifier).state = (cur * 1.1)
          .clamp(0.2, 5.0)
          .toDouble();
      return KeyEventResult.handled;
    }
    if (meta && event.logicalKey == LogicalKeyboardKey.minus) {
      final cur = ref.read(canvasZoomProvider);
      ref.read(canvasZoomProvider.notifier).state = (cur * 0.9)
          .clamp(0.2, 5.0)
          .toDouble();
      return KeyEventResult.handled;
    }

    if (!hasSelection) return KeyEventResult.ignored;

    final step = HardwareKeyboard.instance.isShiftPressed ? 10.0 : 1.0;
    switch (event.logicalKey) {
      case LogicalKeyboardKey.delete:
      case LogicalKeyboardKey.backspace:
        notifier.deleteSelectedLayers();
        return KeyEventResult.handled;
      case LogicalKeyboardKey.arrowLeft:
        notifier.moveSelectedLayers(-step, 0);
        return KeyEventResult.handled;
      case LogicalKeyboardKey.arrowRight:
        notifier.moveSelectedLayers(step, 0);
        return KeyEventResult.handled;
      case LogicalKeyboardKey.arrowUp:
        notifier.moveSelectedLayers(0, -step);
        return KeyEventResult.handled;
      case LogicalKeyboardKey.arrowDown:
        notifier.moveSelectedLayers(0, step);
        return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }
}

// ---------------- Zoom controls ----------------

class _ZoomControls extends ConsumerWidget {
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scale = ref.watch(canvasZoomProvider);
    final onBg = Theme.of(context).colorScheme.surface;
    return Material(
      color: onBg,
      borderRadius: BorderRadius.circular(24),
      elevation: 3,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            IconButton(
              tooltip: 'Zoom out (⌘-)',
              iconSize: 16,
              onPressed: () {
                final v = (scale * 0.9).clamp(0.2, 5.0).toDouble();
                ref.read(canvasZoomProvider.notifier).state = v;
              },
              icon: const Icon(Icons.remove),
            ),
            SizedBox(
              width: 52,
              child: Text(
                '${(scale * 100).toStringAsFixed(0)}%',
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 12),
              ),
            ),
            IconButton(
              tooltip: 'Zoom in (⌘+)',
              iconSize: 16,
              onPressed: () {
                final v = (scale * 1.1).clamp(0.2, 5.0).toDouble();
                ref.read(canvasZoomProvider.notifier).state = v;
              },
              icon: const Icon(Icons.add),
            ),
            IconButton(
              tooltip: 'Reset (⌘0)',
              iconSize: 16,
              onPressed: () {
                ref.read(canvasZoomProvider.notifier).state = 1.0;
              },
              icon: const Icon(Icons.center_focus_strong_outlined),
            ),
          ],
        ),
      ),
    );
  }
}

// ---------------- Layer hitbox (drag to move / tap to select) ----------------

class _LayerHitbox extends ConsumerStatefulWidget {
  const _LayerHitbox({super.key, required this.layer});

  final LayerModel layer;

  @override
  ConsumerState<_LayerHitbox> createState() => _LayerHitboxState();
}

class _LayerHitboxState extends ConsumerState<_LayerHitbox> {
  Map<String, ({double x, double y})>? _startPositions;
  Offset _totalDelta = Offset.zero;
  Offset? _lastPointerGlobal;

  @override
  Widget build(BuildContext context) {
    final l = widget.layer;
    final scale = ref.watch(canvasZoomProvider);
    return Positioned(
      left: l.x,
      top: l.y,
      width: l.width,
      height: l.height,
      child: Transform.rotate(
        angle: l.rotation,
        child: MouseRegion(
          cursor: SystemMouseCursors.move,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: _selectForTap,
            onPanStart: (d) {
              final notifier = ref.read(editorProvider.notifier);
              var state = ref.read(editorProvider);
              if (!state.isLayerSelected(l.id)) {
                if (HardwareKeyboard.instance.isShiftPressed) {
                  notifier.toggleLayerSelection(l.id);
                } else {
                  notifier.selectLayer(l.id);
                }
                state = ref.read(editorProvider);
              }

              final selected = state.selectedLayerIds.toSet();
              final moving = state.scene.layers.where(
                (layer) =>
                    selected.contains(layer.id) &&
                    layer.visible &&
                    !layer.locked,
              );
              _startPositions = {
                for (final layer in moving) layer.id: (x: layer.x, y: layer.y),
              };
              _totalDelta = Offset.zero;
              _lastPointerGlobal = d.globalPosition;
              notifier.beginLiveEdit();
            },
            onPanUpdate: (d) {
              if (_startPositions == null || _lastPointerGlobal == null) {
                return;
              }
              // Use raw global pointer delta to avoid Transform.rotate
              // distorting the delta when dragging near canvas edges.
              final globalDelta = d.globalPosition - _lastPointerGlobal!;
              _lastPointerGlobal = d.globalPosition;
              _totalDelta += globalDelta / scale;
              ref
                  .read(editorProvider.notifier)
                  .liveMoveLayers(
                    _startPositions!,
                    _totalDelta.dx,
                    _totalDelta.dy,
                  );
            },
            onPanEnd: (_) {
              _startPositions = null;
              _totalDelta = Offset.zero;
              _lastPointerGlobal = null;
            },
            onPanCancel: () {
              _startPositions = null;
              _totalDelta = Offset.zero;
              _lastPointerGlobal = null;
            },
            child: const ColoredBox(
              color: Color(0x00000000),
              child: SizedBox.expand(),
            ),
          ),
        ),
      ),
    );
  }

  void _selectForTap() {
    final notifier = ref.read(editorProvider.notifier);
    if (HardwareKeyboard.instance.isShiftPressed) {
      notifier.toggleLayerSelection(widget.layer.id);
    } else {
      notifier.selectLayer(widget.layer.id);
    }
  }
}

// ---------------- Selection border (non-interactive) ----------------

class _SelectionBorder extends StatelessWidget {
  const _SelectionBorder({super.key, required this.layer});
  final LayerModel layer;

  @override
  Widget build(BuildContext context) {
    return Positioned(
      left: layer.x,
      top: layer.y,
      width: layer.width,
      height: layer.height,
      child: IgnorePointer(
        child: Transform.rotate(
          angle: layer.rotation,
          child: DecoratedBox(
            decoration: BoxDecoration(
              border: Border.all(color: const Color(0xFF3E8CFF), width: 1.5),
            ),
          ),
        ),
      ),
    );
  }
}

// ---------------- Selection handles (resize + rotate) ----------------

enum _HandleKind { corner, horizontal, vertical, rotate }

class _HandleSpec {
  const _HandleSpec(this.align, this.localDx, this.localDy, this.kind);
  final Alignment align;

  /// Local (pre-rotation) offset from layer center.
  final double localDx;
  final double localDy;
  final _HandleKind kind;
}

class _SelectionHandlesLayer extends ConsumerStatefulWidget {
  const _SelectionHandlesLayer({super.key, required this.layer});
  final LayerModel layer;

  @override
  ConsumerState<_SelectionHandlesLayer> createState() =>
      _SelectionHandlesLayerState();
}

class _SelectionHandlesLayerState
    extends ConsumerState<_SelectionHandlesLayer> {
  _ResizeSession? _resize;
  _RotateSession? _rotateSession;

  @override
  Widget build(BuildContext context) {
    final l = widget.layer;
    final scale = ref.watch(canvasZoomProvider);
    final halfW = l.width / 2;
    final halfH = l.height / 2;
    final center = Offset(l.x + halfW, l.y + halfH);

    final handles = <_HandleSpec>[
      _HandleSpec(Alignment.topLeft, -halfW, -halfH, _HandleKind.corner),
      _HandleSpec(Alignment.topCenter, 0, -halfH, _HandleKind.vertical),
      _HandleSpec(Alignment.topRight, halfW, -halfH, _HandleKind.corner),
      _HandleSpec(Alignment.centerLeft, -halfW, 0, _HandleKind.horizontal),
      _HandleSpec(Alignment.centerRight, halfW, 0, _HandleKind.horizontal),
      _HandleSpec(Alignment.bottomLeft, -halfW, halfH, _HandleKind.corner),
      _HandleSpec(Alignment.bottomCenter, 0, halfH, _HandleKind.vertical),
      _HandleSpec(Alignment.bottomRight, halfW, halfH, _HandleKind.corner),
    ];

    final rotateWorld =
        center + _rotate(Offset(0, -halfH - 28 / scale), l.rotation);

    // Positioned.fill so our inner Stack shares the canvas coordinate space.
    return Positioned.fill(
      child: IgnorePointer(
        ignoring: false,
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            // Stem from top-center of layer to rotate handle (non-interactive).
            IgnorePointer(
              child: CustomPaint(
                size: Size.infinite,
                painter: _StemPainter(
                  a: center + _rotate(Offset(0, -halfH), l.rotation),
                  b: rotateWorld,
                  color: const Color(0xFF3E8CFF),
                ),
              ),
            ),
            // Resize handles.
            for (final h in handles)
              _buildResizeHandle(
                center: center,
                rotation: l.rotation,
                spec: h,
                scale: scale,
              ),
            // Rotate handle.
            _buildRotateHandle(
              world: rotateWorld,
              rotation: l.rotation,
              center: center,
              scale: scale,
            ),
          ],
        ),
      ),
    );
  }

  Offset _rotate(Offset p, double angle) {
    final c = math.cos(angle);
    final s = math.sin(angle);
    return Offset(p.dx * c - p.dy * s, p.dx * s + p.dy * c);
  }

  Widget _buildResizeHandle({
    required Offset center,
    required double rotation,
    required _HandleSpec spec,
    required double scale,
  }) {
    // Visual knob size in *canvas* pixels; since the whole canvas is scaled
    // by `scale`, dividing by scale keeps the knob visually constant size
    // on screen.
    final visual = 12.0 / scale;
    final hit = 22.0 / scale;
    final world =
        center + _rotate(Offset(spec.localDx, spec.localDy), rotation);

    return Positioned(
      left: world.dx - hit / 2,
      top: world.dy - hit / 2,
      width: hit,
      height: hit,
      child: MouseRegion(
        cursor: _cursorFor(spec.kind),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onPanStart: (_) {
            ref.read(editorProvider.notifier).beginLiveEdit();
            _resize = _ResizeSession(
              startLayer: widget.layer,
              spec: spec,
              delta: Offset.zero,
            );
          },
          onPanUpdate: (d) {
            final s = _resize;
            if (s == null) return;
            _resize = s.copyWith(delta: s.delta + (d.delta / scale));
            _applyResize(_resize!);
          },
          onPanEnd: (_) => _resize = null,
          onPanCancel: () => _resize = null,
          child: Center(
            child: SizedBox(
              width: visual,
              height: visual,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: Colors.white,
                  border: Border.all(
                    color: const Color(0xFF3E8CFF),
                    width: 1.5 / scale,
                  ),
                  borderRadius: BorderRadius.circular(2 / scale),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildRotateHandle({
    required Offset world,
    required double rotation,
    required Offset center,
    required double scale,
  }) {
    final visual = 18.0 / scale;
    final hit = 28.0 / scale;
    return Positioned(
      left: world.dx - hit / 2,
      top: world.dy - hit / 2,
      width: hit,
      height: hit,
      child: MouseRegion(
        cursor: SystemMouseCursors.grab,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onPanStart: (_) {
            ref.read(editorProvider.notifier).beginLiveEdit();
            _rotateSession = _RotateSession(
              startLayer: widget.layer,
              center: center,
              handleStart: world,
              delta: Offset.zero,
            );
          },
          onPanUpdate: (d) {
            final r = _rotateSession;
            if (r == null) return;
            _rotateSession = r.copyWith(delta: r.delta + (d.delta / scale));
            _applyRotate(_rotateSession!);
          },
          onPanEnd: (_) => _rotateSession = null,
          onPanCancel: () => _rotateSession = null,
          child: Center(
            child: Container(
              width: visual,
              height: visual,
              decoration: BoxDecoration(
                color: const Color(0xFF3E8CFF),
                shape: BoxShape.circle,
                border: Border.all(color: Colors.white, width: 2 / scale),
              ),
              child: Icon(
                Icons.rotate_right,
                size: visual * 0.7,
                color: Colors.white,
              ),
            ),
          ),
        ),
      ),
    );
  }

  MouseCursor _cursorFor(_HandleKind kind) {
    switch (kind) {
      case _HandleKind.corner:
        return SystemMouseCursors.resizeUpLeftDownRight;
      case _HandleKind.horizontal:
        return SystemMouseCursors.resizeLeftRight;
      case _HandleKind.vertical:
        return SystemMouseCursors.resizeUpDown;
      case _HandleKind.rotate:
        return SystemMouseCursors.grab;
    }
  }

  void _applyResize(_ResizeSession s) {
    final start = s.startLayer;
    // Rotate pan delta back into the layer's local frame.
    final c = math.cos(-start.rotation);
    final si = math.sin(-start.rotation);
    final local = Offset(
      s.delta.dx * c - s.delta.dy * si,
      s.delta.dx * si + s.delta.dy * c,
    );

    double dwX = 0, dwY = 0, shiftX = 0, shiftY = 0;
    final a = s.spec.align;
    if (a == Alignment.topLeft) {
      shiftX = local.dx;
      shiftY = local.dy;
      dwX = -local.dx;
      dwY = -local.dy;
    } else if (a == Alignment.topCenter) {
      shiftY = local.dy;
      dwY = -local.dy;
    } else if (a == Alignment.topRight) {
      shiftY = local.dy;
      dwX = local.dx;
      dwY = -local.dy;
    } else if (a == Alignment.centerLeft) {
      shiftX = local.dx;
      dwX = -local.dx;
    } else if (a == Alignment.centerRight) {
      dwX = local.dx;
    } else if (a == Alignment.bottomLeft) {
      shiftX = local.dx;
      dwX = -local.dx;
      dwY = local.dy;
    } else if (a == Alignment.bottomCenter) {
      dwY = local.dy;
    } else if (a == Alignment.bottomRight) {
      dwX = local.dx;
      dwY = local.dy;
    }

    // Convert local shift back to world.
    final cw = math.cos(start.rotation);
    final sw = math.sin(start.rotation);
    final worldShift = Offset(
      shiftX * cw - shiftY * sw,
      shiftX * sw + shiftY * cw,
    );

    const minSize = 8.0;
    var newW = start.width + dwX;
    var newH = start.height + dwY;
    if (newW < minSize) newW = minSize;
    if (newH < minSize) newH = minSize;

    ref
        .read(editorProvider.notifier)
        .liveUpdateLayer(
          start.id,
          (layer) => layer.copyWith(
            x: start.x + worldShift.dx,
            y: start.y + worldShift.dy,
            width: newW,
            height: newH,
          ),
        );
  }

  void _applyRotate(_RotateSession r) {
    final currentPointer = r.handleStart + r.delta;
    final startAngle = math.atan2(
      r.handleStart.dy - r.center.dy,
      r.handleStart.dx - r.center.dx,
    );
    final currentAngle = math.atan2(
      currentPointer.dy - r.center.dy,
      currentPointer.dx - r.center.dx,
    );
    final delta = currentAngle - startAngle;
    ref
        .read(editorProvider.notifier)
        .liveUpdateLayer(
          r.startLayer.id,
          (layer) => layer.copyWith(rotation: r.startLayer.rotation + delta),
        );
  }
}

class _StemPainter extends CustomPainter {
  const _StemPainter({required this.a, required this.b, required this.color});
  final Offset a;
  final Offset b;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = 1.5
      ..style = PaintingStyle.stroke;
    canvas.drawLine(a, b, paint);
  }

  @override
  bool shouldRepaint(covariant _StemPainter old) =>
      old.a != a || old.b != b || old.color != color;
}

class _ResizeSession {
  const _ResizeSession({
    required this.startLayer,
    required this.spec,
    required this.delta,
  });
  final LayerModel startLayer;
  final _HandleSpec spec;
  final Offset delta;

  _ResizeSession copyWith({Offset? delta}) => _ResizeSession(
    startLayer: startLayer,
    spec: spec,
    delta: delta ?? this.delta,
  );
}

class _RotateSession {
  const _RotateSession({
    required this.startLayer,
    required this.center,
    required this.handleStart,
    required this.delta,
  });
  final LayerModel startLayer;
  final Offset center;
  final Offset handleStart;
  final Offset delta;

  _RotateSession copyWith({Offset? delta}) => _RotateSession(
    startLayer: startLayer,
    center: center,
    handleStart: handleStart,
    delta: delta ?? this.delta,
  );
}

// ---------------- Canvas resize handles ----------------

/// Three handles on the right / bottom / bottom-right edges of the scene
/// canvas that let the user interactively resize [SceneModel.canvasWidth]
/// and [SceneModel.canvasHeight] by dragging. Shown whenever no layer is
/// selected.
class _CanvasResizeHandles extends ConsumerStatefulWidget {
  const _CanvasResizeHandles({required this.scene});
  final SceneModel scene;

  @override
  ConsumerState<_CanvasResizeHandles> createState() =>
      _CanvasResizeHandlesState();
}

class _CanvasResizeHandlesState extends ConsumerState<_CanvasResizeHandles> {
  Size? _startSize;

  @override
  Widget build(BuildContext context) {
    final scene = widget.scene;
    final scale = ref.watch(canvasZoomProvider);
    final knob = 14.0 / scale;
    final w = scene.canvasWidth;
    final h = scene.canvasHeight;

    Widget handle({
      required Offset worldCenter,
      required MouseCursor cursor,
      required void Function(Offset delta) apply,
      IconData? icon,
    }) {
      return Positioned(
        left: worldCenter.dx - knob / 2,
        top: worldCenter.dy - knob / 2,
        width: knob,
        height: knob,
        child: MouseRegion(
          cursor: cursor,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onPanStart: (_) {
              ref.read(editorProvider.notifier).beginLiveEdit();
              _startSize = Size(w, h);
            },
            onPanUpdate: (d) {
              final s = _startSize;
              if (s == null) return;
              apply(d.delta / scale);
            },
            onPanEnd: (_) => _startSize = null,
            onPanCancel: () => _startSize = null,
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: Colors.white,
                border: Border.all(
                  color: const Color(0xFF7A7A7A),
                  width: 1.5 / scale,
                ),
                borderRadius: BorderRadius.circular(3 / scale),
              ),
              child: icon == null
                  ? null
                  : Icon(
                      icon,
                      size: knob * 0.7,
                      color: const Color(0xFF7A7A7A),
                    ),
            ),
          ),
        ),
      );
    }

    final notifier = ref.read(editorProvider.notifier);
    return Positioned.fill(
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          handle(
            worldCenter: Offset(w, h / 2),
            cursor: SystemMouseCursors.resizeLeftRight,
            apply: (d) {
              notifier.liveUpdateSceneMeta(
                canvasWidth: math.max(40, widget.scene.canvasWidth + d.dx),
              );
            },
          ),
          handle(
            worldCenter: Offset(w / 2, h),
            cursor: SystemMouseCursors.resizeUpDown,
            apply: (d) {
              notifier.liveUpdateSceneMeta(
                canvasHeight: math.max(40, widget.scene.canvasHeight + d.dy),
              );
            },
          ),
          handle(
            worldCenter: Offset(w, h),
            cursor: SystemMouseCursors.resizeUpLeftDownRight,
            icon: Icons.open_in_full,
            apply: (d) {
              notifier.liveUpdateSceneMeta(
                canvasWidth: math.max(40, widget.scene.canvasWidth + d.dx),
                canvasHeight: math.max(40, widget.scene.canvasHeight + d.dy),
              );
            },
          ),
        ],
      ),
    );
  }
}
