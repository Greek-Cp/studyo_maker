# AI Agent Maintenance Guide

This document is the operating manual for AI agents maintaining Studyo Maker.
It is intentionally detailed because the project has several coupled
pipelines: editor state, scene serialization, live rendering, asset import, and
Dart code export.

## How To Use This Doc

Before editing, an agent should:

1. Read `AGENTS.md`.
2. Read this document.
3. Classify the requested task using the touch map.
4. Read the owner files listed for that task.
5. Search references with `rg`.
6. Edit the smallest coherent set of files.
7. Run the relevant validation commands.

If a requested change affects the model, renderer, or exporter, assume it has
cross-pipeline impact until proven otherwise.

## Product Shape

Studyo Maker is a desktop-first Flutter/Riverpod scene editor. Users:

- Choose a target Flutter project folder.
- Import image/SVG assets into that target project's `assets/generated/...`.
- Compose layers on a canvas.
- Edit transforms, opacity, colors, text, SVG parts, animations, and triggers.
- Save/load the scene as JSON.
- Preview animation behavior in the editor.
- Export generated Dart widgets into the target project's `lib/generated/`.

Main pipeline:

```text
Editor widgets
  -> EditorNotifier
  -> SceneModel
  -> SceneRenderer
  -> ExportService
```

Supporting pipeline:

```text
AssetService
  -> copied target-project asset files
  -> PubspecService
  -> SceneModel.assets
```

Save/load pipeline:

```text
SceneIoService
  -> SceneModel.toJson/fromJson
  -> .scene.json file
```

## Source Of Truth

| Concern | Source of truth | Notes |
| --- | --- | --- |
| Scene data shape | `lib/models/scene_model.dart` | Root model for scene name, widget class, canvas, layers, triggers, assets |
| Layer data shape | `lib/models/layer_model.dart` | Layer type, geometry, visibility, lock, text, color, SVG state, animations |
| Animation data shape | `lib/models/animation_model.dart` | Preset enum, duration, autoplay, loop, translate, color, SVG target |
| Trigger data shape | `lib/models/trigger_model.dart` | Event, action, target layer, target animation, external signal |
| Asset manifest shape | `lib/models/asset_model.dart` | Imported asset metadata stored in scenes |
| Scene mutations | `lib/state/editor_state.dart` | Selection, dirty flag, undo/redo, layer/animation/trigger/asset edits |
| Runtime preview | `lib/renderer/scene_renderer.dart` | Draws the scene and fires triggers in editor/play mode |
| Pure animation math | `lib/renderer/animation_playback.dart` | Converts animation track progress to transform/opacity/color |
| SVG part parsing | `lib/renderer/svg_parts.dart`, `svg_bounds.dart`, `svg_source_cache.dart` | Named SVG element discovery, bounds, source caching, overrides |
| Asset import | `lib/services/asset_service.dart` | File picker, safe copy, target folder layout, asset registration |
| Pubspec patching | `lib/services/pubspec_service.dart` | Merges generated asset paths into target `pubspec.yaml` |
| Scene I/O | `lib/services/scene_io_service.dart` | JSON file picker/save/load |
| Dart export | `lib/services/export_service.dart` | Generates widget, controller, and asset constants |
| Editor shell | `lib/editor/editor_page.dart` | Top-level layout and open/save/export/project-folder actions |
| Canvas interaction | `lib/editor/widgets/canvas/editor_canvas.dart` | Zoom, keyboard shortcuts, selection, drag, resize, rotate, canvas resize |
| Inspector UI | `lib/editor/widgets/panels/inspector_panel.dart` | Scene/layer fields, animation controls, trigger controls, SVG part entry |
| Timeline UI | `lib/editor/widgets/panels/timeline_panel.dart` | Animation timing bars, duration/start editing, playhead |
| Layers UI | `lib/editor/widgets/panels/layers_panel.dart` | Layer selection, order, visibility, lock, duplicate/delete controls |
| Assets UI | `lib/editor/widgets/panels/assets_panel.dart` | Import flow, asset thumbnails, double-click layer creation |
| Toolbar UI | `lib/editor/widgets/panels/toolbar.dart` | High-level commands and theme/preview controls |

## Directory Map

| Path | Responsibility | Touch when |
| --- | --- | --- |
| `lib/main.dart` | App bootstrap with `ProviderScope` | App startup changes only |
| `lib/app.dart` | Material app, theme selection, root page | App shell or theme wiring |
| `lib/models/` | Immutable scene, layer, asset, animation, trigger contracts | JSON shape, new properties, new layer/trigger/animation types |
| `lib/state/` | Riverpod state and editor mutation API | Any scene mutation, selection, history, dirty state, theme state |
| `lib/renderer/` | Preview/runtime renderer, animation playback, SVG parsing | Visual behavior, playback parity, SVG part behavior |
| `lib/services/` | Asset import, pubspec patching, scene I/O, Dart export | File I/O, generated code, project asset sync |
| `lib/editor/editor_page.dart` | Desktop editor shell and top-level actions | Toolbar actions, dialogs, panel layout |
| `lib/editor/widgets/canvas/` | Canvas viewport, zoom, selection, drag/resize/rotate | Direct manipulation and keyboard shortcuts |
| `lib/editor/widgets/panels/` | Assets, layers, inspector, timeline, toolbar | Panel UI and user controls |
| `lib/editor/widgets/dialogs/` | Code preview and SVG part picker dialogs | Dialog-only workflows |
| `test/` | Coverage for model JSON, exporter, SVG bounds | Add/update with behavior changes |
| `assets/` | Sample and bundled assets | Samples, tests, local preview assets |

## Core Invariants

- Models are immutable. Add or change fields through constructor, `copyWith`,
  `toJson`, and `fromJson` together.
- Scene edits must go through `EditorNotifier`; widgets should not mutate
  model lists directly.
- `SceneRenderer` and `ExportService` must stay behaviorally aligned. If live
  preview changes, exported code probably needs a matching change.
- `animation_playback.dart` should contain pure animation math when possible.
  Avoid duplicating different math in widgets.
- Asset paths stored in scenes are target-project-relative POSIX paths, for
  example `assets/generated/svg/cat.svg`.
- `PubspecService` should merge with existing `flutter.assets`, not replace
  unrelated pubspec content.
- Undo/redo should receive one meaningful history entry per user action.
  Drag/resize/rotate interactions should use `beginLiveEdit`, live update
  methods, and a single commit pattern.
- Hidden layers should not render in preview or generated widget output.
- Locked layers should not be manipulated by canvas hitboxes.
- Deleting a layer must remove triggers pointing at that layer.
- Deleting an animation must remove triggers pointing at that animation.
- Removing an asset should detach it from layers that reference it.
- Riverpod currently uses `flutter_riverpod/legacy.dart` for
  `StateNotifierProvider`; do not migrate state management unless requested.

## Feature Flows

### Asset Import Flow

```text
AssetsPanel.importFlow
  -> AssetService.pickProjectRoot if needed
  -> AssetService.pickFiles
  -> AssetService.importAsset
  -> copy into target project assets/generated/images or assets/generated/svg
  -> PubspecService.syncAssets
  -> EditorNotifier.registerAsset
  -> SceneModel.assets
```

When changing this flow, inspect:

- `lib/editor/widgets/panels/assets_panel.dart`
- `lib/services/asset_service.dart`
- `lib/services/pubspec_service.dart`
- `lib/models/asset_model.dart`
- tests that create temp projects, especially exporter/service tests

### Layer Creation Flow

```text
Toolbar or AssetsPanel
  -> EditorNotifier.addRectangleLayer/addTextLayer/addImageLayer/addSvgLayer
  -> SceneModel.layers
  -> SceneRenderer renders the layer
  -> InspectorPanel edits the layer
  -> ExportService emits generated Dart for the layer
```

When adding a layer type, update every stage in that flow.

### Animation Flow

```text
InspectorPanel or SvgPartsDialog
  -> EditorNotifier.addAnimation/updateAnimation/deleteAnimation
  -> AnimationTrack on LayerModel
  -> TimelinePanel reads start/duration
  -> SceneRenderer creates AnimationController
  -> animation_playback.playbackFor calculates frame style
  -> ExportService emits equivalent generated animation code
```

When adding a preset, update model label/defaults, runtime math, UI controls,
timeline assumptions if timing changes, and exporter snippets.

### Trigger Flow

```text
InspectorPanel trigger editor
  -> EditorNotifier.addTrigger/updateTrigger/deleteTrigger
  -> TriggerModel
  -> SceneRenderer fires onAppear/onTap/onHover/externalSignal
  -> ExportService emits generated onAppear/onTap/externalSignal handling
```

Current generated code has explicit support for `onAppear`, `onTap`, and
`externalSignal`. If changing `onHover`, verify exporter parity deliberately.

### Save/Load Flow

```text
EditorPage open/save action
  -> SceneIoService picker/load/save
  -> SceneModel.toJson/fromJson
  -> EditorNotifier.loadScene/markSaved
```

If a model field is added, update JSON tests so saved scenes remain stable and
older scene JSON can still load with defaults.

### Export Flow

```text
EditorPage._export
  -> ExportService.export
  -> PubspecService sync for scene assets
  -> lib/generated/generated_assets.dart
  -> lib/generated/generated_scene_controller.dart
  -> lib/generated/generated_scene.dart
```

Generated files are output artifacts. The source of truth is
`lib/services/export_service.dart`, not a generated file copied from a target
project.

## Touch Map By Task

Use this table before editing. Read owner files and direct callers first.

| Task type | Inspect first | Usually edit | Tests to consider |
| --- | --- | --- | --- |
| Add/change scene field | `scene_model.dart`, `inspector_panel.dart`, `editor_state.dart`, `export_service.dart` | model, notifier, inspector/canvas if user-editable, exporter if generated | `test/scene_model_test.dart`, exporter tests if output changes |
| Add layer type | `layer_model.dart`, `scene_renderer.dart`, `inspector_panel.dart`, `assets_panel.dart`, `toolbar.dart`, `export_service.dart` | model enum/JSON, layer creation, renderer child, inspector controls, exporter layer code | model roundtrip, exporter output |
| Add animation preset | `animation_model.dart`, `animation_playback.dart`, `inspector_panel.dart`, `timeline_panel.dart`, `export_service.dart` | preset enum/labels/defaults, playback math, UI control, generated code snippet | exporter test, playback-focused test if complex |
| Add per-SVG-part behavior | `svg_parts.dart`, `svg_source_cache.dart`, `svg_bounds.dart`, `svg_parts_dialog.dart`, `inspector_panel.dart`, `scene_renderer.dart` | parser/cache/dialog/runtime overrides, maybe exporter | SVG parser/bounds tests |
| Change trigger behavior | `trigger_model.dart`, `inspector_panel.dart`, `scene_renderer.dart`, `export_service.dart` | trigger model/UI/runtime/exporter | exporter test, renderer behavior test if added |
| Fix asset import | `asset_service.dart`, `pubspec_service.dart`, `assets_panel.dart`, `editor_page.dart` | service first, then UI messaging | temp-project service/exporter test |
| Fix pubspec sync | `pubspec_service.dart`, `asset_service.dart`, `export_service.dart` | pubspec merge logic | temp pubspec test |
| Fix save/load | `scene_io_service.dart`, affected models | I/O service and model JSON only | `test/scene_model_test.dart` |
| Change canvas interaction | `editor_canvas.dart`, `editor_state.dart`, `scene_renderer.dart` | canvas hitboxes/handles, notifier methods | add isolated state/math test if possible |
| Change inspector UI | `inspector_panel.dart`, relevant model/notifier method | panel widgets and notifier call | model/state test when behavior changes |
| Change timeline behavior | `timeline_panel.dart`, `animation_model.dart`, `editor_state.dart` | timeline layout/drag logic, animation start/duration mutation | state/model test if timing logic changes |
| Change generated Dart output | `export_service.dart`, compare `scene_renderer.dart` behavior | exporter only unless runtime parity requires model/renderer changes | `test/export_service_test.dart` |
| Change theme | `theme_state.dart`, `app.dart`, affected widgets | theme tokens and widget color usage | analyze plus visual check |
| Platform file picker issue | `asset_service.dart`, `scene_io_service.dart`, then platform folders | service error handling first; platform files only if entitlement/config issue | manual platform run |
| Dependency change | `pubspec.yaml`, imports, affected code | manifest, code, maybe `pubspec.lock` | `flutter pub get`, analyze, tests |
| Docs-only maintenance | `README.md`, `AGENTS.md`, `docs/`, skill files | docs only | `git diff --check` |

## Change Recipes

### Add A New Layer Property

1. Add field/default in `LayerModel`.
2. Add `copyWith` parameter.
3. Add `toJson` and backwards-compatible `fromJson` default.
4. Add editor mutation in `EditorNotifier` only if a dedicated helper is
   clearer than `updateLayer`.
5. Add inspector/canvas UI if user-editable.
6. Apply it in `SceneRenderer` if it affects preview.
7. Apply it in `ExportService` if it affects generated widgets.
8. Update `test/scene_model_test.dart`.
9. Update `test/export_service_test.dart` if generated output changes.

### Add A New Layer Type

1. Add enum value and label in `LayerType`.
2. Decide how it is created: toolbar, asset tile, or service import.
3. Add an `EditorNotifier.add...Layer` helper if creation is user-facing.
4. Render it in `_LayerChild` inside `SceneRenderer`.
5. Add inspector controls for type-specific fields.
6. Generate it in `_layerCoreSrc` inside `ExportService`.
7. Confirm visibility, opacity, transforms, triggers, and animations still
   apply consistently.
8. Add or update tests for JSON and generated output.

### Add A New Animation Preset

1. Add enum value in `AnimationPreset`.
2. Add `label`, `defaultDurationMs`, and any helper flags.
3. Add fields to `AnimationTrack` only if the preset needs parameters.
4. Update `copyWith`, `toJson`, and `fromJson` for new fields.
5. Implement preview math in `playbackFor`.
6. Ensure `SceneRenderer` can apply the produced `PlaybackStyle`.
7. Add controls in `InspectorPanel` if the preset has parameters.
8. Ensure `TimelinePanel` handles start/duration as expected.
9. Add matching generated-code math in `ExportService._presetSnippet`.
10. Add exporter test expectations for representative output.

### Add Or Change Trigger Behavior

1. Update `TriggerEvent` or `TriggerAction` only if the data contract changes.
2. Update inspector trigger controls.
3. Update `EditorNotifier` cleanup rules when layers/animations are deleted.
4. Update `SceneRenderer._fireTrigger` or event handlers.
5. Update `ExportService` so generated widgets can perform the same behavior.
6. Add tests for generated output and any pure trigger logic.

### Change Asset Handling

1. Keep target-project paths POSIX and relative.
2. Keep file picker errors user-readable.
3. Keep collision-safe renaming in `AssetService`.
4. Keep `PubspecService` merge-based and non-destructive.
5. Update `SceneModel.assets` only through `EditorNotifier.registerAsset` or
   `removeAsset`.
6. Use temporary project directories in tests when testing file I/O.

### Change Exported Widget Behavior

1. Find the equivalent runtime behavior in `SceneRenderer`.
2. Decide whether the renderer or exporter is wrong.
3. Prefer fixing shared pure logic first if possible.
4. Keep generated code self-contained for target projects.
5. Do not import editor-only files into generated output.
6. Update `test/export_service_test.dart` with string expectations.

### Change Canvas Direct Manipulation

1. Inspect `canvasZoomProvider`, `_LayerHitbox`, `_SelectionHandlesLayer`,
   `_ResizeSession`, `_RotateSession`, and `_CanvasResizeHandles`.
2. Preserve scale compensation: pointer deltas are divided by zoom where
   needed.
3. Preserve single-history-entry behavior for live edits.
4. Preserve keyboard shortcuts listed in `README.md`.
5. Verify locked/hidden layers are not accidentally editable.

## Search Recipes

Use these before editing:

```bash
rg "AnimationPreset" lib test
rg "LayerType" lib test
rg "TriggerEvent" lib test
rg "copyWith" lib/models lib/state
rg "toJson|fromJson" lib/models test
rg "SceneRenderer|ExportService" lib test
rg "generated_scene" lib test
rg "assets/generated" lib test README.md
```

For user-facing copy:

```bash
rg "Run \"flutter pub get\"|Choose project|Export|Timeline|Inspector" lib README.md
```

## Validation Matrix

| Change | Minimum validation |
| --- | --- |
| Docs only | `git diff --check` |
| Dart code formatting | `dart format <changed dart files>` |
| Any Dart code behavior | `flutter analyze` and `flutter test` |
| Model JSON shape | `flutter test test/scene_model_test.dart` plus full tests if possible |
| Exporter output | `flutter test test/export_service_test.dart` |
| SVG bounds/parser | `flutter test test/svg_bounds_test.dart` |
| Dependency change | `flutter pub get`, `flutter analyze`, `flutter test` |
| File picker/platform behavior | Manual run on target platform after analyze/tests |
| Visual canvas/editor change | Analyze/tests plus manual `flutter run -d macos` or relevant device |

## Do Not Touch By Default

Avoid these unless the issue clearly requires them:

- `.dart_tool/`, `build/`, `.pub/`, `.pub-cache/`, `coverage/`
- `.idea/`, `.vscode/`, `*.iml`
- Platform folders (`android/`, `ios/`, `macos/`, `linux/`, `windows/`,
  `web/`) for pure Dart/UI/model changes
- Generated output in a target project as a source of truth
- `pubspec.lock` unless dependency versions changed
- Imported/generated asset copies unless the task is asset cleanup

## Existing Test Coverage

Current tests focus on:

- `test/scene_model_test.dart`: scene JSON roundtrip.
- `test/export_service_test.dart`: generated Dart file creation and selected
  code snippets.
- `test/svg_bounds_test.dart`: SVG bounds parsing for sample SVG.

Gaps to remember:

- Most editor widget interactions are not covered by widget tests.
- `PubspecService` behavior is indirectly covered through export tests, not
  exhaustively.
- Runtime trigger behavior in `SceneRenderer` has limited direct testing.
- Visual parity between preview and generated widget is mostly enforced by
  discipline and exporter tests, not screenshot tests.

When a change touches a gap, either add a focused test or mention residual risk
in the handoff.

## Common Pitfalls

- Updating `SceneRenderer` but forgetting `ExportService`.
- Adding a model field but forgetting `fromJson` defaults for older scenes.
- Updating inspector controls without pushing changes through `EditorNotifier`.
- Mutating existing model lists instead of creating new lists.
- Creating too many undo entries during drag or timeline scrubbing.
- Using local editor project assets when the selected target project root
  should be used.
- Replacing the whole `flutter` pubspec section instead of merging assets.
- Adding package imports that will not exist in exported target projects.
- Assuming SVG part animation works without `id` attributes in the SVG source.
- Touching platform folders for a problem that is actually service/UI-level.

## Handoff Template

Use a concise handoff:

```text
Changed:
- <main behavior or document added>

Validated:
- <commands run or "Not run: docs-only change">

Notes:
- <risk, follow-up, or none>
```
