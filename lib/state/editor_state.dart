import 'package:flutter_riverpod/legacy.dart';
import 'package:uuid/uuid.dart';

import '../models/animation_model.dart';
import '../models/asset_model.dart';
import '../models/layer_model.dart';
import '../models/scene_model.dart';
import '../models/trigger_model.dart';

const _uuid = Uuid();

/// Holds the editor session: current scene, selection, preview mode, history.
class EditorState {
  const EditorState({
    required this.scene,
    this.selectedLayerId,
    this.previewMode = false,
    this.projectRoot,
    this.sceneFilePath,
    this.dirty = false,
  });

  final SceneModel scene;
  final String? selectedLayerId;
  final bool previewMode;

  /// Absolute filesystem path of the Flutter project we write assets into.
  final String? projectRoot;

  /// Absolute path of the last-saved `.scene.json` file.
  final String? sceneFilePath;

  /// Whether there are unsaved changes to the scene.
  final bool dirty;

  LayerModel? get selectedLayer =>
      selectedLayerId == null ? null : scene.layerById(selectedLayerId!);

  EditorState copyWith({
    SceneModel? scene,
    String? selectedLayerId,
    bool clearSelection = false,
    bool? previewMode,
    String? projectRoot,
    String? sceneFilePath,
    bool clearSceneFilePath = false,
    bool? dirty,
  }) {
    return EditorState(
      scene: scene ?? this.scene,
      selectedLayerId:
          clearSelection ? null : (selectedLayerId ?? this.selectedLayerId),
      previewMode: previewMode ?? this.previewMode,
      projectRoot: projectRoot ?? this.projectRoot,
      sceneFilePath: clearSceneFilePath
          ? null
          : (sceneFilePath ?? this.sceneFilePath),
      dirty: dirty ?? this.dirty,
    );
  }
}

class EditorNotifier extends StateNotifier<EditorState> {
  EditorNotifier() : super(EditorState(scene: const SceneModel()));

  // ---- History (undo/redo) ----
  final List<SceneModel> _undo = [];
  final List<SceneModel> _redo = [];
  static const int _historyLimit = 50;

  void _pushHistory() {
    _undo.add(state.scene);
    if (_undo.length > _historyLimit) _undo.removeAt(0);
    _redo.clear();
  }

  bool get canUndo => _undo.isNotEmpty;
  bool get canRedo => _redo.isNotEmpty;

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
      sceneFilePath: filePath,
      dirty: false,
    );
  }

  void markSaved({String? filePath}) {
    state = state.copyWith(
      sceneFilePath: filePath,
      dirty: false,
    );
  }

  // ---- Scene-level edits ----
  void updateSceneMeta({
    String? name,
    String? widgetClassName,
    double? canvasWidth,
    double? canvasHeight,
    int? backgroundColor,
  }) {
    _pushHistory();
    state = state.copyWith(
      scene: state.scene.copyWith(
        name: name,
        widgetClassName: widgetClassName,
        canvasWidth: canvasWidth,
        canvasHeight: canvasHeight,
        backgroundColor: backgroundColor,
      ),
      dirty: true,
    );
  }

  /// Variant of [updateSceneMeta] that does NOT push history on every call.
  /// Used during drag-resize of the canvas so the stack only receives one
  /// entry (pushed once via [beginLiveEdit]).
  void liveUpdateSceneMeta({
    double? canvasWidth,
    double? canvasHeight,
    int? backgroundColor,
  }) {
    state = state.copyWith(
      scene: state.scene.copyWith(
        canvasWidth: canvasWidth,
        canvasHeight: canvasHeight,
        backgroundColor: backgroundColor,
      ),
      dirty: true,
    );
  }

  void togglePreview() {
    state = state.copyWith(previewMode: !state.previewMode);
  }

  // ---- Selection ----
  void selectLayer(String? id) {
    state = id == null
        ? state.copyWith(clearSelection: true)
        : state.copyWith(selectedLayerId: id);
  }

  // ---- Layer CRUD ----
  LayerModel addLayer(LayerModel layer) {
    _pushHistory();
    final layers = [...state.scene.layers, layer];
    state = state.copyWith(
      scene: state.scene.copyWith(layers: layers),
      selectedLayerId: layer.id,
      dirty: true,
    );
    return layer;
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

  void updateLayer(String id, LayerModel Function(LayerModel) update,
      {bool pushHistory = true}) {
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
    _pushHistory();
    final layers = state.scene.layers.where((l) => l.id != id).toList();
    // Remove triggers pointing to the deleted layer.
    final triggers =
        state.scene.triggers.where((t) => t.targetLayerId != id).toList();
    state = state.copyWith(
      scene: state.scene.copyWith(layers: layers, triggers: triggers),
      clearSelection: state.selectedLayerId == id,
      dirty: true,
    );
  }

  void duplicateLayer(String id) {
    final src = state.scene.layerById(id);
    if (src == null) return;
    _pushHistory();
    final clone = src.copyWith(
      id: _uuid.v4(),
      name: '${src.name} copy',
      x: src.x + 16,
      y: src.y + 16,
    );
    state = state.copyWith(
      scene: state.scene.copyWith(
        layers: [...state.scene.layers, clone],
      ),
      selectedLayerId: clone.id,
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

  void updateAnimation(
      String layerId, String trackId, AnimationTrack Function(AnimationTrack) u,
      {bool pushHistory = true}) {
    updateLayer(layerId, (l) {
      final next = l.animations.map((a) {
        if (a.id != trackId) return a;
        return u(a);
      }).toList();
      return l.copyWith(animations: next);
    }, pushHistory: pushHistory);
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
    state = state.copyWith(
      scene: state.scene.copyWith(triggers: triggers),
    );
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
      scene: state.scene.copyWith(
        triggers: [...state.scene.triggers, trig],
      ),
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
    final existing = state.scene.assets.entries
        .indexWhere((e) => e.assetPath == entry.assetPath);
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

final editorProvider =
    StateNotifierProvider<EditorNotifier, EditorState>((ref) {
  return EditorNotifier();
});
