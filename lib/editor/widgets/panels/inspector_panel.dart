import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../models/animation_model.dart';
import '../../../models/layer_model.dart';
import '../../../models/timeline_engine.dart';
import '../../../models/trigger_model.dart';
import '../../../renderer/svg_parts.dart';
import '../../../renderer/svg_source_cache.dart';
import '../../../state/editor_state.dart';
import '../dialogs/svg_parts_dialog.dart';

/// Color helpers that resolve against the current [ThemeData] so labels /
/// section headers / hint strings render correctly in both the default
/// light theme and the Carbon dark theme.
class _InspectorPalette {
  _InspectorPalette(BuildContext context) : _cs = Theme.of(context).colorScheme;
  final ColorScheme _cs;

  Color get labelMuted => _cs.onSurface.withValues(alpha: 0.72);
  Color get labelFaint => _cs.onSurface.withValues(alpha: 0.55);
  Color get border => _cs.outlineVariant;
  Color get rowBg => _cs.surfaceContainerHigh;
}

class InspectorPanel extends ConsumerWidget {
  const InspectorPanel({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(editorProvider);
    final layer = state.selectedLayer;

    if (layer == null) {
      return const _SceneInspector();
    }
    return _LayerInspector(layer: layer);
  }
}

class _SceneInspector extends ConsumerWidget {
  const _SceneInspector();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scene = ref.watch(editorProvider).scene;
    final notifier = ref.read(editorProvider.notifier);
    return ListView(
      padding: const EdgeInsets.all(12),
      children: [
        const _PanelHeader(title: 'Scene'),
        _TextField(
          label: 'Name',
          value: scene.name,
          onChanged: (v) => notifier.updateSceneMeta(name: v),
        ),
        _TextField(
          label: 'Widget class name',
          value: scene.widgetClassName,
          onChanged: (v) => notifier.updateSceneMeta(widgetClassName: v),
        ),
        Row(
          children: [
            Expanded(
              child: _NumberField(
                label: 'Width',
                value: scene.canvasWidth,
                onChanged: (v) => notifier.updateSceneMeta(canvasWidth: v),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: _NumberField(
                label: 'Height',
                value: scene.canvasHeight,
                onChanged: (v) => notifier.updateSceneMeta(canvasHeight: v),
              ),
            ),
          ],
        ),
        _ColorField(
          label: 'Background',
          value: scene.backgroundColor,
          onChanged: (v) => notifier.updateSceneMeta(backgroundColor: v),
        ),
      ],
    );
  }
}

class _LayerInspector extends ConsumerWidget {
  const _LayerInspector({required this.layer});
  final LayerModel layer;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final notifier = ref.read(editorProvider.notifier);
    final palette = _InspectorPalette(context);

    void patch(LayerModel Function(LayerModel) u) {
      notifier.updateLayer(layer.id, u);
    }

    return ListView(
      padding: const EdgeInsets.all(12),
      children: [
        _PanelHeader(title: '${layer.type.label} · ${layer.name}'),
        _TextField(
          label: 'Name',
          value: layer.name,
          onChanged: (v) => patch((l) => l.copyWith(name: v)),
        ),
        _LottiePropertyEditor(layer: layer),
        if (layer.type == LayerType.image || layer.type == LayerType.svg) ...[
          const _SectionTitle('Frame Layout'),
          _FrameLayoutEditor(layer: layer),
        ],
        if (layer.type == LayerType.rectangle ||
            layer.type == LayerType.text) ...[
          const _SectionTitle('Appearance'),
          _ColorField(
            label: 'Color',
            value: layer.color,
            onChanged: (v) => patch((l) => l.copyWith(color: v)),
          ),
        ],
        if (layer.type == LayerType.text) ...[
          _TextField(
            label: 'Text',
            value: layer.text,
            onChanged: (v) => patch((l) => l.copyWith(text: v)),
          ),
          _NumberField(
            label: 'Font size',
            value: layer.fontSize,
            onChanged: (v) => patch((l) => l.copyWith(fontSize: v)),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Alignment',
                  style: TextStyle(fontSize: 11, color: palette.labelMuted),
                ),
                const SizedBox(height: 4),
                SegmentedButton<TextAlignMode>(
                  showSelectedIcon: false,
                  style: SegmentedButton.styleFrom(
                    textStyle: const TextStyle(fontSize: 11),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 4,
                    ),
                  ),
                  segments: const [
                    ButtonSegment(
                      value: TextAlignMode.left,
                      icon: Icon(Icons.format_align_left, size: 14),
                    ),
                    ButtonSegment(
                      value: TextAlignMode.center,
                      icon: Icon(Icons.format_align_center, size: 14),
                    ),
                    ButtonSegment(
                      value: TextAlignMode.right,
                      icon: Icon(Icons.format_align_right, size: 14),
                    ),
                  ],
                  selected: {layer.textAlign},
                  onSelectionChanged: (s) =>
                      patch((l) => l.copyWith(textAlign: s.first)),
                ),
              ],
            ),
          ),
        ],
        if (layer.assetPath != null) ...[
          const _SectionTitle('Asset'),
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Text(
              layer.assetPath!,
              style: TextStyle(fontSize: 11, color: palette.labelFaint),
            ),
          ),
        ],
        if (layer.type == LayerType.svg && layer.assetPath != null) ...[
          const _SectionTitle('SVG Parts'),
          _SvgPartsEditor(layer: layer),
        ],
        const _SectionTitle('Triggers'),
        _TriggersEditor(layer: layer),
      ],
    );
  }
}

class _LottiePropertyEditor extends ConsumerWidget {
  const _LottiePropertyEditor({required this.layer});

  final LayerModel layer;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(editorProvider);
    final notifier = ref.read(editorProvider.notifier);
    final scene = state.scene;
    final position = TimelineEngine.layerPropertyValue(
      scene,
      layer,
      SvgPartAnimationProperty.position,
      state.currentFrame,
    );
    final scale = TimelineEngine.layerPropertyValue(
      scene,
      layer,
      SvgPartAnimationProperty.scale,
      state.currentFrame,
    );
    final rotation = TimelineEngine.layerPropertyValue(
      scene,
      layer,
      SvgPartAnimationProperty.rotation,
      state.currentFrame,
    );
    final opacity = TimelineEngine.layerPropertyValue(
      scene,
      layer,
      SvgPartAnimationProperty.opacity,
      state.currentFrame,
    );
    final anchor = TimelineEngine.layerPropertyValue(
      scene,
      layer,
      SvgPartAnimationProperty.anchor,
      state.currentFrame,
    );
    final hasScaleKey = notifier.hasPropertyKeyframeAtCurrentFrame(
      layer,
      SvgPartAnimationProperty.scale,
    );
    final hasAnchorKey = notifier.hasPropertyKeyframeAtCurrentFrame(
      layer,
      SvgPartAnimationProperty.anchor,
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const _SectionTitle('Transform'),
        _LottieFrameStrip(
          frame: state.currentFrame,
          fps: scene.fps,
          autoKey: state.autoKeyframe,
          onToggleAutoKey: notifier.toggleAutoKeyframe,
        ),
        _PropertyControlRow.vector(
          label: 'Position',
          icon: Icons.open_with,
          xLabel: 'X',
          yLabel: 'Y',
          x: position.x,
          y: position.y ?? layer.y,
          hasKey: notifier.hasPropertyKeyframeAtCurrentFrame(
            layer,
            SvgPartAnimationProperty.position,
          ),
          onKey: () => notifier.togglePropertyKeyframeAtCurrentFrame(
            layerId: layer.id,
            property: SvgPartAnimationProperty.position,
            value: position.x,
            valueY: position.y ?? layer.y,
          ),
          onX: (v) => notifier.setLayerPosition(layer.id, x: v),
          onY: (v) => notifier.setLayerPosition(layer.id, y: v),
        ),
        _PropertyControlRow.vector(
          label: 'Scale',
          icon: Icons.aspect_ratio,
          xLabel: 'X %',
          yLabel: 'Y %',
          x: scale.x * 100,
          y: (scale.y ?? scale.x) * 100,
          hasKey: hasScaleKey,
          onKey: () => notifier.togglePropertyKeyframeAtCurrentFrame(
            layerId: layer.id,
            property: SvgPartAnimationProperty.scale,
            value: scale.x,
            valueY: scale.y ?? scale.x,
          ),
          onX: (v) {
            final factor = (v / 100).clamp(0.05, 20.0).toDouble();
            if (state.autoKeyframe || hasScaleKey) {
              notifier.upsertPropertyKeyframe(
                layerId: layer.id,
                property: SvgPartAnimationProperty.scale,
                value: factor,
                valueY: scale.y ?? scale.x,
                initialValue: layer.scaleX,
                initialValueY: layer.scaleY,
              );
            } else {
              notifier.updateLayer(layer.id, (l) => l.copyWith(scaleX: factor));
            }
          },
          onY: (v) {
            final factor = (v / 100).clamp(0.05, 20.0).toDouble();
            if (state.autoKeyframe || hasScaleKey) {
              notifier.upsertPropertyKeyframe(
                layerId: layer.id,
                property: SvgPartAnimationProperty.scale,
                value: scale.x,
                valueY: factor,
                initialValue: layer.scaleX,
                initialValueY: layer.scaleY,
              );
            } else {
              notifier.updateLayer(layer.id, (l) => l.copyWith(scaleY: factor));
            }
          },
        ),
        _PropertyControlRow.scalar(
          label: 'Rotation',
          icon: Icons.rotate_right,
          unit: '°',
          value: rotation.x,
          hasKey: notifier.hasPropertyKeyframeAtCurrentFrame(
            layer,
            SvgPartAnimationProperty.rotation,
          ),
          onKey: () => notifier.togglePropertyKeyframeAtCurrentFrame(
            layerId: layer.id,
            property: SvgPartAnimationProperty.rotation,
            value: rotation.x,
          ),
          onChanged: (v) =>
              notifier.setLayerRotation(layer.id, v * math.pi / 180),
        ),
        const SizedBox(height: 8),
        _AnchorControl(
          value: anchor,
          layer: layer,
          hasKey: hasAnchorKey,
          onKey: () => notifier.togglePropertyKeyframeAtCurrentFrame(
            layerId: layer.id,
            property: SvgPartAnimationProperty.anchor,
            value: anchor.x,
            valueY: anchor.y ?? 0,
          ),
          onChanged: (value) {
            if (state.autoKeyframe || hasAnchorKey) {
              notifier.upsertPropertyKeyframe(
                layerId: layer.id,
                property: SvgPartAnimationProperty.anchor,
                value: value.x,
                valueY: value.y,
                initialValue: layer.anchorX ?? layer.width / 2,
                initialValueY: layer.anchorY ?? layer.height / 2,
              );
            } else {
              notifier.updateLayer(
                layer.id,
                (l) => l.copyWith(anchorX: value.x, anchorY: value.y),
              );
            }
          },
        ),
        const _SectionTitle('Layer'),
        _PropertyControlRow.scalar(
          label: 'Opacity',
          icon: Icons.opacity,
          unit: '%',
          value: opacity.x * 100,
          hasKey: notifier.hasPropertyKeyframeAtCurrentFrame(
            layer,
            SvgPartAnimationProperty.opacity,
          ),
          onKey: () => notifier.togglePropertyKeyframeAtCurrentFrame(
            layerId: layer.id,
            property: SvgPartAnimationProperty.opacity,
            value: opacity.x,
          ),
          onChanged: (v) =>
              notifier.setLayerOpacity(layer.id, (v / 100).clamp(0, 1)),
        ),
        Padding(
          padding: const EdgeInsets.only(top: 8),
          child: Row(
            children: [
              Expanded(
                child: _NumberField(
                  label: 'Start frame',
                  value: layer.startFrame.toDouble(),
                  onChanged: (v) => notifier.updateLayer(
                    layer.id,
                    (l) => l.copyWith(
                      startFrame: v.round().clamp(0, scene.totalFrames),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _NumberField(
                  label: 'End frame',
                  value: layer.endFrame.toDouble(),
                  onChanged: (v) => notifier.updateLayer(
                    layer.id,
                    (l) => l.copyWith(
                      endFrame: v.round().clamp(
                        l.startFrame + 1,
                        scene.totalFrames,
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _LottieFrameStrip extends StatelessWidget {
  const _LottieFrameStrip({
    required this.frame,
    required this.fps,
    required this.autoKey,
    required this.onToggleAutoKey,
  });

  final int frame;
  final int fps;
  final bool autoKey;
  final VoidCallback onToggleAutoKey;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
      decoration: BoxDecoration(
        color: const Color(0xFF1E2A31),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: const Color(0xFF2B3A43)),
      ),
      child: Row(
        children: [
          Text(
            '${(frame / (fps <= 0 ? 30 : fps)).toStringAsFixed(2)}s  ${frame}f',
            style: const TextStyle(
              fontSize: 12,
              color: Color(0xFFE7EEF3),
              fontWeight: FontWeight.w700,
            ),
          ),
          const Spacer(),
          InkWell(
            borderRadius: BorderRadius.circular(5),
            onTap: onToggleAutoKey,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
              child: Row(
                children: [
                  Icon(
                    Icons.key,
                    size: 14,
                    color: autoKey
                        ? const Color(0xFF00C7B1)
                        : cs.onSurfaceVariant,
                  ),
                  const SizedBox(width: 4),
                  Text(
                    'Auto',
                    style: TextStyle(
                      fontSize: 11,
                      color: autoKey
                          ? const Color(0xFF00C7B1)
                          : cs.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _PropertyControlRow extends StatelessWidget {
  const _PropertyControlRow.scalar({
    required this.label,
    required this.icon,
    required this.value,
    required this.hasKey,
    required this.onKey,
    required this.onChanged,
    this.unit,
  }) : x = value,
       y = null,
       xLabel = null,
       yLabel = null,
       onX = null,
       onY = null;

  const _PropertyControlRow.vector({
    required this.label,
    required this.icon,
    required this.x,
    required this.y,
    required this.xLabel,
    required this.yLabel,
    required this.hasKey,
    required this.onKey,
    required this.onX,
    required this.onY,
  }) : value = x,
       unit = null,
       onChanged = null;

  final String label;
  final IconData icon;
  final double value;
  final double x;
  final double? y;
  final String? unit;
  final String? xLabel;
  final String? yLabel;
  final bool hasKey;
  final VoidCallback onKey;
  final ValueChanged<double>? onChanged;
  final ValueChanged<double>? onX;
  final ValueChanged<double>? onY;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 7),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, size: 14, color: const Color(0xFF96A6B0)),
              const SizedBox(width: 6),
              Text(
                label,
                style: const TextStyle(
                  fontSize: 11.5,
                  color: Color(0xFFC5D0D8),
                  fontWeight: FontWeight.w700,
                ),
              ),
              const Spacer(),
              _InspectorKeyDiamond(active: hasKey, onTap: onKey),
            ],
          ),
          const SizedBox(height: 4),
          if (onChanged != null)
            _NumberField(
              label: unit == null ? label : '$label ($unit)',
              value: value,
              onChanged: onChanged!,
            )
          else
            Row(
              children: [
                Expanded(
                  child: _NumberField(
                    label: xLabel ?? 'X',
                    value: x,
                    onChanged: onX!,
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: _NumberField(
                    label: yLabel ?? 'Y',
                    value: y ?? x,
                    onChanged: onY!,
                  ),
                ),
              ],
            ),
        ],
      ),
    );
  }
}

class _InspectorKeyDiamond extends StatelessWidget {
  const _InspectorKeyDiamond({required this.active, required this.onTap});

  final bool active;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Transform.rotate(
        angle: math.pi / 4,
        child: Container(
          width: 15,
          height: 15,
          decoration: BoxDecoration(
            color: active ? const Color(0xFF00C7B1) : Colors.transparent,
            border: Border.all(
              color: active ? const Color(0xFF00E5CF) : const Color(0xFF9AABB5),
              width: 1.2,
            ),
            borderRadius: BorderRadius.circular(2),
          ),
        ),
      ),
    );
  }
}

class _AnchorControl extends StatelessWidget {
  const _AnchorControl({
    required this.value,
    required this.layer,
    required this.hasKey,
    required this.onKey,
    required this.onChanged,
  });

  final TimelinePropertyValue value;
  final LayerModel layer;
  final bool hasKey;
  final VoidCallback onKey;
  final ValueChanged<TimelinePropertyValue> onChanged;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Text(
                      'Anchor point',
                      style: TextStyle(
                        fontSize: 11.5,
                        color: Color(0xFFC5D0D8),
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const Spacer(),
                    _InspectorKeyDiamond(active: hasKey, onTap: onKey),
                  ],
                ),
                Row(
                  children: [
                    Expanded(
                      child: _NumberField(
                        label: 'X',
                        value: value.x,
                        onChanged: (v) => onChanged(
                          TimelinePropertyValue(v, value.y ?? layer.height / 2),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: _NumberField(
                        label: 'Y',
                        value: value.y ?? layer.height / 2,
                        onChanged: (v) =>
                            onChanged(TimelinePropertyValue(value.x, v)),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          _AnchorGrid(
            width: layer.width,
            height: layer.height,
            value: value,
            onChanged: onChanged,
          ),
        ],
      ),
    );
  }
}

class _AnchorGrid extends StatelessWidget {
  const _AnchorGrid({
    required this.width,
    required this.height,
    required this.value,
    required this.onChanged,
  });

  final double width;
  final double height;
  final TimelinePropertyValue value;
  final ValueChanged<TimelinePropertyValue> onChanged;

  @override
  Widget build(BuildContext context) {
    final points = [
      TimelinePropertyValue(0, 0),
      TimelinePropertyValue(width / 2, 0),
      TimelinePropertyValue(width, 0),
      TimelinePropertyValue(0, height / 2),
      TimelinePropertyValue(width / 2, height / 2),
      TimelinePropertyValue(width, height / 2),
      TimelinePropertyValue(0, height),
      TimelinePropertyValue(width / 2, height),
      TimelinePropertyValue(width, height),
    ];
    return Container(
      width: 96,
      height: 96,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0xFF202B33),
        borderRadius: BorderRadius.circular(8),
      ),
      child: GridView.count(
        padding: EdgeInsets.zero,
        physics: const NeverScrollableScrollPhysics(),
        crossAxisCount: 3,
        children: [
          for (final point in points)
            GestureDetector(
              onTap: () => onChanged(point),
              child: Center(
                child: Container(
                  width: 22,
                  height: 22,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color:
                        (point.x - value.x).abs() < 0.1 &&
                            (point.y! - (value.y ?? 0)).abs() < 0.1
                        ? const Color(0xFF00BFA7)
                        : Colors.transparent,
                    borderRadius: BorderRadius.circular(2),
                  ),
                  child: const Icon(
                    Icons.add,
                    size: 14,
                    color: Color(0xFFE8F3F5),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _FrameLayoutEditor extends ConsumerWidget {
  const _FrameLayoutEditor({required this.layer});
  final LayerModel layer;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final notifier = ref.read(editorProvider.notifier);
    final textStyle = TextStyle(
      fontSize: 12,
      color: Theme.of(context).colorScheme.onSurface,
    );

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: DropdownButtonFormField<LayerFrameFit>(
            isDense: true,
            decoration: _denseDecoration('Fit'),
            initialValue: layer.frameFit,
            style: textStyle,
            items: [
              for (final fit in LayerFrameFit.values)
                DropdownMenuItem(value: fit, child: Text(fit.label)),
            ],
            onChanged: (fit) {
              if (fit == null) return;
              notifier.updateLayer(layer.id, (l) => l.copyWith(frameFit: fit));
            },
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: DropdownButtonFormField<LayerFrameAlignment>(
            isDense: true,
            decoration: _denseDecoration('Alignment'),
            initialValue: layer.frameAlignment,
            style: textStyle,
            items: [
              for (final alignment in LayerFrameAlignment.values)
                DropdownMenuItem(
                  value: alignment,
                  child: Text(alignment.label),
                ),
            ],
            onChanged: (alignment) {
              if (alignment == null) return;
              notifier.updateLayer(
                layer.id,
                (l) => l.copyWith(frameAlignment: alignment),
              );
            },
          ),
        ),
      ],
    );
  }
}

/// Compact summary for the SVG layer. Shows how many parts are currently
/// animated + a button to open the full SVG Parts picker dialog where the
/// user can browse / click / hover-highlight individual elements.
class _SvgPartsEditor extends ConsumerStatefulWidget {
  const _SvgPartsEditor({required this.layer});
  final LayerModel layer;

  @override
  ConsumerState<_SvgPartsEditor> createState() => _SvgPartsEditorState();
}

class _SvgPartsEditorState extends ConsumerState<_SvgPartsEditor> {
  Future<SvgPartsIndex?>? _future;
  String? _key;

  @override
  void initState() {
    super.initState();
    _refresh();
  }

  @override
  void didUpdateWidget(covariant _SvgPartsEditor old) {
    super.didUpdateWidget(old);
    _refresh();
  }

  void _refresh() {
    final path = widget.layer.assetPath;
    if (path == null) {
      _future = Future.value(null);
      _key = null;
      return;
    }
    final root = ref.read(editorProvider).projectRoot;
    final k = '${root ?? ''}|$path';
    if (_key == k) return;
    _key = k;
    _future = SvgSourceCache.instance.load(path, projectRoot: root);
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(editorProvider);
    final palette = _InspectorPalette(context);
    final perPart = widget.layer.animations
        .where((a) => a.targetSvgElementId != null)
        .toList();

    // Summarize animated parts grouped by id.
    final byId = <String, List<AnimationTrack>>{};
    for (final a in perPart) {
      (byId[a.targetSvgElementId!] ??= []).add(a);
    }

    return FutureBuilder<SvgPartsIndex?>(
      future: _future,
      builder: (_, snap) {
        final idx = snap.data;
        final total = idx?.parts.length ?? 0;
        final activePart = state.highlightedSvgLayerId == widget.layer.id
            ? state.highlightedSvgPartId
            : null;
        String summary;
        if (snap.connectionState != ConnectionState.done) {
          summary = 'Parsing SVG…';
        } else if (total == 0) {
          summary = 'No "id" elements found in this SVG.';
        } else if (perPart.isEmpty) {
          summary =
              '$total part${total == 1 ? '' : 's'} available · '
              'none animated yet.';
        } else {
          summary =
              '$total part${total == 1 ? '' : 's'} available · '
              '${byId.length} animated (${perPart.length} anim)';
        }

        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Text(
                summary,
                style: TextStyle(fontSize: 11, color: palette.labelFaint),
              ),
            ),
            FilledButton.tonalIcon(
              onPressed: idx == null || idx.parts.isEmpty
                  ? null
                  : () => SvgPartsDialog.show(context, widget.layer),
              icon: const Icon(Icons.grid_view_rounded, size: 16),
              label: Text(
                idx == null || idx.parts.isEmpty
                    ? 'No parts to pick'
                    : 'Open SVG Parts…',
              ),
            ),
            if (activePart != null || byId.isNotEmpty) ...[
              const SizedBox(height: 8),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  if (activePart != null)
                    _InfoPill(
                      icon: Icons.center_focus_strong,
                      text: 'Active: $activePart',
                    ),
                  if (byId.isNotEmpty)
                    _InfoPill(
                      icon: Icons.motion_photos_auto_outlined,
                      text:
                          '${byId.length} animated part${byId.length == 1 ? '' : 's'}',
                    ),
                  if (perPart.isNotEmpty)
                    _InfoPill(
                      icon: Icons.key,
                      text:
                          '${perPart.length} part track${perPart.length == 1 ? '' : 's'}',
                    ),
                ],
              ),
            ],
            if (idx != null && idx.parts.isNotEmpty) ...[
              const SizedBox(height: 6),
              Text(
                'Browse parts and create new property tracks from the dialog.',
                style: TextStyle(fontSize: 10.5, color: palette.labelFaint),
              ),
            ],
          ],
        );
      },
    );
  }
}

class _InfoPill extends StatelessWidget {
  const _InfoPill({required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: cs.surfaceContainerHigh,
        border: Border.all(color: cs.outlineVariant.withValues(alpha: 0.55)),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 12, color: cs.primary),
          const SizedBox(width: 4),
          Text(text, style: TextStyle(fontSize: 10.5, color: cs.onSurface)),
        ],
      ),
    );
  }
}

// ignore: unused_element
class _AutoKeyframeStrip extends StatelessWidget {
  const _AutoKeyframeStrip({
    required this.enabled,
    required this.playheadMs,
    required this.onToggle,
  });

  final bool enabled;
  final int playheadMs;
  final VoidCallback onToggle;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Container(
      margin: const EdgeInsets.only(bottom: 6),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
      decoration: BoxDecoration(
        color: enabled
            ? cs.primary.withValues(alpha: 0.10)
            : cs.surfaceContainerHigh.withValues(alpha: 0.55),
        borderRadius: BorderRadius.circular(6),
        border: Border.all(
          color: enabled
              ? cs.primary
              : cs.outlineVariant.withValues(alpha: 0.5),
        ),
      ),
      child: Row(
        children: [
          Icon(
            Icons.key,
            size: 14,
            color: enabled ? cs.primary : cs.onSurface.withValues(alpha: 0.55),
          ),
          const SizedBox(width: 6),
          Expanded(
            child: Text(
              'Auto keyframe · ${(playheadMs / 1000).toStringAsFixed(2)}s',
              style: TextStyle(
                fontSize: 11,
                color: enabled
                    ? cs.primary
                    : cs.onSurface.withValues(alpha: 0.68),
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          Switch(
            value: enabled,
            onChanged: (_) => onToggle(),
            materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
          ),
        ],
      ),
    );
  }
}

// ignore: unused_element
class _AnimationsEditor extends ConsumerWidget {
  const _AnimationsEditor({required this.layer});
  final LayerModel layer;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final notifier = ref.read(editorProvider.notifier);
    final palette = _InspectorPalette(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final track in layer.animations)
          _AnimationRow(layerId: layer.id, track: track),
        const SizedBox(height: 4),
        PopupMenuButton<SvgPartAnimationProperty>(
          tooltip: 'Add property track',
          onSelected: (property) => notifier.addLayerPropertyAnimation(
            layerId: layer.id,
            property: property,
            name: property.label,
          ),
          itemBuilder: (_) => [
            for (final property in EditorNotifier.editableAnimationProperties)
              PopupMenuItem(value: property, child: Text(property.label)),
          ],
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            decoration: BoxDecoration(
              border: Border.all(color: palette.border),
              borderRadius: BorderRadius.circular(4),
            ),
            child: const Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.add_chart, size: 14),
                SizedBox(width: 4),
                Text('Add property track', style: TextStyle(fontSize: 12)),
              ],
            ),
          ),
        ),
        const SizedBox(height: 6),
        PopupMenuButton<AnimationPreset>(
          tooltip: 'Add preset animation',
          onSelected: (p) => notifier.addAnimation(layer.id, p),
          itemBuilder: (_) => [
            for (final p in AnimationPreset.values)
              if (p != AnimationPreset.none)
                PopupMenuItem(value: p, child: Text(p.label)),
          ],
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            decoration: BoxDecoration(
              border: Border.all(color: palette.border),
              borderRadius: BorderRadius.circular(4),
            ),
            child: const Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.add, size: 14),
                SizedBox(width: 4),
                Text('Add preset', style: TextStyle(fontSize: 12)),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _AnimationRow extends ConsumerWidget {
  const _AnimationRow({required this.layerId, required this.track});
  final String layerId;
  final AnimationTrack track;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(editorProvider);
    final notifier = ref.read(editorProvider.notifier);
    final cs = Theme.of(context).colorScheme;
    final palette = _InspectorPalette(context);
    final selected = state.selectedAnimationId == track.id;
    final partId = track.targetSvgElementId;
    final isPropertyTrack = track.property != null;
    final typeLabel = track.property?.label ?? track.preset.label;

    void activate() {
      notifier.selectLayer(layerId);
      notifier.selectAnimation(track.id);
      if (partId == null) {
        notifier.clearSvgPartHighlight(clearSelectedAnimation: false);
      } else {
        notifier.highlightSvgPart(
          layerId: layerId,
          partId: partId,
          source: SvgPartHighlightSource.inspector,
          animationId: track.id,
        );
      }
    }

    return MouseRegion(
      onEnter: (_) {
        if (partId != null) {
          notifier.hoverSvgPart(layerId: layerId, partId: partId);
        }
      },
      onExit: (_) {
        if (partId != null) notifier.clearSvgPartHover();
      },
      child: InkWell(
        onTap: activate,
        borderRadius: BorderRadius.circular(4),
        child: Container(
          margin: const EdgeInsets.only(bottom: 6),
          padding: const EdgeInsets.all(8),
          decoration: BoxDecoration(
            color: selected
                ? cs.primary.withValues(alpha: 0.08)
                : cs.surfaceContainerHigh,
            borderRadius: BorderRadius.circular(4),
            border: Border.all(
              color: selected
                  ? cs.primary
                  : cs.outlineVariant.withValues(alpha: 0.45),
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Icon(
                    isPropertyTrack ? Icons.diamond_outlined : Icons.animation,
                    size: 16,
                    color: selected ? cs.primary : palette.labelMuted,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: selected
                        ? _TextField(
                            label: 'Track name',
                            value: track.name,
                            onChanged: (v) => notifier.updateAnimation(
                              layerId,
                              track.id,
                              (t) => t.copyWith(name: v),
                            ),
                          )
                        : Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                track.name,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w700,
                                  color: cs.onSurface,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                partId == null
                                    ? typeLabel
                                    : '$partId · $typeLabel',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 10,
                                  color: palette.labelFaint,
                                ),
                              ),
                            ],
                          ),
                  ),
                  if (!selected)
                    Icon(
                      Icons.edit_outlined,
                      size: 14,
                      color: palette.labelFaint,
                    ),
                  IconButton(
                    tooltip: 'Delete',
                    iconSize: 16,
                    padding: EdgeInsets.zero,
                    constraints: const BoxConstraints(
                      maxWidth: 24,
                      maxHeight: 24,
                    ),
                    onPressed: () =>
                        notifier.deleteAnimation(layerId, track.id),
                    icon: const Icon(Icons.delete_outline),
                  ),
                ],
              ),
              if (partId != null && selected)
                Padding(
                  padding: const EdgeInsets.only(left: 24, bottom: 4),
                  child: Text(
                    'Targets SVG part: $partId',
                    style: TextStyle(fontSize: 10, color: palette.labelFaint),
                  ),
                ),
              if (selected) ...[
                if (isPropertyTrack)
                  _SvgPartTrackEditor(layerId: layerId, track: track)
                else
                  _PresetTrackEditor(layerId: layerId, track: track),
                Row(
                  children: [
                    Expanded(
                      child: _NumberField(
                        label: 'Start (ms)',
                        value: track.startTimeMs.toDouble(),
                        onChanged: (v) => notifier.updateAnimation(
                          layerId,
                          track.id,
                          (t) => t.copyWith(
                            startTimeMs: v.round().clamp(0, 600000).toInt(),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: _NumberField(
                        label: 'Duration (ms)',
                        value: track.durationMs.toDouble(),
                        onChanged: (v) => notifier.updateAnimation(
                          layerId,
                          track.id,
                          (t) => t.copyWith(
                            durationMs: v.round().clamp(50, 600000).toInt(),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
                Row(
                  children: [
                    Expanded(
                      child: CheckboxListTile(
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        controlAffinity: ListTileControlAffinity.leading,
                        title: const Text(
                          'Loop',
                          style: TextStyle(fontSize: 12),
                        ),
                        value: track.loop,
                        onChanged: (v) => notifier.updateAnimation(
                          layerId,
                          track.id,
                          (t) => t.copyWith(loop: v ?? false),
                        ),
                      ),
                    ),
                    Expanded(
                      child: CheckboxListTile(
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        controlAffinity: ListTileControlAffinity.leading,
                        title: const Text(
                          'Auto',
                          style: TextStyle(fontSize: 12),
                        ),
                        value: track.autoPlay,
                        onChanged: (v) => notifier.updateAnimation(
                          layerId,
                          track.id,
                          (t) => t.copyWith(autoPlay: v ?? false),
                        ),
                      ),
                    ),
                  ],
                ),
              ] else
                _TrackInlineSummary(track: track),
            ],
          ),
        ),
      ),
    );
  }
}

class _TrackInlineSummary extends StatelessWidget {
  const _TrackInlineSummary({required this.track});

  final AnimationTrack track;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final textColor = cs.onSurface.withValues(alpha: 0.62);
    return Padding(
      padding: const EdgeInsets.only(left: 24, top: 6),
      child: Wrap(
        spacing: 6,
        runSpacing: 4,
        children: [
          _MiniTag(text: '${track.startTimeMs}ms'),
          _MiniTag(text: '${track.durationMs}ms'),
          if (track.loop) const _MiniTag(text: 'Loop'),
          if (track.autoPlay) const _MiniTag(text: 'Auto'),
          if (track.keyframes.isNotEmpty)
            _MiniTag(text: '${track.keyframes.length} keyframes'),
          Text(
            'Click to edit',
            style: TextStyle(fontSize: 10, color: textColor),
          ),
        ],
      ),
    );
  }
}

class _MiniTag extends StatelessWidget {
  const _MiniTag({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: cs.surfaceContainerLow,
        borderRadius: BorderRadius.circular(5),
        border: Border.all(color: cs.outlineVariant.withValues(alpha: 0.45)),
      ),
      child: Text(
        text,
        style: TextStyle(
          fontSize: 9.5,
          color: cs.onSurface.withValues(alpha: 0.68),
        ),
      ),
    );
  }
}

class _PresetTrackEditor extends ConsumerWidget {
  const _PresetTrackEditor({required this.layerId, required this.track});
  final String layerId;
  final AnimationTrack track;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final notifier = ref.read(editorProvider.notifier);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: DropdownButtonFormField<AnimationPreset>(
            isDense: true,
            decoration: _denseDecoration('Preset'),
            initialValue: track.preset == AnimationPreset.none
                ? null
                : track.preset,
            style: TextStyle(
              fontSize: 12,
              color: Theme.of(context).colorScheme.onSurface,
            ),
            items: [
              for (final p in AnimationPreset.values)
                if (p != AnimationPreset.none)
                  DropdownMenuItem(value: p, child: Text(p.label)),
            ],
            onChanged: (v) {
              if (v == null) return;
              notifier.updateAnimation(
                layerId,
                track.id,
                (t) => t.copyWith(
                  preset: v,
                  clearProperty: true,
                  keyframes: const [],
                ),
              );
            },
          ),
        ),
        if (track.preset == AnimationPreset.translate)
          Row(
            children: [
              Expanded(
                child: _NumberField(
                  label: 'Translate X',
                  value: track.translateX,
                  onChanged: (v) => notifier.updateAnimation(
                    layerId,
                    track.id,
                    (t) => t.copyWith(translateX: v),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _NumberField(
                  label: 'Translate Y',
                  value: track.translateY,
                  onChanged: (v) => notifier.updateAnimation(
                    layerId,
                    track.id,
                    (t) => t.copyWith(translateY: v),
                  ),
                ),
              ),
            ],
          ),
        if (track.preset == AnimationPreset.colorFlash ||
            track.preset == AnimationPreset.colorTween) ...[
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: _ColorField(
              label: 'From color',
              value: track.colorFrom,
              onChanged: (v) => notifier.updateAnimation(
                layerId,
                track.id,
                (t) => t.copyWith(colorFrom: v),
              ),
            ),
          ),
          _ColorField(
            label: 'To color',
            value: track.colorTo,
            onChanged: (v) => notifier.updateAnimation(
              layerId,
              track.id,
              (t) => t.copyWith(colorTo: v),
            ),
          ),
        ],
      ],
    );
  }
}

class _SvgPartTrackEditor extends ConsumerWidget {
  const _SvgPartTrackEditor({required this.layerId, required this.track});
  final String layerId;
  final AnimationTrack track;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final notifier = ref.read(editorProvider.notifier);
    final property = track.property ?? SvgPartAnimationProperty.position;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: DropdownButtonFormField<SvgPartAnimationProperty>(
            isDense: true,
            decoration: _denseDecoration('Property'),
            initialValue: property,
            style: TextStyle(
              fontSize: 12,
              color: Theme.of(context).colorScheme.onSurface,
            ),
            items: [
              for (final p in EditorNotifier.editableAnimationProperties)
                DropdownMenuItem(value: p, child: Text(p.label)),
            ],
            onChanged: (next) {
              if (next == null) return;
              final base = next.defaultValue;
              final valueY = next.isVector ? base : null;
              notifier.updateAnimation(
                layerId,
                track.id,
                (t) => t.copyWith(
                  preset: AnimationPreset.none,
                  property: next,
                  keyframes: t.keyframes.isEmpty
                      ? [
                          AnimationKeyframe(
                            timeMs: 0,
                            value: base,
                            valueY: valueY,
                          ),
                          AnimationKeyframe(
                            timeMs: t.durationMs,
                            value: base,
                            valueY: valueY,
                          ),
                        ]
                      : t.keyframes,
                ),
              );
            },
          ),
        ),
        Row(
          children: [
            Expanded(
              child: _NumberField(
                label: 'Pivot X',
                value: track.pivotX ?? 0,
                onChanged: (v) => notifier.updateAnimation(
                  layerId,
                  track.id,
                  (t) => t.copyWith(pivotX: v),
                ),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: _NumberField(
                label: 'Pivot Y',
                value: track.pivotY ?? 0,
                onChanged: (v) => notifier.updateAnimation(
                  layerId,
                  track.id,
                  (t) => t.copyWith(pivotY: v),
                ),
              ),
            ),
          ],
        ),
        _KeyframesEditor(layerId: layerId, track: track, property: property),
      ],
    );
  }
}

class _KeyframesEditor extends ConsumerWidget {
  const _KeyframesEditor({
    required this.layerId,
    required this.track,
    required this.property,
  });

  final String layerId;
  final AnimationTrack track;
  final SvgPartAnimationProperty property;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(editorProvider);
    final notifier = ref.read(editorProvider.notifier);
    final palette = _InspectorPalette(context);
    final frames = [...track.keyframes]
      ..sort((a, b) => a.timeMs.compareTo(b.timeMs));
    final selectedIndex = state.selectedAnimationId == track.id
        ? state.selectedKeyframeIndex
        : null;

    void updateFrames(List<AnimationKeyframe> next) {
      next.sort((a, b) => a.timeMs.compareTo(b.timeMs));
      notifier.updateAnimation(
        layerId,
        track.id,
        (t) => t.copyWith(keyframes: next),
      );
    }

    return Padding(
      padding: const EdgeInsets.only(top: 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Keyframes (${frames.length})',
            style: TextStyle(fontSize: 11, color: palette.labelMuted),
          ),
          const SizedBox(height: 4),
          for (var i = 0; i < frames.length; i++)
            _KeyframeRow(
              index: i,
              frame: frames[i],
              property: property,
              selected: selectedIndex == i,
              hovered:
                  state.hoveredKeyframeTrackId == track.id &&
                  state.hoveredKeyframeIndex == i,
              canDelete: frames.length > 1,
              onSelect: () =>
                  notifier.selectKeyframe(animationId: track.id, index: i),
              onHover: (hovered) {
                if (hovered) {
                  notifier.hoverKeyframe(animationId: track.id, index: i);
                } else {
                  notifier.clearKeyframeHover();
                }
              },
              onChanged: (nextFrame) {
                final next = [...frames];
                next[i] = nextFrame.copyWith(
                  timeMs: nextFrame.timeMs.clamp(0, track.durationMs).toInt(),
                );
                updateFrames(next);
              },
              onDelete: () {
                final next = [...frames]..removeAt(i);
                updateFrames(next);
                if (selectedIndex == i) {
                  notifier.clearSelectedKeyframe();
                }
              },
            ),
          TextButton.icon(
            onPressed: () {
              final nextTime = frames.isEmpty
                  ? 0
                  : (frames.last.timeMs + 100).clamp(0, track.durationMs);
              final nextValue = frames.isEmpty
                  ? property.defaultValue
                  : frames.last.value;
              final nextValueY = property.isVector
                  ? (frames.isEmpty
                        ? property.defaultValue
                        : frames.last.valueY ?? frames.last.value)
                  : null;
              final next = [
                ...frames,
                AnimationKeyframe(
                  timeMs: nextTime.toInt(),
                  value: nextValue,
                  valueY: nextValueY,
                  easing: AnimationKeyframeEasing.linear,
                ),
              ];
              updateFrames(next);
              notifier.selectKeyframe(
                animationId: track.id,
                index: next.length - 1,
              );
            },
            icon: const Icon(Icons.add, size: 14),
            label: const Text('Add keyframe'),
          ),
        ],
      ),
    );
  }
}

class _KeyframeRow extends StatelessWidget {
  const _KeyframeRow({
    required this.index,
    required this.frame,
    required this.property,
    required this.selected,
    required this.hovered,
    required this.canDelete,
    required this.onSelect,
    required this.onHover,
    required this.onChanged,
    required this.onDelete,
  });

  final int index;
  final AnimationKeyframe frame;
  final SvgPartAnimationProperty property;
  final bool selected;
  final bool hovered;
  final bool canDelete;
  final VoidCallback onSelect;
  final ValueChanged<bool> onHover;
  final ValueChanged<AnimationKeyframe> onChanged;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final unit = property.unitLabel;
    return MouseRegion(
      onEnter: (_) => onHover(true),
      onExit: (_) => onHover(false),
      child: InkWell(
        onTap: onSelect,
        borderRadius: BorderRadius.circular(6),
        child: Container(
          margin: const EdgeInsets.only(bottom: 6),
          padding: const EdgeInsets.fromLTRB(8, 6, 4, 6),
          decoration: BoxDecoration(
            color: selected
                ? cs.primary.withValues(alpha: 0.10)
                : hovered
                ? cs.surfaceContainerHighest.withValues(alpha: 0.55)
                : cs.surfaceContainerHigh.withValues(alpha: 0.55),
            borderRadius: BorderRadius.circular(6),
            border: Border.all(
              color: selected
                  ? cs.primary
                  : cs.outlineVariant.withValues(alpha: 0.45),
            ),
          ),
          child: Row(
            children: [
              Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Transform.rotate(
                    angle: 0.7853981633974483,
                    child: Container(
                      width: 9,
                      height: 9,
                      decoration: BoxDecoration(
                        color: selected ? cs.primary : const Color(0xFFFFC300),
                        border: Border.all(color: Colors.white, width: 1),
                      ),
                    ),
                  ),
                  const SizedBox(height: 5),
                  Text(
                    '${index + 1}',
                    style: TextStyle(
                      fontSize: 9,
                      color: cs.onSurface.withValues(alpha: 0.55),
                    ),
                  ),
                ],
              ),
              const SizedBox(width: 8),
              SizedBox(
                width: 72,
                child: _NumberField(
                  label: 'Time',
                  value: frame.timeMs.toDouble(),
                  onChanged: (v) =>
                      onChanged(frame.copyWith(timeMs: v.round())),
                ),
              ),
              const SizedBox(width: 6),
              if (property.isVector) ...[
                Expanded(
                  child: _NumberField(
                    label: unit.isEmpty ? 'X' : 'X ($unit)',
                    value: frame.value,
                    onChanged: (v) => onChanged(frame.copyWith(value: v)),
                  ),
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: _NumberField(
                    label: unit.isEmpty ? 'Y' : 'Y ($unit)',
                    value: frame.valueY ?? frame.value,
                    onChanged: (v) => onChanged(frame.copyWith(valueY: v)),
                  ),
                ),
              ] else
                Expanded(
                  child: _NumberField(
                    label: unit.isEmpty ? 'Value' : 'Value ($unit)',
                    value: frame.value,
                    onChanged: (v) => onChanged(frame.copyWith(value: v)),
                  ),
                ),
              const SizedBox(width: 6),
              SizedBox(
                width: 96,
                child: DropdownButtonFormField<AnimationKeyframeEasing>(
                  isDense: true,
                  decoration: _denseDecoration('Ease'),
                  initialValue: frame.easing,
                  style: TextStyle(fontSize: 11, color: cs.onSurface),
                  items: [
                    for (final easing in AnimationKeyframeEasing.values)
                      DropdownMenuItem(
                        value: easing,
                        child: Text(easing.label),
                      ),
                  ],
                  onChanged: (easing) {
                    if (easing != null) {
                      onChanged(frame.copyWith(easing: easing));
                    }
                  },
                ),
              ),
              IconButton(
                tooltip: 'Delete keyframe',
                iconSize: 14,
                visualDensity: VisualDensity.compact,
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints(maxWidth: 24, maxHeight: 24),
                onPressed: canDelete ? onDelete : null,
                icon: const Icon(Icons.close),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _TriggersEditor extends ConsumerWidget {
  const _TriggersEditor({required this.layer});
  final LayerModel layer;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(editorProvider);
    final notifier = ref.read(editorProvider.notifier);
    final palette = _InspectorPalette(context);
    final triggers = state.scene.triggers
        .where((t) => t.targetLayerId == layer.id)
        .toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final t in triggers) _TriggerRow(trigger: t, layer: layer),
        const SizedBox(height: 4),
        if (layer.animations.isEmpty)
          Padding(
            padding: const EdgeInsets.all(6),
            child: Text(
              'Add an animation first to bind a trigger.',
              style: TextStyle(fontSize: 11, color: palette.labelFaint),
            ),
          )
        else
          TextButton.icon(
            onPressed: () {
              notifier.addTrigger(
                event: TriggerEvent.onTap,
                targetLayerId: layer.id,
                animationId: layer.animations.first.id,
              );
            },
            icon: const Icon(Icons.add, size: 14),
            label: const Text('Add trigger'),
          ),
      ],
    );
  }
}

class _TriggerRow extends ConsumerWidget {
  const _TriggerRow({required this.trigger, required this.layer});
  final dynamic trigger;
  final LayerModel layer;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final notifier = ref.read(editorProvider.notifier);
    final t = trigger as TriggerModel;

    final cs = Theme.of(context).colorScheme;
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: cs.surfaceContainerHigh,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: cs.outlineVariant.withValues(alpha: 0.5)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: DropdownButtonFormField<TriggerEvent>(
                  isDense: true,
                  decoration: _denseDecoration('Event'),
                  initialValue: t.event,
                  style: TextStyle(fontSize: 12, color: cs.onSurface),
                  items: [
                    for (final e in TriggerEvent.values)
                      DropdownMenuItem(value: e, child: Text(e.label)),
                  ],
                  onChanged: (v) {
                    if (v == null) return;
                    notifier.updateTrigger(t.id, (x) => x.copyWith(event: v));
                  },
                ),
              ),
              const SizedBox(width: 4),
              IconButton(
                iconSize: 16,
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints(maxWidth: 28, maxHeight: 28),
                style: IconButton.styleFrom(
                  backgroundColor: cs.errorContainer.withValues(alpha: 0.3),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(6),
                  ),
                ),
                onPressed: () => notifier.deleteTrigger(t.id),
                icon: Icon(Icons.delete_outline, color: cs.error, size: 14),
              ),
            ],
          ),
          const SizedBox(height: 8),
          DropdownButtonFormField<String>(
            isDense: true,
            decoration: _denseDecoration('Animation'),
            initialValue: t.animationId,
            style: TextStyle(fontSize: 12, color: cs.onSurface),
            items: [
              for (final a in layer.animations)
                DropdownMenuItem(
                  value: a.id,
                  child: Text(
                    '${a.property?.label ?? a.preset.label} · ${a.name}',
                  ),
                ),
            ],
            onChanged: (v) {
              if (v == null) return;
              notifier.updateTrigger(t.id, (x) => x.copyWith(animationId: v));
            },
          ),
          if (t.event == TriggerEvent.externalSignal) ...[
            const SizedBox(height: 8),
            _TextField(
              label: 'Signal name',
              value: t.signalName ?? '',
              onChanged: (v) => notifier.updateTrigger(
                t.id,
                (x) => x.copyWith(signalName: v),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

// ---------- Primitive fields ----------

class _PanelHeader extends StatelessWidget {
  const _PanelHeader({required this.title});
  final String title;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Text(
        title,
        style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
      ),
    );
  }
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle(this.text);
  final String text;

  @override
  Widget build(BuildContext context) {
    final palette = _InspectorPalette(context);
    return Padding(
      padding: const EdgeInsets.only(top: 14, bottom: 6),
      child: Text(
        text.toUpperCase(),
        style: TextStyle(
          fontSize: 10,
          color: palette.labelFaint,
          letterSpacing: 0.6,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}

InputDecoration _denseDecoration(String label, {Color? borderColor}) {
  return InputDecoration(
    labelText: label,
    isDense: true,
    contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
    border: OutlineInputBorder(
      borderRadius: BorderRadius.circular(6),
      borderSide: BorderSide(
        color: borderColor ?? Colors.grey.shade600,
        width: 0.8,
      ),
    ),
    enabledBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(6),
      borderSide: BorderSide(
        color: borderColor ?? Colors.grey.shade600,
        width: 0.8,
      ),
    ),
    focusedBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(6),
      borderSide: const BorderSide(width: 1.2),
    ),
    labelStyle: const TextStyle(fontSize: 11),
    floatingLabelBehavior: FloatingLabelBehavior.auto,
  );
}

class _TextField extends StatefulWidget {
  const _TextField({
    required this.label,
    required this.value,
    required this.onChanged,
  });
  final String label;
  final String value;
  final ValueChanged<String> onChanged;

  @override
  State<_TextField> createState() => _TextFieldState();
}

class _TextFieldState extends State<_TextField> {
  late final TextEditingController _c;

  @override
  void initState() {
    super.initState();
    _c = TextEditingController(text: widget.value);
  }

  @override
  void didUpdateWidget(covariant _TextField old) {
    super.didUpdateWidget(old);
    if (widget.value != _c.text) {
      _c.text = widget.value;
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: TextField(
        controller: _c,
        decoration: _denseDecoration(widget.label),
        style: TextStyle(
          fontSize: 12,
          color: Theme.of(context).colorScheme.onSurface,
        ),
        onChanged: widget.onChanged,
      ),
    );
  }
}

class _NumberField extends StatefulWidget {
  const _NumberField({
    required this.label,
    required this.value,
    required this.onChanged,
  });
  final String label;
  final double value;
  final ValueChanged<double> onChanged;

  @override
  State<_NumberField> createState() => _NumberFieldState();
}

class _NumberFieldState extends State<_NumberField> {
  late final TextEditingController _c;
  final FocusNode _focus = FocusNode();

  @override
  void initState() {
    super.initState();
    _c = TextEditingController(text: _fmt(widget.value));
  }

  @override
  void didUpdateWidget(covariant _NumberField old) {
    super.didUpdateWidget(old);
    if (!_focus.hasFocus) {
      _c.text = _fmt(widget.value);
    }
  }

  String _fmt(double v) {
    if (v == v.roundToDouble()) return v.toInt().toString();
    return v.toStringAsFixed(2);
  }

  @override
  void dispose() {
    _c.dispose();
    _focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: TextField(
        controller: _c,
        focusNode: _focus,
        decoration: _denseDecoration(widget.label),
        style: TextStyle(
          fontSize: 12,
          color: Theme.of(context).colorScheme.onSurface,
        ),
        keyboardType: const TextInputType.numberWithOptions(
          signed: true,
          decimal: true,
        ),
        inputFormatters: [
          FilteringTextInputFormatter.allow(RegExp(r'[0-9.\-]')),
        ],
        onChanged: _commit,
        onSubmitted: _commit,
        onEditingComplete: () => _commit(_c.text),
      ),
    );
  }

  void _commit(String raw) {
    final v = double.tryParse(raw);
    if (v != null) widget.onChanged(v);
  }
}

// ignore: unused_element
class _SliderField extends StatelessWidget {
  const _SliderField({
    required this.label,
    required this.value,
    required this.min,
    required this.max,
    required this.onChanged,
  });

  final String label;
  final double value;
  final double min;
  final double max;
  final ValueChanged<double> onChanged;

  @override
  Widget build(BuildContext context) {
    final palette = _InspectorPalette(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '$label: ${value.toStringAsFixed(2)}',
            style: TextStyle(fontSize: 11, color: palette.labelMuted),
          ),
          SliderTheme(
            data: SliderTheme.of(context).copyWith(
              trackHeight: 2,
              overlayShape: SliderComponentShape.noOverlay,
            ),
            child: Slider(
              value: value.clamp(min, max),
              min: min,
              max: max,
              onChanged: onChanged,
            ),
          ),
        ],
      ),
    );
  }
}

class _ColorField extends StatelessWidget {
  const _ColorField({
    required this.label,
    required this.value,
    required this.onChanged,
  });

  final String label;
  final int value;
  final ValueChanged<int> onChanged;

  static const _palette = <int>[
    0xFF000000,
    0xFFFFFFFF,
    0xFFF5F5F5,
    0xFFE57373,
    0xFFFFB74D,
    0xFFFFF176,
    0xFF81C784,
    0xFF4FC3F7,
    0xFF3F51B5,
    0xFF9575CD,
    0xFFF06292,
    0xFF757575,
  ];

  @override
  Widget build(BuildContext context) {
    final palette = _InspectorPalette(context);
    final cs = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: TextStyle(fontSize: 11, color: palette.labelMuted),
          ),
          const SizedBox(height: 4),
          Wrap(
            spacing: 4,
            runSpacing: 4,
            children: [
              for (final c in _palette)
                GestureDetector(
                  onTap: () => onChanged(c),
                  child: Container(
                    width: 22,
                    height: 22,
                    decoration: BoxDecoration(
                      color: Color(c),
                      borderRadius: BorderRadius.circular(3),
                      border: Border.all(
                        color: c == value ? cs.primary : palette.border,
                        width: c == value ? 2 : 1,
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}
