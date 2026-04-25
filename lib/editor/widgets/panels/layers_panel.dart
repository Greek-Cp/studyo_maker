import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:path/path.dart' as p;

import '../../../models/layer_model.dart';
import '../../../state/editor_state.dart';

class LayersPanel extends ConsumerWidget {
  const LayersPanel({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(editorProvider);
    final notifier = ref.read(editorProvider.notifier);
    // Display top layers first (front-most at top of list).
    final layers = state.scene.layers.reversed.toList();

    final cs = Theme.of(context).colorScheme;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _sectionHeader(
          context,
          title: 'Layers',
          trailing: PopupMenuButton<LayerType>(
            tooltip: 'Add layer',
            icon: const Icon(Icons.add, size: 18),
            onSelected: (t) {
              switch (t) {
                case LayerType.rectangle:
                  notifier.addRectangleLayer();
                  break;
                case LayerType.text:
                  notifier.addTextLayer();
                  break;
                case LayerType.image:
                case LayerType.svg:
                  break;
              }
            },
            itemBuilder: (context) => const [
              PopupMenuItem(
                value: LayerType.rectangle,
                child: Text('Rectangle'),
              ),
              PopupMenuItem(value: LayerType.text, child: Text('Text')),
            ],
          ),
        ),
        Expanded(
          child: layers.isEmpty
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Text(
                      'No layers yet.\nAdd one from the + menu or import an asset.',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: cs.onSurface.withValues(alpha: 0.55),
                        fontSize: 12,
                      ),
                    ),
                  ),
                )
              : ReorderableListView.builder(
                  itemCount: layers.length,
                  buildDefaultDragHandles: false,
                  proxyDecorator: (child, index, anim) {
                    return Material(
                      elevation: 6,
                      color: cs.surfaceContainerHighest,
                      child: child,
                    );
                  },
                  onReorder: (oldIdx, newIdx) {
                    // Our list shows top=front. Storage is bottom=front.
                    final len = layers.length;
                    final realOld = len - 1 - oldIdx;
                    var visualNewIdx = newIdx;
                    if (newIdx > oldIdx) visualNewIdx -= 1;
                    final realNew = len - 1 - visualNewIdx;
                    var destIdx = realNew;
                    if (realNew > realOld) destIdx += 1;
                    notifier.reorderLayer(realOld, destIdx);
                  },
                  itemBuilder: (context, i) {
                    final layer = layers[i];
                    final isSelected = state.isLayerSelected(layer.id);
                    return _LayerTile(
                      key: ValueKey(layer.id),
                      index: i,
                      layer: layer,
                      isSelected: isSelected,
                    );
                  },
                ),
        ),
      ],
    );
  }

  Widget _sectionHeader(
    BuildContext context, {
    required String title,
    Widget? trailing,
  }) {
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 10, 4, 10),
      decoration: BoxDecoration(
        border: Border(
          bottom: BorderSide(
            color: Theme.of(context).dividerColor.withValues(alpha: 0.5),
          ),
        ),
      ),
      child: Row(
        children: [
          Text(
            title,
            style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
          ),
          const Spacer(),
          ?trailing,
        ],
      ),
    );
  }
}

class _LayerTile extends ConsumerWidget {
  const _LayerTile({
    super.key,
    required this.index,
    required this.layer,
    required this.isSelected,
  });

  final int index;
  final LayerModel layer;
  final bool isSelected;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final notifier = ref.read(editorProvider.notifier);
    final state = ref.watch(editorProvider);
    final cs = Theme.of(context).colorScheme;

    final bg = isSelected
        ? cs.primary.withValues(alpha: 0.12)
        : Colors.transparent;
    final textColor = layer.visible
        ? cs.onSurface
        : cs.onSurface.withValues(alpha: 0.45);

    return Container(
      color: bg,
      child: InkWell(
        onTap: () {
          if (HardwareKeyboard.instance.isShiftPressed) {
            notifier.toggleLayerSelection(layer.id);
          } else {
            notifier.selectLayer(layer.id);
          }
        },
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
          child: Row(
            children: [
              ReorderableDragStartListener(
                index: index,
                child: MouseRegion(
                  cursor: SystemMouseCursors.grab,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 2),
                    child: Icon(
                      Icons.drag_indicator,
                      size: 16,
                      color: cs.onSurface.withValues(alpha: 0.45),
                    ),
                  ),
                ),
              ),
              _layerThumb(layer, state.projectRoot, textColor, cs),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  layer.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12,
                    color: textColor,
                    fontStyle: layer.locked ? FontStyle.italic : null,
                  ),
                ),
              ),
              _iconBtn(
                tip: layer.visible ? 'Hide' : 'Show',
                icon: layer.visible
                    ? Icons.visibility_outlined
                    : Icons.visibility_off_outlined,
                onPressed: () => notifier.updateLayer(
                  layer.id,
                  (l) => l.copyWith(visible: !l.visible),
                ),
              ),
              _iconBtn(
                tip: layer.locked ? 'Unlock' : 'Lock',
                icon: layer.locked
                    ? Icons.lock_outline
                    : Icons.lock_open_outlined,
                onPressed: () => notifier.updateLayer(
                  layer.id,
                  (l) => l.copyWith(locked: !l.locked),
                ),
              ),
              PopupMenuButton<String>(
                tooltip: 'More',
                padding: EdgeInsets.zero,
                iconSize: 14,
                onSelected: (v) {
                  if (v == 'duplicate') {
                    notifier.duplicateLayer(layer.id);
                  } else if (v == 'delete') {
                    notifier.deleteLayer(layer.id);
                  } else if (v == 'up') {
                    notifier.moveLayerUp(layer.id);
                  } else if (v == 'down') {
                    notifier.moveLayerDown(layer.id);
                  }
                },
                itemBuilder: (_) => const [
                  PopupMenuItem(value: 'duplicate', child: Text('Duplicate')),
                  PopupMenuItem(value: 'up', child: Text('Bring forward')),
                  PopupMenuItem(value: 'down', child: Text('Send backward')),
                  PopupMenuDivider(),
                  PopupMenuItem(value: 'delete', child: Text('Delete')),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _iconBtn({
    required String tip,
    required IconData icon,
    required VoidCallback onPressed,
  }) {
    return IconButton(
      tooltip: tip,
      iconSize: 14,
      visualDensity: VisualDensity.compact,
      padding: EdgeInsets.zero,
      constraints: const BoxConstraints(minWidth: 24, minHeight: 24),
      onPressed: onPressed,
      icon: Icon(icon),
    );
  }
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

Widget _layerThumb(
  LayerModel layer,
  String? projectRoot,
  Color fallbackColor,
  ColorScheme cs,
) {
  // For image / SVG layers with an asset path, show a tiny preview.
  if (layer.assetPath != null && projectRoot != null) {
    final absPath = p.join(projectRoot, layer.assetPath!);
    final file = File(absPath);
    if (file.existsSync()) {
      if (layer.type == LayerType.svg) {
        return ClipRRect(
          borderRadius: BorderRadius.circular(3),
          child: SizedBox(
            width: 20,
            height: 20,
            child: SvgPicture.file(file, fit: BoxFit.contain),
          ),
        );
      }
      if (layer.type == LayerType.image) {
        return ClipRRect(
          borderRadius: BorderRadius.circular(3),
          child: SizedBox(
            width: 20,
            height: 20,
            child: Image.file(file, fit: BoxFit.cover),
          ),
        );
      }
    }
  }
  // For rectangle layers, show a tiny color swatch.
  if (layer.type == LayerType.rectangle) {
    return Container(
      width: 16,
      height: 16,
      decoration: BoxDecoration(
        color: Color(layer.color),
        borderRadius: BorderRadius.circular(3),
        border: Border.all(color: cs.outlineVariant, width: 0.5),
      ),
    );
  }
  return Icon(_iconFor(layer.type), size: 16, color: fallbackColor);
}
