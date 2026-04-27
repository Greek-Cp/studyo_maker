import '../../../state/editor_state.dart';
import 'canvas_models.dart';

class SelectionController {
  const SelectionController();

  CanvasSelectionState selectObject({
    required EditorNotifier notifier,
    required String objectId,
    required bool toggle,
    required List<String> currentObjectIds,
  }) {
    final nextIds = [...currentObjectIds];
    if (toggle) {
      if (nextIds.contains(objectId)) {
        nextIds.remove(objectId);
      } else {
        nextIds.add(objectId);
      }
      notifier.toggleLayerSelection(objectId);
    } else {
      nextIds
        ..clear()
        ..add(objectId);
      notifier.selectLayer(objectId);
    }
    if (nextIds.isEmpty) {
      return const CanvasSelectionState();
    }
    return CanvasSelectionState(
      kind: CanvasSelectionKind.object,
      objectIds: nextIds,
    );
  }

  CanvasSelectionState selectArtboard(EditorNotifier notifier) {
    notifier.selectLayer(null);
    return const CanvasSelectionState(kind: CanvasSelectionKind.artboard);
  }

  CanvasSelectionState clear(EditorNotifier notifier) {
    notifier.selectLayer(null);
    return const CanvasSelectionState();
  }
}
