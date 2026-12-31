import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../services/asset_service.dart';
import '../services/export_service.dart';
import '../services/project_storage_service.dart';
import '../services/scene_io_service.dart';
import '../state/editor_state.dart';
import 'widgets/canvas/editor_canvas.dart';
import 'widgets/dialogs/code_preview_dialog.dart';
import 'widgets/panels/assets_panel.dart';
import 'widgets/panels/inspector_panel.dart';
import 'widgets/panels/layers_panel.dart';
import 'widgets/panels/timeline_panel.dart';
import 'widgets/panels/toolbar.dart';

class EditorPage extends ConsumerStatefulWidget {
  const EditorPage({super.key, this.projectEntry, this.onSaved});

  final WidgetProjectEntry? projectEntry;
  final Future<void> Function(WidgetProjectEntry entry)? onSaved;

  @override
  ConsumerState<EditorPage> createState() => _EditorPageState();
}

class _EditorPageState extends ConsumerState<EditorPage> {
  final _sceneIo = const SceneIoService();
  final _assetService = AssetService();
  late final _exporter = ExportService(assetService: _assetService);
  final _editorFocus = FocusNode();

  bool _timelineVisible = true;
  bool _allowPop = false;

  @override
  void dispose() {
    _editorFocus.dispose();
    super.dispose();
  }

  Future<void> _openScene() async {
    try {
      final path = await _sceneIo.pickSceneFile();
      if (path == null) return;
      final scene = await _sceneIo.load(path);
      ref.read(editorProvider.notifier).loadScene(scene, filePath: path);
      _snack('Loaded scene: $path');
    } on FilePickerFailure catch (e) {
      _errorDialog('Open failed', e.message);
    } catch (e) {
      _errorDialog('Open failed', '$e');
    }
  }

  Future<void> _saveScene({bool saveAs = false}) async {
    try {
      final state = ref.read(editorProvider);
      var path = state.sceneFilePath;
      if (saveAs || path == null) {
        path = await _sceneIo.pickSaveLocation(
          suggestedName: '${state.scene.name}.json',
        );
        if (path == null) return;
      }
      await _sceneIo.save(state.scene, path);
      ref.read(editorProvider.notifier).markSaved(filePath: path);
      // Update project entry if available.
      final entry = widget.projectEntry;
      if (entry != null && widget.onSaved != null) {
        entry.name = state.scene.name;
        entry.sceneFilePath = path;
        entry.lastModifiedAt = DateTime.now();
        entry.projectRoot = state.projectRoot;
        await widget.onSaved!(entry);
      }
      _snack('Saved: $path');
    } on FilePickerFailure catch (e) {
      _errorDialog('Save failed', e.message);
    } catch (e) {
      _errorDialog('Save failed', '$e');
    }
  }

  Future<void> _export() async {
    final state = ref.read(editorProvider);
    if (state.projectRoot == null) {
      _snack('Pick a project folder first.');
      return;
    }
    try {
      final result = await _exporter.export(
        scene: state.scene,
        projectRoot: state.projectRoot!,
      );
      _snack(
        'Exported ${result.files.length} files. Run "flutter pub get" in the target project.',
      );
    } catch (e) {
      _errorDialog('Export failed', '$e');
    }
  }

  Future<void> _pickProjectFolder() async {
    try {
      final path = await _assetService.pickProjectRoot();
      if (path != null) {
        ref.read(editorProvider.notifier).setProjectRoot(path);
        _snack('Project folder set: $path');
      }
    } on FilePickerFailure catch (e) {
      _errorDialog('Pick folder failed', e.message);
    } catch (e) {
      _errorDialog('Pick folder failed', '$e');
    }
  }

  Future<void> _previewCode() async {
    await CodePreviewDialog.show(context);
  }

  Future<void> _requestLeaveEditor() async {
    if (_allowPop) {
      Navigator.of(context).maybePop();
      return;
    }

    final dirty = ref.read(editorProvider).dirty;
    if (!dirty) {
      Navigator.of(context).maybePop();
      return;
    }

    final leave = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Leave editor?'),
        content: const Text(
          'This scene has unsaved changes. Leaving now will discard them.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Stay'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Leave'),
          ),
        ],
      ),
    );
    if (leave != true || !mounted) return;
    setState(() => _allowPop = true);
    Navigator.of(context).pop();
  }

  KeyEventResult _handleEditorShortcut(KeyEvent event) {
    if (event is! KeyDownEvent && event is! KeyRepeatEvent) {
      return KeyEventResult.ignored;
    }

    final meta =
        HardwareKeyboard.instance.isMetaPressed ||
        HardwareKeyboard.instance.isControlPressed;
    if (!meta) return KeyEventResult.ignored;

    final notifier = ref.read(editorProvider.notifier);
    final state = ref.read(editorProvider);

    if (event.logicalKey == LogicalKeyboardKey.keyZ) {
      if (HardwareKeyboard.instance.isShiftPressed) {
        notifier.redo();
      } else {
        notifier.undo();
      }
      return KeyEventResult.handled;
    }
    if (event.logicalKey == LogicalKeyboardKey.keyD &&
        state.selectedLayerIds.isNotEmpty) {
      notifier.duplicateSelectedLayers();
      return KeyEventResult.handled;
    }
    if (event.logicalKey == LogicalKeyboardKey.keyC &&
        state.selectedLayerIds.isNotEmpty) {
      notifier.copySelectedLayers();
      return KeyEventResult.handled;
    }
    if (event.logicalKey == LogicalKeyboardKey.keyV && notifier.hasClipboard) {
      notifier.pasteClipboard();
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  void _snack(String msg) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).hideCurrentSnackBar();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(msg), duration: const Duration(seconds: 3)),
    );
  }

  void _errorDialog(String title, String message) {
    if (!mounted) return;
    showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(title),
        content: SingleChildScrollView(child: SelectableText(message)),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('OK'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final dirty = ref.watch(editorProvider.select((state) => state.dirty));
    return PopScope(
      canPop: _allowPop || !dirty,
      onPopInvokedWithResult: (didPop, result) async {
        if (didPop) return;
        await _requestLeaveEditor();
      },
      child: Scaffold(
        body: Focus(
          focusNode: _editorFocus,
          autofocus: true,
          onKeyEvent: (node, event) => _handleEditorShortcut(event),
          child: Column(
            children: [
              EditorToolbar(
                onBack: _requestLeaveEditor,
                onOpen: _openScene,
                onSave: () => _saveScene(),
                onSaveAs: () => _saveScene(saveAs: true),
                onExport: _export,
                onPickProjectFolder: _pickProjectFolder,
                onPreviewCode: _previewCode,
              ),
              Expanded(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _panel(
                      width: 288,
                      child: const Column(
                        children: [
                          Expanded(child: LayersPanel()),
                          Divider(height: 1),
                          Expanded(child: AssetsPanel()),
                        ],
                      ),
                    ),
                    // Canvas + optional timeline.
                    Expanded(
                      child: Column(
                        children: [
                          const Expanded(child: EditorCanvas()),
                          if (_timelineVisible)
                            SizedBox(
                              height: 200,
                              child: Stack(
                                children: [
                                  const Positioned.fill(child: TimelinePanel()),
                                  Positioned(
                                    top: 2,
                                    right: 6,
                                    child: IconButton(
                                      tooltip: 'Hide timeline',
                                      iconSize: 14,
                                      visualDensity: VisualDensity.compact,
                                      padding: EdgeInsets.zero,
                                      constraints: const BoxConstraints(
                                        minWidth: 22,
                                        minHeight: 22,
                                      ),
                                      onPressed: () => setState(
                                        () => _timelineVisible = false,
                                      ),
                                      icon: const Icon(
                                        Icons.keyboard_arrow_down,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            )
                          else
                            Container(
                              height: 24,
                              decoration: BoxDecoration(
                                color: cs.surfaceContainer,
                                border: Border(
                                  top: BorderSide(color: cs.outlineVariant),
                                ),
                              ),
                              child: Row(
                                children: [
                                  const SizedBox(width: 8),
                                  Icon(
                                    Icons.timeline,
                                    size: 12,
                                    color: cs.onSurface,
                                  ),
                                  const SizedBox(width: 6),
                                  Text(
                                    'Timeline hidden',
                                    style: TextStyle(
                                      fontSize: 11,
                                      color: cs.onSurface.withValues(
                                        alpha: 0.6,
                                      ),
                                    ),
                                  ),
                                  const Spacer(),
                                  TextButton.icon(
                                    icon: const Icon(
                                      Icons.keyboard_arrow_up,
                                      size: 14,
                                    ),
                                    label: const Text('Show'),
                                    style: TextButton.styleFrom(
                                      textStyle: const TextStyle(fontSize: 11),
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 8,
                                        vertical: 0,
                                      ),
                                    ),
                                    onPressed: () =>
                                        setState(() => _timelineVisible = true),
                                  ),
                                  const SizedBox(width: 4),
                                ],
                              ),
                            ),
                        ],
                      ),
                    ),
                    _panel(
                      width: 300,
                      leftBorder: true,
                      child: const InspectorPanel(),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _panel({
    required double width,
    required Widget child,
    bool leftBorder = false,
  }) {
    final cs = Theme.of(context).colorScheme;
    return Container(
      width: width,
      decoration: BoxDecoration(
        color: cs.surface,
        border: Border(
          right: leftBorder
              ? BorderSide.none
              : BorderSide(color: cs.outlineVariant),
          left: leftBorder
              ? BorderSide(color: cs.outlineVariant)
              : BorderSide.none,
        ),
      ),
      child: child,
    );
  }
}
