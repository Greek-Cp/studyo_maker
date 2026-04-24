# Studyo Maker

Studyo Maker is a desktop-first Flutter **scene editor** for building layered
animated widgets. You can compose scenes with images, SVGs, shapes, and text,
preview them live, then **export production-ready Flutter widget code**
(`.dart`) plus asset registration with minimal manual setup.

It is designed for teams that want a visual editor for reusable Flutter motion
widgets while still keeping the output in clean, editable Dart files.

## Core capabilities

- **Desktop-first canvas** with drag / resize (8 handles) / rotate
- **Project dashboard** to create, reopen, and manage saved widget scenes
- **Layer types**: Image, SVG (via `flutter_svg`), Rectangle, Text
- **Layers panel**: reorder, visibility toggle, lock, duplicate, delete
- **Inspector**: position, size, rotation, opacity, color, per-type props
- **Asset pipeline**: one-click import of PNG / JPG / WEBP / GIF / SVG →
  copied into `<project>/assets/generated/{images,svg}/` with safe renames
  and automatic `pubspec.yaml` `flutter.assets:` sync.
- **Animation presets** per layer: `fadeIn`, `fadeOut`, `wiggle`, `bounce`,
  `pulse`, `spin`, `slideUp`, `slideDown` (duration / loop / autoplay).
- **Trigger system**: `onAppear`, `onTap`, `onHover`, `externalSignal`.
- **Shared renderer** (`SceneRenderer`) drives both the live preview and
  the exported widget — guarantees visual parity.
- **JSON save / load** of the internal scene model.
- **Undo / redo / duplicate / arrow-key nudge** (Desktop shortcuts).
- **Export Dart**: generates
  - `lib/generated/generated_scene.dart` — a `StatefulWidget`
  - `lib/generated/generated_scene_controller.dart` — `ChangeNotifier`
    signal bus for external triggers
  - `lib/generated/generated_assets.dart` — typed asset path constants

## Quick start

```bash
flutter pub get
flutter run -d macos     # or: -d chrome, -d windows, -d linux
```

By default, Studyo Maker stores its local project index in the user's home
directory so recent scenes can be reopened from the dashboard.

### Typical workflow

1. Click **"Choose project"** in the toolbar and pick the **target**
   Flutter project folder (the one that contains the `pubspec.yaml` you
   want to add generated assets + widget into). The target project can be
   different from this editor project.
2. Click the **upload** icon in the **Assets** panel → pick image / SVG
   files. They are copied to `<target>/assets/generated/...` and
   `pubspec.yaml` is patched automatically.
3. **Double-click** an asset tile in the Assets panel to spawn a layer on
   the canvas.
4. Drag / resize / rotate in the canvas. Use the **Inspector** on the
   right to tweak numerically, add animations, and bind triggers.
5. Press **Play** in the toolbar to preview triggers (`onTap`, `onAppear`,
   autoplay loops).
6. **Save** → JSON file you can reopen later.
7. **Export Dart** → writes `lib/generated/*.dart` into the target
   project. Then, in the target project:
   ```bash
   flutter pub get
   ```
   and use the widget:
   ```dart
   import 'generated/generated_scene.dart';
   import 'generated/generated_scene_controller.dart';

   class Demo extends StatelessWidget {
     const Demo({super.key});
     @override
     Widget build(BuildContext context) {
       final controller = GeneratedSceneWidgetController();
       return Column(
         children: [
           GeneratedSceneWidget(controller: controller),
           ElevatedButton(
             onPressed: () => controller.fire('cat_jump'),
             child: const Text('Fire'),
           ),
         ],
       );
     }
   }
   ```

### Keyboard shortcuts

| Shortcut              | Action               |
| --------------------- | -------------------- |
| `⌘/Ctrl + Z`          | Undo                 |
| `⌘/Ctrl + Shift + Z`  | Redo                 |
| `⌘/Ctrl + D`          | Duplicate selection  |
| `Delete` / `Backspace`| Delete selection     |
| `Arrow keys`          | Nudge 1 px           |
| `Shift + Arrow keys`  | Nudge 10 px          |

## Architecture

```
lib/
  models/               scene / layer / asset / trigger / animation models
  state/                Riverpod editor notifier (+ undo history)
  services/
    asset_service.dart      import + copy + pubspec sync
    pubspec_service.dart    yaml_edit-based patcher
    scene_io_service.dart   JSON load/save
    export_service.dart     Dart code generator
  renderer/
    scene_renderer.dart     shared runtime (editor + export)
    animation_playback.dart pure preset → transform/opacity math
  editor/
    editor_page.dart        desktop layout
    widgets/canvas/         interactive canvas + selection handles
    widgets/panels/         toolbar, layers, assets, inspector
```

**Key design rule**: editor UI ≠ runtime widget. Both consume the same
`SceneModel` and use the same `SceneRenderer` so the preview matches the
exported widget as closely as possible.

## Use cases

- Build animated hero sections and promo widgets for Flutter apps
- Prepare reusable onboarding or empty-state animations without hand-wiring
  assets
- Turn designer/developer experiments into exportable Dart widgets quickly

## Roadmap

- **Phase 2** — timeline / keyframes, easing editor, groups, nested
  scenes, full SVG part extraction (tail / ears / eyes addressed via
  `id` attributes in the source SVG).
- **Phase 3** — custom event bus, conditional triggers, inspector
  devtools, package export, animation presets per SVG node.

## Development checks

```bash
flutter test
flutter analyze
```

Currently covers: scene JSON roundtrip and the Dart exporter.
