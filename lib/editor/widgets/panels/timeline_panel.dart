import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../models/animation_model.dart';
import '../../../models/layer_model.dart';
import '../../../models/timeline_engine.dart';
import '../../../state/editor_state.dart';

class TimelinePanel extends ConsumerStatefulWidget {
  const TimelinePanel({super.key});

  @override
  ConsumerState<TimelinePanel> createState() => _TimelinePanelState();
}

enum _TimelineRowKind { layer, property }

class _TimelineRow {
  const _TimelineRow.layer({
    required this.layer,
    required this.height,
    required this.expanded,
  }) : kind = _TimelineRowKind.layer,
       track = null,
       depth = 0;

  const _TimelineRow.property({
    required this.layer,
    required this.track,
    required this.height,
  }) : kind = _TimelineRowKind.property,
       depth = 1,
       expanded = false;

  final _TimelineRowKind kind;
  final LayerModel layer;
  final AnimationTrack? track;
  final double height;
  final int depth;
  final bool expanded;
}

class _TimelinePanelState extends ConsumerState<TimelinePanel> {
  static const _labelWidth = 292.0;
  static const _sceneTabHeight = 34.0;
  static const _toolbarHeight = 34.0;
  static const _layerRowHeight = 34.0;
  static const _propertyRowHeight = 34.0;
  static const _minFrameWidth = 4.0;
  static const _maxFrameWidth = 28.0;

  double _pxPerFrame = 8.0;
  double? _pinchBasePxPerFrame;
  DateTime? _playStartTime;
  int _playStartFrame = 0;
  Timer? _playTimer;
  double? _pinchAnchorLocalX;

  final _hScroll = ScrollController();
  final _labelScroll = ScrollController();
  final _trackScroll = ScrollController();
  final _collapsedLayerIds = <String>{};
  bool _syncingVerticalScroll = false;
  bool _wasPlaying = false;

  @override
  void initState() {
    super.initState();
    _labelScroll.addListener(_syncLabelsToTracks);
    _trackScroll.addListener(_syncTracksToLabels);
  }

  @override
  void dispose() {
    _playTimer?.cancel();
    _hScroll.dispose();
    _labelScroll
      ..removeListener(_syncLabelsToTracks)
      ..dispose();
    _trackScroll
      ..removeListener(_syncTracksToLabels)
      ..dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(editorProvider);
    final scene = state.scene;
    final cs = Theme.of(context).colorScheme;
    final rows = _buildRows(state.scene.layers.reversed.toList());
    final rowTops = _rowTops(rows);
    final totalRowsHeight =
        rows.fold<double>(0, (sum, row) => sum + row.height) + 18;
    final totalFrames = math.max(1, scene.totalFrames);
    final timelineWidth = math.max(totalFrames * _pxPerFrame, 720.0);

    if (_wasPlaying != state.previewMode) {
      _wasPlaying = state.previewMode;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        if (state.previewMode) {
          _startPlayback(state.currentFrame);
        } else {
          _stopTimer();
        }
      });
    }

    return DecoratedBox(
      decoration: BoxDecoration(
        color: const Color(0xFF10181C),
        border: Border(top: BorderSide(color: cs.outlineVariant)),
      ),
      child: Column(
        children: [
          _SceneTab(sceneName: scene.name),
          SizedBox(
            height: _toolbarHeight,
            child: Row(
              children: [
                SizedBox(
                  width: _labelWidth,
                  child: _TimelineToolbar(
                    frame: state.currentFrame,
                    fps: scene.fps,
                    isPlaying: state.previewMode,
                    autoKey: state.autoKeyframe,
                    loop: state.loopPlayback,
                    onStart: () =>
                        ref.read(editorProvider.notifier).goToStart(),
                    onEnd: () => ref.read(editorProvider.notifier).goToEnd(),
                    onPlayPause: () => ref
                        .read(editorProvider.notifier)
                        .setPlaybackRunning(!state.previewMode),
                    onStop: () =>
                        ref.read(editorProvider.notifier).stopPlayback(),
                    onToggleAutoKey: () =>
                        ref.read(editorProvider.notifier).toggleAutoKeyframe(),
                    onToggleLoop: () =>
                        ref.read(editorProvider.notifier).toggleLoopPlayback(),
                  ),
                ),
                Expanded(
                  child: Listener(
                    onPointerSignal: _handleZoomSignal,
                    onPointerPanZoomStart: (_) {
                      _pinchBasePxPerFrame = _pxPerFrame;
                      _pinchAnchorLocalX = null;
                    },
                    onPointerPanZoomUpdate: (event) {
                      if (event.scale != 1) {
                        final base = _pinchBasePxPerFrame ?? _pxPerFrame;
                        _pinchAnchorLocalX ??= event.localPosition.dx;
                        _setTimelineZoom(
                          base * event.scale,
                          localX: _pinchAnchorLocalX!,
                        );
                      }
                    },
                    onPointerPanZoomEnd: (_) {
                      _pinchBasePxPerFrame = null;
                      _pinchAnchorLocalX = null;
                    },
                    child: Scrollbar(
                      controller: _hScroll,
                      thumbVisibility: true,
                      child: SingleChildScrollView(
                        controller: _hScroll,
                        scrollDirection: Axis.horizontal,
                        child: SizedBox(
                          width: timelineWidth,
                          child: _RulerStrip(
                            fps: scene.fps,
                            totalFrames: totalFrames,
                            pxPerFrame: _pxPerFrame,
                            currentFrame: state.currentFrame,
                            onSeek: _seekFromLocalX,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: Row(
              children: [
                SizedBox(width: _labelWidth, child: _labels(rows, cs)),
                Container(width: 1, color: const Color(0xFF263238)),
                Expanded(
                  child: Listener(
                    onPointerSignal: _handleZoomSignal,
                    onPointerPanZoomStart: (_) {
                      _pinchBasePxPerFrame = _pxPerFrame;
                      _pinchAnchorLocalX = null;
                    },
                    onPointerPanZoomUpdate: (event) {
                      if (event.scale != 1) {
                        final base = _pinchBasePxPerFrame ?? _pxPerFrame;
                        _pinchAnchorLocalX ??= event.localPosition.dx;
                        _setTimelineZoom(
                          base * event.scale,
                          localX: _pinchAnchorLocalX!,
                        );
                      }
                    },
                    onPointerPanZoomEnd: (_) {
                      _pinchBasePxPerFrame = null;
                      _pinchAnchorLocalX = null;
                    },
                    child: Scrollbar(
                      controller: _hScroll,
                      thumbVisibility: true,
                      child: SingleChildScrollView(
                        controller: _hScroll,
                        scrollDirection: Axis.horizontal,
                        child: SizedBox(
                          width: timelineWidth,
                          child: _tracks(
                            state: state,
                            rows: rows,
                            rowTops: rowTops,
                            totalRowsHeight: totalRowsHeight,
                            totalFrames: totalFrames,
                            width: timelineWidth,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  List<_TimelineRow> _buildRows(List<LayerModel> layers) {
    final rows = <_TimelineRow>[];
    for (final layer in layers) {
      final expanded = !_collapsedLayerIds.contains(layer.id);
      rows.add(
        _TimelineRow.layer(
          layer: layer,
          height: _layerRowHeight,
          expanded: expanded,
        ),
      );
      if (!expanded) continue;
      final tracks =
          layer.animations.where((track) => track.property != null).toList()
            ..sort((a, b) {
              final partCompare = (a.targetSvgElementId ?? '').compareTo(
                b.targetSvgElementId ?? '',
              );
              if (partCompare != 0) return partCompare;
              return _propertyOrder(
                a.property,
              ).compareTo(_propertyOrder(b.property));
            });
      for (final track in tracks) {
        rows.add(
          _TimelineRow.property(
            layer: layer,
            track: track,
            height: _propertyRowHeight,
          ),
        );
      }
    }
    return rows;
  }

  int _propertyOrder(SvgPartAnimationProperty? property) {
    return switch (property) {
      SvgPartAnimationProperty.position => 0,
      SvgPartAnimationProperty.scale => 1,
      SvgPartAnimationProperty.rotation => 2,
      SvgPartAnimationProperty.opacity => 3,
      SvgPartAnimationProperty.anchor => 4,
      SvgPartAnimationProperty.translateX => 5,
      SvgPartAnimationProperty.translateY => 6,
      SvgPartAnimationProperty.scaleX => 7,
      SvgPartAnimationProperty.scaleY => 8,
      null => 99,
    };
  }

  List<double> _rowTops(List<_TimelineRow> rows) {
    final result = <double>[];
    var y = 0.0;
    for (final row in rows) {
      result.add(y);
      y += row.height;
    }
    return result;
  }

  Widget _labels(List<_TimelineRow> rows, ColorScheme cs) {
    return SingleChildScrollView(
      controller: _labelScroll,
      child: Column(
        children: [
          for (final row in rows) _labelRow(row, cs),
          const SizedBox(height: 18),
        ],
      ),
    );
  }

  Widget _labelRow(_TimelineRow row, ColorScheme cs) {
    final state = ref.watch(editorProvider);
    final track = row.track;
    final isLayer = row.kind == _TimelineRowKind.layer;
    final selectedLayer = state.isLayerSelected(row.layer.id);
    final selectedTrack =
        track != null && state.selectedAnimationId == track.id;
    final active = selectedTrack || (isLayer && selectedLayer);
    final indent = isLayer ? 12.0 : 46.0;
    final value = track == null
        ? null
        : TimelineEngine.layerPropertyValue(
            state.scene,
            row.layer,
            track.property!,
            state.currentFrame,
            targetSvgElementId: track.targetSvgElementId,
          );

    return InkWell(
      onTap: () => _activateRow(row),
      child: Container(
        height: row.height,
        margin: const EdgeInsets.only(left: 6, right: 6, bottom: 3),
        padding: EdgeInsets.only(left: indent, right: 8),
        decoration: BoxDecoration(
          color: active
              ? const Color(0xFF415064)
              : isLayer
              ? const Color(0xFF25323B)
              : const Color(0xFF202B33),
          borderRadius: BorderRadius.circular(6),
          border: active ? Border.all(color: const Color(0xFFB8C4CC)) : null,
        ),
        child: Row(
          children: [
            if (isLayer)
              SizedBox(
                width: 22,
                child: IconButton(
                  tooltip: row.expanded ? 'Collapse' : 'Expand',
                  iconSize: 16,
                  visualDensity: VisualDensity.compact,
                  padding: EdgeInsets.zero,
                  onPressed: () => _toggleLayer(row.layer.id),
                  icon: Icon(
                    row.expanded
                        ? Icons.keyboard_arrow_down
                        : Icons.keyboard_arrow_right,
                    color: const Color(0xFFA8B5BE),
                  ),
                ),
              )
            else
              const SizedBox(width: 22),
            Icon(
              isLayer ? _iconForLayer(row.layer.type) : _iconForProperty(track),
              size: 15,
              color: active ? Colors.white : const Color(0xFF9EADB7),
            ),
            const SizedBox(width: 7),
            Expanded(
              child: Text(
                isLayer ? row.layer.name : _trackLabel(track!),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: isLayer ? 12 : 11,
                  fontWeight: isLayer ? FontWeight.w700 : FontWeight.w500,
                  color: active ? Colors.white : const Color(0xFFB5C1CA),
                ),
              ),
            ),
            if (value != null) ...[
              const SizedBox(width: 6),
              Text(
                _formatValue(track!.property!, value),
                style: const TextStyle(
                  fontSize: 10.5,
                  color: Color(0xFFD7DEE4),
                  fontFeatures: [FontFeature.tabularFigures()],
                ),
              ),
            ],
            if (track != null) ...[
              const SizedBox(width: 8),
              _KeyDiamond(
                active: TimelineEngine.hasKeyframeAtFrame(
                  track,
                  state.currentFrame,
                  state.scene.fps,
                ),
                selected: selectedTrack,
                onTap: () => _toggleKeyframe(row.layer, track),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _tracks({
    required EditorState state,
    required List<_TimelineRow> rows,
    required List<double> rowTops,
    required double totalRowsHeight,
    required int totalFrames,
    required double width,
  }) {
    return Scrollbar(
      controller: _trackScroll,
      thumbVisibility: true,
      child: SingleChildScrollView(
        controller: _trackScroll,
        child: SizedBox(
          width: width,
          height: totalRowsHeight,
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              Positioned.fill(
                child: GestureDetector(
                  behavior: HitTestBehavior.translucent,
                  onTapDown: (details) =>
                      _seekFromLocalX(details.localPosition.dx),
                  onHorizontalDragStart: (details) =>
                      _seekFromLocalX(details.localPosition.dx),
                  onHorizontalDragUpdate: (details) =>
                      _seekFromLocalX(details.localPosition.dx),
                  child: CustomPaint(
                    painter: _TimelineGridPainter(
                      fps: state.scene.fps,
                      totalFrames: totalFrames,
                      pxPerFrame: _pxPerFrame,
                      rowTops: rowTops,
                    ),
                  ),
                ),
              ),
              for (var i = 0; i < rows.length; i++)
                ..._rowTrackWidgets(state, rows[i], rowTops[i], width),
              Positioned(
                left: state.currentFrame * _pxPerFrame,
                top: 0,
                bottom: 0,
                child: IgnorePointer(
                  child: Container(
                    width: 2,
                    decoration: BoxDecoration(
                      color: const Color(0xFFD46A00),
                      boxShadow: [
                        BoxShadow(
                          color: const Color(0xFFD46A00).withValues(alpha: 0.4),
                          blurRadius: 10,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  List<Widget> _rowTrackWidgets(
    EditorState state,
    _TimelineRow row,
    double top,
    double width,
  ) {
    final widgets = <Widget>[
      Positioned(
        left: 0,
        top: top,
        width: width,
        height: row.height,
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: row.kind == _TimelineRowKind.layer
                ? const Color(0xFF10181C)
                : const Color(0xFF0D1418),
            border: const Border(
              bottom: BorderSide(color: Color(0xFF1D2A30), width: 1),
            ),
          ),
        ),
      ),
    ];

    if (row.kind == _TimelineRowKind.layer) {
      final start = row.layer.startFrame.clamp(0, state.scene.totalFrames);
      final end = row.layer.endFrame.clamp(start + 1, state.scene.totalFrames);
      widgets.add(
        Positioned(
          left: start * _pxPerFrame,
          top: top + 6,
          width: math.max(18, (end - start) * _pxPerFrame),
          height: row.height - 12,
          child: _LayerDurationBar(
            layer: row.layer,
            startFrame: start,
            endFrame: end,
            totalFrames: state.scene.totalFrames,
            pxPerFrame: _pxPerFrame,
            selected: state.isLayerSelected(row.layer.id),
            onTap: () =>
                ref.read(editorProvider.notifier).selectLayer(row.layer.id),
            onDragStart: () {
              final notifier = ref.read(editorProvider.notifier);
              notifier.selectLayer(row.layer.id);
              notifier.beginLiveEdit();
            },
            onRangeChanged: (range) {
              ref
                  .read(editorProvider.notifier)
                  .updateLayer(
                    row.layer.id,
                    (layer) => layer.copyWith(
                      startFrame: range.start,
                      endFrame: range.end,
                    ),
                    pushHistory: false,
                  );
            },
          ),
        ),
      );
      return widgets;
    }

    final track = row.track!;
    final selectedTrack = state.selectedAnimationId == track.id;
    final startFrame = TimelineEngine.trackStartFrame(track, state.scene.fps);
    final durationFrames = TimelineEngine.trackDurationFrames(
      track,
      state.scene.fps,
    );
    final frames = [...track.keyframes]
      ..sort((a, b) => a.timeMs.compareTo(b.timeMs));
    final minTrackDurationFrames = math.max(
      1,
      frames.fold<int>(
        1,
        (maxFrame, keyframe) => math.max(
          maxFrame,
          TimelineEngine.keyframeFrame(keyframe, state.scene.fps),
        ),
      ),
    );
    widgets.add(
      Positioned(
        left: startFrame * _pxPerFrame,
        top: top + row.height / 2 - 9,
        width: math.max(16, durationFrames * _pxPerFrame),
        height: 18,
        child: _TrackDurationBar(
          selected: selectedTrack,
          startFrame: startFrame,
          endFrame: startFrame + durationFrames,
          totalFrames: state.scene.totalFrames,
          minDurationFrames: minTrackDurationFrames,
          pxPerFrame: _pxPerFrame,
          onTap: () => _activateRow(row),
          onDragStart: () {
            final notifier = ref.read(editorProvider.notifier);
            _activateRow(row);
            notifier.beginLiveEdit();
          },
          onRangeChanged: (range) {
            final duration = math.max(1, range.end - range.start);
            ref
                .read(editorProvider.notifier)
                .updateAnimation(
                  row.layer.id,
                  track.id,
                  (track) => track.copyWith(
                    startTimeMs: TimelineEngine.frameToMs(
                      range.start,
                      state.scene.fps,
                    ),
                    durationMs: TimelineEngine.frameToMs(
                      duration,
                      state.scene.fps,
                    ),
                  ),
                  pushHistory: false,
                );
          },
        ),
      ),
    );

    for (var i = 0; i < frames.length; i++) {
      final keyframe = frames[i];
      final globalFrame = TimelineEngine.keyframeGlobalFrame(
        track,
        keyframe,
        state.scene.fps,
      );
      widgets.add(
        Positioned(
          left: globalFrame * _pxPerFrame - 13,
          top: top + row.height / 2 - 13,
          width: 26,
          height: 26,
          child: _DraggableKeyframe(
            selected: selectedTrack && state.selectedKeyframeIndex == i,
            hovered:
                state.hoveredKeyframeTrackId == track.id &&
                state.hoveredKeyframeIndex == i,
            onTap: () => _selectKeyframe(row.layer, track, i),
            onHover: (hovered) {
              final notifier = ref.read(editorProvider.notifier);
              if (hovered) {
                notifier.hoverKeyframe(animationId: track.id, index: i);
              } else {
                notifier.clearKeyframeHover();
              }
            },
            onDragStart: () {
              final notifier = ref.read(editorProvider.notifier);
              _selectKeyframe(row.layer, track, i);
              notifier.beginLiveEdit();
            },
            onDragUpdate: (deltaDx) {
              final deltaFrames = (deltaDx / _pxPerFrame).round();
              ref
                  .read(editorProvider.notifier)
                  .moveKeyframe(
                    layerId: row.layer.id,
                    trackId: track.id,
                    keyframeIndex: i,
                    globalFrame: globalFrame + deltaFrames,
                    pushHistory: false,
                  );
            },
          ),
        ),
      );
    }
    return widgets;
  }

  void _selectKeyframe(LayerModel layer, AnimationTrack track, int index) {
    final notifier = ref.read(editorProvider.notifier);
    notifier.selectLayer(layer.id);
    notifier.selectKeyframe(animationId: track.id, index: index);
    final partId = track.targetSvgElementId;
    if (partId != null) {
      notifier.highlightSvgPart(
        layerId: layer.id,
        partId: partId,
        source: SvgPartHighlightSource.timeline,
        animationId: track.id,
      );
    }
  }

  void _activateRow(_TimelineRow row) {
    final notifier = ref.read(editorProvider.notifier);
    notifier.selectLayer(row.layer.id);
    final track = row.track;
    if (track == null) {
      notifier.clearSelectedKeyframe();
      notifier.clearSvgPartHighlight();
      return;
    }
    notifier.selectAnimation(track.id);
    final partId = track.targetSvgElementId;
    if (partId == null) {
      notifier.clearSvgPartHighlight(clearSelectedAnimation: false);
    } else {
      notifier.highlightSvgPart(
        layerId: row.layer.id,
        partId: partId,
        source: SvgPartHighlightSource.timeline,
        animationId: track.id,
      );
    }
  }

  void _toggleKeyframe(LayerModel layer, AnimationTrack track) {
    final state = ref.read(editorProvider);
    final value = TimelineEngine.layerPropertyValue(
      state.scene,
      layer,
      track.property!,
      state.currentFrame,
      targetSvgElementId: track.targetSvgElementId,
    );
    ref
        .read(editorProvider.notifier)
        .togglePropertyKeyframeAtCurrentFrame(
          layerId: layer.id,
          property: track.property!,
          targetSvgElementId: track.targetSvgElementId,
          value: value.x,
          valueY: value.y,
        );
  }

  void _toggleLayer(String layerId) {
    setState(() {
      if (!_collapsedLayerIds.add(layerId)) {
        _collapsedLayerIds.remove(layerId);
      }
    });
  }

  void _seekFromLocalX(double x) {
    final frame = (x / _pxPerFrame).round();
    ref.read(editorProvider.notifier).setCurrentFrame(frame);
  }

  void _startPlayback(int startFrame) {
    _playStartFrame = startFrame;
    _playStartTime = DateTime.now();
    _playTimer?.cancel();
    _playTimer = Timer.periodic(const Duration(milliseconds: 16), (_) {
      if (!mounted) return;
      final state = ref.read(editorProvider);
      if (!state.previewMode) return;
      final elapsedMs = DateTime.now()
          .difference(_playStartTime!)
          .inMilliseconds;
      final elapsedFrames = (elapsedMs * state.scene.fps / 1000).floor();
      var next = _playStartFrame + elapsedFrames;
      if (next > state.scene.totalFrames) {
        if (state.loopPlayback) {
          next = next % math.max(1, state.scene.totalFrames);
        } else {
          ref
              .read(editorProvider.notifier)
              .setCurrentFrame(state.scene.totalFrames);
          ref.read(editorProvider.notifier).setPlaybackRunning(false);
          return;
        }
      }
      ref.read(editorProvider.notifier).setCurrentFrame(next);
    });
  }

  void _stopTimer() {
    _playTimer?.cancel();
    _playTimer = null;
    _playStartTime = null;
  }

  void _syncLabelsToTracks() {
    _syncVerticalScroll(from: _labelScroll, to: _trackScroll);
  }

  void _syncTracksToLabels() {
    _syncVerticalScroll(from: _trackScroll, to: _labelScroll);
  }

  void _syncVerticalScroll({
    required ScrollController from,
    required ScrollController to,
  }) {
    if (_syncingVerticalScroll || !from.hasClients || !to.hasClients) return;
    final target = from.offset.clamp(
      to.position.minScrollExtent,
      to.position.maxScrollExtent,
    );
    if ((target - to.offset).abs() < 0.5) return;
    _syncingVerticalScroll = true;
    to.jumpTo(target);
    _syncingVerticalScroll = false;
  }

  void _handleZoomSignal(PointerSignalEvent signal) {
    if (signal is! PointerScrollEvent) return;
    final zoomMod =
        HardwareKeyboard.instance.isControlPressed ||
        HardwareKeyboard.instance.isMetaPressed;
    if (!zoomMod) return;
    final factor = signal.scrollDelta.dy > 0 ? 0.9 : 1.1;
    _setTimelineZoom(_pxPerFrame * factor, localX: signal.localPosition.dx);
  }

  void _setTimelineZoom(double value, {required double localX}) {
    final oldPx = _pxPerFrame;
    final nextPx = value.clamp(_minFrameWidth, _maxFrameWidth).toDouble();
    if ((nextPx - oldPx).abs() < 0.001) return;
    final scrollOffset = _hScroll.hasClients ? _hScroll.offset : 0.0;
    final anchorFrame = (scrollOffset + localX) / oldPx;
    setState(() {
      _pxPerFrame = nextPx;
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_hScroll.hasClients) return;
      final nextOffset = (anchorFrame * nextPx - localX).clamp(
        _hScroll.position.minScrollExtent,
        _hScroll.position.maxScrollExtent,
      );
      _hScroll.jumpTo(nextOffset);
    });
  }

  IconData _iconForLayer(LayerType type) {
    return switch (type) {
      LayerType.image => Icons.image_outlined,
      LayerType.svg => Icons.polyline_outlined,
      LayerType.rectangle => Icons.crop_square_outlined,
      LayerType.text => Icons.text_fields_outlined,
    };
  }

  IconData _iconForProperty(AnimationTrack? track) {
    return switch (track?.property) {
      SvgPartAnimationProperty.position => Icons.open_with,
      SvgPartAnimationProperty.scale => Icons.aspect_ratio,
      SvgPartAnimationProperty.rotation => Icons.rotate_right,
      SvgPartAnimationProperty.opacity => Icons.opacity,
      SvgPartAnimationProperty.anchor => Icons.center_focus_strong,
      _ => Icons.diamond_outlined,
    };
  }

  String _trackLabel(AnimationTrack track) {
    final partId = track.targetSvgElementId;
    final property = track.property?.label ?? track.name;
    return partId == null ? property : '$partId · $property';
  }

  String _formatValue(
    SvgPartAnimationProperty property,
    TimelinePropertyValue value,
  ) {
    switch (property) {
      case SvgPartAnimationProperty.position:
      case SvgPartAnimationProperty.anchor:
        return 'X ${value.x.toStringAsFixed(1)}   Y ${(value.y ?? 0).toStringAsFixed(1)}';
      case SvgPartAnimationProperty.scale:
        return '${(value.x * 100).toStringAsFixed(0)}%   ${((value.y ?? value.x) * 100).toStringAsFixed(0)}%';
      case SvgPartAnimationProperty.rotation:
        return '${value.x.toStringAsFixed(1)}°';
      case SvgPartAnimationProperty.opacity:
        return '${(value.x * 100).toStringAsFixed(0)}%';
      case SvgPartAnimationProperty.translateX:
      case SvgPartAnimationProperty.translateY:
      case SvgPartAnimationProperty.scaleX:
      case SvgPartAnimationProperty.scaleY:
        return value.x.toStringAsFixed(1);
    }
  }
}

class _SceneTab extends StatelessWidget {
  const _SceneTab({required this.sceneName});

  final String sceneName;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: _TimelinePanelState._sceneTabHeight,
      child: Row(
        children: [
          Container(
            width: _TimelinePanelState._labelWidth - 36,
            height: 34,
            padding: const EdgeInsets.symmetric(horizontal: 14),
            decoration: const BoxDecoration(
              color: Color(0xFF152024),
              borderRadius: BorderRadius.only(
                topRight: Radius.circular(14),
                bottomRight: Radius.circular(14),
              ),
            ),
            child: Row(
              children: [
                const Icon(Icons.grid_4x4, color: Color(0xFFE7EDF2), size: 18),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    sceneName,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: Color(0xFFE7EDF2),
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _TimelineToolbar extends StatelessWidget {
  const _TimelineToolbar({
    required this.frame,
    required this.fps,
    required this.isPlaying,
    required this.autoKey,
    required this.loop,
    required this.onStart,
    required this.onEnd,
    required this.onPlayPause,
    required this.onStop,
    required this.onToggleAutoKey,
    required this.onToggleLoop,
  });

  final int frame;
  final int fps;
  final bool isPlaying;
  final bool autoKey;
  final bool loop;
  final VoidCallback onStart;
  final VoidCallback onEnd;
  final VoidCallback onPlayPause;
  final VoidCallback onStop;
  final VoidCallback onToggleAutoKey;
  final VoidCallback onToggleLoop;

  @override
  Widget build(BuildContext context) {
    final seconds = frame / (fps <= 0 ? 30 : fps);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8),
      decoration: const BoxDecoration(
        border: Border(bottom: BorderSide(color: Color(0xFF243139))),
      ),
      child: Row(
        children: [
          Text(
            '${seconds.toStringAsFixed(1)}s ${frame}f',
            style: const TextStyle(
              fontSize: 12,
              color: Color(0xFFE6EDF2),
              fontFeatures: [FontFeature.tabularFigures()],
            ),
          ),
          const Spacer(),
          _ToolButton(icon: Icons.first_page, onPressed: onStart),
          _ToolButton(
            icon: isPlaying ? Icons.pause : Icons.play_arrow,
            selected: isPlaying,
            onPressed: onPlayPause,
          ),
          _ToolButton(icon: Icons.stop, onPressed: onStop),
          _ToolButton(icon: Icons.last_page, onPressed: onEnd),
          _ToolButton(
            icon: Icons.sync,
            selected: loop,
            onPressed: onToggleLoop,
          ),
          _ToolButton(
            icon: Icons.key,
            selected: autoKey,
            onPressed: onToggleAutoKey,
          ),
        ],
      ),
    );
  }
}

class _ToolButton extends StatelessWidget {
  const _ToolButton({
    required this.icon,
    required this.onPressed,
    this.selected = false,
  });

  final IconData icon;
  final VoidCallback onPressed;
  final bool selected;

  @override
  Widget build(BuildContext context) {
    return IconButton(
      iconSize: 15,
      visualDensity: VisualDensity.compact,
      padding: EdgeInsets.zero,
      constraints: const BoxConstraints(minWidth: 25, minHeight: 25),
      style: IconButton.styleFrom(
        foregroundColor: selected ? const Color(0xFF00C7B1) : Colors.white,
      ),
      onPressed: onPressed,
      icon: Icon(icon),
    );
  }
}

class _RulerStrip extends StatelessWidget {
  const _RulerStrip({
    required this.fps,
    required this.totalFrames,
    required this.pxPerFrame,
    required this.currentFrame,
    required this.onSeek,
  });

  final int fps;
  final int totalFrames;
  final double pxPerFrame;
  final int currentFrame;
  final ValueChanged<double> onSeek;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTapDown: (details) => onSeek(details.localPosition.dx),
      onHorizontalDragStart: (details) => onSeek(details.localPosition.dx),
      onHorizontalDragUpdate: (details) => onSeek(details.localPosition.dx),
      child: CustomPaint(
        painter: _RulerPainter(
          fps: fps,
          totalFrames: totalFrames,
          pxPerFrame: pxPerFrame,
          currentFrame: currentFrame,
        ),
      ),
    );
  }
}

typedef _FrameRange = ({int start, int end});

enum _FrameRangeDragMode { move, trimStart, trimEnd }

class _LayerDurationBar extends StatelessWidget {
  const _LayerDurationBar({
    required this.layer,
    required this.startFrame,
    required this.endFrame,
    required this.totalFrames,
    required this.pxPerFrame,
    required this.selected,
    required this.onTap,
    required this.onDragStart,
    required this.onRangeChanged,
  });

  final LayerModel layer;
  final int startFrame;
  final int endFrame;
  final int totalFrames;
  final double pxPerFrame;
  final bool selected;
  final VoidCallback onTap;
  final VoidCallback onDragStart;
  final ValueChanged<_FrameRange> onRangeChanged;

  @override
  Widget build(BuildContext context) {
    return _FrameRangeBar(
      startFrame: startFrame,
      endFrame: endFrame,
      totalFrames: totalFrames,
      minDurationFrames: 1,
      pxPerFrame: pxPerFrame,
      selected: selected,
      compact: false,
      onTap: onTap,
      onDragStart: onDragStart,
      onRangeChanged: onRangeChanged,
      color: const Color(0xFF05BFA7),
      borderColor: selected ? Colors.white : const Color(0xFF13D8C0),
    );
  }
}

class _TrackDurationBar extends StatelessWidget {
  const _TrackDurationBar({
    required this.selected,
    required this.startFrame,
    required this.endFrame,
    required this.totalFrames,
    required this.minDurationFrames,
    required this.pxPerFrame,
    required this.onTap,
    required this.onDragStart,
    required this.onRangeChanged,
  });

  final bool selected;
  final int startFrame;
  final int endFrame;
  final int totalFrames;
  final int minDurationFrames;
  final double pxPerFrame;
  final VoidCallback onTap;
  final VoidCallback onDragStart;
  final ValueChanged<_FrameRange> onRangeChanged;

  @override
  Widget build(BuildContext context) {
    return _FrameRangeBar(
      startFrame: startFrame,
      endFrame: endFrame,
      totalFrames: totalFrames,
      minDurationFrames: minDurationFrames,
      pxPerFrame: pxPerFrame,
      selected: selected,
      compact: true,
      onTap: onTap,
      onDragStart: onDragStart,
      onRangeChanged: onRangeChanged,
      color: selected ? const Color(0xFF00C7B1) : const Color(0xFF46606A),
      borderColor: selected ? const Color(0xFF8FFCEF) : const Color(0xFF69818A),
    );
  }
}

class _FrameRangeBar extends StatefulWidget {
  const _FrameRangeBar({
    required this.startFrame,
    required this.endFrame,
    required this.totalFrames,
    required this.minDurationFrames,
    required this.pxPerFrame,
    required this.selected,
    required this.compact,
    required this.onTap,
    required this.onDragStart,
    required this.onRangeChanged,
    required this.color,
    required this.borderColor,
  });

  final int startFrame;
  final int endFrame;
  final int totalFrames;
  final int minDurationFrames;
  final double pxPerFrame;
  final bool selected;
  final bool compact;
  final VoidCallback onTap;
  final VoidCallback onDragStart;
  final ValueChanged<_FrameRange> onRangeChanged;
  final Color color;
  final Color borderColor;

  @override
  State<_FrameRangeBar> createState() => _FrameRangeBarState();
}

class _FrameRangeBarState extends State<_FrameRangeBar> {
  _FrameRangeDragMode? _mode;
  double _dragDx = 0;
  int _initialStart = 0;
  int _initialEnd = 1;

  @override
  Widget build(BuildContext context) {
    final handleColor = Colors.white.withValues(alpha: 0.88);
    final body = widget.compact
        ? Center(
            child: Container(
              height: widget.selected ? 5 : 4,
              decoration: BoxDecoration(
                color: widget.color,
                borderRadius: BorderRadius.circular(4),
                border: Border.all(
                  color: widget.selected
                      ? widget.borderColor
                      : widget.borderColor.withValues(alpha: 0.55),
                  width: widget.selected ? 1.2 : 1,
                ),
              ),
            ),
          )
        : DecoratedBox(
            decoration: BoxDecoration(
              color: widget.color,
              borderRadius: BorderRadius.circular(4),
              border: Border.all(
                color: widget.borderColor,
                width: widget.selected ? 2 : 1,
              ),
            ),
          );

    return Stack(
      clipBehavior: Clip.none,
      children: [
        Positioned.fill(
          child: MouseRegion(
            cursor: SystemMouseCursors.grab,
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: widget.onTap,
              onPanStart: (_) => _begin(_FrameRangeDragMode.move),
              onPanUpdate: (details) => _update(details.delta.dx),
              child: body,
            ),
          ),
        ),
        Positioned(
          left: -4,
          top: 0,
          bottom: 0,
          width: 18,
          child: _RangeHandle(
            alignment: Alignment.centerLeft,
            color: handleColor,
            onPanStart: () => _begin(_FrameRangeDragMode.trimStart),
            onPanUpdate: _update,
          ),
        ),
        Positioned(
          right: -4,
          top: 0,
          bottom: 0,
          width: 18,
          child: _RangeHandle(
            alignment: Alignment.centerRight,
            color: handleColor,
            onPanStart: () => _begin(_FrameRangeDragMode.trimEnd),
            onPanUpdate: _update,
          ),
        ),
      ],
    );
  }

  void _begin(_FrameRangeDragMode mode) {
    _mode = mode;
    _dragDx = 0;
    _initialStart = widget.startFrame;
    _initialEnd = widget.endFrame;
    widget.onDragStart();
  }

  void _update(double dx) {
    final mode = _mode;
    if (mode == null) return;
    _dragDx += dx;
    final deltaFrames = (_dragDx / widget.pxPerFrame).round();
    final minDuration = math.max(1, widget.minDurationFrames);
    final duration = math.max(minDuration, _initialEnd - _initialStart);
    var start = _initialStart;
    var end = _initialEnd;

    switch (mode) {
      case _FrameRangeDragMode.move:
        start = (_initialStart + deltaFrames).clamp(
          0,
          math.max(0, widget.totalFrames - duration),
        );
        end = start + duration;
        break;
      case _FrameRangeDragMode.trimStart:
        start = (_initialStart + deltaFrames).clamp(
          0,
          math.max(0, _initialEnd - minDuration),
        );
        end = _initialEnd;
        break;
      case _FrameRangeDragMode.trimEnd:
        start = _initialStart;
        end = (_initialEnd + deltaFrames).clamp(
          _initialStart + minDuration,
          math.max(_initialStart + minDuration, widget.totalFrames),
        );
        break;
    }

    widget.onRangeChanged((start: start, end: end));
  }
}

class _RangeHandle extends StatelessWidget {
  const _RangeHandle({
    required this.alignment,
    required this.color,
    required this.onPanStart,
    required this.onPanUpdate,
  });

  final Alignment alignment;
  final Color color;
  final VoidCallback onPanStart;
  final ValueChanged<double> onPanUpdate;

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      cursor: SystemMouseCursors.resizeLeftRight,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onPanStart: (_) => onPanStart(),
        onPanUpdate: (details) => onPanUpdate(details.delta.dx),
        child: Align(
          alignment: alignment,
          child: Container(
            width: 4,
            height: 16,
            decoration: BoxDecoration(
              color: color,
              borderRadius: BorderRadius.circular(2),
            ),
          ),
        ),
      ),
    );
  }
}

class _KeyDiamond extends StatelessWidget {
  const _KeyDiamond({
    required this.active,
    required this.selected,
    required this.onTap,
  });

  final bool active;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: SizedBox(
        width: 24,
        height: 24,
        child: Center(
          child: Transform.rotate(
            angle: math.pi / 4,
            child: Container(
              width: 13,
              height: 13,
              decoration: BoxDecoration(
                color: active
                    ? const Color(0xFF00C7B1)
                    : selected
                    ? const Color(0x3340EEDB)
                    : Colors.transparent,
                border: Border.all(
                  color: active
                      ? const Color(0xFF00E5CF)
                      : const Color(0xFF8EA0AA),
                  width: 1.2,
                ),
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _DraggableKeyframe extends StatefulWidget {
  const _DraggableKeyframe({
    required this.selected,
    required this.hovered,
    required this.onTap,
    required this.onHover,
    required this.onDragStart,
    required this.onDragUpdate,
  });

  final bool selected;
  final bool hovered;
  final VoidCallback onTap;
  final ValueChanged<bool> onHover;
  final VoidCallback onDragStart;
  final ValueChanged<double> onDragUpdate;

  @override
  State<_DraggableKeyframe> createState() => _DraggableKeyframeState();
}

class _DraggableKeyframeState extends State<_DraggableKeyframe> {
  double _dragDx = 0;

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      cursor: SystemMouseCursors.resizeLeftRight,
      onEnter: (_) => widget.onHover(true),
      onExit: (_) => widget.onHover(false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onTap,
        onPanStart: (_) {
          _dragDx = 0;
          widget.onDragStart();
        },
        onPanUpdate: (details) {
          _dragDx += details.delta.dx;
          widget.onDragUpdate(_dragDx);
        },
        child: Center(
          child: Transform.rotate(
            angle: math.pi / 4,
            child: Container(
              width: widget.selected ? 12 : 10,
              height: widget.selected ? 12 : 10,
              decoration: BoxDecoration(
                color: widget.selected
                    ? Colors.white
                    : widget.hovered
                    ? const Color(0xFFE8F7FF)
                    : const Color(0xFFB8C4CC),
                border: Border.all(
                  color: widget.selected
                      ? const Color(0xFF00C7B1)
                      : const Color(0xFF0D1418),
                  width: widget.selected ? 2 : 1.2,
                ),
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _RulerPainter extends CustomPainter {
  const _RulerPainter({
    required this.fps,
    required this.totalFrames,
    required this.pxPerFrame,
    required this.currentFrame,
  });

  final int fps;
  final int totalFrames;
  final double pxPerFrame;
  final int currentFrame;

  @override
  void paint(Canvas canvas, Size size) {
    final minorPaint = Paint()
      ..color = const Color(0xFF2C3A42)
      ..strokeWidth = 1;
    final majorPaint = Paint()
      ..color = const Color(0xFF53656E)
      ..strokeWidth = 1.2;
    final durationPaint = Paint()
      ..color = const Color(0xFF00C7B1)
      ..strokeWidth = 1.4;
    final textPaint = const TextStyle(color: Color(0xFF9FACB5), fontSize: 10);
    final step = _chooseFrameStep();
    for (var frame = 0; frame <= totalFrames; frame += step) {
      final x = frame * pxPerFrame;
      final major = frame % math.max(1, fps) == 0 || frame == 0;
      canvas.drawLine(
        Offset(x, major ? size.height - 18 : size.height - 10),
        Offset(x, size.height),
        major ? majorPaint : minorPaint,
      );
      if (major) {
        final label = frame == 0 ? '0' : '${(frame / fps).toStringAsFixed(0)}s';
        final tp = TextPainter(
          text: TextSpan(text: label, style: textPaint),
          textDirection: TextDirection.ltr,
        )..layout();
        tp.paint(canvas, Offset(x + 3, 4));
      }
    }
    final endX = totalFrames * pxPerFrame;
    canvas.drawLine(Offset(endX, 0), Offset(endX, size.height), durationPaint);
    final x = currentFrame * pxPerFrame;
    final badge = RRect.fromRectAndRadius(
      Rect.fromLTWH(x - 13, 2, 26, 22),
      const Radius.circular(6),
    );
    canvas.drawRRect(badge, Paint()..color = const Color(0xFFD46A00));
    final tp = TextPainter(
      text: TextSpan(
        text: '$currentFrame',
        style: const TextStyle(
          color: Colors.white,
          fontSize: 11,
          fontWeight: FontWeight.w700,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout(maxWidth: 24);
    tp.paint(canvas, Offset(x - tp.width / 2, 7));
  }

  int _chooseFrameStep() {
    final target = 76 / pxPerFrame;
    const steps = [1, 2, 5, 10, 15, 30, 60, 120];
    for (final step in steps) {
      if (target <= step) return step;
    }
    return 240;
  }

  @override
  bool shouldRepaint(covariant _RulerPainter old) {
    return old.fps != fps ||
        old.totalFrames != totalFrames ||
        old.pxPerFrame != pxPerFrame ||
        old.currentFrame != currentFrame;
  }
}

class _TimelineGridPainter extends CustomPainter {
  const _TimelineGridPainter({
    required this.fps,
    required this.totalFrames,
    required this.pxPerFrame,
    required this.rowTops,
  });

  final int fps;
  final int totalFrames;
  final double pxPerFrame;
  final List<double> rowTops;

  @override
  void paint(Canvas canvas, Size size) {
    final minorPaint = Paint()
      ..color = const Color(0xFF1A252B)
      ..strokeWidth = 1;
    final halfSecondPaint = Paint()
      ..color = const Color(0xFF2A3941)
      ..strokeWidth = 1;
    final secondPaint = Paint()
      ..color = const Color(0xFF52656F)
      ..strokeWidth = 1.1;
    final durationPaint = Paint()
      ..color = const Color(0xFF00C7B1).withValues(alpha: 0.85)
      ..strokeWidth = 1.4;
    final step = _chooseFrameStep();
    for (var frame = 0; frame <= totalFrames; frame += step) {
      final x = frame * pxPerFrame;
      final isSecond = frame % math.max(1, fps) == 0;
      final isHalfSecond = frame % math.max(1, fps ~/ 2) == 0;
      canvas.drawLine(
        Offset(x, 0),
        Offset(x, size.height),
        isSecond
            ? secondPaint
            : isHalfSecond
            ? halfSecondPaint
            : minorPaint,
      );
    }
    final endX = totalFrames * pxPerFrame;
    canvas.drawLine(Offset(endX, 0), Offset(endX, size.height), durationPaint);
    for (final top in rowTops.skip(1)) {
      canvas.drawLine(Offset(0, top), Offset(size.width, top), minorPaint);
    }
  }

  int _chooseFrameStep() {
    final target = 22 / pxPerFrame;
    const steps = [1, 2, 5, 10, 15, 30, 60, 120];
    for (final step in steps) {
      if (target <= step) return step;
    }
    return 240;
  }

  @override
  bool shouldRepaint(covariant _TimelineGridPainter old) {
    return old.fps != fps ||
        old.totalFrames != totalFrames ||
        old.pxPerFrame != pxPerFrame ||
        old.rowTops.length != rowTops.length;
  }
}
