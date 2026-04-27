import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import '../models/animation_model.dart';
import '../models/timeline_engine.dart';

/// Pure function that maps an [AnimationPreset] + progress value (0..1)
/// into a [Matrix4] transform + opacity delta + optional color override.
/// This is used both by the editor's preview and by the generated Dart
/// widget, so behavior stays identical.
class PlaybackStyle {
  const PlaybackStyle({
    this.translate = Offset.zero,
    this.rotation = 0,
    this.scale = 1,
    this.scaleX = 1,
    this.scaleY = 1,
    this.opacityMultiplier = 1,
    this.colorOverride,
    this.pivot,
  });

  final Offset translate;
  final double rotation;
  final double scale;
  final double scaleX;
  final double scaleY;
  final double opacityMultiplier;
  final Offset? pivot;

  /// When not null, descendants of the animation's target should render
  /// with this color (replacing their fill).
  final Color? colorOverride;

  PlaybackStyle merge(PlaybackStyle other) {
    return PlaybackStyle(
      translate: translate + other.translate,
      rotation: rotation + other.rotation,
      scale: scale * other.scale,
      scaleX: scaleX * other.scaleX,
      scaleY: scaleY * other.scaleY,
      opacityMultiplier: opacityMultiplier * other.opacityMultiplier,
      colorOverride: other.colorOverride ?? colorOverride,
      pivot: other.pivot ?? pivot,
    );
  }

  Matrix4 asMatrix({required Size size}) {
    final p = pivot ?? Offset(size.width / 2, size.height / 2);
    return Matrix4.identity()
      ..translateByDouble(translate.dx + p.dx, translate.dy + p.dy, 0, 1)
      ..rotateZ(rotation)
      ..scaleByDouble(scale * scaleX, scale * scaleY, 1, 1)
      ..translateByDouble(-p.dx, -p.dy, 0, 1);
  }
}

class SvgPartPlaybackStyle {
  const SvgPartPlaybackStyle({
    this.translateX = 0,
    this.translateY = 0,
    this.scaleX = 1,
    this.scaleY = 1,
    this.rotationDeg = 0,
    this.opacity,
    this.pivot,
  });

  final double translateX;
  final double translateY;
  final double scaleX;
  final double scaleY;
  final double rotationDeg;
  final double? opacity;
  final Offset? pivot;

  bool get isEmpty =>
      translateX == 0 &&
      translateY == 0 &&
      scaleX == 1 &&
      scaleY == 1 &&
      rotationDeg == 0 &&
      opacity == null;

  SvgPartPlaybackStyle merge(SvgPartPlaybackStyle other) {
    return SvgPartPlaybackStyle(
      translateX: translateX + other.translateX,
      translateY: translateY + other.translateY,
      scaleX: scaleX * other.scaleX,
      scaleY: scaleY * other.scaleY,
      rotationDeg: rotationDeg + other.rotationDeg,
      opacity: other.opacity ?? opacity,
      pivot: other.pivot ?? pivot,
    );
  }

  String? toTransformString({required Offset fallbackPivot}) {
    final transforms = <String>[];
    if (translateX != 0 || translateY != 0) {
      transforms.add(
        'translate(${translateX.toStringAsFixed(3)} ${translateY.toStringAsFixed(3)})',
      );
    }
    if (rotationDeg != 0 || scaleX != 1 || scaleY != 1) {
      final p = pivot ?? fallbackPivot;
      transforms.add(
        'translate(${p.dx.toStringAsFixed(3)} ${p.dy.toStringAsFixed(3)})',
      );
      if (rotationDeg != 0) {
        transforms.add('rotate(${rotationDeg.toStringAsFixed(3)})');
      }
      if (scaleX != 1 || scaleY != 1) {
        transforms.add(
          'scale(${scaleX.toStringAsFixed(3)} ${scaleY.toStringAsFixed(3)})',
        );
      }
      transforms.add(
        'translate(${(-p.dx).toStringAsFixed(3)} ${(-p.dy).toStringAsFixed(3)})',
      );
    }
    return transforms.isEmpty ? null : transforms.join(' ');
  }
}

PlaybackStyle playbackFor(AnimationTrack track, double t) {
  final preset = track.preset;
  switch (preset) {
    case AnimationPreset.none:
      return const PlaybackStyle();
    case AnimationPreset.fadeIn:
      return PlaybackStyle(opacityMultiplier: t);
    case AnimationPreset.fadeOut:
      return PlaybackStyle(opacityMultiplier: 1.0 - t);
    case AnimationPreset.wiggle:
      final angle = math.sin(t * math.pi * 4) * 0.15;
      return PlaybackStyle(rotation: angle);
    case AnimationPreset.bounce:
      final y = -math.sin(t * math.pi) * 30;
      return PlaybackStyle(translate: Offset(0, y));
    case AnimationPreset.pulse:
      final s = 1 + math.sin(t * math.pi * 2) * 0.1;
      return PlaybackStyle(scale: s);
    case AnimationPreset.spin:
      return PlaybackStyle(rotation: t * math.pi * 2);
    case AnimationPreset.slideUp:
      return PlaybackStyle(translate: Offset(0, (1 - t) * 40));
    case AnimationPreset.slideDown:
      return PlaybackStyle(translate: Offset(0, -(1 - t) * 40));
    case AnimationPreset.translate:
      // When loop is true, pingpong: 0 -> 1 -> 0 across the track.
      final k = track.loop ? math.sin(t * math.pi) : t;
      return PlaybackStyle(
        translate: Offset(track.translateX * k, track.translateY * k),
      );
    case AnimationPreset.colorCycle:
      final hue = (t * 360) % 360;
      final c = HSVColor.fromAHSV(1.0, hue, 1.0, 1.0).toColor();
      return PlaybackStyle(colorOverride: c);
    case AnimationPreset.colorFlash:
      final k = (math.sin(t * math.pi * 2) + 1) / 2; // 0..1..0
      final c = Color.lerp(Color(track.colorFrom), Color(track.colorTo), k)!;
      return PlaybackStyle(colorOverride: c);
    case AnimationPreset.colorTween:
      final c = Color.lerp(Color(track.colorFrom), Color(track.colorTo), t)!;
      return PlaybackStyle(colorOverride: c);
  }
}

SvgPartPlaybackStyle svgPartPlaybackFor(
  AnimationTrack track,
  double progress, {
  Offset? fallbackPivot,
}) {
  final property = track.property;
  if (property == null || track.keyframes.isEmpty) {
    final legacy = playbackFor(track, progress);
    return SvgPartPlaybackStyle(
      translateX: legacy.translate.dx,
      translateY: legacy.translate.dy,
      scaleX: legacy.scale,
      scaleY: legacy.scale,
      rotationDeg: legacy.rotation * 180 / math.pi,
      opacity: legacy.opacityMultiplier < 1 ? legacy.opacityMultiplier : null,
      pivot: fallbackPivot,
    );
  }

  final timeMs = progress * track.durationMs;
  final value = interpolateKeyframes(track.keyframes, timeMs);
  final vector = interpolateKeyframeValue(track.keyframes, timeMs);
  final pivot = track.pivotX == null || track.pivotY == null
      ? fallbackPivot
      : Offset(track.pivotX!, track.pivotY!);
  switch (property) {
    case SvgPartAnimationProperty.position:
      return SvgPartPlaybackStyle(
        translateX: vector.x,
        translateY: vector.y ?? 0,
        pivot: pivot,
      );
    case SvgPartAnimationProperty.scale:
      return SvgPartPlaybackStyle(
        scaleX: vector.x,
        scaleY: vector.y ?? vector.x,
        pivot: pivot,
      );
    case SvgPartAnimationProperty.translateX:
      return SvgPartPlaybackStyle(translateX: value, pivot: pivot);
    case SvgPartAnimationProperty.translateY:
      return SvgPartPlaybackStyle(translateY: value, pivot: pivot);
    case SvgPartAnimationProperty.scaleX:
      return SvgPartPlaybackStyle(scaleX: value, pivot: pivot);
    case SvgPartAnimationProperty.scaleY:
      return SvgPartPlaybackStyle(scaleY: value, pivot: pivot);
    case SvgPartAnimationProperty.rotation:
      return SvgPartPlaybackStyle(rotationDeg: value, pivot: pivot);
    case SvgPartAnimationProperty.opacity:
      return SvgPartPlaybackStyle(
        opacity: value.clamp(0.0, 1.0).toDouble(),
        pivot: pivot,
      );
    case SvgPartAnimationProperty.anchor:
      return SvgPartPlaybackStyle(pivot: Offset(vector.x, vector.y ?? 0));
  }
}

typedef KeyframeValue = TimelinePropertyValue;

double interpolateKeyframes(List<AnimationKeyframe> keyframes, double timeMs) {
  return TimelineEngine.interpolateScalar(keyframes, timeMs);
}

KeyframeValue interpolateKeyframeValue(
  List<AnimationKeyframe> keyframes,
  double timeMs,
) {
  return TimelineEngine.interpolateKeyframeValue(keyframes, timeMs);
}
