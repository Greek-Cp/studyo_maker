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
      expect(restored.layers, hasLength(1));
      expect(restored.layers.first.name, 'Cat');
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

    test('older layer JSON defaults frame layout', () {
      final layer = LayerModel.fromJson({
        'id': 'legacy',
        'name': 'Legacy image',
        'type': 'image',
        'assetPath': 'assets/generated/images/cat.png',
      });

      expect(layer.frameFit, LayerFrameFit.contain);
      expect(layer.frameAlignment, LayerFrameAlignment.center);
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
    });
  });
}
