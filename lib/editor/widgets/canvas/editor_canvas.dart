import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../state/editor_state.dart';
import 'canvas_editor_widget.dart';

/// Interactive scene canvas shell.
///
/// The old canvas mixed viewport math, object hitboxes, transform handles, and
/// state mutation in one widget tree. The new implementation keeps this file
/// intentionally small: Riverpod state and keyboard shortcuts stay here, while
/// the editor engine lives in the modular canvas files next to it.
class EditorCanvas extends ConsumerStatefulWidget {
  const EditorCanvas({super.key});

  @override
  ConsumerState<EditorCanvas> createState() => _EditorCanvasState();
}

class _EditorCanvasState extends ConsumerState<EditorCanvas> {
  final FocusNode _focus = FocusNode();

  @override
  void dispose() {
    _focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(editorProvider);
    final notifier = ref.read(editorProvider.notifier);
    return CanvasEditorWidget(
      editorState: state,
      notifier: notifier,
      focusNode: _focus,
      onKeyEvent: _handleKey,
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
