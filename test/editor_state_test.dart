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

    test('live layer edit creates one undo checkpoint', () {
      final notifier = EditorNotifier();
      notifier.loadScene(
        const SceneModel(
          layers: [
            LayerModel(
              id: 'rect',
              name: 'Rect',
              type: LayerType.rectangle,
              x: 10,
              y: 20,
            ),
          ],
        ),
      );

      notifier.beginLiveEdit();
      notifier.liveUpdateLayer(
        'rect',
        (layer) => layer.copyWith(x: 42, y: 64, width: 180),
      );

      expect(notifier.state.scene.layerById('rect')!.x, 42);
      expect(notifier.state.scene.layerById('rect')!.width, 180);

      notifier.undo();

      expect(notifier.state.scene.layerById('rect')!.x, 10);
      expect(notifier.state.scene.layerById('rect')!.y, 20);
      expect(notifier.state.scene.layerById('rect')!.width, 120);
    });

    test('live artboard resize undo restores size and origin', () {
      final notifier = EditorNotifier();
      notifier.loadScene(
        const SceneModel(
          canvasX: 0,
          canvasY: 0,
          canvasWidth: 800,
          canvasHeight: 600,
        ),
      );

      notifier.beginLiveEdit();
      notifier.liveUpdateSceneMeta(
        canvasX: 24,
        canvasY: 32,
        canvasWidth: 640,
        canvasHeight: 480,
      );

      expect(notifier.state.scene.canvasX, 24);
      expect(notifier.state.scene.canvasWidth, 640);

      notifier.undo();

      expect(notifier.state.scene.canvasX, 0);
      expect(notifier.state.scene.canvasY, 0);
      expect(notifier.state.scene.canvasWidth, 800);
      expect(notifier.state.scene.canvasHeight, 600);
    });
  });
}
