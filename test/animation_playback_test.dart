import 'package:flutter_test/flutter_test.dart';
import 'package:studyo_maker/models/animation_model.dart';
import 'package:studyo_maker/renderer/animation_playback.dart';

void main() {
  group('SVG part keyframe playback', () {
    test('interpolates authored keyframes', () {
      const frames = [
        AnimationKeyframe(timeMs: 0, value: 0),
        AnimationKeyframe(timeMs: 1000, value: 10),
      ];

      expect(interpolateKeyframes(frames, 0), 0);
      expect(interpolateKeyframes(frames, 500), 5);
      expect(interpolateKeyframes(frames, 1000), 10);
    });

    test('interpolates vector keyframes and hold easing', () {
      const vectorFrames = [
        AnimationKeyframe(timeMs: 0, value: 100, valueY: 200),
        AnimationKeyframe(timeMs: 1000, value: 140, valueY: 260),
      ];

      final mid = interpolateKeyframeValue(vectorFrames, 500);
      expect(mid.x, 120);
      expect(mid.y, 230);

      const holdFrames = [
        AnimationKeyframe(timeMs: 0, value: 0),
        AnimationKeyframe(
          timeMs: 1000,
          value: 90,
          easing: AnimationKeyframeEasing.hold,
        ),
      ];

      expect(interpolateKeyframes(holdFrames, 500), 0);
      expect(interpolateKeyframes(holdFrames, 1000), 90);
    });

    test('builds local pivot transform for rotation track', () {
      const track = AnimationTrack(
        id: 'rotate-tail',
        name: 'Rotate tail',
        preset: AnimationPreset.none,
        durationMs: 1000,
        targetSvgElementId: 'tail',
        property: SvgPartAnimationProperty.rotation,
        pivotX: 20,
        pivotY: 40,
        keyframes: [
          AnimationKeyframe(timeMs: 0, value: 0),
          AnimationKeyframe(timeMs: 1000, value: 30),
        ],
      );

      final style = svgPartPlaybackFor(track, 0.5);
      final transform = style.toTransformString(fallbackPivot: Offset.zero);

      expect(style.rotationDeg, 15);
      expect(transform, contains('translate(20.000 40.000)'));
      expect(transform, contains('rotate(15.000)'));
      expect(transform, contains('translate(-20.000 -40.000)'));
    });

    test('builds local position and scale transform from property tracks', () {
      const track = AnimationTrack(
        id: 'eye-scale',
        name: 'Eye scale',
        preset: AnimationPreset.none,
        durationMs: 1000,
        targetSvgElementId: 'eye',
        property: SvgPartAnimationProperty.scale,
        keyframes: [
          AnimationKeyframe(timeMs: 0, value: 1, valueY: 1),
          AnimationKeyframe(timeMs: 1000, value: 1.2, valueY: 0.2),
        ],
      );

      final style = svgPartPlaybackFor(track, 0.5);

      expect(style.scaleX, closeTo(1.1, 0.0001));
      expect(style.scaleY, closeTo(0.6, 0.0001));
    });
  });
}
