import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import '../models/animation_model.dart';

/// Pure function that maps an [AnimationPreset] + progress value (0..1)
/// into a [Matrix4] transform + opacity delta + optional color override.
/// This is used both by the editor's preview and by the generated Dart
/// widget, so behavior stays identical.
class PlaybackStyle {
  const PlaybackStyle({
    this.translate = Offset.zero,
    this.rotation = 0,
    this.scale = 1,
    this.opacityMultiplier = 1,
    this.colorOverride,
  });

  final Offset translate;
  final double rotation;
  final double scale;
  final double opacityMultiplier;

  /// When not null, descendants of the animation's target should render
  /// with this color (replacing their fill).
  final Color? colorOverride;

  PlaybackStyle merge(PlaybackStyle other) {
    return PlaybackStyle(
      translate: translate + other.translate,
      rotation: rotation + other.rotation,
      scale: scale * other.scale,
      opacityMultiplier: opacityMultiplier * other.opacityMultiplier,
      colorOverride: other.colorOverride ?? colorOverride,
    );
  }

  Matrix4 asMatrix({required Size size}) {
    final cx = size.width / 2;
    final cy = size.height / 2;
    return Matrix4.identity()
      ..translateByDouble(translate.dx + cx, translate.dy + cy, 0, 1)
      ..rotateZ(rotation)
      ..scaleByDouble(scale, scale, 1, 1)
      ..translateByDouble(-cx, -cy, 0, 1);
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
