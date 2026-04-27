import 'package:flutter_test/flutter_test.dart';
import 'package:studyo_maker/models/animation_model.dart';
import 'package:studyo_maker/models/layer_model.dart';
import 'package:studyo_maker/models/scene_model.dart';
import 'package:studyo_maker/models/timeline_engine.dart';

void main() {
  group('TimelineEngine', () {
    test('converts frames and milliseconds using composition fps', () {
      expect(TimelineEngine.frameToMs(12, 24), 500);
      expect(TimelineEngine.msToFrame(500, 24), 12);
      expect(TimelineEngine.frameToMs(15, 30), 500);
      expect(TimelineEngine.msToFrame(500, 30), 15);
    });

    test('evaluates vector property tracks at global frame', () {
      const layer = LayerModel(
        id: 'tail',
        name: 'Tail',
        type: LayerType.svg,
        x: 100,
        y: 200,
        animations: [
          AnimationTrack(
            id: 'tail-position',
            name: 'Position',
            preset: AnimationPreset.none,
            startTimeMs: 0,
            durationMs: 2000,
            property: SvgPartAnimationProperty.position,
            keyframes: [
              AnimationKeyframe(timeMs: 0, value: 100, valueY: 200),
              AnimationKeyframe(timeMs: 1000, value: 130, valueY: 220),
            ],
          ),
        ],
      );
      const scene = SceneModel(durationSeconds: 2, fps: 30, layers: [layer]);

      final value = TimelineEngine.layerPropertyValue(
        scene,
        layer,
        SvgPartAnimationProperty.position,
        15,
      );

      expect(value.x, 115);
      expect(value.y, 210);
    });

    test('uses static scale and anchor as default property values', () {
      const layer = LayerModel(
        id: 'tail',
        name: 'Tail',
        type: LayerType.svg,
        width: 80,
        height: 40,
        scaleX: 1.25,
        scaleY: 0.75,
        anchorX: 10,
        anchorY: 20,
      );

      final scale = TimelineEngine.defaultLayerPropertyValue(
        layer,
        SvgPartAnimationProperty.scale,
      );
      final anchor = TimelineEngine.defaultLayerPropertyValue(
        layer,
        SvgPartAnimationProperty.anchor,
      );

      expect(scale.x, 1.25);
      expect(scale.y, 0.75);
      expect(anchor.x, 10);
      expect(anchor.y, 20);
    });

    test('materializes evaluated layer values for canvas overlays', () {
      const layer = LayerModel(
        id: 'tail',
        name: 'Tail',
        type: LayerType.svg,
        x: 100,
        y: 200,
        scaleX: 1,
        scaleY: 1,
        rotation: 0,
        opacity: 1,
        animations: [
          AnimationTrack(
            id: 'tail-position',
            name: 'Position',
            preset: AnimationPreset.none,
            property: SvgPartAnimationProperty.position,
            keyframes: [
              AnimationKeyframe(timeMs: 0, value: 100, valueY: 200),
              AnimationKeyframe(timeMs: 1000, value: 130, valueY: 220),
            ],
          ),
          AnimationTrack(
            id: 'tail-rotation',
            name: 'Rotation',
            preset: AnimationPreset.none,
            property: SvgPartAnimationProperty.rotation,
            keyframes: [
              AnimationKeyframe(timeMs: 0, value: 0),
              AnimationKeyframe(timeMs: 1000, value: 90),
            ],
          ),
          AnimationTrack(
            id: 'tail-opacity',
            name: 'Opacity',
            preset: AnimationPreset.none,
            property: SvgPartAnimationProperty.opacity,
            keyframes: [
              AnimationKeyframe(timeMs: 0, value: 1),
              AnimationKeyframe(timeMs: 1000, value: 0.5),
            ],
          ),
        ],
      );
      const scene = SceneModel(durationSeconds: 2, fps: 30, layers: [layer]);

      final evaluated = TimelineEngine.evaluatedLayerAtFrame(scene, layer, 15);

      expect(evaluated.x, 115);
      expect(evaluated.y, 210);
      expect(evaluated.rotation, closeTo(0.7853, 0.001));
      expect(evaluated.opacity, 0.75);
    });

    test('marks layer inactive outside its frame range', () {
      const layer = LayerModel(
        id: 'tail',
        name: 'Tail',
        type: LayerType.svg,
        startFrame: 10,
        endFrame: 20,
      );
      const scene = SceneModel(fps: 30, layers: [layer]);

      expect(
        TimelineEngine.evaluatedLayerAtFrame(scene, layer, 5).visible,
        isFalse,
      );
      expect(
        TimelineEngine.evaluatedLayerAtFrame(scene, layer, 15).visible,
        isTrue,
      );
    });

    test('honors track start frame when detecting keyframes', () {
      const track = AnimationTrack(
        id: 'rotation',
        name: 'Rotation',
        preset: AnimationPreset.none,
        startTimeMs: 500,
        durationMs: 1000,
        property: SvgPartAnimationProperty.rotation,
        keyframes: [
          AnimationKeyframe(timeMs: 0, value: 0),
          AnimationKeyframe(timeMs: 500, value: 45),
        ],
      );

      expect(TimelineEngine.trackStartFrame(track, 30), 15);
      expect(TimelineEngine.hasKeyframeAtFrame(track, 15, 30), isTrue);
      expect(TimelineEngine.hasKeyframeAtFrame(track, 30, 30), isTrue);
      expect(TimelineEngine.keyframeIndexAtFrame(track, 30, 30), 1);
      expect(TimelineEngine.hasKeyframeAtFrame(track, 10, 30), isFalse);
    });

    test('supports hold easing for stepped property values', () {
      const track = AnimationTrack(
        id: 'opacity',
        name: 'Opacity',
        preset: AnimationPreset.none,
        property: SvgPartAnimationProperty.opacity,
        keyframes: [
          AnimationKeyframe(timeMs: 0, value: 0.25),
          AnimationKeyframe(
            timeMs: 1000,
            value: 1,
            easing: AnimationKeyframeEasing.hold,
          ),
        ],
      );

      expect(TimelineEngine.evaluateTrack(track, 15, 30).x, 0.25);
      expect(TimelineEngine.evaluateTrack(track, 30, 30).x, 1);
    });
  });
}
