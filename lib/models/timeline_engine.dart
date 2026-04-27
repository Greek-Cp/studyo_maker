import 'dart:math' as math;

import 'animation_model.dart';
import 'layer_model.dart';
import 'scene_model.dart';

class TimelinePropertyValue {
  const TimelinePropertyValue(this.x, [this.y]);

  final double x;
  final double? y;
}

class TimelineEngine {
  const TimelineEngine._();

  static int frameToMs(int frame, int fps) {
    final safeFps = fps <= 0 ? 30 : fps;
    return (frame * 1000 / safeFps).round();
  }

  static int msToFrame(int ms, int fps) {
    final safeFps = fps <= 0 ? 30 : fps;
    return (ms * safeFps / 1000).round();
  }

  static int trackStartFrame(AnimationTrack track, int fps) {
    return msToFrame(track.startTimeMs, fps);
  }

  static int trackDurationFrames(AnimationTrack track, int fps) {
    return math.max(1, msToFrame(track.durationMs, fps));
  }

  static int trackEndFrame(AnimationTrack track, int fps) {
    return trackStartFrame(track, fps) + trackDurationFrames(track, fps);
  }

  static int keyframeFrame(AnimationKeyframe keyframe, int fps) {
    return msToFrame(keyframe.timeMs, fps);
  }

  static int keyframeGlobalFrame(
    AnimationTrack track,
    AnimationKeyframe keyframe,
    int fps,
  ) {
    return trackStartFrame(track, fps) + keyframeFrame(keyframe, fps);
  }

  static int localFrameToMs(int localFrame, int fps) {
    return frameToMs(math.max(0, localFrame), fps);
  }

  static AnimationTrack? findPropertyTrack(
    LayerModel layer,
    SvgPartAnimationProperty property, {
    String? targetSvgElementId,
  }) {
    for (final track in layer.animations) {
      if (track.property == property &&
          track.targetSvgElementId == targetSvgElementId) {
        return track;
      }
    }
    return null;
  }

  static bool hasKeyframeAtFrame(AnimationTrack track, int frame, int fps) {
    final localFrame = frame - trackStartFrame(track, fps);
    if (localFrame < 0) return false;
    final localMs = localFrameToMs(localFrame, fps);
    return track.keyframes.any((keyframe) => keyframe.timeMs == localMs);
  }

  static int keyframeIndexAtFrame(AnimationTrack track, int frame, int fps) {
    final localFrame = frame - trackStartFrame(track, fps);
    if (localFrame < 0) return -1;
    final localMs = localFrameToMs(localFrame, fps);
    return track.keyframes.indexWhere((keyframe) => keyframe.timeMs == localMs);
  }

  static TimelinePropertyValue layerPropertyValue(
    SceneModel scene,
    LayerModel layer,
    SvgPartAnimationProperty property,
    int frame, {
    String? targetSvgElementId,
  }) {
    final track = findPropertyTrack(
      layer,
      property,
      targetSvgElementId: targetSvgElementId,
    );
    if (track == null || track.keyframes.isEmpty) {
      return defaultLayerPropertyValue(layer, property);
    }
    return evaluateTrack(track, frame, scene.fps);
  }

  static SceneModel evaluatedSceneAtFrame(SceneModel scene, int frame) {
    return scene.copyWith(
      layers: [
        for (final layer in scene.layers)
          evaluatedLayerAtFrame(scene, layer, frame),
      ],
    );
  }

  static LayerModel evaluatedLayerAtFrame(
    SceneModel scene,
    LayerModel layer,
    int frame,
  ) {
    if (frame < layer.startFrame || frame > layer.endFrame) {
      return layer.copyWith(visible: false);
    }

    var next = layer;

    final position = _trackValueIfPresent(
      scene,
      layer,
      SvgPartAnimationProperty.position,
      frame,
    );
    if (position != null) {
      next = next.copyWith(x: position.x, y: position.y ?? next.y);
    }

    final scale = _trackValueIfPresent(
      scene,
      layer,
      SvgPartAnimationProperty.scale,
      frame,
    );
    if (scale != null) {
      next = next.copyWith(scaleX: scale.x, scaleY: scale.y ?? scale.x);
    }

    final rotation = _trackValueIfPresent(
      scene,
      layer,
      SvgPartAnimationProperty.rotation,
      frame,
    );
    if (rotation != null) {
      next = next.copyWith(rotation: rotation.x * math.pi / 180);
    }

    final opacity = _trackValueIfPresent(
      scene,
      layer,
      SvgPartAnimationProperty.opacity,
      frame,
    );
    if (opacity != null) {
      next = next.copyWith(opacity: opacity.x.clamp(0.0, 1.0).toDouble());
    }

    final anchor = _trackValueIfPresent(
      scene,
      layer,
      SvgPartAnimationProperty.anchor,
      frame,
    );
    if (anchor != null) {
      next = next.copyWith(anchorX: anchor.x, anchorY: anchor.y ?? 0);
    }

    return next;
  }

  static TimelinePropertyValue? _trackValueIfPresent(
    SceneModel scene,
    LayerModel layer,
    SvgPartAnimationProperty property,
    int frame,
  ) {
    final track = findPropertyTrack(layer, property);
    if (track == null || track.keyframes.isEmpty) return null;
    return evaluateTrack(track, frame, scene.fps);
  }

  static TimelinePropertyValue defaultLayerPropertyValue(
    LayerModel layer,
    SvgPartAnimationProperty property,
  ) {
    switch (property) {
      case SvgPartAnimationProperty.position:
        return TimelinePropertyValue(layer.x, layer.y);
      case SvgPartAnimationProperty.scale:
        return TimelinePropertyValue(layer.scaleX, layer.scaleY);
      case SvgPartAnimationProperty.rotation:
        return TimelinePropertyValue(layer.rotation * 180 / math.pi);
      case SvgPartAnimationProperty.opacity:
        return TimelinePropertyValue(layer.opacity);
      case SvgPartAnimationProperty.anchor:
        return TimelinePropertyValue(
          layer.anchorX ?? layer.width / 2,
          layer.anchorY ?? layer.height / 2,
        );
      case SvgPartAnimationProperty.translateX:
      case SvgPartAnimationProperty.translateY:
        return const TimelinePropertyValue(0);
      case SvgPartAnimationProperty.scaleX:
        return TimelinePropertyValue(layer.scaleX);
      case SvgPartAnimationProperty.scaleY:
        return TimelinePropertyValue(layer.scaleY);
    }
  }

  static TimelinePropertyValue evaluateTrack(
    AnimationTrack track,
    int frame,
    int fps,
  ) {
    final localFrame = frame - trackStartFrame(track, fps);
    final localMs = localFrameToMs(localFrame, fps);
    return interpolateKeyframeValue(track.keyframes, localMs.toDouble());
  }

  static double interpolateScalar(
    List<AnimationKeyframe> keyframes,
    double timeMs,
  ) {
    return interpolateKeyframeValue(keyframes, timeMs).x;
  }

  static TimelinePropertyValue interpolateKeyframeValue(
    List<AnimationKeyframe> keyframes,
    double timeMs,
  ) {
    if (keyframes.isEmpty) return const TimelinePropertyValue(0);
    final sorted = [...keyframes]..sort((a, b) => a.timeMs.compareTo(b.timeMs));
    if (timeMs <= sorted.first.timeMs) {
      return TimelinePropertyValue(sorted.first.value, sorted.first.valueY);
    }
    if (timeMs >= sorted.last.timeMs) {
      return TimelinePropertyValue(sorted.last.value, sorted.last.valueY);
    }

    for (var i = 0; i < sorted.length - 1; i++) {
      final a = sorted[i];
      final b = sorted[i + 1];
      if (timeMs < a.timeMs || timeMs > b.timeMs) continue;
      if (b.easing == AnimationKeyframeEasing.hold) {
        return TimelinePropertyValue(a.value, a.valueY);
      }
      final span = (b.timeMs - a.timeMs).clamp(1, 1 << 31).toDouble();
      final rawT = ((timeMs - a.timeMs) / span).clamp(0.0, 1.0);
      final eased = _ease(rawT, b.easing);
      final x = a.value + (b.value - a.value) * eased;
      final ay = a.valueY;
      final by = b.valueY;
      final y = ay == null && by == null
          ? null
          : (ay ?? a.value) + ((by ?? b.value) - (ay ?? a.value)) * eased;
      return TimelinePropertyValue(x, y);
    }
    return TimelinePropertyValue(sorted.last.value, sorted.last.valueY);
  }

  static double _ease(double t, AnimationKeyframeEasing easing) {
    switch (easing) {
      case AnimationKeyframeEasing.linear:
        return t;
      case AnimationKeyframeEasing.easeIn:
        return t * t;
      case AnimationKeyframeEasing.easeOut:
        return 1 - (1 - t) * (1 - t);
      case AnimationKeyframeEasing.easeInOut:
        return (t < 0.5 ? 2 * t * t : 1 - math.pow(-2 * t + 2, 2) / 2)
            .toDouble();
      case AnimationKeyframeEasing.hold:
        return 0;
    }
  }
}
