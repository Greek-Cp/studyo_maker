import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../models/asset_model.dart';
import '../../../models/timeline_engine.dart';
import '../../../renderer/scene_renderer.dart';
import '../../../state/editor_state.dart';
import 'canvas_gesture_layer.dart';
import 'canvas_interaction_controller.dart';
import 'canvas_models.dart';
import 'canvas_painters.dart';
import 'viewport_controller.dart';

class CanvasEditorWidget extends StatefulWidget {
  const CanvasEditorWidget({
    super.key,
    required this.editorState,
    required this.notifier,
    required this.focusNode,
    required this.onKeyEvent,
  });

  final EditorState editorState;
  final EditorNotifier notifier;
  final FocusNode focusNode;
  final KeyEventResult Function(KeyEvent event) onKeyEvent;

  @override
  State<CanvasEditorWidget> createState() => _CanvasEditorWidgetState();
}

class _CanvasEditorWidgetState extends State<CanvasEditorWidget> {
  final _viewportKey = GlobalKey();
  final _viewport = CanvasViewportController();
  final _interaction = CanvasInteractionController();
  CanvasSelectionState _selection = const CanvasSelectionState(
    kind: CanvasSelectionKind.artboard,
  );
  bool _didCenter = false;

  @override
  void initState() {
    super.initState();
    _viewport.addListener(_rebuild);
    _interaction.addListener(_rebuild);
  }

  @override
  void dispose() {
    _viewport.removeListener(_rebuild);
    _interaction.removeListener(_rebuild);
    _viewport.dispose();
    _interaction.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final scene = widget.editorState.scene;
    final displayScene = TimelineEngine.evaluatedSceneAtFrame(
      scene,
      widget.editorState.currentFrame,
    );
    final artboard = CanvasArtboardModel.fromScene(scene);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final artboardSelected =
        widget.editorState.selectedLayerIds.isEmpty &&
        _selection.isArtboardSelected;

    return DragTarget<AssetEntry>(
      onAcceptWithDetails: (details) => _handleAssetDrop(details, artboard),
      builder: (context, candidateData, rejectedData) {
        return DecoratedBox(
          decoration: BoxDecoration(
            border: candidateData.isEmpty
                ? null
                : Border.all(
                    color: Theme.of(context).colorScheme.primary,
                    width: 2,
                  ),
          ),
          child: LayoutBuilder(
            builder: (context, constraints) {
              final viewportSize = Size(
                constraints.maxWidth,
                constraints.maxHeight,
              );
              _syncViewport(viewportSize, artboard);

              return Focus(
                focusNode: widget.focusNode,
                autofocus: true,
                onKeyEvent: (node, event) => _handleKey(event, artboard),
                child: ClipRect(
                  key: _viewportKey,
                  child: Stack(
                    children: [
                      Positioned.fill(
                        child: CustomPaint(
                          painter: CanvasPainter(
                            viewport: _viewport.state,
                            artboard: artboard,
                            isDark: isDark,
                          ),
                        ),
                      ),
                      _SceneContent(
                        editorState: widget.editorState,
                        viewport: _viewport,
                        artboard: artboard,
                      ),
                      if (!widget.editorState.previewMode)
                        Positioned.fill(
                          child: CustomPaint(
                            painter: OverlayPainter(
                              viewport: _viewport.state,
                              artboard: artboard,
                              scene: displayScene,
                              selectedLayerIds:
                                  widget.editorState.selectedLayerIds,
                              artboardSelected: artboardSelected,
                            ),
                          ),
                        ),
                      Positioned.fill(
                        child: CanvasGestureLayer(
                          editorState: widget.editorState,
                          displayScene: displayScene,
                          notifier: widget.notifier,
                          viewport: _viewport,
                          interaction: _interaction,
                          artboard: artboard,
                          artboardSelected: artboardSelected,
                          onSelectionChanged: (selection) {
                            setState(() {
                              _selection = selection;
                            });
                          },
                          editingEnabled: !widget.editorState.previewMode,
                          onFocusRequested: widget.focusNode.requestFocus,
                        ),
                      ),
                      Positioned(
                        right: 12,
                        bottom: 12,
                        child: _ZoomControls(
                          viewport: _viewport,
                          artboard: artboard,
                        ),
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
        );
      },
    );
  }

  void _handleAssetDrop(
    DragTargetDetails<AssetEntry> details,
    CanvasArtboardModel artboard,
  ) {
    final context = _viewportKey.currentContext;
    if (context == null) return;

    final entry = details.data;
    final world = _viewport.globalToWorld(context, details.offset);
    final canvas = _viewport.worldToCanvas(world, artboard);
    final maxX = math.max(0.0, artboard.width - 200);
    final maxY = math.max(0.0, artboard.height - 200);
    final x = (canvas.dx - 100).clamp(0.0, maxX).toDouble();
    final y = (canvas.dy - 100).clamp(0.0, maxY).toDouble();

    if (entry.type == AssetType.image) {
      widget.notifier.addImageLayer(
        assetPath: entry.assetPath,
        displayName: entry.displayName,
        x: x,
        y: y,
      );
    } else {
      widget.notifier.addSvgLayer(
        assetPath: entry.assetPath,
        displayName: entry.displayName,
        x: x,
        y: y,
      );
    }
  }

  void _syncViewport(Size size, CanvasArtboardModel artboard) {
    final needsSize = _viewport.state.viewportSize != size;
    final needsCenter = !_didCenter && size != Size.zero;
    if (!needsSize && !needsCenter) return;

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (needsSize) _viewport.updateViewportSize(size);
      if (!_didCenter && size != Size.zero) {
        _viewport.centerOnArtboard(artboard);
        _didCenter = true;
      }
    });
  }

  void _rebuild() {
    if (mounted) setState(() {});
  }

  KeyEventResult _handleKey(KeyEvent event, CanvasArtboardModel artboard) {
    if (event is KeyDownEvent || event is KeyRepeatEvent) {
      final meta =
          HardwareKeyboard.instance.isMetaPressed ||
          HardwareKeyboard.instance.isControlPressed;
      if (meta && event.logicalKey == LogicalKeyboardKey.digit0) {
        _viewport.setZoom(1);
        _viewport.centerOnArtboard(artboard);
        return KeyEventResult.handled;
      }
      if (meta && event.logicalKey == LogicalKeyboardKey.equal) {
        _zoomAtViewportCenter(1.1);
        return KeyEventResult.handled;
      }
      if (meta && event.logicalKey == LogicalKeyboardKey.minus) {
        _zoomAtViewportCenter(0.9);
        return KeyEventResult.handled;
      }
    }
    return widget.onKeyEvent(event);
  }

  void _zoomAtViewportCenter(double factor) {
    final center = Offset(
      _viewport.state.viewportSize.width / 2,
      _viewport.state.viewportSize.height / 2,
    );
    _viewport.zoomByFactor(center, factor);
  }
}

class _SceneContent extends StatelessWidget {
  const _SceneContent({
    required this.editorState,
    required this.viewport,
    required this.artboard,
  });

  final EditorState editorState;
  final CanvasViewportController viewport;
  final CanvasArtboardModel artboard;

  @override
  Widget build(BuildContext context) {
    final topLeft = viewport.worldToScreen(artboard.origin);
    final zoom = viewport.zoom;
    return Positioned(
      left: topLeft.dx,
      top: topLeft.dy,
      child: IgnorePointer(
        child: Transform.scale(
          scale: zoom,
          alignment: Alignment.topLeft,
          child: SizedBox(
            width: artboard.width,
            height: artboard.height,
            child: SceneRenderer(
              key: ValueKey(
                'scene-renderer-preview-${editorState.previewMode}',
              ),
              scene: editorState.scene,
              resolver: SceneAssetResolver(
                projectRoot: editorState.projectRoot,
              ),
              highlightSvgPartLayerId: editorState.highlightedSvgLayerId,
              highlightSvgPartId: editorState.highlightedSvgPartId,
              hoveredSvgPartLayerId: editorState.hoveredSvgLayerId,
              hoveredSvgPartId: editorState.hoveredSvgPartId,
              previewTimeMs: editorState.playheadMs,
              playAllAutoPlay: editorState.previewMode,
              playAllTracks: editorState.previewMode,
            ),
          ),
        ),
      ),
    );
  }
}

class _ZoomControls extends StatelessWidget {
  const _ZoomControls({required this.viewport, required this.artboard});

  final CanvasViewportController viewport;
  final CanvasArtboardModel artboard;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Theme.of(context).colorScheme.surface,
      borderRadius: BorderRadius.circular(24),
      elevation: 3,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            IconButton(
              tooltip: 'Zoom out',
              iconSize: 16,
              onPressed: () => _zoom(context, 0.9),
              icon: const Icon(Icons.remove),
            ),
            SizedBox(
              width: 52,
              child: Text(
                '${(viewport.zoom * 100).toStringAsFixed(0)}%',
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 12),
              ),
            ),
            IconButton(
              tooltip: 'Zoom in',
              iconSize: 16,
              onPressed: () => _zoom(context, 1.1),
              icon: const Icon(Icons.add),
            ),
            IconButton(
              tooltip: 'Reset zoom',
              iconSize: 16,
              onPressed: () {
                viewport.setZoom(1);
                viewport.centerOnArtboard(artboard);
              },
              icon: const Icon(Icons.center_focus_strong_outlined),
            ),
          ],
        ),
      ),
    );
  }

  void _zoom(BuildContext context, double factor) {
    final center = Offset(
      viewport.state.viewportSize.width / 2,
      viewport.state.viewportSize.height / 2,
    );
    viewport.zoomByFactor(center, factor);
  }
}
