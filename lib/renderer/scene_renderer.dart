import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:path/path.dart' as p;

import '../models/animation_model.dart';
import '../models/layer_model.dart';
import '../models/scene_model.dart';
import '../models/trigger_model.dart';
import 'animation_playback.dart';
import 'svg_parts.dart';
import 'svg_source_cache.dart';

/// Resolves the file bytes for an asset path while the editor is running.
/// - If [projectRoot] is set, assets are loaded directly from disk
///   (so import ↔ render works without rerunning `flutter pub get`).
/// - Falls back to the in-bundle [AssetImage] if the file isn't available.
class SceneAssetResolver {
  const SceneAssetResolver({this.projectRoot});

  final String? projectRoot;

  ImageProvider image(String assetPath) {
    if (projectRoot != null) {
      final f = File(p.join(projectRoot!, assetPath));
      if (f.existsSync()) return FileImage(f);
    }
    return AssetImage(assetPath);
  }

  Widget svg(
    String assetPath, {
    double? width,
    double? height,
    BoxFit fit = BoxFit.contain,
    AlignmentGeometry alignment = Alignment.center,
  }) {
    if (projectRoot != null) {
      final f = File(p.join(projectRoot!, assetPath));
      if (f.existsSync()) {
        return SvgPicture.file(
          f,
          width: width,
          height: height,
          fit: fit,
          alignment: alignment,
        );
      }
    }
    return SvgPicture.asset(
      assetPath,
      width: width,
      height: height,
      fit: fit,
      alignment: alignment,
    );
  }
}

/// Pure renderer that draws a [SceneModel] into a fixed-size canvas.
/// Used by: (1) the editor preview canvas (wrapped in interactive overlays),
///          (2) "Play" preview, (3) as reference implementation for the
///          generated widget exporter (same widget tree, simplified props).
class SceneRenderer extends StatefulWidget {
  const SceneRenderer({
    super.key,
    required this.scene,
    this.resolver = const SceneAssetResolver(),
    this.interactive = false,
    this.externalSignals = const {},
    this.highlightLayerId,
    this.onLayerTap,
    this.playAllAutoPlay = true,
  });

  final SceneModel scene;
  final SceneAssetResolver resolver;

  final bool interactive;
  final Set<String> externalSignals;
  final String? highlightLayerId;
  final void Function(LayerModel layer)? onLayerTap;
  final bool playAllAutoPlay;

  @override
  State<SceneRenderer> createState() => _SceneRendererState();
}

class _SceneRendererState extends State<SceneRenderer>
    with TickerProviderStateMixin {
  final Map<String, AnimationController> _controllers = {};
  final List<Timer> _autoPlayTimers = [];
  Set<String> _lastSignals = const {};

  @override
  void initState() {
    super.initState();
    _syncControllers();
    _restartPlayback();
  }

  @override
  void didUpdateWidget(covariant SceneRenderer oldWidget) {
    super.didUpdateWidget(oldWidget);
    final sceneChanged = oldWidget.scene != widget.scene;
    final playbackModeChanged =
        oldWidget.playAllAutoPlay != widget.playAllAutoPlay;
    if (sceneChanged) {
      _syncControllers();
    }
    if (sceneChanged || playbackModeChanged) {
      _restartPlayback();
    }
    final prev = _lastSignals;
    final curr = widget.externalSignals;
    final newSignals = curr.difference(prev);
    if (newSignals.isNotEmpty) {
      for (final trig in widget.scene.triggers) {
        if (trig.event == TriggerEvent.externalSignal &&
            trig.signalName != null &&
            newSignals.contains(trig.signalName)) {
          _fireTrigger(trig);
        }
      }
    }
    _lastSignals = curr;
  }

  @override
  void dispose() {
    _cancelAutoPlayTimers();
    for (final c in _controllers.values) {
      c.dispose();
    }
    _controllers.clear();
    super.dispose();
  }

  String _key(String layerId, String animId) => '$layerId::$animId';

  void _cancelAutoPlayTimers() {
    for (final t in _autoPlayTimers) {
      t.cancel();
    }
    _autoPlayTimers.clear();
  }

  void _syncControllers() {
    final needed = <String>{};
    for (final layer in widget.scene.layers) {
      for (final a in layer.animations) {
        needed.add(_key(layer.id, a.id));
      }
    }
    final toRemove = _controllers.keys
        .where((k) => !needed.contains(k))
        .toList();
    for (final k in toRemove) {
      _controllers.remove(k)?.dispose();
    }
    for (final layer in widget.scene.layers) {
      for (final a in layer.animations) {
        final k = _key(layer.id, a.id);
        final existing = _controllers[k];
        final dur = Duration(milliseconds: a.durationMs);
        if (existing == null) {
          final ctrl = AnimationController(vsync: this, duration: dur);
          _controllers[k] = ctrl;
        } else if (existing.duration != dur) {
          existing.duration = dur;
        }
      }
    }
  }

  void _restartPlayback() {
    _cancelAutoPlayTimers();
    for (final ctrl in _controllers.values) {
      ctrl.stop();
      ctrl.reset();
    }
    if (!widget.playAllAutoPlay) return;
    _scheduleAutoPlayTracks();
    _fireAppearTriggers();
  }

  void _scheduleAutoPlayTracks() {
    for (final layer in widget.scene.layers) {
      for (final track in layer.animations) {
        if (!track.autoPlay) continue;
        final ctrl = _controllers[_key(layer.id, track.id)];
        if (ctrl == null) continue;

        void start() {
          if (!mounted) return;
          if (track.loop) {
            ctrl.repeat();
          } else {
            ctrl.forward(from: 0);
          }
        }

        if (track.startTimeMs <= 0) {
          start();
        } else {
          _autoPlayTimers.add(
            Timer(Duration(milliseconds: track.startTimeMs), start),
          );
        }
      }
    }
  }

  void _fireAppearTriggers() {
    for (final t in widget.scene.triggers) {
      if (t.event == TriggerEvent.onAppear) {
        _fireTrigger(t);
      }
    }
  }

  void _fireTrigger(TriggerModel trig) {
    final ctrl = _controllers[_key(trig.targetLayerId, trig.animationId)];
    if (ctrl == null) return;
    final layer = widget.scene.layerById(trig.targetLayerId);
    final track = layer?.animations.firstWhere(
      (a) => a.id == trig.animationId,
      orElse: () =>
          const AnimationTrack(id: '', name: '', preset: AnimationPreset.none),
    );
    if (trig.action == TriggerAction.stopAnimation) {
      ctrl.stop();
      return;
    }
    if (track != null && track.loop) {
      ctrl.repeat();
    } else {
      ctrl.forward(from: 0);
    }
  }

  /// Returns only the tracks that animate the *whole* layer (not a single
  /// SVG part).
  List<AnimationTrack> _layerLevelTracks(LayerModel layer) {
    return layer.animations.where((t) => !t.isPerPart).toList();
  }

  /// Returns true when [preset] modifies opacity at t=0, so the layer
  /// must not be shown at full opacity while waiting to animate.
  bool _affectsInitialOpacity(AnimationPreset preset) =>
      preset == AnimationPreset.fadeIn;

  /// Gather all active whole-layer [PlaybackStyle]s at the current frame.
  PlaybackStyle _combinedStyle(LayerModel layer) {
    var style = const PlaybackStyle();
    for (final track in _layerLevelTracks(layer)) {
      final ctrl = _controllers[_key(layer.id, track.id)];
      if (ctrl == null) continue;
      // Always apply presets that change opacity at t=0 (e.g. fadeIn),
      // even when the controller hasn't started yet.
      if (!ctrl.isAnimating &&
          ctrl.value == 0 &&
          !_affectsInitialOpacity(track.preset)) {
        continue;
      }
      style = style.merge(playbackFor(track, ctrl.value));
    }
    return style;
  }

  @override
  Widget build(BuildContext context) {
    final scene = widget.scene;
    return SizedBox(
      width: scene.canvasWidth,
      height: scene.canvasHeight,
      child: DecoratedBox(
        decoration: BoxDecoration(color: Color(scene.backgroundColor)),
        child: Stack(
          clipBehavior: Clip.hardEdge,
          children: [
            for (final layer in scene.layers)
              if (layer.visible) _buildLayer(layer),
            if (widget.highlightLayerId != null)
              _HighlightBox(
                layer: scene.layerById(widget.highlightLayerId!) ?? _emptyLayer,
              ),
          ],
        ),
      ),
    );
  }

  static final _emptyLayer = LayerModel(
    id: '',
    name: '',
    type: LayerType.rectangle,
    width: 0,
    height: 0,
  );

  Widget _buildLayer(LayerModel layer) {
    final controllers = layer.animations
        .map((a) => _controllers[_key(layer.id, a.id)])
        .whereType<AnimationController>()
        .toList();

    final hasPerPart =
        layer.type == LayerType.svg && layer.animations.any((a) => a.isPerPart);

    Widget core;
    if (hasPerPart) {
      final perParts = layer.animations.where((a) => a.isPerPart).toList();
      core = AnimatedBuilder(
        animation: Listenable.merge(
          perParts
              .map((t) => _controllers[_key(layer.id, t.id)])
              .whereType<Listenable>()
              .toList(),
        ),
        builder: (_, _) {
          final overrides = <String, SvgPartOverride>{};
          for (final t in perParts) {
            final ctrl = _controllers[_key(layer.id, t.id)];
            if (ctrl == null) continue;
            if (!ctrl.isAnimating &&
                ctrl.value == 0 &&
                !_affectsInitialOpacity(t.preset)) {
              continue;
            }
            final style = playbackFor(t, ctrl.value);
            final ov = _overrideFrom(style);
            if (ov.isEmpty) continue;
            final id = t.targetSvgElementId!;
            overrides[id] = _merge(overrides[id], ov);
          }
          return _PerPartSvg(
            assetPath: layer.assetPath ?? '',
            width: layer.width,
            height: layer.height,
            fit: layer.frameFit,
            alignment: layer.frameAlignment,
            overrides: overrides,
            projectRoot: widget.resolver.projectRoot,
            fallback: () => _LayerChild(
              layer: layer,
              resolver: widget.resolver,
              colorOverride: null,
            ),
          );
        },
      );
    } else {
      core = _LayerChild(layer: layer, resolver: widget.resolver);
    }

    Widget animated;
    if (controllers.isEmpty) {
      animated = core;
    } else {
      animated = AnimatedBuilder(
        animation: Listenable.merge(
          _layerLevelTracks(layer)
              .map((t) => _controllers[_key(layer.id, t.id)])
              .whereType<Listenable>()
              .toList(),
        ),
        builder: (context, child) {
          final style = _combinedStyle(layer);
          final size = Size(layer.width, layer.height);
          Widget body = child!;
          if (style.colorOverride != null && !hasPerPart) {
            body = _LayerChild(
              layer: layer,
              resolver: widget.resolver,
              colorOverride: style.colorOverride,
            );
          }
          return Opacity(
            opacity: (layer.opacity * style.opacityMultiplier).clamp(0.0, 1.0),
            child: Transform(
              transform: style.asMatrix(size: size),
              child: body,
            ),
          );
        },
        child: core,
      );
    }

    if (controllers.isEmpty && layer.opacity < 1) {
      animated = Opacity(opacity: layer.opacity, child: animated);
    }

    Widget positioned = Positioned(
      left: layer.x,
      top: layer.y,
      width: layer.width,
      height: layer.height,
      child: Transform.rotate(angle: layer.rotation, child: animated),
    );

    if (widget.interactive && !layer.locked) {
      final hasTapTrigger = widget.scene.triggers.any(
        (t) => t.event == TriggerEvent.onTap && t.targetLayerId == layer.id,
      );
      positioned = Positioned(
        left: layer.x,
        top: layer.y,
        width: layer.width,
        height: layer.height,
        child: MouseRegion(
          onEnter: (_) {
            for (final t in widget.scene.triggers) {
              if (t.event == TriggerEvent.onHover &&
                  t.targetLayerId == layer.id) {
                _fireTrigger(t);
              }
            }
          },
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () {
              widget.onLayerTap?.call(layer);
              if (hasTapTrigger) {
                for (final t in widget.scene.triggers) {
                  if (t.event == TriggerEvent.onTap &&
                      t.targetLayerId == layer.id) {
                    _fireTrigger(t);
                  }
                }
              }
            },
            child: Transform.rotate(angle: layer.rotation, child: animated),
          ),
        ),
      );
    }

    return positioned;
  }

  SvgPartOverride _overrideFrom(PlaybackStyle s) {
    final transforms = <String>[];
    if (s.translate != Offset.zero) {
      transforms.add(
        'translate(${s.translate.dx.toStringAsFixed(3)} ${s.translate.dy.toStringAsFixed(3)})',
      );
    }
    if (s.rotation != 0) {
      final deg = (s.rotation * 180 / 3.141592653589793).toStringAsFixed(3);
      transforms.add('rotate($deg)');
    }
    if (s.scale != 1) {
      transforms.add('scale(${s.scale.toStringAsFixed(3)})');
    }
    return SvgPartOverride(
      transform: transforms.isEmpty ? null : transforms.join(' '),
      fill: s.colorOverride,
      opacity: s.opacityMultiplier < 1 ? s.opacityMultiplier : null,
    );
  }

  SvgPartOverride _merge(SvgPartOverride? a, SvgPartOverride b) {
    if (a == null) return b;
    final combinedT = [
      if (a.transform != null) a.transform!,
      if (b.transform != null) b.transform!,
    ].join(' ');
    return SvgPartOverride(
      transform: combinedT.isEmpty ? null : combinedT,
      fill: b.fill ?? a.fill,
      opacity: b.opacity ?? a.opacity,
    );
  }
}

class _LayerChild extends StatelessWidget {
  const _LayerChild({
    required this.layer,
    required this.resolver,
    this.colorOverride,
  });

  final LayerModel layer;
  final SceneAssetResolver resolver;

  /// Optional color animation override (applies to rectangles / text fill).
  final Color? colorOverride;

  @override
  Widget build(BuildContext context) {
    switch (layer.type) {
      case LayerType.rectangle:
        return DecoratedBox(
          decoration: BoxDecoration(
            color: colorOverride ?? Color(layer.color),
            borderRadius: BorderRadius.circular(6),
          ),
        );
      case LayerType.text:
        final align = switch (layer.textAlign) {
          TextAlignMode.left => Alignment.centerLeft,
          TextAlignMode.center => Alignment.center,
          TextAlignMode.right => Alignment.centerRight,
        };
        final textAlign = switch (layer.textAlign) {
          TextAlignMode.left => TextAlign.left,
          TextAlignMode.center => TextAlign.center,
          TextAlignMode.right => TextAlign.right,
        };
        return Align(
          alignment: align,
          child: Text(
            layer.text,
            textAlign: textAlign,
            style: TextStyle(
              color: colorOverride ?? Color(layer.color),
              fontSize: layer.fontSize,
              fontWeight: FontWeight.w500,
            ),
          ),
        );
      case LayerType.image:
        if (layer.assetPath == null) {
          return _missingBox('No image');
        }
        return ClipRect(
          child: Image(
            image: resolver.image(layer.assetPath!),
            width: layer.width,
            height: layer.height,
            fit: _boxFitFor(layer.frameFit),
            alignment: _alignmentFor(layer.frameAlignment),
            errorBuilder: (_, _, _) => _missingBox('Image load error'),
          ),
        );
      case LayerType.svg:
        if (layer.assetPath == null) {
          return _missingBox('No SVG');
        }
        return ClipRect(
          child: resolver.svg(
            layer.assetPath!,
            width: layer.width,
            height: layer.height,
            fit: _boxFitFor(layer.frameFit),
            alignment: _alignmentFor(layer.frameAlignment),
          ),
        );
    }
  }

  Widget _missingBox(String msg) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: const Color(0xFFFAE1E1),
        border: Border.all(color: const Color(0xFFBE3A3A), width: 1),
      ),
      child: Center(
        child: Padding(
          padding: const EdgeInsets.all(4),
          child: Text(
            msg,
            textAlign: TextAlign.center,
            style: const TextStyle(color: Color(0xFFBE3A3A), fontSize: 11),
          ),
        ),
      ),
    );
  }
}

BoxFit _boxFitFor(LayerFrameFit fit) {
  switch (fit) {
    case LayerFrameFit.contain:
      return BoxFit.contain;
    case LayerFrameFit.cover:
      return BoxFit.cover;
    case LayerFrameFit.fill:
      return BoxFit.fill;
    case LayerFrameFit.none:
      return BoxFit.none;
  }
}

Alignment _alignmentFor(LayerFrameAlignment alignment) {
  switch (alignment) {
    case LayerFrameAlignment.topLeft:
      return Alignment.topLeft;
    case LayerFrameAlignment.topCenter:
      return Alignment.topCenter;
    case LayerFrameAlignment.topRight:
      return Alignment.topRight;
    case LayerFrameAlignment.centerLeft:
      return Alignment.centerLeft;
    case LayerFrameAlignment.center:
      return Alignment.center;
    case LayerFrameAlignment.centerRight:
      return Alignment.centerRight;
    case LayerFrameAlignment.bottomLeft:
      return Alignment.bottomLeft;
    case LayerFrameAlignment.bottomCenter:
      return Alignment.bottomCenter;
    case LayerFrameAlignment.bottomRight:
      return Alignment.bottomRight;
  }
}

/// Renders an SVG layer with per-part overrides (transform + fill). The
/// source is loaded/cached via [SvgSourceCache]. While loading, the layer
/// is shown through [fallback] so the user still sees something.
class _PerPartSvg extends StatefulWidget {
  const _PerPartSvg({
    required this.assetPath,
    required this.width,
    required this.height,
    required this.fit,
    required this.alignment,
    required this.overrides,
    required this.projectRoot,
    required this.fallback,
  });

  final String assetPath;
  final double width;
  final double height;
  final LayerFrameFit fit;
  final LayerFrameAlignment alignment;
  final Map<String, SvgPartOverride> overrides;
  final String? projectRoot;
  final Widget Function() fallback;

  @override
  State<_PerPartSvg> createState() => _PerPartSvgState();
}

class _PerPartSvgState extends State<_PerPartSvg> {
  SvgPartsIndex? _index;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(covariant _PerPartSvg old) {
    super.didUpdateWidget(old);
    if (old.assetPath != widget.assetPath ||
        old.projectRoot != widget.projectRoot) {
      _index = null;
      _load();
    }
  }

  Future<void> _load() async {
    final idx = await SvgSourceCache.instance.load(
      widget.assetPath,
      projectRoot: widget.projectRoot,
    );
    if (!mounted) return;
    setState(() => _index = idx);
  }

  @override
  Widget build(BuildContext context) {
    final idx = _index;
    if (idx == null) return widget.fallback();
    try {
      final rewritten = idx.applyOverrides(widget.overrides);
      return ClipRect(
        child: SvgPicture.string(
          rewritten,
          width: widget.width,
          height: widget.height,
          fit: _boxFitFor(widget.fit),
          alignment: _alignmentFor(widget.alignment),
        ),
      );
    } catch (_) {
      return widget.fallback();
    }
  }
}

class _HighlightBox extends StatelessWidget {
  const _HighlightBox({required this.layer});
  final LayerModel layer;

  @override
  Widget build(BuildContext context) {
    if (layer.id.isEmpty) return const SizedBox.shrink();
    return Positioned(
      left: layer.x - 2,
      top: layer.y - 2,
      width: layer.width + 4,
      height: layer.height + 4,
      child: IgnorePointer(
        child: Transform.rotate(
          angle: layer.rotation,
          child: DecoratedBox(
            decoration: BoxDecoration(
              border: Border.all(color: const Color(0xFF3E8CFF), width: 2),
            ),
          ),
        ),
      ),
    );
  }
}
