import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../models/animation_model.dart';
import '../../../models/layer_model.dart';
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
        const _SectionTitle('Transform'),
        Row(
          children: [
            Expanded(
              child: _NumberField(
                label: 'X',
                value: layer.x,
                onChanged: (v) => patch((l) => l.copyWith(x: v)),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: _NumberField(
                label: 'Y',
                value: layer.y,
                onChanged: (v) => patch((l) => l.copyWith(y: v)),
              ),
            ),
          ],
        ),
        Row(
          children: [
            Expanded(
              child: _NumberField(
                label: 'Width',
                value: layer.width,
                onChanged: (v) => patch((l) => l.copyWith(width: v)),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: _NumberField(
                label: 'Height',
                value: layer.height,
                onChanged: (v) => patch((l) => l.copyWith(height: v)),
              ),
            ),
          ],
        ),
        _NumberField(
          label: 'Rotation (deg)',
          value: layer.rotation * 180 / math.pi,
          onChanged: (v) =>
              patch((l) => l.copyWith(rotation: v * math.pi / 180)),
        ),
        _SliderField(
          label: 'Opacity',
          value: layer.opacity,
          min: 0,
          max: 1,
          onChanged: (v) => patch((l) => l.copyWith(opacity: v)),
        ),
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
        const _SectionTitle('Animations'),
        _AnimationsEditor(layer: layer),
        const _SectionTitle('Triggers'),
        _TriggersEditor(layer: layer),
      ],
    );
  }
}

class _FrameLayoutEditor extends ConsumerWidget {
  const _FrameLayoutEditor({required this.layer});
  final LayerModel layer;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final notifier = ref.read(editorProvider.notifier);
    final textStyle = Theme.of(context).textTheme.bodyMedium?.copyWith(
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
    final palette = _InspectorPalette(context);
    final cs = Theme.of(context).colorScheme;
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
              key: const Key('open-svg-parts'),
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
            if (byId.isNotEmpty) ...[
              const SizedBox(height: 6),
              for (final entry in byId.entries)
                _SvgAnimatedPartRow(
                  layer: widget.layer,
                  partId: entry.key,
                  partInfo: idx?.parts.firstWhere(
                    (p) => p.id == entry.key,
                    orElse: () => SvgPartInfo(
                      id: entry.key,
                      displayName: entry.key,
                      elementType: '',
                    ),
                  ),
                  tracks: entry.value,
                  palette: palette,
                  cs: cs,
                ),
            ],
          ],
        );
      },
    );
  }
}

class _SvgAnimatedPartRow extends ConsumerWidget {
  const _SvgAnimatedPartRow({
    required this.layer,
    required this.partId,
    required this.partInfo,
    required this.tracks,
    required this.palette,
    required this.cs,
  });

  final LayerModel layer;
  final String partId;
  final SvgPartInfo? partInfo;
  final List<AnimationTrack> tracks;
  final _InspectorPalette palette;
  final ColorScheme cs;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final notifier = ref.read(editorProvider.notifier);
    final name = partInfo?.displayName ?? partId;
    return Container(
      margin: const EdgeInsets.only(bottom: 6),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
      decoration: BoxDecoration(
        color: palette.rowBg,
        borderRadius: BorderRadius.circular(4),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(
                Icons.polyline_outlined,
                size: 14,
                color: palette.labelMuted,
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  name,
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              PopupMenuButton<AnimationPreset>(
                tooltip: 'Add animation for this part',
                onSelected: (p) => notifier.addAnimation(
                  layer.id,
                  p,
                  targetSvgElementId: partId,
                  name: '$name · ${p.label}',
                ),
                itemBuilder: (_) => [
                  for (final p in AnimationPreset.values)
                    if (p != AnimationPreset.none)
                      PopupMenuItem(value: p, child: Text(p.label)),
                ],
                child: Icon(Icons.add, size: 16, color: cs.primary),
              ),
            ],
          ),
          Padding(
            padding: const EdgeInsets.only(top: 2, left: 2),
            child: Text(
              'id="$partId"',
              style: TextStyle(fontSize: 10, color: palette.labelFaint),
            ),
          ),
        ],
      ),
    );
  }
}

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
        PopupMenuButton<AnimationPreset>(
          tooltip: 'Add animation',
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
                Text('Add animation', style: TextStyle(fontSize: 12)),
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
    final notifier = ref.read(editorProvider.notifier);
    final cs = Theme.of(context).colorScheme;
    final palette = _InspectorPalette(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Material(
        color: cs.surfaceContainerHigh,
        borderRadius: BorderRadius.circular(4),
        child: Padding(
          padding: const EdgeInsets.all(8),
          child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _TextField(
                      label: 'Name',
                      value: track.name,
                      onChanged: (v) => notifier.updateAnimation(
                        layerId,
                        track.id,
                        (t) => t.copyWith(name: v),
                      ),
                    ),
                    if (track.targetSvgElementId != null)
                      Padding(
                        padding: const EdgeInsets.only(top: 2),
                        child: Text(
                          'Targets part: ${track.targetSvgElementId}',
                          style: TextStyle(
                            fontSize: 10,
                            color: palette.labelFaint,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              IconButton(
                tooltip: 'Delete',
                iconSize: 16,
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints(maxWidth: 24, maxHeight: 24),
                onPressed: () => notifier.deleteAnimation(layerId, track.id),
                icon: const Icon(Icons.delete_outline),
              ),
            ],
          ),
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: DropdownButtonFormField<AnimationPreset>(
              isDense: true,
              decoration: _denseDecoration('Preset'),
              initialValue: track.preset,
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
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
                  (t) => t.copyWith(preset: v),
                );
              },
            ),
          ),
          Row(
            children: [
              Expanded(
                child: _NumberField(
                  label: 'Start (ms)',
                  value: track.startTimeMs.toDouble(),
                  onChanged: (v) => notifier.updateAnimation(
                    layerId,
                    track.id,
                    (t) => t.copyWith(startTimeMs: v.toInt()),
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
                    (t) => t.copyWith(durationMs: v.toInt()),
                  ),
                ),
              ),
            ],
          ),
          if (track.preset == AnimationPreset.translate) ...[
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
          ],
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
          Row(
            children: [
              Expanded(
                child: CheckboxListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  controlAffinity: ListTileControlAffinity.leading,
                  title: const Text('Loop', style: TextStyle(fontSize: 12)),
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
                  title: const Text('Auto', style: TextStyle(fontSize: 12)),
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
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    fontSize: 12,
                    color: cs.onSurface,
                  ),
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
                  child: Text('${a.preset.label} · ${a.name}'),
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
