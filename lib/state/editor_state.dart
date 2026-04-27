import 'package:flutter_riverpod/legacy.dart';
import 'package:uuid/uuid.dart';

import '../models/animation_model.dart';
import '../models/asset_model.dart';
import '../models/layer_model.dart';
import '../models/scene_model.dart';
import '../models/timeline_engine.dart';
import '../models/trigger_model.dart';

const _uuid = Uuid();

enum SvgPartHighlightSource { timeline, inspector, svgPicker, canvas }

/// Holds the editor session: current scene, selection, preview mode, history.
class EditorState {
  EditorState({
    required this.scene,
    String? selectedLayerId,
    List<String> selectedLayerIds = const [],
    this.selectedAnimationId,
    this.selectedKeyframeIndex,
    this.highlightedSvgLayerId,
    this.highlightedSvgPartId,
    this.hoveredSvgLayerId,
    this.hoveredSvgPartId,
    this.hoveredKeyframeTrackId,
    this.hoveredKeyframeIndex,
    this.svgPartHighlightSource,
    this.currentFrame = 0,
    this.playheadMs = 0,
    this.autoKeyframe = false,
    this.loopPlayback = true,
    this.previewMode = false,
    this.projectRoot,
    this.sceneFilePath,
    this.dirty = false,
  }) : selectedLayerIds = List.unmodifiable(
         selectedLayerIds.isNotEmpty ? selectedLayerIds : [?selectedLayerId],
       );

  final SceneModel scene;
  final List<String> selectedLayerIds;
  final String? selectedAnimationId;
  final int? selectedKeyframeIndex;
  final String? highlightedSvgLayerId;
  final String? highlightedSvgPartId;
  final String? hoveredSvgLayerId;
  final String? hoveredSvgPartId;
  final String? hoveredKeyframeTrackId;
  final int? hoveredKeyframeIndex;
  final SvgPartHighlightSource? svgPartHighlightSource;
  final int currentFrame;
  final int playheadMs;
  final bool autoKeyframe;
  final bool loopPlayback;
  final bool previewMode;

  /// Absolute filesystem path of the Flutter project we write assets into.
  final String? projectRoot;

  /// Absolute path of the last-saved `.scene.json` file.
  final String? sceneFilePath;

  /// Whether there are unsaved changes to the scene.
  final bool dirty;

  String? get selectedLayerId =>
      selectedLayerIds.isEmpty ? null : selectedLayerIds.last;

  LayerModel? get selectedLayer =>
      selectedLayerId == null ? null : scene.layerById(selectedLayerId!);

  List<LayerModel> get selectedLayers {
    final ids = selectedLayerIds.toSet();
    return scene.layers.where((l) => ids.contains(l.id)).toList();
  }

  bool isLayerSelected(String id) => selectedLayerIds.contains(id);

  EditorState copyWith({
    SceneModel? scene,
    String? selectedLayerId,
    List<String>? selectedLayerIds,
    bool clearSelection = false,
    String? selectedAnimationId,
    bool clearSelectedAnimation = false,
    int? selectedKeyframeIndex,
    bool clearSelectedKeyframe = false,
    String? highlightedSvgLayerId,
    String? highlightedSvgPartId,
    String? hoveredSvgLayerId,
    String? hoveredSvgPartId,
    String? hoveredKeyframeTrackId,
    int? hoveredKeyframeIndex,
    SvgPartHighlightSource? svgPartHighlightSource,
    bool clearSvgPartHighlight = false,
    bool clearSvgPartHover = false,
    bool clearKeyframeHover = false,
    int? currentFrame,
    int? playheadMs,
    bool? autoKeyframe,
    bool? loopPlayback,
    bool? previewMode,
    String? projectRoot,
    String? sceneFilePath,
    bool clearSceneFilePath = false,
    bool? dirty,
  }) {
    final nextScene = scene ?? this.scene;
    final nextSelection = clearSelection
        ? const <String>[]
        : selectedLayerIds ??
              (selectedLayerId == null
                  ? this.selectedLayerIds
                  : <String>[selectedLayerId]);
    final requestedAnimationId = clearSelectedAnimation
        ? null
        : (selectedAnimationId ?? this.selectedAnimationId);
    final nextAnimationId = _validAnimationId(nextScene, requestedAnimationId);
    final requestedKeyframeIndex = clearSelectedKeyframe
        ? null
        : (selectedKeyframeIndex ?? this.selectedKeyframeIndex);
    final nextKeyframeIndex = _validKeyframeIndex(
      nextScene,
      nextAnimationId,
      requestedKeyframeIndex,
    );

    var nextHighlightedLayerId = clearSvgPartHighlight
        ? null
        : (highlightedSvgLayerId ?? this.highlightedSvgLayerId);
    var nextHighlightedPartId = clearSvgPartHighlight
        ? null
        : (highlightedSvgPartId ?? this.highlightedSvgPartId);
    var nextHighlightSource = clearSvgPartHighlight
        ? null
        : (svgPartHighlightSource ?? this.svgPartHighlightSource);
    if (nextHighlightedLayerId != null &&
        nextScene.layerById(nextHighlightedLayerId) == null) {
      nextHighlightedLayerId = null;
      nextHighlightedPartId = null;
      nextHighlightSource = null;
    }
    if (requestedAnimationId != null && nextAnimationId == null) {
      nextHighlightedLayerId = null;
      nextHighlightedPartId = null;
      nextHighlightSource = null;
    }

    var nextHoveredLayerId = clearSvgPartHover
        ? null
        : (hoveredSvgLayerId ?? this.hoveredSvgLayerId);
    var nextHoveredPartId = clearSvgPartHover
        ? null
        : (hoveredSvgPartId ?? this.hoveredSvgPartId);
    var nextHoveredKeyframeTrackId = clearKeyframeHover
        ? null
        : (hoveredKeyframeTrackId ?? this.hoveredKeyframeTrackId);
    var nextHoveredKeyframeIndex = clearKeyframeHover
        ? null
        : (hoveredKeyframeIndex ?? this.hoveredKeyframeIndex);
    if (nextHoveredLayerId != null &&
        nextScene.layerById(nextHoveredLayerId) == null) {
      nextHoveredLayerId = null;
      nextHoveredPartId = null;
    }
    if (_validAnimationId(nextScene, nextHoveredKeyframeTrackId) == null ||
        _validKeyframeIndex(
              nextScene,
              nextHoveredKeyframeTrackId,
              nextHoveredKeyframeIndex,
            ) ==
            null) {
      nextHoveredKeyframeTrackId = null;
      nextHoveredKeyframeIndex = null;
    }

    return EditorState(
      scene: nextScene,
      selectedLayerIds: _validSelection(nextScene, nextSelection),
      selectedAnimationId: nextAnimationId,
      selectedKeyframeIndex: nextKeyframeIndex,
      highlightedSvgLayerId: nextHighlightedLayerId,
      highlightedSvgPartId: nextHighlightedPartId,
      hoveredSvgLayerId: nextHoveredLayerId,
      hoveredSvgPartId: nextHoveredPartId,
      hoveredKeyframeTrackId: nextHoveredKeyframeTrackId,
      hoveredKeyframeIndex: nextHoveredKeyframeIndex,
      svgPartHighlightSource: nextHighlightSource,
      currentFrame: (currentFrame ?? this.currentFrame).clamp(
        0,
        nextScene.totalFrames,
      ),
      playheadMs: playheadMs ?? this.playheadMs,
      autoKeyframe: autoKeyframe ?? this.autoKeyframe,
      loopPlayback: loopPlayback ?? this.loopPlayback,
      previewMode: previewMode ?? this.previewMode,
      projectRoot: projectRoot ?? this.projectRoot,
      sceneFilePath: clearSceneFilePath
          ? null
          : (sceneFilePath ?? this.sceneFilePath),
      dirty: dirty ?? this.dirty,
    );
  }

  static List<String> _validSelection(SceneModel scene, Iterable<String> ids) {
    final layerIds = scene.layers.map((l) => l.id).toSet();
    return ids.where(layerIds.contains).toList(growable: false);
  }

  static String? _validAnimationId(SceneModel scene, String? id) {
    if (id == null) return null;
    for (final layer in scene.layers) {
      if (layer.animations.any((track) => track.id == id)) return id;
    }
    return null;
  }

  static int? _validKeyframeIndex(
    SceneModel scene,
    String? animationId,
    int? index,
  ) {
    if (animationId == null || index == null || index < 0) return null;
    for (final layer in scene.layers) {
      for (final track in layer.animations) {
        if (track.id == animationId && index < track.keyframes.length) {
          return index;
        }
      }
    }
    return null;
  }
}

class EditorNotifier extends StateNotifier<EditorState> {
  EditorNotifier() : super(EditorState(scene: const SceneModel()));

  // ---- History (undo/redo) ----
  final List<SceneModel> _undo = [];
  final List<SceneModel> _redo = [];
  final List<LayerModel> _clipboard = [];
  static const int _historyLimit = 50;
  int _pasteCount = 0;

  void _pushHistory() {
    _undo.add(state.scene);
    if (_undo.length > _historyLimit) _undo.removeAt(0);
    _redo.clear();
  }

  bool get canUndo => _undo.isNotEmpty;
  bool get canRedo => _redo.isNotEmpty;
  bool get hasClipboard => _clipboard.isNotEmpty;

  void undo() {
    if (_undo.isEmpty) return;
    _redo.add(state.scene);
    final prev = _undo.removeLast();
    state = state.copyWith(scene: prev, dirty: true);
  }

  void redo() {
    if (_redo.isEmpty) return;
    _undo.add(state.scene);
    final next = _redo.removeLast();
    state = state.copyWith(scene: next, dirty: true);
  }

  // ---- Scene I/O wiring ----
  void setProjectRoot(String path) {
    state = state.copyWith(projectRoot: path);
  }

  void loadScene(SceneModel scene, {String? filePath}) {
    _undo.clear();
    _redo.clear();
    state = state.copyWith(
      scene: scene,
      clearSelection: true,
      clearSelectedAnimation: true,
      clearSelectedKeyframe: true,
      clearSvgPartHighlight: true,
      clearSvgPartHover: true,
      clearKeyframeHover: true,
      sceneFilePath: filePath,
      dirty: false,
    );
  }

  void markSaved({String? filePath}) {
    state = state.copyWith(sceneFilePath: filePath, dirty: false);
  }

  // ---- Scene-level edits ----
  void updateSceneMeta({
    String? name,
    String? widgetClassName,
    double? canvasX,
    double? canvasY,
    double? canvasWidth,
    double? canvasHeight,
    int? backgroundColor,
    double? durationSeconds,
    int? fps,
  }) {
    _pushHistory();
    state = state.copyWith(
      scene: state.scene.copyWith(
        name: name,
        widgetClassName: widgetClassName,
        canvasX: canvasX,
        canvasY: canvasY,
        canvasWidth: canvasWidth,
        canvasHeight: canvasHeight,
        backgroundColor: backgroundColor,
        durationSeconds: durationSeconds,
        fps: fps,
      ),
      dirty: true,
    );
  }

  /// Variant of [updateSceneMeta] that does NOT push history on every call.
  /// Used during drag-resize of the canvas so the stack only receives one
  /// entry (pushed once via [beginLiveEdit]).
  void liveUpdateSceneMeta({
    double? canvasX,
    double? canvasY,
    double? canvasWidth,
    double? canvasHeight,
    int? backgroundColor,
  }) {
    state = state.copyWith(
      scene: state.scene.copyWith(
        canvasX: canvasX,
        canvasY: canvasY,
        canvasWidth: canvasWidth,
        canvasHeight: canvasHeight,
        backgroundColor: backgroundColor,
      ),
      dirty: true,
    );
  }

  void togglePreview() {
    final next = !state.previewMode;
    state = state.copyWith(previewMode: next, currentFrame: 0, playheadMs: 0);
  }

  void setPlayhead(int ms) {
    final frame = TimelineEngine.msToFrame(ms, state.scene.fps);
    setCurrentFrame(frame);
  }

  void setCurrentFrame(int frame) {
    final next = frame.clamp(0, state.scene.totalFrames).toInt();
    state = state.copyWith(
      currentFrame: next,
      playheadMs: TimelineEngine.frameToMs(next, state.scene.fps),
    );
  }

  void goToStart() {
    setCurrentFrame(0);
  }

  void goToEnd() {
    setCurrentFrame(state.scene.totalFrames);
  }

  void setPlaybackRunning(bool running) {
    state = state.copyWith(previewMode: running);
  }

  void stopPlayback() {
    state = state.copyWith(previewMode: false, currentFrame: 0, playheadMs: 0);
  }

  void toggleLoopPlayback() {
    state = state.copyWith(loopPlayback: !state.loopPlayback);
  }

  int get _sceneDurationMs =>
      TimelineEngine.frameToMs(state.scene.totalFrames, state.scene.fps);

  int get _currentFrameMs =>
      TimelineEngine.frameToMs(state.currentFrame, state.scene.fps);

  void toggleAutoKeyframe() {
    state = state.copyWith(autoKeyframe: !state.autoKeyframe);
  }

  void setAutoKeyframe(bool enabled) {
    state = state.copyWith(autoKeyframe: enabled);
  }

  // ---- Selection ----
  void selectLayer(String? id) {
    if (id == null) {
      state = state.copyWith(
        clearSelection: true,
        clearSelectedAnimation: true,
        clearSelectedKeyframe: true,
        clearSvgPartHighlight: true,
        clearSvgPartHover: true,
        clearKeyframeHover: true,
      );
      return;
    }
    final shouldClearSvgPart =
        state.highlightedSvgLayerId != null &&
        state.highlightedSvgLayerId != id;
    state = state.copyWith(
      selectedLayerId: id,
      clearSelectedAnimation: shouldClearSvgPart,
      clearSelectedKeyframe: shouldClearSvgPart,
      clearSvgPartHighlight: shouldClearSvgPart,
      clearSvgPartHover: shouldClearSvgPart,
    );
  }

  void selectAnimation(String? id) {
    state = state.copyWith(
      selectedAnimationId: id,
      clearSelectedAnimation: id == null,
      clearSelectedKeyframe: true,
    );
  }

  void selectKeyframe({required String animationId, required int index}) {
    state = state.copyWith(
      selectedAnimationId: animationId,
      selectedKeyframeIndex: index,
    );
  }

  void clearSelectedKeyframe() {
    state = state.copyWith(clearSelectedKeyframe: true);
  }

  void highlightSvgPart({
    required String layerId,
    required String partId,
    required SvgPartHighlightSource source,
    String? animationId,
  }) {
    state = state.copyWith(
      highlightedSvgLayerId: layerId,
      highlightedSvgPartId: partId,
      svgPartHighlightSource: source,
      selectedAnimationId: animationId,
      clearSelectedAnimation: animationId == null,
      clearSelectedKeyframe: true,
    );
  }

  void clearSvgPartHighlight({bool clearSelectedAnimation = true}) {
    state = state.copyWith(
      clearSvgPartHighlight: true,
      clearSelectedAnimation: clearSelectedAnimation,
    );
  }

  void hoverSvgPart({required String layerId, required String partId}) {
    state = state.copyWith(
      hoveredSvgLayerId: layerId,
      hoveredSvgPartId: partId,
    );
  }

  void clearSvgPartHover() {
    state = state.copyWith(clearSvgPartHover: true);
  }

  void hoverKeyframe({required String animationId, required int index}) {
    state = state.copyWith(
      hoveredKeyframeTrackId: animationId,
      hoveredKeyframeIndex: index,
    );
  }

  void clearKeyframeHover() {
    state = state.copyWith(clearKeyframeHover: true);
  }

  void toggleLayerSelection(String id) {
    final ids = [...state.selectedLayerIds];
    if (ids.contains(id)) {
      ids.remove(id);
    } else {
      ids.add(id);
    }
    state = ids.isEmpty
        ? state.copyWith(clearSelection: true)
        : state.copyWith(selectedLayerIds: ids);
  }

  void selectLayers(Iterable<String> ids) {
    final next = ids.toList(growable: false);
    state = next.isEmpty
        ? state.copyWith(clearSelection: true)
        : state.copyWith(selectedLayerIds: next);
  }

  // ---- Layer CRUD ----
  LayerModel addLayer(LayerModel layer) {
    _pushHistory();
    final normalizedLayer = layer.startFrame == 0 && layer.endFrame == 150
        ? layer.copyWith(endFrame: state.scene.totalFrames)
        : layer;
    final layers = [...state.scene.layers, normalizedLayer];
    state = state.copyWith(
      scene: state.scene.copyWith(layers: layers),
      selectedLayerId: normalizedLayer.id,
      dirty: true,
    );
    return normalizedLayer;
  }

  LayerModel addImageLayer({
    required String assetPath,
    required String displayName,
    double x = 40,
    double y = 40,
  }) {
    return addLayer(
      LayerModel(
        id: _uuid.v4(),
        name: displayName,
        type: LayerType.image,
        assetPath: assetPath,
        x: x,
        y: y,
        width: 200,
        height: 200,
      ),
    );
  }

  LayerModel addSvgLayer({
    required String assetPath,
    required String displayName,
    double x = 40,
    double y = 40,
  }) {
    return addLayer(
      LayerModel(
        id: _uuid.v4(),
        name: displayName,
        type: LayerType.svg,
        assetPath: assetPath,
        x: x,
        y: y,
        width: 200,
        height: 200,
        svgState: const SvgStateConfig(parts: []),
      ),
    );
  }

  LayerModel addRectangleLayer() {
    return addLayer(
      LayerModel(
        id: _uuid.v4(),
        name: 'Rectangle',
        type: LayerType.rectangle,
        x: 80,
        y: 80,
        width: 160,
        height: 120,
        color: 0xFF3F51B5,
      ),
    );
  }

  LayerModel addTextLayer() {
    return addLayer(
      LayerModel(
        id: _uuid.v4(),
        name: 'Text',
        type: LayerType.text,
        x: 80,
        y: 80,
        width: 240,
        height: 60,
        text: 'Hello',
        color: 0xFF202020,
        textAlign: TextAlignMode.center,
      ),
    );
  }

  void updateLayer(
    String id,
    LayerModel Function(LayerModel) update, {
    bool pushHistory = true,
  }) {
    final idx = state.scene.layers.indexWhere((l) => l.id == id);
    if (idx < 0) return;
    if (pushHistory) _pushHistory();
    final next = [...state.scene.layers];
    next[idx] = update(next[idx]);
    state = state.copyWith(
      scene: state.scene.copyWith(layers: next),
      dirty: true,
    );
  }

  /// Live update (no history push) — used during drag so we don't flood undo.
  void liveUpdateLayer(String id, LayerModel Function(LayerModel) update) {
    updateLayer(id, update, pushHistory: false);
  }

  void moveSelectedLayers(double dx, double dy) {
    if (state.selectedLayerIds.isEmpty) return;
    final before = {
      for (final id in state.selectedLayerIds)
        if (state.scene.layerById(id) != null) id: state.scene.layerById(id)!,
    };
    _pushHistory();
    final selected = state.selectedLayerIds.toSet();
    final next = state.scene.layers.map((l) {
      if (!selected.contains(l.id) || l.locked || !l.visible) return l;
      return l.copyWith(x: l.x + dx, y: l.y + dy);
    }).toList();
    state = state.copyWith(
      scene: state.scene.copyWith(layers: next),
      dirty: true,
    );
    commitCanvasAutoKeyframes(before);
  }

  void liveMoveLayers(
    Map<String, ({double x, double y})> startPositions,
    double dx,
    double dy,
  ) {
    if (startPositions.isEmpty) return;
    final next = state.scene.layers.map((l) {
      final start = startPositions[l.id];
      if (start == null || l.locked || !l.visible) return l;
      return l.copyWith(x: start.x + dx, y: start.y + dy);
    }).toList();
    state = state.copyWith(
      scene: state.scene.copyWith(layers: next),
      dirty: true,
    );
  }

  void setLayerPosition(String id, {double? x, double? y}) {
    final before = state.scene.layerById(id);
    if (before == null) return;
    updateLayer(id, (layer) => layer.copyWith(x: x, y: y));
    final after = state.scene.layerById(id);
    if (after != null) {
      _maybeAutoKeyframeLayerChange(before, after, pushHistory: false);
    }
  }

  void setLayerSize(String id, {double? width, double? height}) {
    final before = state.scene.layerById(id);
    if (before == null) return;
    updateLayer(id, (layer) => layer.copyWith(width: width, height: height));
    final after = state.scene.layerById(id);
    if (after != null) {
      _maybeAutoKeyframeLayerChange(before, after, pushHistory: false);
    }
  }

  void setLayerRotation(String id, double rotation) {
    final before = state.scene.layerById(id);
    if (before == null) return;
    updateLayer(id, (layer) => layer.copyWith(rotation: rotation));
    final after = state.scene.layerById(id);
    if (after != null) {
      _maybeAutoKeyframeLayerChange(before, after, pushHistory: false);
    }
  }

  void setLayerOpacity(String id, double opacity) {
    final before = state.scene.layerById(id);
    if (before == null) return;
    updateLayer(id, (layer) => layer.copyWith(opacity: opacity));
    final after = state.scene.layerById(id);
    if (after != null) {
      _maybeAutoKeyframeLayerChange(before, after, pushHistory: false);
    }
  }

  void commitCanvasAutoKeyframes(Map<String, LayerModel> beforeById) {
    if (beforeById.isEmpty) return;
    for (final entry in beforeById.entries) {
      final after = state.scene.layerById(entry.key);
      if (after == null) continue;
      _maybeAutoKeyframeLayerChange(entry.value, after, pushHistory: false);
    }
  }

  void _maybeAutoKeyframeLayerChange(
    LayerModel before,
    LayerModel after, {
    required bool pushHistory,
  }) {
    if (before.locked || !before.visible) return;
    if (before.x != after.x || before.y != after.y) {
      final property = SvgPartAnimationProperty.position;
      if (_shouldWritePropertyKeyframe(after.id, property)) {
        upsertPropertyKeyframe(
          layerId: after.id,
          property: property,
          value: after.x,
          valueY: after.y,
          initialValue: before.x,
          initialValueY: before.y,
          pushHistory: pushHistory,
        );
        pushHistory = false;
      }
    }
    if (before.width != after.width || before.height != after.height) {
      final sx = before.width == 0 ? 1.0 : after.width / before.width;
      final sy = before.height == 0 ? 1.0 : after.height / before.height;
      final property = SvgPartAnimationProperty.scale;
      if (_shouldWritePropertyKeyframe(after.id, property)) {
        upsertPropertyKeyframe(
          layerId: after.id,
          property: property,
          value: sx,
          valueY: sy,
          initialValue: 1,
          initialValueY: 1,
          pushHistory: pushHistory,
        );
        pushHistory = false;
      }
    }
    if (before.rotation != after.rotation) {
      final property = SvgPartAnimationProperty.rotation;
      if (_shouldWritePropertyKeyframe(after.id, property)) {
        upsertPropertyKeyframe(
          layerId: after.id,
          property: property,
          value: after.rotation * 180 / 3.141592653589793,
          initialValue: before.rotation * 180 / 3.141592653589793,
          pushHistory: pushHistory,
        );
        pushHistory = false;
      }
    }
    if (before.opacity != after.opacity) {
      final property = SvgPartAnimationProperty.opacity;
      if (_shouldWritePropertyKeyframe(after.id, property)) {
        upsertPropertyKeyframe(
          layerId: after.id,
          property: property,
          value: after.opacity,
          initialValue: before.opacity,
          pushHistory: pushHistory,
        );
      }
    }
  }

  bool _shouldWritePropertyKeyframe(
    String layerId,
    SvgPartAnimationProperty property,
  ) {
    if (state.autoKeyframe) return true;
    final layer = state.scene.layerById(layerId);
    if (layer == null) return false;
    final track = TimelineEngine.findPropertyTrack(layer, property);
    if (track == null) return false;
    return TimelineEngine.hasKeyframeAtFrame(
      track,
      state.currentFrame,
      state.scene.fps,
    );
  }

  ({double x, double? y}) _layerPropertyValue(
    LayerModel layer,
    SvgPartAnimationProperty property,
  ) {
    switch (property) {
      case SvgPartAnimationProperty.position:
        return (x: layer.x, y: layer.y);
      case SvgPartAnimationProperty.scale:
        return (x: layer.scaleX, y: layer.scaleY);
      case SvgPartAnimationProperty.rotation:
        return (x: layer.rotation * 180 / 3.141592653589793, y: null);
      case SvgPartAnimationProperty.opacity:
        return (x: layer.opacity, y: null);
      case SvgPartAnimationProperty.anchor:
        return (
          x: layer.anchorX ?? layer.width / 2,
          y: layer.anchorY ?? layer.height / 2,
        );
      case SvgPartAnimationProperty.translateX:
        return (x: 0, y: null);
      case SvgPartAnimationProperty.translateY:
        return (x: 0, y: null);
      case SvgPartAnimationProperty.scaleX:
        return (x: layer.scaleX, y: null);
      case SvgPartAnimationProperty.scaleY:
        return (x: layer.scaleY, y: null);
    }
  }

  /// Commit a drag — snapshots current state so a single undo reverts it.
  void commitLiveEdit() {
    _pushHistory();
    // The mutation already happened via liveUpdateLayer; history captures
    // the post-edit state as the new baseline point. That's fine because
    // the previous pushHistory'd entry is the pre-drag state.
  }

  /// Capture a history checkpoint BEFORE a live edit begins, so undo brings
  /// us back to before the drag started.
  void beginLiveEdit() {
    _pushHistory();
  }

  void deleteLayer(String id) {
    deleteLayers([id]);
  }

  void deleteSelectedLayers() {
    deleteLayers(state.selectedLayerIds);
  }

  void deleteLayers(Iterable<String> ids) {
    final toDelete = ids.toSet();
    if (toDelete.isEmpty) return;
    _pushHistory();
    final layers = state.scene.layers
        .where((l) => !toDelete.contains(l.id))
        .toList();
    // Remove triggers pointing to the deleted layer.
    final triggers = state.scene.triggers
        .where((t) => !toDelete.contains(t.targetLayerId))
        .toList();
    state = state.copyWith(
      scene: state.scene.copyWith(layers: layers, triggers: triggers),
      selectedLayerIds: state.selectedLayerIds
          .where((id) => !toDelete.contains(id))
          .toList(),
      dirty: true,
    );
  }

  void duplicateLayer(String id) {
    duplicateLayers([id]);
  }

  void duplicateSelectedLayers() {
    duplicateLayers(state.selectedLayerIds);
  }

  void duplicateLayers(Iterable<String> ids) {
    final toDuplicate = ids.toSet();
    if (toDuplicate.isEmpty) return;
    final sources = state.scene.layers
        .where((l) => toDuplicate.contains(l.id))
        .toList();
    if (sources.isEmpty) return;
    _pushHistory();
    final cloneIds = <String>[];
    final clones = sources.map((src) {
      final id = _uuid.v4();
      cloneIds.add(id);
      return src.copyWith(
        id: id,
        name: '${src.name} copy',
        x: src.x + 16,
        y: src.y + 16,
      );
    }).toList();
    state = state.copyWith(
      scene: state.scene.copyWith(layers: [...state.scene.layers, ...clones]),
      selectedLayerIds: cloneIds,
      dirty: true,
    );
  }

  void copySelectedLayers() {
    copyLayers(state.selectedLayerIds);
  }

  void copyLayers(Iterable<String> ids) {
    final toCopy = ids.toSet();
    _clipboard
      ..clear()
      ..addAll(state.scene.layers.where((l) => toCopy.contains(l.id)));
    _pasteCount = 0;
  }

  void pasteClipboard() {
    if (_clipboard.isEmpty) return;
    _pushHistory();
    _pasteCount += 1;
    final offset = 16.0 * _pasteCount;
    final cloneIds = <String>[];
    final clones = _clipboard.map((src) {
      final id = _uuid.v4();
      cloneIds.add(id);
      return src.copyWith(
        id: id,
        name: '${src.name} copy',
        x: src.x + offset,
        y: src.y + offset,
      );
    }).toList();
    state = state.copyWith(
      scene: state.scene.copyWith(layers: [...state.scene.layers, ...clones]),
      selectedLayerIds: cloneIds,
      dirty: true,
    );
  }

  void reorderLayer(int oldIndex, int newIndex) {
    if (oldIndex == newIndex) return;
    _pushHistory();
    final list = [...state.scene.layers];
    if (newIndex > oldIndex) newIndex -= 1;
    final item = list.removeAt(oldIndex);
    list.insert(newIndex, item);
    state = state.copyWith(
      scene: state.scene.copyWith(layers: list),
      dirty: true,
    );
  }

  void moveLayerUp(String id) {
    final idx = state.scene.layers.indexWhere((l) => l.id == id);
    if (idx < 0 || idx == state.scene.layers.length - 1) return;
    _pushHistory();
    final list = [...state.scene.layers];
    final item = list.removeAt(idx);
    list.insert(idx + 1, item);
    state = state.copyWith(
      scene: state.scene.copyWith(layers: list),
      dirty: true,
    );
  }

  void moveLayerDown(String id) {
    final idx = state.scene.layers.indexWhere((l) => l.id == id);
    if (idx <= 0) return;
    _pushHistory();
    final list = [...state.scene.layers];
    final item = list.removeAt(idx);
    list.insert(idx - 1, item);
    state = state.copyWith(
      scene: state.scene.copyWith(layers: list),
      dirty: true,
    );
  }

  // ---- Animations ----
  static const editableAnimationProperties = <SvgPartAnimationProperty>[
    SvgPartAnimationProperty.position,
    SvgPartAnimationProperty.scale,
    SvgPartAnimationProperty.rotation,
    SvgPartAnimationProperty.opacity,
    SvgPartAnimationProperty.anchor,
  ];

  AnimationTrack addAnimation(
    String layerId,
    AnimationPreset preset, {
    String? targetSvgElementId,
    String? name,
  }) {
    final track = AnimationTrack(
      id: _uuid.v4(),
      name: name ?? preset.label,
      preset: preset,
      durationMs: preset.defaultDurationMs,
      targetSvgElementId: targetSvgElementId,
    );
    updateLayer(layerId, (l) {
      return l.copyWith(animations: [...l.animations, track]);
    });
    return track;
  }

  AnimationTrack addLayerPropertyAnimation({
    required String layerId,
    required SvgPartAnimationProperty property,
    String? name,
  }) {
    final layer = state.scene.layerById(layerId);
    if (layer == null) {
      return AnimationTrack(
        id: _uuid.v4(),
        name: name ?? property.label,
        preset: AnimationPreset.none,
      );
    }
    final duration = _sceneDurationMs;
    final initial = _layerPropertyValue(layer, property);
    final track = AnimationTrack(
      id: _uuid.v4(),
      name: name ?? property.label,
      preset: AnimationPreset.none,
      durationMs: duration,
      autoPlay: true,
      property: property,
      keyframes: [
        AnimationKeyframe(timeMs: 0, value: initial.x, valueY: initial.y),
        AnimationKeyframe(
          timeMs: duration,
          value: initial.x,
          valueY: initial.y,
        ),
      ],
    );
    updateLayer(layerId, (l) {
      return l.copyWith(animations: [...l.animations, track]);
    });
    state = state.copyWith(selectedAnimationId: track.id);
    return track;
  }

  AnimationTrack addSvgPartAnimation({
    required String layerId,
    required String partId,
    required SvgPartAnimationProperty property,
    String? name,
    double? pivotX,
    double? pivotY,
  }) {
    final duration = _sceneDurationMs;
    final base = property == SvgPartAnimationProperty.scale
        ? 1.0
        : property.defaultValue;
    final y = property.isVector ? base : null;
    final track = AnimationTrack(
      id: _uuid.v4(),
      name: name ?? '$partId · ${property.label}',
      preset: AnimationPreset.none,
      durationMs: duration,
      autoPlay: true,
      targetSvgElementId: partId,
      property: property,
      pivotX: pivotX,
      pivotY: pivotY,
      keyframes: [
        AnimationKeyframe(timeMs: 0, value: base, valueY: y),
        AnimationKeyframe(timeMs: duration, value: base, valueY: y),
      ],
    );
    updateLayer(layerId, (l) {
      return l.copyWith(animations: [...l.animations, track]);
    });
    state = state.copyWith(selectedAnimationId: track.id);
    highlightSvgPart(
      layerId: layerId,
      partId: partId,
      source: SvgPartHighlightSource.inspector,
      animationId: track.id,
    );
    return track;
  }

  void updateAnimation(
    String layerId,
    String trackId,
    AnimationTrack Function(AnimationTrack) u, {
    bool pushHistory = true,
  }) {
    updateLayer(layerId, (l) {
      final next = l.animations.map((a) {
        if (a.id != trackId) return a;
        return u(a);
      }).toList();
      return l.copyWith(animations: next);
    }, pushHistory: pushHistory);
  }

  void upsertKeyframe({
    required String layerId,
    required String trackId,
    required int timeMs,
    required double value,
    double? valueY,
    AnimationKeyframeEasing easing = AnimationKeyframeEasing.linear,
    bool pushHistory = true,
  }) {
    var selectedIndex = -1;
    updateAnimation(layerId, trackId, (track) {
      final frames = [...track.keyframes];
      final idx = frames.indexWhere((f) => f.timeMs == timeMs);
      final frame = AnimationKeyframe(
        timeMs: timeMs,
        value: value,
        valueY: valueY,
        easing: idx >= 0 ? frames[idx].easing : easing,
      );
      if (idx >= 0) {
        frames[idx] = frame;
      } else {
        frames.add(frame);
      }
      frames.sort((a, b) => a.timeMs.compareTo(b.timeMs));
      selectedIndex = frames.indexWhere((f) => f.timeMs == timeMs);
      return track.copyWith(keyframes: frames);
    }, pushHistory: pushHistory);
    state = state.copyWith(
      selectedAnimationId: trackId,
      selectedKeyframeIndex: selectedIndex < 0 ? null : selectedIndex,
    );
  }

  void upsertPropertyKeyframe({
    required String layerId,
    required SvgPartAnimationProperty property,
    required double value,
    double? valueY,
    String? targetSvgElementId,
    String? name,
    double? initialValue,
    double? initialValueY,
    bool pushHistory = true,
  }) {
    final layer = state.scene.layerById(layerId);
    if (layer == null) return;
    var track = layer.animations.firstWhere(
      (a) =>
          a.property == property && a.targetSvgElementId == targetSvgElementId,
      orElse: () =>
          AnimationTrack(id: '', name: '', preset: AnimationPreset.none),
    );
    if (track.id.isEmpty) {
      final base = initialValue ?? property.defaultValue;
      track = AnimationTrack(
        id: _uuid.v4(),
        name: name ?? property.label,
        preset: AnimationPreset.none,
        durationMs: _sceneDurationMs,
        autoPlay: true,
        targetSvgElementId: targetSvgElementId,
        property: property,
        keyframes: [
          AnimationKeyframe(timeMs: 0, value: base, valueY: initialValueY),
        ],
      );
      updateLayer(
        layerId,
        (l) => l.copyWith(animations: [...l.animations, track]),
        pushHistory: pushHistory,
      );
      pushHistory = false;
    }
    upsertKeyframe(
      layerId: layerId,
      trackId: track.id,
      timeMs: _currentFrameMs,
      value: value,
      valueY: valueY,
      pushHistory: pushHistory,
    );
  }

  bool hasPropertyKeyframeAtCurrentFrame(
    LayerModel layer,
    SvgPartAnimationProperty property, {
    String? targetSvgElementId,
  }) {
    final track = TimelineEngine.findPropertyTrack(
      layer,
      property,
      targetSvgElementId: targetSvgElementId,
    );
    if (track == null) return false;
    return TimelineEngine.hasKeyframeAtFrame(
      track,
      state.currentFrame,
      state.scene.fps,
    );
  }

  void togglePropertyKeyframeAtCurrentFrame({
    required String layerId,
    required SvgPartAnimationProperty property,
    double? value,
    double? valueY,
    String? targetSvgElementId,
  }) {
    final layer = state.scene.layerById(layerId);
    if (layer == null) return;
    final track = TimelineEngine.findPropertyTrack(
      layer,
      property,
      targetSvgElementId: targetSvgElementId,
    );
    if (track != null &&
        TimelineEngine.hasKeyframeAtFrame(
          track,
          state.currentFrame,
          state.scene.fps,
        )) {
      deleteKeyframeAtCurrentFrame(
        layerId: layerId,
        property: property,
        targetSvgElementId: targetSvgElementId,
      );
      return;
    }
    final current = value == null
        ? TimelineEngine.layerPropertyValue(
            state.scene,
            layer,
            property,
            state.currentFrame,
            targetSvgElementId: targetSvgElementId,
          )
        : TimelinePropertyValue(value, valueY);
    final initial = TimelineEngine.defaultLayerPropertyValue(layer, property);
    upsertPropertyKeyframe(
      layerId: layerId,
      property: property,
      targetSvgElementId: targetSvgElementId,
      value: current.x,
      valueY: property.isVector ? (current.y ?? current.x) : null,
      initialValue: initial.x,
      initialValueY: initial.y,
    );
  }

  void deleteKeyframeAtCurrentFrame({
    required String layerId,
    required SvgPartAnimationProperty property,
    String? targetSvgElementId,
  }) {
    final layer = state.scene.layerById(layerId);
    if (layer == null) return;
    final track = TimelineEngine.findPropertyTrack(
      layer,
      property,
      targetSvgElementId: targetSvgElementId,
    );
    if (track == null) return;
    final localFrame =
        state.currentFrame -
        TimelineEngine.trackStartFrame(track, state.scene.fps);
    final localMs = TimelineEngine.localFrameToMs(localFrame, state.scene.fps);
    updateAnimation(layerId, track.id, (track) {
      return track.copyWith(
        keyframes: track.keyframes
            .where((keyframe) => keyframe.timeMs != localMs)
            .toList(),
      );
    });
    state = state.copyWith(clearSelectedKeyframe: true);
  }

  void moveKeyframe({
    required String layerId,
    required String trackId,
    required int keyframeIndex,
    required int globalFrame,
    bool pushHistory = true,
  }) {
    final layer = state.scene.layerById(layerId);
    if (layer == null) return;
    final track = layer.animations.firstWhere(
      (animation) => animation.id == trackId,
      orElse: () =>
          AnimationTrack(id: '', name: '', preset: AnimationPreset.none),
    );
    if (track.id.isEmpty || keyframeIndex < 0) return;
    final trackStart = TimelineEngine.trackStartFrame(track, state.scene.fps);
    final localFrame = (globalFrame - trackStart).clamp(
      0,
      TimelineEngine.trackDurationFrames(track, state.scene.fps),
    );
    final localMs = TimelineEngine.localFrameToMs(localFrame, state.scene.fps);
    var selectedIndex = -1;
    updateAnimation(layerId, trackId, (track) {
      if (keyframeIndex >= track.keyframes.length) return track;
      final frames = [...track.keyframes];
      final moved = frames[keyframeIndex].copyWith(timeMs: localMs);
      frames[keyframeIndex] = moved;
      frames.sort((a, b) => a.timeMs.compareTo(b.timeMs));
      selectedIndex = frames.indexOf(moved);
      return track.copyWith(keyframes: frames);
    }, pushHistory: pushHistory);
    state = state.copyWith(
      selectedAnimationId: trackId,
      selectedKeyframeIndex: selectedIndex < 0 ? null : selectedIndex,
    );
  }

  void deleteAnimation(String layerId, String trackId) {
    updateLayer(layerId, (l) {
      return l.copyWith(
        animations: l.animations.where((a) => a.id != trackId).toList(),
      );
    });
    final triggers = state.scene.triggers
        .where((t) => !(t.targetLayerId == layerId && t.animationId == trackId))
        .toList();
    state = state.copyWith(scene: state.scene.copyWith(triggers: triggers));
    if (state.selectedAnimationId == trackId) {
      state = state.copyWith(
        clearSelectedAnimation: true,
        clearSelectedKeyframe: true,
        clearSvgPartHighlight: true,
        clearKeyframeHover: true,
      );
    }
  }

  // ---- Triggers ----
  TriggerModel addTrigger({
    required TriggerEvent event,
    required String targetLayerId,
    required String animationId,
    String? signalName,
  }) {
    final trig = TriggerModel(
      id: _uuid.v4(),
      event: event,
      targetLayerId: targetLayerId,
      animationId: animationId,
      signalName: signalName,
    );
    _pushHistory();
    state = state.copyWith(
      scene: state.scene.copyWith(triggers: [...state.scene.triggers, trig]),
      dirty: true,
    );
    return trig;
  }

  void updateTrigger(String id, TriggerModel Function(TriggerModel) u) {
    final idx = state.scene.triggers.indexWhere((t) => t.id == id);
    if (idx < 0) return;
    _pushHistory();
    final list = [...state.scene.triggers];
    list[idx] = u(list[idx]);
    state = state.copyWith(
      scene: state.scene.copyWith(triggers: list),
      dirty: true,
    );
  }

  void deleteTrigger(String id) {
    _pushHistory();
    final list = state.scene.triggers.where((t) => t.id != id).toList();
    state = state.copyWith(
      scene: state.scene.copyWith(triggers: list),
      dirty: true,
    );
  }

  // ---- Assets ----
  void registerAsset(AssetEntry entry) {
    final existing = state.scene.assets.entries.indexWhere(
      (e) => e.assetPath == entry.assetPath,
    );
    final list = [...state.scene.assets.entries];
    if (existing >= 0) {
      list[existing] = entry;
    } else {
      list.add(entry);
    }
    _pushHistory();
    state = state.copyWith(
      scene: state.scene.copyWith(
        assets: state.scene.assets.copyWith(entries: list),
      ),
      dirty: true,
    );
  }

  void removeAsset(String assetPath) {
    _pushHistory();
    final entries = state.scene.assets.entries
        .where((e) => e.assetPath != assetPath)
        .toList();
    // Detach any layer using this asset.
    final layers = state.scene.layers.map((l) {
      if (l.assetPath == assetPath) {
        return l.copyWith(clearAsset: true);
      }
      return l;
    }).toList();
    state = state.copyWith(
      scene: state.scene.copyWith(
        assets: state.scene.assets.copyWith(entries: entries),
        layers: layers,
      ),
      dirty: true,
    );
  }
}

final editorProvider = StateNotifierProvider<EditorNotifier, EditorState>((
  ref,
) {
  return EditorNotifier();
});
