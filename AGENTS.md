# AI Agent Maintenance Entry

Use this file as the first stop for any AI agent working in this repository.
The detailed project map lives in `docs/AI_AGENT_MAINTENANCE.md`.

## Required First Reads

Before changing code, read:

1. `README.md` for product intent and current capabilities.
2. `docs/AI_AGENT_MAINTENANCE.md` for the touch map and invariants.
3. `plan.md` only when the task is about roadmap, unfinished feature scope,
   or original implementation intent.
4. The direct owner files for the requested change plus their tests.

Minimum context checklist before editing:

- Identify whether the task touches model, state, renderer, service, exporter,
  UI, assets, platform, or docs.
- Search references with `rg` before choosing files to edit.
- If `SceneRenderer`, models, or `ExportService` are involved, check preview
  vs exported-widget parity explicitly.
- If JSON shape changes, update `toJson`, `fromJson`, defaults, and tests.
- If a user action changes state, preserve undo/redo and dirty-state behavior.

## Project Contract

Studyo Maker is a desktop-first Flutter scene editor. The app edits a
`SceneModel`, previews it through `SceneRenderer`, and exports Dart widget code
through `ExportService`.

Core invariants:

- `SceneModel` and nested model classes are the data contract.
- `SceneRenderer` is the runtime preview source of truth.
- `ExportService` must preserve behavior parity with `SceneRenderer`.
- `EditorNotifier` owns scene mutation, selection, dirty state, and undo/redo.
- Imported assets live under the selected target project's
  `assets/generated/...`, not necessarily this editor project's assets.

## Files To Avoid Unless Relevant

Do not edit generated, cache, or platform scaffolding unless the task is
explicitly about them:

- `.dart_tool/`, `build/`, `.flutter-plugins-dependencies`
- `.idea/`, `*.iml`
- `android/`, `ios/`, `macos/`, `linux/`, `windows/`, `web/`
- `pubspec.lock` unless dependencies changed

## Standard Validation

For Dart/Flutter code changes, prefer this order:

```bash
dart format <changed dart files>
flutter analyze
flutter test
```

If validation cannot run, say why in the handoff.
