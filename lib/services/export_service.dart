import 'dart:io';

import 'package:path/path.dart' as p;

import '../models/animation_model.dart';
import '../models/layer_model.dart';
import '../models/scene_model.dart';
import '../models/trigger_model.dart';
import 'asset_service.dart';

class ExportResult {
  const ExportResult({required this.files});
  final List<String> files;
}

/// Generates Dart source for a scene in a clean, modular structure:
///
/// ```
/// assets/studyo_collection/<scene_name>/  — copied assets
/// lib/<widget_dir>/scene/<scene_name>.dart  — the widget
/// lib/<widget_dir>/scene/controller.dart  — external signal bus
/// lib/<widget_dir>/scene/<scene_name>_assets.dart — asset constants
/// ```
///
/// The generated widget accepts SceneScaleMode (fit/cover/fill/none),
/// width/height, and responsive auto-scaling.
class ExportService {
  const ExportService({this.assetService});
  final AssetService? assetService;

  Future<ExportResult> export({
    required SceneModel scene,
    required String projectRoot,
  }) async {
    final sceneDirName = _toSnakeCase(scene.name);
    final widgetDirName = _toSnakeCase(
      scene.widgetClassName.replaceAll('Widget', ''),
    );

    // Copy assets to assets/studyo_collection/<scene_name>/.
    final assetOutDir = Directory(
      p.join(projectRoot, 'assets', 'studyo_collection', sceneDirName),
    );
    if (!await assetOutDir.exists()) {
      await assetOutDir.create(recursive: true);
    }

    final assetMapping = <String, String>{};
    for (final entry in scene.assets.entries) {
      final srcAbs = p.join(projectRoot, entry.assetPath);
      final fileName = p.basename(entry.assetPath);
      final destRel = p.posix.join(
        'assets',
        'studyo_collection',
        sceneDirName,
        fileName,
      );
      final destAbs = p.join(projectRoot, destRel);
      final srcFile = File(srcAbs);
      if (srcFile.existsSync()) {
        await srcFile.copy(destAbs);
      }
      assetMapping[entry.assetPath] = destRel;
    }

    final allAssetPaths = <String>{
      ...scene.assets.entries.map((e) => e.assetPath),
      ...assetMapping.values,
    };
    await (assetService ?? AssetService()).ensurePubspecSync(
      projectRoot,
      allAssetPaths,
    );

    // Write Dart files.
    final dartOutDir = Directory(
      p.join(projectRoot, 'lib', widgetDirName, 'scene'),
    );
    if (!await dartOutDir.exists()) {
      await dartOutDir.create(recursive: true);
    }

    final files = <String>[];

    final assetsFile = File(
      p.join(dartOutDir.path, '${sceneDirName}_assets.dart'),
    );
    await assetsFile.writeAsString(
      _buildAssets(scene, assetMapping, sceneDirName),
    );
    files.add(assetsFile.path);

    final controllerFile = File(p.join(dartOutDir.path, 'controller.dart'));
    await controllerFile.writeAsString(_buildController(scene));
    files.add(controllerFile.path);

    final sceneFile = File(p.join(dartOutDir.path, '$sceneDirName.dart'));
    await sceneFile.writeAsString(
      _buildSceneFull(scene, assetMapping, sceneDirName),
    );
    files.add(sceneFile.path);

    return ExportResult(files: files);
  }

  Map<String, String> previewSources(SceneModel scene) {
    final sceneDirName = _toSnakeCase(scene.name);
    return {
      '$sceneDirName.dart': _buildSceneFull(scene, {}, sceneDirName),
      'controller.dart': _buildController(scene),
      '${sceneDirName}_assets.dart': _buildAssets(scene, {}, sceneDirName),
    };
  }

  String _buildAssets(
    SceneModel scene,
    Map<String, String> mapping,
    String sceneDirName,
  ) {
    final b = StringBuffer();
    b.writeln('// GENERATED FILE — do not edit by hand.');
    b.writeln('// Produced by Studyo Maker.');
    b.writeln();
    b.writeln('/// Asset paths for the ${scene.name} scene.');
    final pascal = _toPascalCase(sceneDirName);
    b.writeln('class ${pascal}Assets {');
    b.writeln('  ${pascal}Assets._();');
    for (final e in scene.assets.entries) {
      final id = _toDartId(e.displayName);
      final resolvedPath = mapping[e.assetPath] ?? e.assetPath;
      b.writeln("  static const String $id = '$resolvedPath';");
    }
    b.writeln('}');
    return b.toString();
  }

  String _buildController(SceneModel scene) {
    final b = StringBuffer();
    b.writeln('// GENERATED FILE — do not edit by hand.');
    b.writeln("import 'package:flutter/foundation.dart';");
    b.writeln();
    b.writeln('/// External signal bus for ${scene.widgetClassName}.');
    b.writeln('///');
    b.writeln('/// ```dart');
    b.writeln('/// final controller = ${scene.widgetClassName}Controller();');
    b.writeln('/// ${scene.widgetClassName}(controller: controller);');
    b.writeln("/// controller.fire('signal_name');");
    b.writeln('/// ```');
    b.writeln(
      'class ${scene.widgetClassName}Controller extends ChangeNotifier {',
    );
    b.writeln('  final Set<String> _active = <String>{};');
    b.writeln('  Set<String> get activeSignals => Set.unmodifiable(_active);');
    b.writeln();
    b.writeln('  void fire(String signalName) {');
    b.writeln('    _active.add(signalName);');
    b.writeln('    notifyListeners();');
    b.writeln('    _active.remove(signalName);');
    b.writeln('  }');
    b.writeln('}');
    return b.toString();
  }

  String _buildSceneFull(
    SceneModel scene,
    Map<String, String> assetMapping,
    String sceneDirName,
  ) {
    final cls = scene.widgetClassName;
    final b = StringBuffer();
    b.writeln('// GENERATED FILE — do not edit by hand.');
    b.writeln("import 'dart:math' as math;");
    b.writeln();
    b.writeln("import 'package:flutter/material.dart';");
    if (scene.layers.any((l) => l.type == LayerType.svg)) {
      b.writeln("import 'package:flutter_svg/flutter_svg.dart';");
    }
    b.writeln();
    b.writeln("import 'controller.dart';");
    b.writeln();

    // SceneScaleMode enum.
    b.writeln('/// Controls how the scene fills the available space.');
    b.writeln('enum SceneScaleMode {');
    b.writeln('  /// Scale uniformly to fit inside the container (letterbox).');
    b.writeln('  fit,');
    b.writeln('  /// Scale uniformly to cover the container (may crop).');
    b.writeln('  cover,');
    b.writeln('  /// Stretch to fill exactly (may distort).');
    b.writeln('  fill,');
    b.writeln('  /// Use the canvas size without scaling.');
    b.writeln('  none,');
    b.writeln('}');
    b.writeln();

    // Widget class.
    b.writeln('class $cls extends StatefulWidget {');
    b.writeln('  const $cls({');
    b.writeln('    super.key,');
    b.writeln('    this.controller,');
    b.writeln('    this.width,');
    b.writeln('    this.height,');
    b.writeln('    this.scaleMode = SceneScaleMode.fit,');
    b.writeln('    this.responsive = true,');
    b.writeln('  });');
    b.writeln();
    b.writeln('  final ${cls}Controller? controller;');
    b.writeln('  final double? width;');
    b.writeln('  final double? height;');
    b.writeln('  final SceneScaleMode scaleMode;');
    b.writeln('  final bool responsive;');
    b.writeln();
    b.writeln('  @override');
    b.writeln('  State<$cls> createState() => _${cls}State();');
    b.writeln('}');
    b.writeln();

    // State.
    b.writeln(
      'class _${cls}State extends State<$cls> with TickerProviderStateMixin {',
    );
    b.writeln('  static const double _designWidth = ${scene.canvasWidth};');
    b.writeln('  static const double _designHeight = ${scene.canvasHeight};');
    b.writeln();
    // Declare controllers.
    for (final layer in scene.layers) {
      for (final track in layer.animations) {
        b.writeln(
          '  late final AnimationController ${_ctrlName(layer, track)};',
        );
      }
    }
    b.writeln();
    b.writeln('  @override');
    b.writeln('  void initState() {');
    b.writeln('    super.initState();');
    for (final layer in scene.layers) {
      for (final track in layer.animations) {
        b.writeln('    ${_ctrlName(layer, track)} = AnimationController(');
        b.writeln('      vsync: this,');
        b.writeln(
          '      duration: const Duration(milliseconds: ${track.durationMs}),',
        );
        b.writeln('    );');
        if (track.autoPlay) {
          final startSnippet = track.loop
              ? '${_ctrlName(layer, track)}.repeat()'
              : '${_ctrlName(layer, track)}.forward(from: 0)';
          if (track.startTimeMs <= 0) {
            b.writeln('    $startSnippet;');
          } else {
            b.writeln(
              '    Future.delayed(const Duration(milliseconds: ${track.startTimeMs}), () {',
            );
            b.writeln('      if (mounted) $startSnippet;');
            b.writeln('    });');
          }
        }
      }
    }
    // onAppear triggers.
    for (final trig in scene.triggers) {
      if (trig.event == TriggerEvent.onAppear) {
        b.writeln('    ${_fireTriggerSnippet(scene, trig)}');
      }
    }
    b.writeln('    widget.controller?.addListener(_onController);');
    b.writeln('  }');
    b.writeln();
    b.writeln('  void _onController() {');
    b.writeln(
      '    final signals = widget.controller?.activeSignals ?? const <String>{};',
    );
    b.writeln('    for (final s in signals) {');
    final extTriggers = scene.triggers.where(
      (t) => t.event == TriggerEvent.externalSignal,
    );
    for (final trig in extTriggers) {
      if (trig.signalName == null) continue;
      final escaped = trig.signalName!.replaceAll("'", r"\'");
      b.writeln("      if (s == '$escaped') {");
      b.writeln('        ${_fireTriggerSnippet(scene, trig)}');
      b.writeln('      }');
    }
    b.writeln('    }');
    b.writeln('  }');
    b.writeln();
    b.writeln('  @override');
    b.writeln('  void didUpdateWidget(covariant $cls oldWidget) {');
    b.writeln('    super.didUpdateWidget(oldWidget);');
    b.writeln('    if (oldWidget.controller != widget.controller) {');
    b.writeln('      oldWidget.controller?.removeListener(_onController);');
    b.writeln('      widget.controller?.addListener(_onController);');
    b.writeln('    }');
    b.writeln('  }');
    b.writeln();
    b.writeln('  @override');
    b.writeln('  void dispose() {');
    b.writeln('    widget.controller?.removeListener(_onController);');
    for (final layer in scene.layers) {
      for (final track in layer.animations) {
        b.writeln('    ${_ctrlName(layer, track)}.dispose();');
      }
    }
    b.writeln('    super.dispose();');
    b.writeln('  }');
    b.writeln();
    // build.
    b.writeln('  @override');
    b.writeln('  Widget build(BuildContext context) {');
    b.writeln('    Widget scene = SizedBox(');
    b.writeln('      width: _designWidth,');
    b.writeln('      height: _designHeight,');
    b.writeln('      child: ColoredBox(');
    b.writeln('        color: Color(${_hex(scene.backgroundColor)}),');
    b.writeln('        child: Stack(');
    b.writeln('          clipBehavior: Clip.hardEdge,');
    b.writeln('          children: [');
    for (final layer in scene.layers) {
      b.write(
        _buildLayerSrc(scene, layer, assetMapping, indent: '            '),
      );
    }
    b.writeln('          ],');
    b.writeln('        ),');
    b.writeln('      ),');
    b.writeln('    );');
    b.writeln();
    b.writeln(
      '    if (!widget.responsive && widget.width == null && widget.height == null) {',
    );
    b.writeln('      return scene;');
    b.writeln('    }');
    b.writeln();
    b.writeln('    return LayoutBuilder(');
    b.writeln('      builder: (context, constraints) {');
    b.writeln('        final availW = widget.width ?? constraints.maxWidth;');
    b.writeln('        final availH = widget.height ?? constraints.maxHeight;');
    b.writeln();
    b.writeln('        BoxFit boxFit;');
    b.writeln('        switch (widget.scaleMode) {');
    b.writeln('          case SceneScaleMode.fit:');
    b.writeln('            boxFit = BoxFit.contain;');
    b.writeln('          case SceneScaleMode.cover:');
    b.writeln('            boxFit = BoxFit.cover;');
    b.writeln('          case SceneScaleMode.fill:');
    b.writeln('            boxFit = BoxFit.fill;');
    b.writeln('          case SceneScaleMode.none:');
    b.writeln('            boxFit = BoxFit.none;');
    b.writeln('        }');
    b.writeln();
    b.writeln('        return SizedBox(');
    b.writeln('          width: availW.isFinite ? availW : null,');
    b.writeln('          height: availH.isFinite ? availH : null,');
    b.writeln('          child: FittedBox(');
    b.writeln('            fit: boxFit,');
    b.writeln('            clipBehavior: Clip.hardEdge,');
    b.writeln('            child: scene,');
    b.writeln('          ),');
    b.writeln('        );');
    b.writeln('      },');
    b.writeln('    );');
    b.writeln('  }');

    b.writeln('}');
    return b.toString();
  }

  String _buildLayerSrc(
    SceneModel scene,
    LayerModel layer,
    Map<String, String> assetMapping, {
    required String indent,
  }) {
    final b = StringBuffer();

    final hasAnim = layer.animations.isNotEmpty;
    final hasTapTrigger = scene.triggers.any(
      (t) => t.event == TriggerEvent.onTap && t.targetLayerId == layer.id,
    );

    b.writeln('$indent// Layer: ${layer.name}');
    if (!layer.visible) {
      // Skip hidden layers entirely.
      return b.toString();
    }
    if (layer.animations.any((a) => a.isPerPart)) {
      b.writeln(
        '$indent// NOTE: SVG part animation tracks are editor-preview only in this exporter version.',
      );
    }
    b.writeln('${indent}Positioned(');
    b.writeln('$indent  left: ${layer.x},');
    b.writeln('$indent  top: ${layer.y},');
    b.writeln('$indent  width: ${layer.width},');
    b.writeln('$indent  height: ${layer.height},');
    final anchorX = layer.anchorX ?? layer.width / 2;
    final anchorY = layer.anchorY ?? layer.height / 2;
    b.writeln('$indent  child: Transform(');
    b.writeln('$indent    transform: Matrix4.identity()');
    b.writeln('$indent      ..translate($anchorX, $anchorY)');
    b.writeln('$indent      ..rotateZ(${layer.rotation})');
    b.writeln('$indent      ..scale(${layer.scaleX}, ${layer.scaleY})');
    b.writeln('$indent      ..translate(${-anchorX}, ${-anchorY}),');

    // Build inner content: Opacity → (animated transform) → asset widget.
    final coreIndent = '$indent      ';
    final core = _layerCoreSrc(layer, assetMapping, indent: coreIndent);

    final wholeLayerTracks = layer.animations
        .where((a) => !a.isPerPart)
        .toList();
    if (hasAnim && wholeLayerTracks.isNotEmpty) {
      b.writeln('$indent    child: AnimatedBuilder(');
      b.writeln('$indent      animation: Listenable.merge(<Listenable>[');
      for (final track in wholeLayerTracks) {
        b.writeln('$indent        ${_ctrlName(layer, track)},');
      }
      b.writeln('$indent      ]),');
      b.writeln('$indent      builder: (context, child) {');
      b.writeln('$indent        double opacity = ${layer.opacity};');
      b.writeln('$indent        double rotation = 0;');
      b.writeln('$indent        double scale = 1;');
      b.writeln('$indent        double tx = 0;');
      b.writeln('$indent        double ty = 0;');
      b.writeln('$indent        int colorOverride = -1;');
      for (final track in wholeLayerTracks) {
        final snippet = _presetSnippet(
          track,
          '${_ctrlName(layer, track)}.value',
        );
        b.writeln('$indent        {');
        b.writeln('$indent          final r = $snippet;');
        b.writeln(
          '$indent          opacity *= r.\$1; rotation += r.\$2; scale *= r.\$3; tx += r.\$4; ty += r.\$5;',
        );
        b.writeln('$indent          if (r.\$6 != -1) colorOverride = r.\$6;');
        b.writeln('$indent        }');
      }
      // If this layer is recolorable and there's an override, wrap `child`
      // with a Theme-aware color filter swap.
      final recolorable =
          layer.type == LayerType.rectangle || layer.type == LayerType.text;
      b.writeln('$indent        Widget body = child!;');
      if (recolorable) {
        final baseHex = _hex(layer.color);
        b.writeln(
          "$indent        if (colorOverride != -1) { body = ${_recolorBodySrc(layer, 'Color(colorOverride)')}; } else { body = ${_recolorBodySrc(layer, 'Color($baseHex)')}; }",
        );
      }
      b.writeln('$indent        return Opacity(');
      b.writeln('$indent          opacity: opacity.clamp(0.0, 1.0),');
      b.writeln('$indent          child: Transform(');
      b.writeln('$indent            alignment: Alignment.center,');
      b.writeln('$indent            transform: Matrix4.identity()');
      b.writeln('$indent              ..translate(tx, ty)');
      b.writeln('$indent              ..rotateZ(rotation)');
      b.writeln('$indent              ..scale(scale, scale),');
      b.writeln('$indent            child: body,');
      b.writeln('$indent          ),');
      b.writeln('$indent        );');
      b.writeln('$indent      },');
      b.writeln('$indent      child: $core,');
      b.writeln('$indent    ),');
    } else if (layer.opacity < 1) {
      b.writeln('$indent    child: Opacity(');
      b.writeln('$indent      opacity: ${layer.opacity},');
      b.writeln('$indent      child: $core,');
      b.writeln('$indent    ),');
    } else {
      b.writeln('$indent    child: $core,');
    }
    b.writeln('$indent  ),');
    b.writeln('$indent),');

    // Wrap with GestureDetector if a tap trigger targets this layer.
    if (hasTapTrigger) {
      // Retroactively wrap the last emitted Positioned isn't easy; instead,
      // we emit a separate overlay Positioned for the tap area. Keeping it
      // simple and correct.
      b.writeln('$indent// Tap hit-area for layer: ${layer.name}');
      b.writeln('${indent}Positioned(');
      b.writeln('$indent  left: ${layer.x},');
      b.writeln('$indent  top: ${layer.y},');
      b.writeln('$indent  width: ${layer.width},');
      b.writeln('$indent  height: ${layer.height},');
      b.writeln('$indent  child: Transform(');
      b.writeln('$indent    transform: Matrix4.identity()');
      b.writeln('$indent      ..translate($anchorX, $anchorY)');
      b.writeln('$indent      ..rotateZ(${layer.rotation})');
      b.writeln('$indent      ..scale(${layer.scaleX}, ${layer.scaleY})');
      b.writeln('$indent      ..translate(${-anchorX}, ${-anchorY}),');
      b.writeln('$indent    child: GestureDetector(');
      b.writeln('$indent      behavior: HitTestBehavior.opaque,');
      b.writeln('$indent      onTap: () {');
      for (final t in scene.triggers.where(
        (t) => t.event == TriggerEvent.onTap && t.targetLayerId == layer.id,
      )) {
        b.writeln('$indent        ${_fireTriggerSnippet(scene, t)}');
      }
      b.writeln('$indent      },');
      b.writeln('$indent      child: const SizedBox.expand(),');
      b.writeln('$indent    ),');
      b.writeln('$indent  ),');
      b.writeln('$indent),');
    }

    return b.toString();
  }

  String _layerCoreSrc(
    LayerModel layer,
    Map<String, String> assetMapping, {
    required String indent,
  }) {
    switch (layer.type) {
      case LayerType.rectangle:
        final hex = _hex(layer.color);
        return 'DecoratedBox(\n'
            '$indent  decoration: BoxDecoration(\n'
            '$indent    color: Color($hex),\n'
            '$indent    borderRadius: BorderRadius.circular(6),\n'
            '$indent  ),\n'
            '$indent)';
      case LayerType.text:
        final escapedText = layer.text.replaceAll("'", r"\'");
        final hex = _hex(layer.color);
        final fs = layer.fontSize;
        final alignExpr = switch (layer.textAlign) {
          TextAlignMode.left => 'Alignment.centerLeft',
          TextAlignMode.center => 'Alignment.center',
          TextAlignMode.right => 'Alignment.centerRight',
        };
        final taExpr = switch (layer.textAlign) {
          TextAlignMode.left => 'TextAlign.left',
          TextAlignMode.center => 'TextAlign.center',
          TextAlignMode.right => 'TextAlign.right',
        };
        return 'Align(\n'
            '$indent  alignment: $alignExpr,\n'
            "$indent  child: Text('$escapedText',\n"
            '$indent    textAlign: $taExpr,\n'
            '$indent    style: TextStyle(\n'
            '$indent      color: Color($hex),\n'
            '$indent      fontSize: $fs,\n'
            '$indent      fontWeight: FontWeight.w500,\n'
            '$indent    ),\n'
            '$indent  ),\n'
            '$indent)';
      case LayerType.image:
        if (layer.assetPath == null) return 'const SizedBox.shrink()';
        final resolvedPath = assetMapping[layer.assetPath] ?? layer.assetPath!;
        return 'ClipRect(\n'
            "$indent  child: Image.asset('$resolvedPath',\n"
            '$indent    fit: ${_boxFitExpr(layer.frameFit)},\n'
            '$indent    alignment: ${_alignmentExpr(layer.frameAlignment)},\n'
            '$indent  ),\n'
            '$indent)';
      case LayerType.svg:
        if (layer.assetPath == null) return 'const SizedBox.shrink()';
        final resolvedPath = assetMapping[layer.assetPath] ?? layer.assetPath!;
        final w = layer.width;
        final h = layer.height;
        return 'ClipRect(\n'
            "$indent  child: SvgPicture.asset('$resolvedPath',\n"
            '$indent    width: $w,\n'
            '$indent    height: $h,\n'
            '$indent    fit: ${_boxFitExpr(layer.frameFit)},\n'
            '$indent    alignment: ${_alignmentExpr(layer.frameAlignment)},\n'
            '$indent  ),\n'
            '$indent)';
    }
  }

  String _boxFitExpr(LayerFrameFit fit) {
    switch (fit) {
      case LayerFrameFit.contain:
        return 'BoxFit.contain';
      case LayerFrameFit.cover:
        return 'BoxFit.cover';
      case LayerFrameFit.fill:
        return 'BoxFit.fill';
      case LayerFrameFit.none:
        return 'BoxFit.none';
    }
  }

  String _alignmentExpr(LayerFrameAlignment alignment) {
    switch (alignment) {
      case LayerFrameAlignment.topLeft:
        return 'Alignment.topLeft';
      case LayerFrameAlignment.topCenter:
        return 'Alignment.topCenter';
      case LayerFrameAlignment.topRight:
        return 'Alignment.topRight';
      case LayerFrameAlignment.centerLeft:
        return 'Alignment.centerLeft';
      case LayerFrameAlignment.center:
        return 'Alignment.center';
      case LayerFrameAlignment.centerRight:
        return 'Alignment.centerRight';
      case LayerFrameAlignment.bottomLeft:
        return 'Alignment.bottomLeft';
      case LayerFrameAlignment.bottomCenter:
        return 'Alignment.bottomCenter';
      case LayerFrameAlignment.bottomRight:
        return 'Alignment.bottomRight';
    }
  }

  String _fireTriggerSnippet(SceneModel scene, TriggerModel trig) {
    final layer = scene.layerById(trig.targetLayerId);
    if (layer == null) return '// missing layer ${trig.targetLayerId}';
    final track = layer.animations
        .where((a) => a.id == trig.animationId)
        .cast<AnimationTrack?>()
        .firstWhere((a) => a != null, orElse: () => null);
    if (track == null) return '// missing animation';

    final ctrl = _ctrlName(layer, track);
    if (trig.action == TriggerAction.stopAnimation) {
      return '$ctrl.stop();';
    }
    return track.loop ? '$ctrl.repeat();' : '$ctrl.forward(from: 0);';
  }

  String _ctrlName(LayerModel layer, AnimationTrack track) {
    final short = track.id.length > 6 ? track.id.substring(0, 6) : track.id;
    return '_ctrl_${_toDartId(layer.name)}_${_toDartId(track.name)}_${short.replaceAll('-', '_')}';
  }

  String _toDartId(String raw) {
    var s = raw.replaceAll(RegExp(r'[^A-Za-z0-9]+'), '_').toLowerCase();
    if (s.isEmpty) return 'id';
    if (RegExp(r'^[0-9]').hasMatch(s)) s = 'a_$s';
    return s;
  }

  String _hex(int color) {
    return '0x${color.toRadixString(16).toUpperCase().padLeft(8, '0')}';
  }

  /// Returns a Dart expression producing a 6-tuple
  /// `(opacity, rotation, scale, tx, ty, colorArgbOrMinusOne)`
  /// representing the frame-local style of [track] at progress [tExpr].
  String _presetSnippet(AnimationTrack track, String tExpr) {
    switch (track.preset) {
      case AnimationPreset.none:
        return '(1.0, 0.0, 1.0, 0.0, 0.0, -1)';
      case AnimationPreset.fadeIn:
        return '($tExpr, 0.0, 1.0, 0.0, 0.0, -1)';
      case AnimationPreset.fadeOut:
        return '(1.0 - $tExpr, 0.0, 1.0, 0.0, 0.0, -1)';
      case AnimationPreset.wiggle:
        return '(1.0, math.sin($tExpr * math.pi * 4) * 0.15, 1.0, 0.0, 0.0, -1)';
      case AnimationPreset.bounce:
        return '(1.0, 0.0, 1.0, 0.0, -math.sin($tExpr * math.pi) * 30, -1)';
      case AnimationPreset.pulse:
        return '(1.0, 0.0, 1 + math.sin($tExpr * math.pi * 2) * 0.1, 0.0, 0.0, -1)';
      case AnimationPreset.spin:
        return '(1.0, $tExpr * math.pi * 2, 1.0, 0.0, 0.0, -1)';
      case AnimationPreset.slideUp:
        return '(1.0, 0.0, 1.0, 0.0, (1 - $tExpr) * 40, -1)';
      case AnimationPreset.slideDown:
        return '(1.0, 0.0, 1.0, 0.0, -(1 - $tExpr) * 40, -1)';
      case AnimationPreset.translate:
        final loop = track.loop;
        final k = loop ? 'math.sin($tExpr * math.pi)' : tExpr;
        return '(1.0, 0.0, 1.0, ${track.translateX} * $k, ${track.translateY} * $k, -1)';
      case AnimationPreset.colorCycle:
        return '(1.0, 0.0, 1.0, 0.0, 0.0, HSVColor.fromAHSV(1.0, ($tExpr * 360) % 360, 1.0, 1.0).toColor().toARGB32())';
      case AnimationPreset.colorFlash:
        final from = _hex(track.colorFrom);
        final to = _hex(track.colorTo);
        return '(1.0, 0.0, 1.0, 0.0, 0.0, Color.lerp(Color($from), Color($to), (math.sin($tExpr * math.pi * 2) + 1) / 2)!.toARGB32())';
      case AnimationPreset.colorTween:
        final from = _hex(track.colorFrom);
        final to = _hex(track.colorTo);
        return '(1.0, 0.0, 1.0, 0.0, 0.0, Color.lerp(Color($from), Color($to), $tExpr)!.toARGB32())';
    }
  }

  /// Emits source for the layer body re-rendered with a new [colorExpr].
  /// Used when a color animation overrides the layer's fill.
  String _recolorBodySrc(LayerModel layer, String colorExpr) {
    switch (layer.type) {
      case LayerType.rectangle:
        return 'DecoratedBox(decoration: BoxDecoration(color: $colorExpr, borderRadius: BorderRadius.circular(6)))';
      case LayerType.text:
        final escapedText = layer.text.replaceAll("'", r"\'");
        final fs = layer.fontSize;
        final alignExpr = switch (layer.textAlign) {
          TextAlignMode.left => 'Alignment.centerLeft',
          TextAlignMode.center => 'Alignment.center',
          TextAlignMode.right => 'Alignment.centerRight',
        };
        final taExpr = switch (layer.textAlign) {
          TextAlignMode.left => 'TextAlign.left',
          TextAlignMode.center => 'TextAlign.center',
          TextAlignMode.right => 'TextAlign.right',
        };
        return "Align(alignment: $alignExpr, child: Text('$escapedText', textAlign: $taExpr, style: TextStyle(color: $colorExpr, fontSize: $fs, fontWeight: FontWeight.w500)))";
      case LayerType.image:
      case LayerType.svg:
        // Color override isn't applied to image/svg layers in generated
        // code yet; render the original body.
        return 'child';
    }
  }

  String _toSnakeCase(String raw) {
    var s = raw
        .replaceAllMapped(RegExp(r'([a-z])([A-Z])'), (m) => '${m[1]}_${m[2]}')
        .replaceAll(RegExp(r'[^A-Za-z0-9]+'), '_')
        .toLowerCase();
    if (s.startsWith('_')) s = s.substring(1);
    if (s.endsWith('_')) s = s.substring(0, s.length - 1);
    if (s.isEmpty) return 'scene';
    return s;
  }

  String _toPascalCase(String snake) {
    return snake
        .split('_')
        .where((w) => w.isNotEmpty)
        .map((w) => w[0].toUpperCase() + w.substring(1))
        .join();
  }
}
