import 'package:flutter_test/flutter_test.dart';
import 'package:studyo_maker/models/layer_model.dart';
import 'package:studyo_maker/models/scene_model.dart';
import 'package:studyo_maker/state/editor_state.dart';

void main() {
  group('EditorNotifier selection', () {
    test('moves multiple selected layers with one undo step', () {
      final notifier = EditorNotifier();
      notifier.loadScene(
        const SceneModel(
          layers: [
            LayerModel(
              id: 'cat',
              name: 'Cat',
              type: LayerType.image,
              x: 10,
              y: 20,
            ),
            LayerModel(
              id: 'star',
              name: 'Star',
              type: LayerType.svg,
              x: 30,
              y: 40,
            ),
          ],
        ),
      );

      notifier.selectLayer('cat');
      notifier.toggleLayerSelection('star');

      expect(notifier.state.selectedLayerIds, ['cat', 'star']);

      notifier.moveSelectedLayers(7, -3);

      expect(notifier.state.scene.layerById('cat')!.x, 17);
      expect(notifier.state.scene.layerById('cat')!.y, 17);
      expect(notifier.state.scene.layerById('star')!.x, 37);
      expect(notifier.state.scene.layerById('star')!.y, 37);

      notifier.undo();

      expect(notifier.state.scene.layerById('cat')!.x, 10);
      expect(notifier.state.scene.layerById('cat')!.y, 20);
      expect(notifier.state.scene.layerById('star')!.x, 30);
      expect(notifier.state.scene.layerById('star')!.y, 40);
    });
  });
}
