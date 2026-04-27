/// Built-in animation presets that the runtime renderer knows how to play.
enum AnimationPreset {
  none,
  fadeIn,
  fadeOut,
  wiggle,
  bounce,
  pulse,
  spin,
  slideUp,
  slideDown,

  /// Free translation by [AnimationTrack.translateX]/[translateY]. When
  /// `loop == true` the motion pingpongs back to origin.
  translate,

  /// Cycle hue around the color wheel based on progress.
  colorCycle,

  /// Flash between [AnimationTrack.colorFrom] and [AnimationTrack.colorTo].
  colorFlash,

  /// Tween from [AnimationTrack.colorFrom] to [AnimationTrack.colorTo].
  colorTween,
}

enum SvgPartAnimationProperty {
  position,
  scale,
  translateX,
  translateY,
  scaleX,
  scaleY,
  rotation,
  opacity,
  anchor,
}

extension SvgPartAnimationPropertyX on SvgPartAnimationProperty {
  String get label {
    switch (this) {
      case SvgPartAnimationProperty.position:
        return 'Position';
      case SvgPartAnimationProperty.scale:
        return 'Scale';
      case SvgPartAnimationProperty.translateX:
        return 'Translate X';
      case SvgPartAnimationProperty.translateY:
        return 'Translate Y';
      case SvgPartAnimationProperty.scaleX:
        return 'Scale X';
      case SvgPartAnimationProperty.scaleY:
        return 'Scale Y';
      case SvgPartAnimationProperty.rotation:
        return 'Rotation';
      case SvgPartAnimationProperty.opacity:
        return 'Opacity';
      case SvgPartAnimationProperty.anchor:
        return 'Anchor';
    }
  }

  String get unitLabel {
    switch (this) {
      case SvgPartAnimationProperty.position:
      case SvgPartAnimationProperty.anchor:
      case SvgPartAnimationProperty.translateX:
      case SvgPartAnimationProperty.translateY:
        return 'px';
      case SvgPartAnimationProperty.rotation:
        return 'deg';
      case SvgPartAnimationProperty.scale:
      case SvgPartAnimationProperty.scaleX:
      case SvgPartAnimationProperty.scaleY:
      case SvgPartAnimationProperty.opacity:
        return '';
    }
  }

  double get defaultValue {
    switch (this) {
      case SvgPartAnimationProperty.position:
      case SvgPartAnimationProperty.anchor:
      case SvgPartAnimationProperty.translateX:
      case SvgPartAnimationProperty.translateY:
      case SvgPartAnimationProperty.rotation:
        return 0;
      case SvgPartAnimationProperty.scale:
      case SvgPartAnimationProperty.scaleX:
      case SvgPartAnimationProperty.scaleY:
      case SvgPartAnimationProperty.opacity:
        return 1;
    }
  }

  bool get isVector {
    switch (this) {
      case SvgPartAnimationProperty.position:
      case SvgPartAnimationProperty.scale:
      case SvgPartAnimationProperty.anchor:
        return true;
      case SvgPartAnimationProperty.translateX:
      case SvgPartAnimationProperty.translateY:
      case SvgPartAnimationProperty.scaleX:
      case SvgPartAnimationProperty.scaleY:
      case SvgPartAnimationProperty.rotation:
      case SvgPartAnimationProperty.opacity:
        return false;
    }
  }

  bool get isLegacyAxisProperty {
    switch (this) {
      case SvgPartAnimationProperty.translateX:
      case SvgPartAnimationProperty.translateY:
      case SvgPartAnimationProperty.scaleX:
      case SvgPartAnimationProperty.scaleY:
        return true;
      case SvgPartAnimationProperty.position:
      case SvgPartAnimationProperty.scale:
      case SvgPartAnimationProperty.rotation:
      case SvgPartAnimationProperty.opacity:
      case SvgPartAnimationProperty.anchor:
        return false;
    }
  }
}

enum AnimationKeyframeEasing { linear, easeIn, easeOut, easeInOut, hold }

extension AnimationKeyframeEasingX on AnimationKeyframeEasing {
  String get label {
    switch (this) {
      case AnimationKeyframeEasing.linear:
        return 'Linear';
      case AnimationKeyframeEasing.easeIn:
        return 'Ease in';
      case AnimationKeyframeEasing.easeOut:
        return 'Ease out';
      case AnimationKeyframeEasing.easeInOut:
        return 'Ease in-out';
      case AnimationKeyframeEasing.hold:
        return 'Hold';
    }
  }
}

class AnimationKeyframe {
  const AnimationKeyframe({
    required this.timeMs,
    required this.value,
    this.valueY,
    this.easing = AnimationKeyframeEasing.linear,
  });

  final int timeMs;
  final double value;
  final double? valueY;
  final AnimationKeyframeEasing easing;

  AnimationKeyframe copyWith({
    int? timeMs,
    double? value,
    double? valueY,
    AnimationKeyframeEasing? easing,
    bool clearValueY = false,
  }) {
    return AnimationKeyframe(
      timeMs: timeMs ?? this.timeMs,
      value: value ?? this.value,
      valueY: clearValueY ? null : (valueY ?? this.valueY),
      easing: easing ?? this.easing,
    );
  }

  Map<String, dynamic> toJson() => {
    'timeMs': timeMs,
    'value': value,
    if (valueY != null) 'valueY': valueY,
    'easing': easing.name,
  };

  factory AnimationKeyframe.fromJson(Map<String, dynamic> json) {
    return AnimationKeyframe(
      timeMs: (json['timeMs'] as num?)?.toInt() ?? 0,
      value: (json['value'] as num?)?.toDouble() ?? 0,
      valueY: (json['valueY'] as num?)?.toDouble(),
      easing: AnimationKeyframeEasing.values.firstWhere(
        (e) => e.name == json['easing'],
        orElse: () => AnimationKeyframeEasing.linear,
      ),
    );
  }
}

extension AnimationPresetX on AnimationPreset {
  String get label {
    switch (this) {
      case AnimationPreset.none:
        return 'None';
      case AnimationPreset.fadeIn:
        return 'Fade In';
      case AnimationPreset.fadeOut:
        return 'Fade Out';
      case AnimationPreset.wiggle:
        return 'Wiggle';
      case AnimationPreset.bounce:
        return 'Bounce';
      case AnimationPreset.pulse:
        return 'Pulse';
      case AnimationPreset.spin:
        return 'Spin';
      case AnimationPreset.slideUp:
        return 'Slide Up';
      case AnimationPreset.slideDown:
        return 'Slide Down';
      case AnimationPreset.translate:
        return 'Translate';
      case AnimationPreset.colorCycle:
        return 'Color Cycle';
      case AnimationPreset.colorFlash:
        return 'Color Flash';
      case AnimationPreset.colorTween:
        return 'Color Tween';
    }
  }

  /// Animations in this set change the color of the target (use with SVG
  /// parts or recolorable layers).
  bool get isColorAnimation =>
      this == AnimationPreset.colorCycle ||
      this == AnimationPreset.colorFlash ||
      this == AnimationPreset.colorTween;

  int get defaultDurationMs {
    switch (this) {
      case AnimationPreset.wiggle:
        return 700;
      case AnimationPreset.bounce:
        return 800;
      case AnimationPreset.pulse:
        return 600;
      case AnimationPreset.spin:
        return 1200;
      case AnimationPreset.fadeIn:
      case AnimationPreset.fadeOut:
        return 400;
      case AnimationPreset.slideUp:
      case AnimationPreset.slideDown:
        return 500;
      case AnimationPreset.translate:
        return 800;
      case AnimationPreset.colorCycle:
        return 2000;
      case AnimationPreset.colorFlash:
        return 600;
      case AnimationPreset.colorTween:
        return 1000;
      case AnimationPreset.none:
        return 300;
    }
  }
}

class AnimationTrack {
  const AnimationTrack({
    required this.id,
    required this.name,
    required this.preset,
    this.durationMs = 600,
    this.startTimeMs = 0,
    this.loop = false,
    this.autoPlay = false,
    this.translateX = 0,
    this.translateY = 0,
    this.colorFrom = 0xFFFF6666,
    this.colorTo = 0xFF6666FF,
    this.targetSvgElementId,
    this.property,
    this.keyframes = const [],
    this.pivotX,
    this.pivotY,
  });

  final String id;
  final String name;
  final AnimationPreset preset;
  final int durationMs;

  /// Offset (in ms) from the scene's t=0 at which the animation begins
  /// playing when `autoPlay` is true. Also used as the visual position on
  /// the horizontal timeline panel.
  final int startTimeMs;

  final bool loop;
  final bool autoPlay;

  /// Used by [AnimationPreset.translate]. If `loop` is true the motion
  /// pingpongs back to origin over the track duration.
  final double translateX;
  final double translateY;

  /// Used by color presets.
  final int colorFrom;
  final int colorTo;

  /// When set, this animation only affects the SVG element with this
  /// `id` attribute (inside the layer's SVG asset). When null the
  /// animation targets the whole layer.
  final String? targetSvgElementId;

  /// Property-driven authoring track for SVG part animation. This replaces
  /// preset-based part animation for new tracks while preserving legacy JSON.
  final SvgPartAnimationProperty? property;
  final List<AnimationKeyframe> keyframes;

  /// Optional pivot in SVG viewBox coordinates. When null, runtime uses the
  /// resolved bounds center for the target part.
  final double? pivotX;
  final double? pivotY;

  bool get isPerPart => targetSvgElementId != null;
  bool get isPropertyTrack => property != null && keyframes.isNotEmpty;

  int get endTimeMs => startTimeMs + durationMs;

  AnimationTrack copyWith({
    String? id,
    String? name,
    AnimationPreset? preset,
    int? durationMs,
    int? startTimeMs,
    bool? loop,
    bool? autoPlay,
    double? translateX,
    double? translateY,
    int? colorFrom,
    int? colorTo,
    String? targetSvgElementId,
    SvgPartAnimationProperty? property,
    List<AnimationKeyframe>? keyframes,
    double? pivotX,
    double? pivotY,
    bool clearTarget = false,
    bool clearProperty = false,
    bool clearPivot = false,
  }) {
    return AnimationTrack(
      id: id ?? this.id,
      name: name ?? this.name,
      preset: preset ?? this.preset,
      durationMs: durationMs ?? this.durationMs,
      startTimeMs: startTimeMs ?? this.startTimeMs,
      loop: loop ?? this.loop,
      autoPlay: autoPlay ?? this.autoPlay,
      translateX: translateX ?? this.translateX,
      translateY: translateY ?? this.translateY,
      colorFrom: colorFrom ?? this.colorFrom,
      colorTo: colorTo ?? this.colorTo,
      targetSvgElementId: clearTarget
          ? null
          : (targetSvgElementId ?? this.targetSvgElementId),
      property: clearProperty ? null : (property ?? this.property),
      keyframes: keyframes ?? this.keyframes,
      pivotX: clearPivot ? null : (pivotX ?? this.pivotX),
      pivotY: clearPivot ? null : (pivotY ?? this.pivotY),
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'preset': preset.name,
    'durationMs': durationMs,
    'startTimeMs': startTimeMs,
    'loop': loop,
    'autoPlay': autoPlay,
    'translateX': translateX,
    'translateY': translateY,
    'colorFrom': colorFrom,
    'colorTo': colorTo,
    if (targetSvgElementId != null) 'targetSvgElementId': targetSvgElementId,
    if (property != null) 'property': property!.name,
    if (keyframes.isNotEmpty)
      'keyframes': keyframes.map((k) => k.toJson()).toList(),
    if (pivotX != null) 'pivotX': pivotX,
    if (pivotY != null) 'pivotY': pivotY,
  };

  factory AnimationTrack.fromJson(Map<String, dynamic> json) {
    final property = SvgPartAnimationProperty.values.firstWhere(
      (e) => e.name == json['property'],
      orElse: () => SvgPartAnimationProperty.translateX,
    );
    final hasProperty = json['property'] != null;
    final keyframes = ((json['keyframes'] as List?) ?? const [])
        .map(
          (e) =>
              AnimationKeyframe.fromJson(Map<String, dynamic>.from(e as Map)),
        )
        .toList();
    return AnimationTrack(
      id: json['id'] as String,
      name: json['name'] as String? ?? '',
      preset: AnimationPreset.values.firstWhere(
        (e) => e.name == json['preset'],
        orElse: () => AnimationPreset.none,
      ),
      durationMs: (json['durationMs'] as num?)?.toInt() ?? 600,
      startTimeMs: (json['startTimeMs'] as num?)?.toInt() ?? 0,
      loop: json['loop'] as bool? ?? false,
      autoPlay: json['autoPlay'] as bool? ?? false,
      translateX: (json['translateX'] as num?)?.toDouble() ?? 0,
      translateY: (json['translateY'] as num?)?.toDouble() ?? 0,
      colorFrom: (json['colorFrom'] as num?)?.toInt() ?? 0xFFFF6666,
      colorTo: (json['colorTo'] as num?)?.toInt() ?? 0xFF6666FF,
      targetSvgElementId: json['targetSvgElementId'] as String?,
      property: hasProperty ? property : null,
      keyframes: keyframes,
      pivotX: (json['pivotX'] as num?)?.toDouble(),
      pivotY: (json['pivotY'] as num?)?.toDouble(),
    );
  }
}
