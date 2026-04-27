import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../../../models/animation_model.dart';
import '../../../models/layer_model.dart';
import '../../../renderer/svg_bounds.dart';
import '../../../renderer/svg_parts.dart';
import '../../../renderer/svg_source_cache.dart';
import '../../../state/editor_state.dart';

/// Modal dialog that lets the user pick a specific SVG element to animate.
///
/// Layout: large SVG preview on the left, scrollable list of discovered
/// parts on the right. Hovering or clicking a part in the list highlights
/// it with a blue outline in the preview. Clicking directly on the SVG
/// finds the smallest enclosing bbox and selects that part in the list.
/// The bottom bar exposes an "Add animation" action that spawns a per-part
/// animation on the layer.
class SvgPartsDialog extends ConsumerStatefulWidget {
  const SvgPartsDialog({super.key, required this.layer});
  final LayerModel layer;

  static Future<void> show(BuildContext context, LayerModel layer) {
    return showDialog(
      context: context,
      builder: (_) => SvgPartsDialog(layer: layer),
    );
  }

  @override
  ConsumerState<SvgPartsDialog> createState() => _SvgPartsDialogState();
}

class _SvgPartsDialogState extends ConsumerState<SvgPartsDialog> {
  SvgPartsIndex? _index;
  SvgBoundsIndex? _bounds;
  String? _loadError;

  String? _selectedId;
  String? _hoverId;

  @override
  void initState() {
    super.initState();
    final state = ref.read(editorProvider);
    if (state.highlightedSvgLayerId == widget.layer.id) {
      _selectedId = state.highlightedSvgPartId;
    }
    _load();
  }

  @override
  void dispose() {
    ref.read(editorProvider.notifier).clearSvgPartHover();
    super.dispose();
  }

  Future<void> _load() async {
    final path = widget.layer.assetPath;
    if (path == null) return;
    final root = ref.read(editorProvider).projectRoot;
    try {
      final idx = await SvgSourceCache.instance.load(path, projectRoot: root);
      if (!mounted) return;
      if (idx == null) {
        setState(() => _loadError = 'Could not read SVG at "$path".');
        return;
      }
      final bounds = SvgBoundsIndex.fromSource(idx.source);
      if (!mounted) return;
      setState(() {
        _index = idx;
        _bounds = bounds;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _loadError = 'Failed to parse SVG: $e');
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final sz = MediaQuery.of(context).size;
    final w = (sz.width * 0.85).clamp(640.0, 1200.0);
    final h = (sz.height * 0.82).clamp(480.0, 900.0);

    return Dialog(
      child: SizedBox(
        width: w,
        height: h,
        child: Column(
          children: [
            _buildHeader(cs),
            const Divider(height: 1),
            Expanded(child: _buildBody(cs)),
            const Divider(height: 1),
            _buildFooter(cs),
          ],
        ),
      ),
    );
  }

  Widget _buildHeader(ColorScheme cs) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 8, 12),
      child: Row(
        children: [
          const Icon(Icons.polyline_outlined),
          const SizedBox(width: 8),
          Text(
            'SVG Parts · ${widget.layer.name}',
            style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 15),
          ),
          const Spacer(),
          IconButton(
            tooltip: 'Close',
            onPressed: () => Navigator.of(context).pop(),
            icon: const Icon(Icons.close),
          ),
        ],
      ),
    );
  }

  Widget _buildBody(ColorScheme cs) {
    if (_loadError != null) {
      return Padding(
        padding: const EdgeInsets.all(24),
        child: Center(
          child: Text(_loadError!, style: TextStyle(color: cs.error)),
        ),
      );
    }
    if (_index == null || _bounds == null) {
      return const Center(child: CircularProgressIndicator());
    }

    final idx = _index!;
    final bounds = _bounds!;

    return Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(
          flex: 3,
          child: _SvgPreview(
            source: idx.source,
            viewBox: bounds.viewBox,
            bounds: bounds.bounds,
            selectedId: _selectedId,
            hoverId: _hoverId,
            onPickPoint: (local) {
              final hit = _pick(local, bounds);
              if (hit != null) {
                _select(hit);
              }
            },
          ),
        ),
        Container(width: 1, color: cs.outlineVariant),
        Expanded(
          flex: 2,
          child: _PartsList(
            parts: idx.parts,
            bounds: bounds.bounds,
            selectedId: _selectedId,
            onHover: _hover,
            onSelect: _select,
          ),
        ),
      ],
    );
  }

  Widget _buildFooter(ColorScheme cs) {
    final idx = _index;
    final selectedPart = idx == null || _selectedId == null
        ? null
        : idx.parts.firstWhere(
            (p) => p.id == _selectedId,
            orElse: () => SvgPartInfo(
              id: _selectedId!,
              displayName: _selectedId!,
              elementType: '',
            ),
          );
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
      child: Row(
        children: [
          Expanded(
            child: Text(
              selectedPart == null
                  ? 'Click an element in the preview, or pick one from the list.'
                  : 'Selected: ${selectedPart.displayName} · '
                        '<${selectedPart.elementType}>  (id="${selectedPart.id}")',
              style: TextStyle(
                fontSize: 12,
                color: cs.onSurface.withValues(alpha: 0.75),
              ),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Close'),
          ),
          const SizedBox(width: 8),
          PopupMenuButton<SvgPartAnimationProperty>(
            enabled: selectedPart != null,
            tooltip: 'Add property animation for the selected part',
            onSelected: (property) {
              final part = selectedPart!;
              final pivot = _bounds?.bounds[part.id]?.center;
              ref
                  .read(editorProvider.notifier)
                  .addSvgPartAnimation(
                    layerId: widget.layer.id,
                    partId: part.id,
                    property: property,
                    name: '${part.displayName} · ${property.label}',
                    pivotX: pivot?.dx,
                    pivotY: pivot?.dy,
                  );
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  behavior: SnackBarBehavior.floating,
                  content: Text(
                    'Added ${property.label} track for "${part.displayName}"',
                  ),
                ),
              );
            },
            itemBuilder: (_) => [
              for (final property in EditorNotifier.editableAnimationProperties)
                PopupMenuItem(value: property, child: Text(property.label)),
            ],
            child: IgnorePointer(
              child: FilledButton.icon(
                onPressed: selectedPart == null ? null : () {},
                icon: const Icon(Icons.animation, size: 16),
                label: const Text('Add property track'),
              ),
            ),
          ),
        ],
      ),
    );
  }

  void _select(String id) {
    setState(() => _selectedId = id);
    ref
        .read(editorProvider.notifier)
        .highlightSvgPart(
          layerId: widget.layer.id,
          partId: id,
          source: SvgPartHighlightSource.svgPicker,
        );
  }

  void _hover(String? id) {
    setState(() => _hoverId = id);
    final notifier = ref.read(editorProvider.notifier);
    if (id == null) {
      notifier.clearSvgPartHover();
    } else {
      notifier.hoverSvgPart(layerId: widget.layer.id, partId: id);
    }
  }

  /// Finds the element whose bbox contains [localViewBoxPoint] with the
  /// smallest area (most specific match).
  String? _pick(Offset localViewBoxPoint, SvgBoundsIndex b) {
    String? bestId;
    double bestArea = double.infinity;
    for (final entry in b.bounds.entries) {
      if (entry.value.contains(localViewBoxPoint)) {
        final area = entry.value.width * entry.value.height;
        if (area > 0 && area < bestArea) {
          bestArea = area;
          bestId = entry.key;
        }
      }
    }
    return bestId;
  }
}

// ---------------- Preview ----------------

class _SvgPreview extends StatelessWidget {
  const _SvgPreview({
    required this.source,
    required this.viewBox,
    required this.bounds,
    required this.selectedId,
    required this.hoverId,
    required this.onPickPoint,
  });

  final String source;
  final Rect viewBox;
  final Map<String, Rect> bounds;
  final String? selectedId;
  final String? hoverId;
  final ValueChanged<Offset> onPickPoint;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return ColoredBox(
      color: cs.surface,
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Center(
          child: AspectRatio(
            aspectRatio: viewBox.width / viewBox.height,
            child: LayoutBuilder(
              builder: (context, constraints) {
                final scale = constraints.maxWidth / viewBox.width;
                Offset toView(Offset local) {
                  return Offset(
                    local.dx / scale + viewBox.left,
                    local.dy / scale + viewBox.top,
                  );
                }

                Rect toLocal(Rect r) {
                  return Rect.fromLTWH(
                    (r.left - viewBox.left) * scale,
                    (r.top - viewBox.top) * scale,
                    r.width * scale,
                    r.height * scale,
                  );
                }

                return DecoratedBox(
                  decoration: BoxDecoration(
                    color: Colors.white,
                    border: Border.all(color: cs.outlineVariant),
                  ),
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTapDown: (d) => onPickPoint(toView(d.localPosition)),
                    child: Stack(
                      children: [
                        Positioned.fill(
                          child: IgnorePointer(
                            child: SvgPicture.string(
                              source,
                              fit: BoxFit.contain,
                            ),
                          ),
                        ),
                        if (hoverId != null && bounds[hoverId] != null)
                          _boxOverlay(
                            toLocal(bounds[hoverId]!),
                            color: const Color(0xFFFFC300),
                            dashed: true,
                          ),
                        if (selectedId != null && bounds[selectedId] != null)
                          _boxOverlay(
                            toLocal(bounds[selectedId]!),
                            color: const Color(0xFF3E8CFF),
                          ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
        ),
      ),
    );
  }

  Widget _boxOverlay(Rect r, {required Color color, bool dashed = false}) {
    return Positioned(
      left: r.left - 2,
      top: r.top - 2,
      width: r.width + 4,
      height: r.height + 4,
      child: IgnorePointer(
        child: DecoratedBox(
          decoration: BoxDecoration(
            border: Border.all(
              color: color,
              width: 2,
              style: dashed ? BorderStyle.solid : BorderStyle.solid,
            ),
            color: color.withValues(alpha: dashed ? 0.06 : 0.12),
            borderRadius: BorderRadius.circular(3),
          ),
        ),
      ),
    );
  }
}

// ---------------- List ----------------

class _PartsList extends StatelessWidget {
  const _PartsList({
    required this.parts,
    required this.bounds,
    required this.selectedId,
    required this.onHover,
    required this.onSelect,
  });
  final List<SvgPartInfo> parts;
  final Map<String, Rect> bounds;
  final String? selectedId;
  final ValueChanged<String?> onHover;
  final ValueChanged<String> onSelect;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    if (parts.isEmpty) {
      return Padding(
        padding: const EdgeInsets.all(16),
        child: Text(
          'No element ids found in this SVG. Open it in an editor and give '
          'groups or paths an "id" attribute to animate them individually.',
          style: TextStyle(
            fontSize: 12,
            color: cs.onSurface.withValues(alpha: 0.7),
          ),
        ),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          height: 36,
          padding: const EdgeInsets.symmetric(horizontal: 12),
          alignment: Alignment.centerLeft,
          decoration: BoxDecoration(
            color: cs.surfaceContainerHigh,
            border: Border(bottom: BorderSide(color: cs.outlineVariant)),
          ),
          child: Text(
            '${parts.length} element${parts.length == 1 ? '' : 's'} with id',
            style: TextStyle(
              fontSize: 11,
              color: cs.onSurface.withValues(alpha: 0.75),
              fontWeight: FontWeight.w500,
            ),
          ),
        ),
        Expanded(
          child: ListView.builder(
            itemCount: parts.length,
            itemBuilder: (_, i) {
              final part = parts[i];
              final selected = part.id == selectedId;
              final hasBounds = bounds[part.id] != null;
              return MouseRegion(
                onEnter: (_) => onHover(part.id),
                onExit: (_) => onHover(null),
                child: InkWell(
                  onTap: () => onSelect(part.id),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 8,
                    ),
                    decoration: BoxDecoration(
                      color: selected
                          ? cs.primary.withValues(alpha: 0.14)
                          : null,
                      border: Border(
                        bottom: BorderSide(
                          color: cs.outlineVariant.withValues(alpha: 0.5),
                        ),
                        left: BorderSide(
                          color: selected ? cs.primary : Colors.transparent,
                          width: 3,
                        ),
                      ),
                    ),
                    child: Row(
                      children: [
                        if (part.fill != null)
                          Container(
                            width: 14,
                            height: 14,
                            margin: const EdgeInsets.only(right: 8),
                            decoration: BoxDecoration(
                              color: part.fill,
                              borderRadius: BorderRadius.circular(3),
                              border: Border.all(color: cs.outlineVariant),
                            ),
                          )
                        else
                          const SizedBox(width: 22),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                part.displayName,
                                style: const TextStyle(fontSize: 13),
                                overflow: TextOverflow.ellipsis,
                              ),
                              Text(
                                '<${part.elementType}>  ·  id="${part.id}"',
                                style: TextStyle(
                                  fontSize: 10,
                                  color: cs.onSurface.withValues(alpha: 0.55),
                                ),
                                overflow: TextOverflow.ellipsis,
                              ),
                            ],
                          ),
                        ),
                        if (!hasBounds)
                          Tooltip(
                            message:
                                'Geometry unresolved '
                                '(rare tag or missing data); hover highlight '
                                'unavailable.',
                            child: Icon(
                              Icons.help_outline,
                              size: 14,
                              color: cs.onSurface.withValues(alpha: 0.4),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              );
            },
          ),
        ),
      ],
    );
  }
}
