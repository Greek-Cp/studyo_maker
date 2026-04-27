import 'animation_model.dart';

enum LayerType { image, svg, rectangle, text }

extension LayerTypeX on LayerType {
  String get label {
    switch (this) {
      case LayerType.image:
        return 'Image';
      case LayerType.svg:
        return 'SVG';
      case LayerType.rectangle:
        return 'Rectangle';
      case LayerType.text:
        return 'Text';
    }
  }
}

enum TextAlignMode { left, center, right }

extension TextAlignModeX on TextAlignMode {
  String get label {
    switch (this) {
      case TextAlignMode.left:
        return 'Left';
      case TextAlignMode.center:
        return 'Center';
      case TextAlignMode.right:
        return 'Right';
    }
  }
}

enum LayerFrameFit { contain, cover, fill, none }

extension LayerFrameFitX on LayerFrameFit {
  String get label {
    switch (this) {
      case LayerFrameFit.contain:
        return 'Contain';
      case LayerFrameFit.cover:
        return 'Cover';
      case LayerFrameFit.fill:
        return 'Fill';
      case LayerFrameFit.none:
        return 'None';
    }
  }
}

enum LayerFrameAlignment {
  topLeft,
  topCenter,
  topRight,
  centerLeft,
  center,
  centerRight,
  bottomLeft,
  bottomCenter,
  bottomRight,
}

extension LayerFrameAlignmentX on LayerFrameAlignment {
  String get label {
    switch (this) {
      case LayerFrameAlignment.topLeft:
        return 'Top left';
      case LayerFrameAlignment.topCenter:
        return 'Top center';
      case LayerFrameAlignment.topRight:
        return 'Top right';
      case LayerFrameAlignment.centerLeft:
        return 'Center left';
      case LayerFrameAlignment.center:
        return 'Center';
      case LayerFrameAlignment.centerRight:
        return 'Center right';
      case LayerFrameAlignment.bottomLeft:
        return 'Bottom left';
      case LayerFrameAlignment.bottomCenter:
        return 'Bottom center';
      case LayerFrameAlignment.bottomRight:
        return 'Bottom right';
    }
  }
}

class SvgPartState {
  const SvgPartState({required this.id, this.animationId});

  /// e.g. "tail", "ear_left" (SVG element id attribute).
  final String id;

  /// Reference to an [AnimationTrack] id on the owning layer.
  final String? animationId;

  SvgPartState copyWith({String? id, String? animationId}) {
    return SvgPartState(
      id: id ?? this.id,
      animationId: animationId ?? this.animationId,
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    if (animationId != null) 'animationId': animationId,
  };

  factory SvgPartState.fromJson(Map<String, dynamic> json) => SvgPartState(
    id: json['id'] as String,
    animationId: json['animationId'] as String?,
  );
}

class SvgStateConfig {
  const SvgStateConfig({this.parts = const []});

  final List<SvgPartState> parts;

  SvgStateConfig copyWith({List<SvgPartState>? parts}) =>
      SvgStateConfig(parts: parts ?? this.parts);

  Map<String, dynamic> toJson() => {
    'parts': parts.map((p) => p.toJson()).toList(),
  };

  factory SvgStateConfig.fromJson(Map<String, dynamic> json) {
    final list = (json['parts'] as List? ?? const [])
        .map((e) => SvgPartState.fromJson(e as Map<String, dynamic>))
        .toList();
    return SvgStateConfig(parts: list);
  }
}

class LayerModel {
  const LayerModel({
    required this.id,
    required this.name,
    required this.type,
    this.assetPath,
    this.x = 0,
    this.y = 0,
    this.width = 120,
    this.height = 120,
    this.scaleX = 1,
    this.scaleY = 1,
    this.anchorX,
    this.anchorY,
    this.rotation = 0,
    this.opacity = 1,
    this.color = 0xFF3F51B5,
    this.text = 'Text',
    this.fontSize = 24,
    this.textAlign = TextAlignMode.center,
    this.frameFit = LayerFrameFit.contain,
    this.frameAlignment = LayerFrameAlignment.center,
    this.visible = true,
    this.locked = false,
    this.startFrame = 0,
    this.endFrame = 150,
    this.animations = const [],
    this.svgState,
  });

  final String id;
  final String name;
  final LayerType type;
  final String? assetPath;
  final double x;
  final double y;
  final double width;
  final double height;
  final double scaleX;
  final double scaleY;
  final double? anchorX;
  final double? anchorY;

  /// Rotation in radians.
  final double rotation;

  /// 0.0 .. 1.0
  final double opacity;

  /// ARGB int, used for rectangle / text foreground fill.
  final int color;

  final String text;
  final double fontSize;
  final TextAlignMode textAlign;
  final LayerFrameFit frameFit;
  final LayerFrameAlignment frameAlignment;

  final bool visible;
  final bool locked;
  final int startFrame;
  final int endFrame;

  final List<AnimationTrack> animations;
  final SvgStateConfig? svgState;

  LayerModel copyWith({
    String? id,
    String? name,
    LayerType? type,
    String? assetPath,
    double? x,
    double? y,
    double? width,
    double? height,
    double? scaleX,
    double? scaleY,
    double? anchorX,
    double? anchorY,
    double? rotation,
    double? opacity,
    int? color,
    String? text,
    double? fontSize,
    TextAlignMode? textAlign,
    LayerFrameFit? frameFit,
    LayerFrameAlignment? frameAlignment,
    bool? visible,
    bool? locked,
    int? startFrame,
    int? endFrame,
    List<AnimationTrack>? animations,
    SvgStateConfig? svgState,
    bool clearAsset = false,
    bool clearSvgState = false,
  }) {
    return LayerModel(
      id: id ?? this.id,
      name: name ?? this.name,
      type: type ?? this.type,
      assetPath: clearAsset ? null : (assetPath ?? this.assetPath),
      x: x ?? this.x,
      y: y ?? this.y,
      width: width ?? this.width,
      height: height ?? this.height,
      scaleX: scaleX ?? this.scaleX,
      scaleY: scaleY ?? this.scaleY,
      anchorX: anchorX ?? this.anchorX,
      anchorY: anchorY ?? this.anchorY,
      rotation: rotation ?? this.rotation,
      opacity: opacity ?? this.opacity,
      color: color ?? this.color,
      text: text ?? this.text,
      fontSize: fontSize ?? this.fontSize,
      textAlign: textAlign ?? this.textAlign,
      frameFit: frameFit ?? this.frameFit,
      frameAlignment: frameAlignment ?? this.frameAlignment,
      visible: visible ?? this.visible,
      locked: locked ?? this.locked,
      startFrame: startFrame ?? this.startFrame,
      endFrame: endFrame ?? this.endFrame,
      animations: animations ?? this.animations,
      svgState: clearSvgState ? null : (svgState ?? this.svgState),
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'type': type.name,
    if (assetPath != null) 'assetPath': assetPath,
    'x': x,
    'y': y,
    'width': width,
    'height': height,
    'scaleX': scaleX,
    'scaleY': scaleY,
    if (anchorX != null) 'anchorX': anchorX,
    if (anchorY != null) 'anchorY': anchorY,
    'rotation': rotation,
    'opacity': opacity,
    'color': color,
    'text': text,
    'fontSize': fontSize,
    'textAlign': textAlign.name,
    'frameFit': frameFit.name,
    'frameAlignment': frameAlignment.name,
    'visible': visible,
    'locked': locked,
    'startFrame': startFrame,
    'endFrame': endFrame,
    'animations': animations.map((a) => a.toJson()).toList(),
    if (svgState != null) 'svgState': svgState!.toJson(),
  };

  factory LayerModel.fromJson(Map<String, dynamic> json) {
    return LayerModel(
      id: json['id'] as String,
      name: json['name'] as String? ?? 'Layer',
      type: LayerType.values.firstWhere(
        (e) => e.name == json['type'],
        orElse: () => LayerType.rectangle,
      ),
      assetPath: json['assetPath'] as String?,
      x: (json['x'] as num?)?.toDouble() ?? 0,
      y: (json['y'] as num?)?.toDouble() ?? 0,
      width: (json['width'] as num?)?.toDouble() ?? 120,
      height: (json['height'] as num?)?.toDouble() ?? 120,
      scaleX: (json['scaleX'] as num?)?.toDouble() ?? 1,
      scaleY: (json['scaleY'] as num?)?.toDouble() ?? 1,
      anchorX: (json['anchorX'] as num?)?.toDouble(),
      anchorY: (json['anchorY'] as num?)?.toDouble(),
      rotation: (json['rotation'] as num?)?.toDouble() ?? 0,
      opacity: (json['opacity'] as num?)?.toDouble() ?? 1,
      color: (json['color'] as num?)?.toInt() ?? 0xFF3F51B5,
      text: json['text'] as String? ?? 'Text',
      fontSize: (json['fontSize'] as num?)?.toDouble() ?? 24,
      textAlign: TextAlignMode.values.firstWhere(
        (e) => e.name == json['textAlign'],
        orElse: () => TextAlignMode.center,
      ),
      frameFit: LayerFrameFit.values.firstWhere(
        (e) => e.name == json['frameFit'],
        orElse: () => LayerFrameFit.contain,
      ),
      frameAlignment: LayerFrameAlignment.values.firstWhere(
        (e) => e.name == json['frameAlignment'],
        orElse: () => LayerFrameAlignment.center,
      ),
      visible: json['visible'] as bool? ?? true,
      locked: json['locked'] as bool? ?? false,
      startFrame: (json['startFrame'] as num?)?.toInt() ?? 0,
      endFrame: (json['endFrame'] as num?)?.toInt() ?? 150,
      animations: ((json['animations'] as List?) ?? const [])
          .map((e) => AnimationTrack.fromJson(e as Map<String, dynamic>))
          .toList(),
      svgState: json['svgState'] == null
          ? null
          : SvgStateConfig.fromJson(json['svgState'] as Map<String, dynamic>),
    );
  }
}
