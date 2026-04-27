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
  EditorState({
    required this.scene,
    String? selectedLayerId,
    List<String> selectedLayerIds = const [],
    this.previewMode = false,
    this.projectRoot,
    this.sceneFilePath,
    this.dirty = false,
  }) : selectedLayerIds = List.unmodifiable(
         selectedLayerIds.isNotEmpty ? selectedLayerIds : [?selectedLayerId],
       );

  final SceneModel scene;
  final List<String> selectedLayerIds;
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
    return EditorState(
      scene: nextScene,
      selectedLayerIds: _validSelection(nextScene, nextSelection),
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
    state = state.copyWith(previewMode: !state.previewMode);
  }

  // ---- Selection ----
  void selectLayer(String? id) {
    state = id == null
        ? state.copyWith(clearSelection: true)
        : state.copyWith(selectedLayerId: id);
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
