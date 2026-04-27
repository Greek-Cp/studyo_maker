import 'package:flutter_test/flutter_test.dart';
import 'package:studyo_maker/models/animation_model.dart';
import 'package:studyo_maker/models/asset_model.dart';
import 'package:studyo_maker/models/layer_model.dart';
import 'package:studyo_maker/models/scene_model.dart';
import 'package:studyo_maker/models/trigger_model.dart';

void main() {
  group('SceneModel JSON roundtrip', () {
    test('preserves layers, animations, triggers, assets', () {
      final scene = SceneModel(
        name: 'Demo',
        canvasX: 24,
        canvasY: 36,
        canvasWidth: 640,
        canvasHeight: 480,
        durationSeconds: 8,
        fps: 24,
        assets: const AssetManifestModel(
          entries: [
            AssetEntry(
              id: 'a1',
              sourcePath: '/tmp/cat.svg',
              assetPath: 'assets/generated/svg/cat.svg',
              type: AssetType.svg,
              displayName: 'cat.svg',
            ),
          ],
        ),
        layers: [
          LayerModel(
            id: 'layer-1',
            name: 'Cat',
            type: LayerType.svg,
            assetPath: 'assets/generated/svg/cat.svg',
            x: 80,
            y: 40,
            width: 120,
            height: 120,
            scaleX: 1.2,
            scaleY: 0.8,
            anchorX: 24,
            anchorY: 48,
            startFrame: 12,
            endFrame: 144,
            frameFit: LayerFrameFit.cover,
            frameAlignment: LayerFrameAlignment.bottomRight,
            animations: const [
              AnimationTrack(
                id: 'anim-1',
                name: 'Wiggle',
                preset: AnimationPreset.wiggle,
                durationMs: 700,
              ),
            ],
            svgState: const SvgStateConfig(
              parts: [SvgPartState(id: 'tail', animationId: 'anim-1')],
            ),
          ),
        ],
        triggers: const [
          TriggerModel(
            id: 'trig-1',
            event: TriggerEvent.onTap,
            targetLayerId: 'layer-1',
            animationId: 'anim-1',
          ),
        ],
      );

      final json = scene.toJson();
      final restored = SceneModel.fromJson(json);

      expect(restored.name, 'Demo');
      expect(restored.canvasX, 24);
      expect(restored.canvasY, 36);
      expect(restored.canvasWidth, 640);
      expect(restored.durationSeconds, 8);
      expect(restored.fps, 24);
      expect(restored.totalFrames, 192);
      expect(restored.layers, hasLength(1));
      expect(restored.layers.first.name, 'Cat');
      expect(restored.layers.first.scaleX, 1.2);
      expect(restored.layers.first.scaleY, 0.8);
      expect(restored.layers.first.anchorX, 24);
      expect(restored.layers.first.anchorY, 48);
      expect(restored.layers.first.startFrame, 12);
      expect(restored.layers.first.endFrame, 144);
      expect(restored.layers.first.frameFit, LayerFrameFit.cover);
      expect(
        restored.layers.first.frameAlignment,
        LayerFrameAlignment.bottomRight,
      );
      expect(
        restored.layers.first.animations.first.preset,
        AnimationPreset.wiggle,
      );
      expect(restored.layers.first.svgState!.parts.first.id, 'tail');
      expect(restored.triggers.first.event, TriggerEvent.onTap);
      expect(restored.assets.entries, hasLength(1));
      expect(
        restored.assets.entries.first.assetPath,
        'assets/generated/svg/cat.svg',
      );
    });

    test('empty scene roundtrips', () {
      final scene = const SceneModel();
      final back = SceneModel.fromJson(scene.toJson());
      expect(back.name, scene.name);
      expect(back.layers, isEmpty);
    });

    test('preserves SVG part property keyframes and pivot', () {
      const scene = SceneModel(
        layers: [
          LayerModel(
            id: 'cat',
            name: 'Cat',
            type: LayerType.svg,
            animations: [
              AnimationTrack(
                id: 'tail-rotate',
                name: 'Tail rotation',
                preset: AnimationPreset.none,
                durationMs: 900,
                startTimeMs: 120,
                loop: true,
                autoPlay: true,
                targetSvgElementId: 'tail',
                property: SvgPartAnimationProperty.rotation,
                pivotX: 32,
                pivotY: 48,
                keyframes: [
                  AnimationKeyframe(timeMs: 0, value: -12),
                  AnimationKeyframe(
                    timeMs: 450,
                    value: 12,
                    easing: AnimationKeyframeEasing.easeInOut,
                  ),
                ],
              ),
            ],
          ),
        ],
      );

      final restored = SceneModel.fromJson(scene.toJson());
      final track = restored.layers.single.animations.single;

      expect(track.targetSvgElementId, 'tail');
      expect(track.property, SvgPartAnimationProperty.rotation);
      expect(track.pivotX, 32);
      expect(track.pivotY, 48);
      expect(track.keyframes, hasLength(2));
      expect(track.keyframes.last.easing, AnimationKeyframeEasing.easeInOut);
      expect(track.loop, isTrue);
      expect(track.autoPlay, isTrue);
    });

    test('preserves vector property keyframes', () {
      const scene = SceneModel(
        layers: [
          LayerModel(
            id: 'tail',
            name: 'Tail',
            type: LayerType.svg,
            animations: [
              AnimationTrack(
                id: 'tail-position',
                name: 'Tail position',
                preset: AnimationPreset.none,
                property: SvgPartAnimationProperty.position,
                keyframes: [
                  AnimationKeyframe(timeMs: 0, value: 100, valueY: 200),
                  AnimationKeyframe(
                    timeMs: 600,
                    value: 130,
                    valueY: 220,
                    easing: AnimationKeyframeEasing.hold,
                  ),
                ],
              ),
            ],
          ),
        ],
      );

      final track = SceneModel.fromJson(
        scene.toJson(),
      ).layers.single.animations.single;

      expect(track.property, SvgPartAnimationProperty.position);
      expect(track.keyframes.first.valueY, 200);
      expect(track.keyframes.last.valueY, 220);
      expect(track.keyframes.last.easing, AnimationKeyframeEasing.hold);
    });

    test('older layer JSON defaults frame layout', () {
      final layer = LayerModel.fromJson({
        'id': 'legacy',
        'name': 'Legacy image',
        'type': 'image',
        'assetPath': 'assets/generated/images/cat.png',
      });

      expect(layer.frameFit, LayerFrameFit.contain);
      expect(layer.frameAlignment, LayerFrameAlignment.center);
      expect(layer.scaleX, 1);
      expect(layer.scaleY, 1);
      expect(layer.anchorX, isNull);
      expect(layer.anchorY, isNull);
      expect(layer.startFrame, 0);
      expect(layer.endFrame, 150);
    });

    test('older scene JSON defaults artboard origin', () {
      final scene = SceneModel.fromJson({
        'name': 'Legacy',
        'canvasWidth': 320,
        'canvasHeight': 240,
      });

      expect(scene.canvasX, 0);
      expect(scene.canvasY, 0);
      expect(scene.canvasWidth, 320);
      expect(scene.canvasHeight, 240);
      expect(scene.durationSeconds, 5);
      expect(scene.fps, 30);
      expect(scene.totalFrames, 150);
    });
  });
}
