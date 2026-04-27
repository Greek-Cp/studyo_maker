import 'package:flutter_test/flutter_test.dart';
import 'package:studyo_maker/models/animation_model.dart';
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

    test('adds SVG part property animation and central highlight state', () {
      final notifier = EditorNotifier();
      notifier.loadScene(
        const SceneModel(
          layers: [
            LayerModel(
              id: 'cat',
              name: 'Cat',
              type: LayerType.svg,
              assetPath: 'assets/generated/svg/cat.svg',
            ),
          ],
        ),
      );

      final track = notifier.addSvgPartAnimation(
        layerId: 'cat',
        partId: 'tail',
        property: SvgPartAnimationProperty.rotation,
        pivotX: 12,
        pivotY: 24,
      );

      final stored = notifier.state.scene.layerById('cat')!.animations.single;
      expect(stored.id, track.id);
      expect(stored.targetSvgElementId, 'tail');
      expect(stored.property, SvgPartAnimationProperty.rotation);
      expect(stored.pivotX, 12);
      expect(stored.pivotY, 24);
      expect(stored.keyframes, hasLength(2));
      expect(stored.autoPlay, isTrue);
      expect(notifier.state.selectedAnimationId, track.id);
      expect(notifier.state.highlightedSvgLayerId, 'cat');
      expect(notifier.state.highlightedSvgPartId, 'tail');

      notifier.selectKeyframe(animationId: track.id, index: 1);

      expect(notifier.state.selectedAnimationId, track.id);
      expect(notifier.state.selectedKeyframeIndex, 1);

      notifier.updateAnimation(
        'cat',
        track.id,
        (track) => track.copyWith(
          keyframes: const [AnimationKeyframe(timeMs: 0, value: 0)],
        ),
      );

      expect(notifier.state.selectedAnimationId, track.id);
      expect(notifier.state.selectedKeyframeIndex, isNull);

      notifier.undo();

      expect(
        notifier.state.scene.layerById('cat')!.animations.single.keyframes,
        hasLength(2),
      );

      notifier.undo();

      expect(notifier.state.scene.layerById('cat')!.animations, isEmpty);
      expect(notifier.state.selectedAnimationId, isNull);
      expect(notifier.state.highlightedSvgPartId, isNull);
    });

    test('auto keyframe upserts layer position at the current playhead', () {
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

      notifier.setPlayhead(600);
      notifier.setAutoKeyframe(true);
      notifier.setLayerPosition('rect', x: 30, y: 40);

      final layer = notifier.state.scene.layerById('rect')!;
      final track = layer.animations.single;

      expect(track.property, SvgPartAnimationProperty.position);
      expect(track.keyframes, hasLength(2));
      expect(track.keyframes.first.timeMs, 0);
      expect(track.keyframes.first.value, 10);
      expect(track.keyframes.first.valueY, 20);
      expect(track.keyframes.last.timeMs, 600);
      expect(track.keyframes.last.value, 30);
      expect(track.keyframes.last.valueY, 40);
      expect(notifier.state.selectedAnimationId, track.id);
      expect(notifier.state.selectedKeyframeIndex, 1);

      notifier.undo();

      final restored = notifier.state.scene.layerById('rect')!;
      expect(restored.x, 10);
      expect(restored.y, 20);
      expect(restored.animations, isEmpty);
    });

    test('current frame drives auto-keyframe timing', () {
      final notifier = EditorNotifier();
      notifier.loadScene(
        const SceneModel(
          fps: 30,
          layers: [
            LayerModel(
              id: 'rect',
              name: 'Rect',
              type: LayerType.rectangle,
              rotation: 0,
            ),
          ],
        ),
      );

      notifier.setAutoKeyframe(true);
      notifier.setCurrentFrame(15);
      notifier.setLayerRotation('rect', 0.5);

      final track = notifier.state.scene.layerById('rect')!.animations.single;
      expect(notifier.state.playheadMs, 500);
      expect(track.property, SvgPartAnimationProperty.rotation);
      expect(track.keyframes.map((f) => f.timeMs), [0, 500]);
      expect(track.keyframes.last.value, closeTo(28.6479, 0.001));
    });

    test(
      'editing property updates existing keyframe when auto-keyframe is off',
      () {
        final notifier = EditorNotifier();
        notifier.loadScene(
          const SceneModel(
            fps: 30,
            layers: [
              LayerModel(
                id: 'rect',
                name: 'Rect',
                type: LayerType.rectangle,
                x: 10,
                y: 20,
                animations: [
                  AnimationTrack(
                    id: 'position',
                    name: 'Position',
                    preset: AnimationPreset.none,
                    durationMs: 1000,
                    property: SvgPartAnimationProperty.position,
                    keyframes: [
                      AnimationKeyframe(timeMs: 0, value: 10, valueY: 20),
                      AnimationKeyframe(timeMs: 500, value: 20, valueY: 30),
                    ],
                  ),
                ],
              ),
            ],
          ),
        );

        notifier.setAutoKeyframe(false);
        notifier.setCurrentFrame(15);
        notifier.setLayerPosition('rect', x: 40, y: 50);

        final frames = notifier.state.scene
            .layerById('rect')!
            .animations
            .single
            .keyframes;
        expect(frames, hasLength(2));
        expect(frames.last.timeMs, 500);
        expect(frames.last.value, 40);
        expect(frames.last.valueY, 50);
      },
    );

    test('canvas live edit updates existing current-frame keyframe', () {
      final notifier = EditorNotifier();
      notifier.loadScene(
        const SceneModel(
          fps: 30,
          layers: [
            LayerModel(
              id: 'rect',
              name: 'Rect',
              type: LayerType.rectangle,
              x: 10,
              y: 20,
              animations: [
                AnimationTrack(
                  id: 'position',
                  name: 'Position',
                  preset: AnimationPreset.none,
                  durationMs: 1000,
                  property: SvgPartAnimationProperty.position,
                  keyframes: [
                    AnimationKeyframe(timeMs: 0, value: 10, valueY: 20),
                    AnimationKeyframe(timeMs: 500, value: 20, valueY: 30),
                  ],
                ),
              ],
            ),
          ],
        ),
      );

      notifier.setAutoKeyframe(false);
      notifier.setCurrentFrame(15);
      final before = {
        'rect': notifier.state.scene.layerById('rect')!.copyWith(x: 20, y: 30),
      };

      notifier.beginLiveEdit();
      notifier.liveUpdateLayer('rect', (layer) => layer.copyWith(x: 48, y: 64));
      notifier.commitCanvasAutoKeyframes(before);

      final frames = notifier.state.scene
          .layerById('rect')!
          .animations
          .single
          .keyframes;
      expect(frames.map((frame) => frame.timeMs), [0, 500]);
      expect(frames.last.value, 48);
      expect(frames.last.valueY, 64);
    });

    test('moving keyframe keeps selection on moved keyframe', () {
      final notifier = EditorNotifier();
      notifier.loadScene(
        const SceneModel(
          fps: 30,
          layers: [
            LayerModel(
              id: 'rect',
              name: 'Rect',
              type: LayerType.rectangle,
              animations: [
                AnimationTrack(
                  id: 'position',
                  name: 'Position',
                  preset: AnimationPreset.none,
                  durationMs: 1000,
                  property: SvgPartAnimationProperty.position,
                  keyframes: [
                    AnimationKeyframe(timeMs: 0, value: 0, valueY: 0),
                    AnimationKeyframe(timeMs: 500, value: 10, valueY: 10),
                    AnimationKeyframe(timeMs: 1000, value: 20, valueY: 20),
                  ],
                ),
              ],
            ),
          ],
        ),
      );

      notifier.selectKeyframe(animationId: 'position', index: 1);
      notifier.moveKeyframe(
        layerId: 'rect',
        trackId: 'position',
        keyframeIndex: 1,
        globalFrame: 24,
      );

      final frames = notifier.state.scene
          .layerById('rect')!
          .animations
          .single
          .keyframes;
      expect(frames.map((f) => f.timeMs), [0, 800, 1000]);
      expect(notifier.state.selectedAnimationId, 'position');
      expect(notifier.state.selectedKeyframeIndex, 1);
    });

    test('canvas live edit can commit auto keyframes without history spam', () {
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

      notifier.setAutoKeyframe(true);
      notifier.setPlayhead(300);
      final before = {'rect': notifier.state.scene.layerById('rect')!};

      notifier.beginLiveEdit();
      notifier.liveUpdateLayer('rect', (layer) => layer.copyWith(x: 50, y: 70));
      notifier.commitCanvasAutoKeyframes(before);

      final track = notifier.state.scene.layerById('rect')!.animations.single;
      expect(track.property, SvgPartAnimationProperty.position);
      expect(track.keyframes.map((f) => f.timeMs), [0, 300]);

      notifier.undo();

      final restored = notifier.state.scene.layerById('rect')!;
      expect(restored.x, 10);
      expect(restored.y, 20);
      expect(restored.animations, isEmpty);
    });
  });
}
