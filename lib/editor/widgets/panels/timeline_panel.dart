import 'dart:async';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../models/animation_model.dart';
import '../../../models/layer_model.dart';
import '../../../state/editor_state.dart';

/// A CapCut-style horizontal timeline shown at the bottom of the editor.
/// - Left: per-layer label column (scrollable vertically).
/// - Right: time-ruler + animation bars, draggable to change start time,
///   with a right-edge handle to change duration. A playhead animates
///   during preview mode.
///
/// Animations belonging to the same layer that overlap in time are
/// placed on separate sub-rows so bars never visually stack on top of
/// each other. Non-overlapping animations share a sub-row.
class TimelinePanel extends ConsumerStatefulWidget {
  const TimelinePanel({super.key});

  @override
  ConsumerState<TimelinePanel> createState() => _TimelinePanelState();
}

class _TimelinePanelState extends ConsumerState<TimelinePanel> {
  static const double _labelColWidth = 160;
  static const double _baseRowHeight = 36;
  static const double _subRowHeight = 30;
  static const double _rulerHeight = 26;

  /// Pixels per ms. Default lets 6s fit in ~720px.
  double _pxPerMs = 0.12;
  double? _pinchBasePxPerMs;

  Timer? _playheadTimer;
  DateTime? _playheadStart;
  int _playheadMs = 0;

  final ScrollController _hScroll = ScrollController();
  final ScrollController _labelsVScroll = ScrollController();
  final ScrollController _tracksVScroll = ScrollController();
  bool _syncingVerticalScroll = false;

  bool _previewMode = false;

  @override
  void initState() {
    super.initState();
    _labelsVScroll.addListener(_syncLabelsToTracks);
    _tracksVScroll.addListener(_syncTracksToLabels);
  }

  @override
  void dispose() {
    _playheadTimer?.cancel();
    _hScroll.dispose();
    _labelsVScroll
      ..removeListener(_syncLabelsToTracks)
      ..dispose();
    _tracksVScroll
      ..removeListener(_syncTracksToLabels)
      ..dispose();
    super.dispose();
  }

  void _syncLabelsToTracks() {
    _syncVerticalScroll(from: _labelsVScroll, to: _tracksVScroll);
  }

  void _syncTracksToLabels() {
    _syncVerticalScroll(from: _tracksVScroll, to: _labelsVScroll);
  }

  void _syncVerticalScroll({
    required ScrollController from,
    required ScrollController to,
  }) {
    if (_syncingVerticalScroll || !from.hasClients || !to.hasClients) {
      return;
    }
    final target = from.offset.clamp(
      to.position.minScrollExtent,
      to.position.maxScrollExtent,
    );
    if ((to.offset - target).abs() < 0.5) return;
    _syncingVerticalScroll = true;
    to.jumpTo(target);
    _syncingVerticalScroll = false;
  }

  void _jumpVerticalBy(double delta) {
    if (!_tracksVScroll.hasClients) return;
    final pos = _tracksVScroll.position;
    _tracksVScroll.jumpTo(
      (pos.pixels + delta).clamp(pos.minScrollExtent, pos.maxScrollExtent),
    );
  }

  void _startPlayhead() {
    _playheadStart = DateTime.now();
    _playheadMs = 0;
    _playheadTimer?.cancel();
    _playheadTimer = Timer.periodic(const Duration(milliseconds: 33), (_) {
      if (!mounted) return;
      setState(() {
        _playheadMs = DateTime.now().difference(_playheadStart!).inMilliseconds;
      });
    });
  }

  void _stopPlayhead() {
    _playheadTimer?.cancel();
    _playheadTimer = null;
    _playheadStart = null;
    _playheadMs = 0;
  }

  /// Groups the animations of a single layer into sub-rows such that bars
  /// on the same sub-row never overlap in time. Uses a greedy algorithm:
  /// sort by start time, assign each animation to the first sub-row whose
  /// last end-time is <= the new start-time, otherwise open a new row.
  List<List<AnimationTrack>> _rowsFor(LayerModel layer) {
    final sorted = [...layer.animations]
      ..sort((a, b) => a.startTimeMs.compareTo(b.startTimeMs));
    final rows = <List<AnimationTrack>>[];
    for (final a in sorted) {
      var placed = false;
      for (final row in rows) {
        if (row.last.endTimeMs <= a.startTimeMs) {
          row.add(a);
          placed = true;
          break;
        }
      }
      if (!placed) rows.add([a]);
    }
    if (rows.isEmpty) rows.add(const []);
    return rows;
  }

  double _rowHeightFor(List<List<AnimationTrack>> subRows) {
    if (subRows.length <= 1) return _baseRowHeight;
    return 8 + subRows.length * _subRowHeight;
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(editorProvider);
    final layers = state.scene.layers.reversed.toList();
    final cs = Theme.of(context).colorScheme;

    if (_previewMode != state.previewMode) {
      _previewMode = state.previewMode;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (state.previewMode) {
          _startPlayhead();
        } else {
          setState(_stopPlayhead);
        }
      });
    }

    final perLayerRows = [for (final l in layers) _rowsFor(l)];
    final layerHeights = [for (final r in perLayerRows) _rowHeightFor(r)];
    final rowTops = _rowTops(layerHeights);
    final totalRowsHeight = layerHeights.fold<double>(0, (a, b) => a + b) + 20;

    var totalMs = 4000;
    for (final l in state.scene.layers) {
      for (final a in l.animations) {
        final e = a.endTimeMs;
        if (e > totalMs) totalMs = e;
      }
    }
    totalMs = ((totalMs / 1000).ceil()) * 1000;
    final totalWidth = totalMs * _pxPerMs;

    return Container(
      decoration: BoxDecoration(
        color: cs.surfaceContainer,
        border: Border(top: BorderSide(color: cs.outlineVariant)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _buildHeader(totalMs),
          Expanded(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _buildLabelsColumn(layers, layerHeights, cs),
                Container(width: 1, color: cs.outlineVariant),
                Expanded(
                  child: Listener(
                    onPointerSignal: (signal) {
                      if (signal is PointerScrollEvent) {
                        final zoomMod =
                            HardwareKeyboard.instance.isControlPressed ||
                            HardwareKeyboard.instance.isMetaPressed;
                        if (zoomMod) {
                          final f = signal.scrollDelta.dy > 0 ? 0.9 : 1.1;
                          setState(() {
                            _pxPerMs = (_pxPerMs * f).clamp(0.02, 2.0);
                          });
                        }
                      }
                    },
                    onPointerPanZoomStart: (_) {
                      _pinchBasePxPerMs = _pxPerMs;
                    },
                    onPointerPanZoomUpdate: (e) {
                      if (e.scale != 1.0) {
                        final base = _pinchBasePxPerMs ?? _pxPerMs;
                        setState(() {
                          _pxPerMs = (base * e.scale).clamp(0.02, 2.0);
                        });
                      }
                      final dx = e.panDelta.dx;
                      final dy = e.panDelta.dy;
                      if (dx != 0 && _hScroll.hasClients) {
                        final pos = _hScroll.position;
                        _hScroll.jumpTo(
                          (pos.pixels - dx).clamp(
                            pos.minScrollExtent,
                            pos.maxScrollExtent,
                          ),
                        );
                      }
                      if (dy != 0) {
                        _jumpVerticalBy(-dy);
                      }
                    },
                    onPointerPanZoomEnd: (_) {
                      _pinchBasePxPerMs = null;
                    },
                    child: Scrollbar(
                      controller: _hScroll,
                      thumbVisibility: true,
                      child: SingleChildScrollView(
                        controller: _hScroll,
                        scrollDirection: Axis.horizontal,
                        child: SizedBox(
                          width: totalWidth,
                          child: Column(
                            children: [
                              _buildRuler(totalMs, totalWidth, cs),
                              Expanded(
                                child: Scrollbar(
                                  controller: _tracksVScroll,
                                  thumbVisibility: true,
                                  notificationPredicate: (n) => n.depth == 1,
                                  child: SingleChildScrollView(
                                    controller: _tracksVScroll,
                                    scrollDirection: Axis.vertical,
                                    child: SizedBox(
                                      width: totalWidth,
                                      height: totalRowsHeight,
                                      child: Stack(
                                        children: [
                                          CustomPaint(
                                            size: Size(
                                              totalWidth,
                                              totalRowsHeight,
                                            ),
                                            painter: _GridPainter(
                                              pxPerMs: _pxPerMs,
                                              totalMs: totalMs,
                                              rowTops: rowTops,
                                              color: cs.outlineVariant
                                                  .withValues(alpha: 0.35),
                                            ),
                                          ),
                                          for (
                                            var i = 0;
                                            i < layers.length;
                                            i++
                                          )
                                            ..._buildBars(
                                              context,
                                              layers[i],
                                              perLayerRows[i],
                                              rowTops[i],
                                              cs,
                                            ),
                                          if (state.previewMode)
                                            Positioned(
                                              left: _playheadMs * _pxPerMs,
                                              top: 0,
                                              bottom: 0,
                                              child: Container(
                                                width: 2,
                                                color: const Color(0xFFEC4545),
                                              ),
                                            ),
                                        ],
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ],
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

  List<double> _rowTops(List<double> rowHeights) {
    final tops = <double>[];
    var y = 0.0;
    for (final h in rowHeights) {
      tops.add(y);
      y += h;
    }
    return tops;
  }

  Widget _buildHeader(int totalMs) {
    final cs = Theme.of(context).colorScheme;
    return Container(
      height: 28,
      padding: const EdgeInsets.symmetric(horizontal: 8),
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: cs.outlineVariant)),
      ),
      child: Row(
        children: [
          Icon(Icons.timeline, size: 14, color: cs.onSurface),
          const SizedBox(width: 6),
          Text(
            'Timeline',
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w600,
              color: cs.onSurface,
            ),
          ),
          const SizedBox(width: 12),
          Text(
            '${(totalMs / 1000).toStringAsFixed(1)}s',
            style: TextStyle(
              fontSize: 11,
              color: cs.onSurface.withValues(alpha: 0.55),
            ),
          ),
          const SizedBox(width: 12),
          Tooltip(
            message:
                'Pinch on trackpad or Ctrl/⌘+scroll over the timeline to zoom',
            child: Icon(
              Icons.touch_app_outlined,
              size: 12,
              color: cs.onSurface.withValues(alpha: 0.4),
            ),
          ),
          const Spacer(),
          IconButton(
            tooltip: 'Zoom out timeline',
            iconSize: 14,
            visualDensity: VisualDensity.compact,
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints(minWidth: 22, minHeight: 22),
            onPressed: () {
              setState(() {
                _pxPerMs = (_pxPerMs * 0.8).clamp(0.02, 2.0);
              });
            },
            icon: const Icon(Icons.zoom_out),
          ),
          IconButton(
            tooltip: 'Zoom in timeline',
            iconSize: 14,
            visualDensity: VisualDensity.compact,
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints(minWidth: 22, minHeight: 22),
            onPressed: () {
              setState(() {
                _pxPerMs = (_pxPerMs * 1.25).clamp(0.02, 2.0);
              });
            },
            icon: const Icon(Icons.zoom_in),
          ),
        ],
      ),
    );
  }

  Widget _buildLabelsColumn(
    List<LayerModel> layers,
    List<double> layerHeights,
    ColorScheme cs,
  ) {
    return SizedBox(
      width: _labelColWidth,
      child: Column(
        children: [
          Container(
            height: _rulerHeight,
            padding: const EdgeInsets.symmetric(horizontal: 8),
            alignment: Alignment.centerLeft,
            decoration: BoxDecoration(
              color: cs.surfaceContainerHigh,
              border: Border(bottom: BorderSide(color: cs.outlineVariant)),
            ),
            child: Text(
              'Layers',
              style: TextStyle(fontSize: 11, color: cs.onSurface),
            ),
          ),
          Expanded(
            child: SingleChildScrollView(
              controller: _labelsVScroll,
              scrollDirection: Axis.vertical,
              child: Column(
                children: [
                  for (var i = 0; i < layers.length; i++)
                    Container(
                      height: layerHeights[i],
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        border: Border(
                          bottom: BorderSide(color: cs.outlineVariant),
                        ),
                      ),
                      alignment: Alignment.centerLeft,
                      child: Row(
                        children: [
                          Icon(
                            _iconFor(layers[i].type),
                            size: 14,
                            color: cs.onSurface.withValues(alpha: 0.7),
                          ),
                          const SizedBox(width: 6),
                          Expanded(
                            child: Text(
                              layers[i].name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 11,
                                color: cs.onSurface,
                              ),
                            ),
                          ),
                          if (layers[i].animations.isNotEmpty)
                            Text(
                              '${layers[i].animations.length}',
                              style: TextStyle(
                                fontSize: 10,
                                color: cs.primary,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                        ],
                      ),
                    ),
                  const SizedBox(height: 20),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildRuler(int totalMs, double totalWidth, ColorScheme cs) {
    return Container(
      height: _rulerHeight,
      decoration: BoxDecoration(
        color: cs.surfaceContainerHigh,
        border: Border(bottom: BorderSide(color: cs.outlineVariant)),
      ),
      child: CustomPaint(
        size: Size(totalWidth, _rulerHeight),
        painter: _RulerPainter(
          pxPerMs: _pxPerMs,
          totalMs: totalMs,
          tickColor: cs.outlineVariant,
          textColor: cs.onSurface.withValues(alpha: 0.7),
          fontFamily: Theme.of(context).textTheme.bodySmall?.fontFamily,
        ),
      ),
    );
  }

  List<Widget> _buildBars(
    BuildContext context,
    LayerModel layer,
    List<List<AnimationTrack>> subRows,
    double rowTop,
    ColorScheme cs,
  ) {
    final result = <Widget>[];
    final barH = subRows.length <= 1 ? _baseRowHeight - 10 : _subRowHeight - 6;
    final rowPad = subRows.length <= 1 ? 4.0 : 6.0;
    var animIndex = 0;
    for (var r = 0; r < subRows.length; r++) {
      final row = subRows[r];
      for (final a in row) {
        final left = a.startTimeMs * _pxPerMs;
        final width = (a.durationMs * _pxPerMs).clamp(16.0, double.infinity);
        final top =
            rowTop + rowPad + (subRows.length <= 1 ? 0 : r * _subRowHeight);
        result.add(
          Positioned(
            left: left,
            top: top,
            width: width,
            height: barH,
            child: _AnimationBar(
              layerId: layer.id,
              track: a,
              pxPerMs: _pxPerMs,
              color: _colorForPreset(animIndex),
            ),
          ),
        );
        animIndex++;
      }
    }
    return result;
  }

  Color _colorForPreset(int index) {
    const palette = [
      Color(0xFF3E8CFF),
      Color(0xFFFF8F3E),
      Color(0xFF3ECD79),
      Color(0xFFB060D1),
      Color(0xFFEC4545),
      Color(0xFFD1B000),
    ];
    return palette[index % palette.length];
  }

  IconData _iconFor(LayerType type) {
    switch (type) {
      case LayerType.image:
        return Icons.image_outlined;
      case LayerType.svg:
        return Icons.polyline_outlined;
      case LayerType.rectangle:
        return Icons.crop_square_outlined;
      case LayerType.text:
        return Icons.text_fields_outlined;
    }
  }
}

class _AnimationBar extends ConsumerStatefulWidget {
  const _AnimationBar({
    required this.layerId,
    required this.track,
    required this.pxPerMs,
    required this.color,
  });
  final String layerId;
  final AnimationTrack track;
  final double pxPerMs;
  final Color color;

  @override
  ConsumerState<_AnimationBar> createState() => _AnimationBarState();
}

class _AnimationBarState extends ConsumerState<_AnimationBar> {
  int? _startTimeAtDragStart;
  int? _durationAtDragStart;
  double _accDxMove = 0;
  double _accDxResize = 0;

  @override
  Widget build(BuildContext context) {
    final a = widget.track;

    return Tooltip(
      message:
          '${a.name}\n'
          '${a.preset.label} • ${a.durationMs}ms @ ${a.startTimeMs}ms',
      waitDuration: const Duration(milliseconds: 400),
      child: Stack(
        children: [
          Positioned.fill(
            child: MouseRegion(
              cursor: SystemMouseCursors.move,
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => ref
                    .read(editorProvider.notifier)
                    .selectLayer(widget.layerId),
                onPanStart: (_) {
                  ref.read(editorProvider.notifier).beginLiveEdit();
                  _startTimeAtDragStart = a.startTimeMs;
                  _accDxMove = 0;
                },
                onPanUpdate: (d) {
                  _accDxMove += d.delta.dx;
                  final ms = (_accDxMove / widget.pxPerMs).round();
                  final next = (_startTimeAtDragStart! + ms).clamp(0, 600000);
                  ref
                      .read(editorProvider.notifier)
                      .updateAnimation(
                        widget.layerId,
                        a.id,
                        (t) => t.copyWith(startTimeMs: next),
                        pushHistory: false,
                      );
                },
                onPanEnd: (_) {
                  _startTimeAtDragStart = null;
                },
                child: Container(
                  decoration: BoxDecoration(
                    color: widget.color.withValues(alpha: 0.65),
                    borderRadius: BorderRadius.circular(4),
                    border: Border.all(color: widget.color),
                  ),
                  child: Stack(
                    children: [
                      // Curved motion path visualization.
                      Positioned.fill(
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 4,
                            vertical: 3,
                          ),
                          child: CustomPaint(
                            painter: _CurvePainter(
                              preset: a.preset,
                              color: Colors.white.withValues(alpha: 0.35),
                            ),
                          ),
                        ),
                      ),
                      // Label.
                      Positioned.fill(
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 6),
                          child: Align(
                            alignment: Alignment.centerLeft,
                            child: Text(
                              '${a.name} (${a.preset.label})',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 10,
                                color: Colors.white,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
          Positioned(
            right: 0,
            top: 0,
            bottom: 0,
            width: 8,
            child: MouseRegion(
              cursor: SystemMouseCursors.resizeLeftRight,
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onPanStart: (_) {
                  ref.read(editorProvider.notifier).beginLiveEdit();
                  _durationAtDragStart = a.durationMs;
                  _accDxResize = 0;
                },
                onPanUpdate: (d) {
                  _accDxResize += d.delta.dx;
                  final ms = (_accDxResize / widget.pxPerMs).round();
                  final next = (_durationAtDragStart! + ms).clamp(50, 600000);
                  ref
                      .read(editorProvider.notifier)
                      .updateAnimation(
                        widget.layerId,
                        a.id,
                        (t) => t.copyWith(durationMs: next),
                        pushHistory: false,
                      );
                },
                onPanEnd: (_) => _durationAtDragStart = null,
                child: Container(
                  color: Colors.transparent,
                  alignment: Alignment.center,
                  child: Container(
                    width: 3,
                    margin: const EdgeInsets.symmetric(vertical: 4),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.8),
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Draws a small easing/motion curve inside a timeline animation bar.
/// The curve shape is derived from the [AnimationPreset] so each preset
/// shows a distinctive visual signature (rising curve for fadeIn,
/// oscillation for wiggle, bounce arc, etc.).
class _CurvePainter extends CustomPainter {
  const _CurvePainter({required this.preset, required this.color});
  final AnimationPreset preset;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5
      ..strokeCap = StrokeCap.round;

    final path = Path();
    const steps = 60;
    for (var i = 0; i <= steps; i++) {
      final t = i / steps;
      final x = t * size.width;
      final y = size.height - _eval(t) * size.height;
      if (i == 0) {
        path.moveTo(x, y);
      } else {
        path.lineTo(x, y);
      }
    }
    canvas.drawPath(path, paint);
  }

  /// Normalized 0→1 curve value for a given progress t (0..1).
  double _eval(double t) {
    switch (preset) {
      case AnimationPreset.none:
        return 0.5;
      case AnimationPreset.fadeIn:
        // Ease-out cubic rise.
        return 1 - (1 - t) * (1 - t) * (1 - t);
      case AnimationPreset.fadeOut:
        // Ease-in cubic fall.
        return 1 - t * t * t;
      case AnimationPreset.wiggle:
        return 0.5 + 0.45 * _sin(t * 3.14159 * 4);
      case AnimationPreset.bounce:
        return _sin(t * 3.14159).abs();
      case AnimationPreset.pulse:
        return 0.5 + 0.4 * _sin(t * 3.14159 * 2);
      case AnimationPreset.spin:
        return t;
      case AnimationPreset.slideUp:
        return 1 - (1 - t) * (1 - t);
      case AnimationPreset.slideDown:
        return 1 - (1 - t) * (1 - t);
      case AnimationPreset.translate:
        return _sin(t * 3.14159);
      case AnimationPreset.colorCycle:
        return (t * 3).remainder(1.0);
      case AnimationPreset.colorFlash:
        return 0.5 + 0.45 * _sin(t * 3.14159 * 2);
      case AnimationPreset.colorTween:
        return t;
    }
  }

  double _sin(double v) {
    // Approximate sine for painting (close enough for visual).
    // Use dart:math import from surrounding file.
    return _sinApprox(v);
  }

  static double _sinApprox(double x) {
    // Taylor series for small visual shapes; good enough at ±6π.
    x = x % (2 * 3.14159265);
    if (x > 3.14159265) x -= 2 * 3.14159265;
    final x2 = x * x;
    return x * (1 - x2 / 6 * (1 - x2 / 20 * (1 - x2 / 42)));
  }

  @override
  bool shouldRepaint(covariant _CurvePainter old) =>
      old.preset != preset || old.color != color;
}

class _RulerPainter extends CustomPainter {
  _RulerPainter({
    required this.pxPerMs,
    required this.totalMs,
    required this.tickColor,
    required this.textColor,
    this.fontFamily,
  });

  final double pxPerMs;
  final int totalMs;
  final Color tickColor;
  final Color textColor;
  final String? fontFamily;

  @override
  void paint(Canvas canvas, Size size) {
    final tickPaint = Paint()
      ..color = tickColor
      ..strokeWidth = 1;

    final intervalMs = _chooseInterval(pxPerMs);
    for (var ms = 0; ms <= totalMs; ms += intervalMs) {
      final x = ms * pxPerMs;
      canvas.drawLine(
        Offset(x, size.height - 6),
        Offset(x, size.height),
        tickPaint,
      );

      final tp = TextPainter(
        text: TextSpan(
          text: _fmt(ms),
          style: TextStyle(
            fontSize: 9,
            color: textColor,
            fontFamily: fontFamily,
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      tp.paint(canvas, Offset(x + 2, 4));
    }
  }

  int _chooseInterval(double ppm) {
    const target = 80.0;
    final rawMs = target / ppm;
    const snaps = [100, 200, 500, 1000, 2000, 5000, 10000, 30000];
    for (final s in snaps) {
      if (rawMs <= s) return s;
    }
    return 60000;
  }

  String _fmt(int ms) {
    if (ms < 1000) return '${ms}ms';
    final s = ms / 1000;
    return '${s.toStringAsFixed(s.truncate() == s ? 0 : 1)}s';
  }

  @override
  bool shouldRepaint(covariant _RulerPainter old) =>
      old.pxPerMs != pxPerMs || old.totalMs != totalMs;
}

class _GridPainter extends CustomPainter {
  _GridPainter({
    required this.pxPerMs,
    required this.totalMs,
    required this.rowTops,
    required this.color,
  });

  final double pxPerMs;
  final int totalMs;
  final List<double> rowTops;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = 1;
    for (var ms = 0; ms <= totalMs; ms += 1000) {
      final x = ms * pxPerMs;
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), paint);
    }
    for (final y in rowTops.skip(1)) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y), paint);
    }
  }

  @override
  bool shouldRepaint(covariant _GridPainter old) =>
      old.pxPerMs != pxPerMs ||
      old.totalMs != totalMs ||
      old.rowTops.length != rowTops.length;
}
