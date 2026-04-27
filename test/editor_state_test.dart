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

    test('move selected layers skips locked and hidden layers', () {
      final notifier = EditorNotifier();
      notifier.loadScene(
        const SceneModel(
          layers: [
            LayerModel(
              id: 'free',
              name: 'Free',
              type: LayerType.rectangle,
              x: 10,
              y: 20,
            ),
            LayerModel(
              id: 'locked',
              name: 'Locked',
              type: LayerType.rectangle,
              x: 30,
              y: 40,
              locked: true,
            ),
            LayerModel(
              id: 'hidden',
              name: 'Hidden',
              type: LayerType.rectangle,
              x: 50,
              y: 60,
              visible: false,
            ),
          ],
        ),
      );

      notifier.selectLayers(['free', 'locked', 'hidden']);
      notifier.moveSelectedLayers(5, 6);

      expect(notifier.state.scene.layerById('free')!.x, 15);
      expect(notifier.state.scene.layerById('free')!.y, 26);
      expect(notifier.state.scene.layerById('locked')!.x, 30);
      expect(notifier.state.scene.layerById('hidden')!.x, 50);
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

    test(
      'copy and paste selected layers creates new ids and one undo step',
      () {
        final notifier = EditorNotifier();
        notifier.loadScene(
          const SceneModel(
            layers: [
              LayerModel(
                id: 'cat',
                name: 'Cat',
                type: LayerType.image,
                assetPath: 'assets/generated/images/cat.png',
                x: 10,
                y: 20,
              ),
              LayerModel(
                id: 'star',
                name: 'Star',
                type: LayerType.svg,
                x: 30,
                y: 40,
                locked: true,
              ),
            ],
          ),
        );

        notifier.selectLayers(['cat', 'star']);
        notifier.copySelectedLayers();
        notifier.pasteClipboard();

        expect(notifier.state.scene.layers, hasLength(4));
        expect(notifier.state.selectedLayerIds, hasLength(2));
        expect(notifier.state.selectedLayerIds, isNot(contains('cat')));
        expect(notifier.state.selectedLayerIds, isNot(contains('star')));

        final pasted = notifier.state.selectedLayers;
        expect(pasted.map((l) => l.name), ['Cat copy', 'Star copy']);
        expect(pasted[0].assetPath, 'assets/generated/images/cat.png');
        expect(pasted[0].x, 26);
        expect(pasted[0].y, 36);
        expect(pasted[1].locked, isTrue);

        notifier.undo();

        expect(notifier.state.scene.layers, hasLength(2));
        expect(notifier.state.scene.layerById('cat'), isNotNull);
        expect(notifier.state.scene.layerById('star'), isNotNull);
      },
    );
  });
}
