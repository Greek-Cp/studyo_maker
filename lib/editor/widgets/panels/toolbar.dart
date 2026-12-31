import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;

import '../../../state/editor_state.dart';
import '../../../state/theme_state.dart';

class EditorToolbar extends ConsumerWidget {
  const EditorToolbar({
    super.key,
    required this.onBack,
    required this.onOpen,
    required this.onSave,
    required this.onSaveAs,
    required this.onExport,
    required this.onPickProjectFolder,
    required this.onPreviewCode,
  });

  final Future<void> Function() onBack;
  final Future<void> Function() onOpen;
  final Future<void> Function() onSave;
  final Future<void> Function() onSaveAs;
  final Future<void> Function() onExport;
  final Future<void> Function() onPickProjectFolder;
  final Future<void> Function() onPreviewCode;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(editorProvider);
    final notifier = ref.read(editorProvider.notifier);
    final themeMode = ref.watch(themeProvider);
    final cs = Theme.of(context).colorScheme;
    final sceneLabel = '${state.scene.name}${state.dirty ? ' •' : ''}';
    final projectName = state.projectRoot == null
        ? 'Choose project'
        : p.basename(state.projectRoot!);

    return Container(
      height: 48,
      decoration: BoxDecoration(
        color: cs.surfaceContainer,
        border: Border(bottom: BorderSide(color: cs.outlineVariant)),
      ),
      padding: const EdgeInsets.symmetric(horizontal: 8),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final width = constraints.maxWidth;
          final compactSecondary = width < 1220;
          final compactFileActions = width < 980;
          final showBrandText = width >= 860;

          return Row(
            children: [
              const SizedBox(width: 4),
              IconButton(
                key: const Key('toolbar-home'),
                tooltip: 'Back to home',
                onPressed: onBack,
                iconSize: 18,
                icon: const Icon(Icons.home_outlined),
              ),
              const SizedBox(width: 4),
              Icon(Icons.movie_creation_outlined, size: 18, color: cs.onSurface),
              if (showBrandText) ...[
                const SizedBox(width: 8),
                Text(
                  'Studyo Maker',
                  style: TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: 13,
                    color: cs.onSurface,
                  ),
                ),
              ],
              const SizedBox(width: 12),
              ConstrainedBox(
                constraints: BoxConstraints(maxWidth: width < 980 ? 120 : 240),
                child: Tooltip(
                  message: sceneLabel,
                  child: Text(
                    sceneLabel,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 12,
                      color: cs.onSurface.withValues(alpha: 0.72),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 16),
              _toolBtn(
                context,
                icon: Icons.folder_open,
                label: 'Open',
                compact: compactFileActions,
                onPressed: onOpen,
              ),
              _toolBtn(
                context,
                icon: Icons.save_outlined,
                label: 'Save',
                compact: compactFileActions,
                onPressed: onSave,
              ),
              PopupMenuButton<String>(
                tooltip: 'More file actions',
                iconSize: 16,
                onSelected: (v) {
                  if (v == 'save_as') onSaveAs();
                },
                itemBuilder: (_) => const [
                  PopupMenuItem(value: 'save_as', child: Text('Save As…')),
                ],
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 2),
                  child: Icon(Icons.arrow_drop_down, size: 18, color: cs.onSurface),
                ),
              ),
              const VerticalDivider(width: 16, indent: 12, endIndent: 12),
              _toolBtn(
                context,
                icon: Icons.undo,
                label: 'Undo',
                compact: compactSecondary,
                onPressed: notifier.canUndo ? () async => notifier.undo() : null,
              ),
              _toolBtn(
                context,
                icon: Icons.redo,
                label: 'Redo',
                compact: compactSecondary,
                onPressed: notifier.canRedo ? () async => notifier.redo() : null,
              ),
              const VerticalDivider(width: 16, indent: 12, endIndent: 12),
              _toolBtn(
                context,
                buttonKey: const Key('toolbar-play'),
                icon: state.previewMode
                    ? Icons.stop_circle_outlined
                    : Icons.play_arrow,
                label: state.previewMode ? 'Stop' : 'Play',
                onPressed: () async => notifier.togglePreview(),
              ),
              const Spacer(),
              IconButton(
                key: const Key('toolbar-theme'),
                tooltip: themeMode == AppThemeMode.light
                    ? 'Switch to Carbon dark'
                    : 'Switch to light',
                onPressed: () => ref.read(themeProvider.notifier).toggle(),
                iconSize: 18,
                icon: Icon(
                  themeMode == AppThemeMode.light
                      ? Icons.dark_mode_outlined
                      : Icons.light_mode_outlined,
                ),
              ),
              _toolBtn(
                context,
                buttonKey: const Key('toolbar-preview-code'),
                icon: Icons.code,
                label: 'Preview Code',
                compact: compactSecondary,
                onPressed: onPreviewCode,
              ),
              _toolBtn(
                context,
                icon: Icons.folder_special_outlined,
                label: projectName,
                tooltip: state.projectRoot == null
                    ? 'Choose project folder'
                    : 'Project folder: $projectName',
                compact: compactSecondary,
                maxLabelWidth: 160,
                onPressed: onPickProjectFolder,
              ),
              const SizedBox(width: 8),
              FilledButton.icon(
                onPressed: state.projectRoot == null ? null : onExport,
                icon: const Icon(Icons.ios_share, size: 16),
                label: const Text('Export Dart'),
                style: FilledButton.styleFrom(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  textStyle: Theme.of(
                    context,
                  ).textTheme.labelLarge?.copyWith(fontSize: 12),
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _toolBtn(
    BuildContext context, {
    Key? buttonKey,
    required IconData icon,
    required String label,
    String? tooltip,
    bool compact = false,
    double? maxLabelWidth,
    required Future<void> Function()? onPressed,
  }) {
    final cs = Theme.of(context).colorScheme;
    if (compact) {
      return IconButton(
        key: buttonKey,
        tooltip: tooltip ?? label,
        onPressed: onPressed == null ? null : () => onPressed(),
        iconSize: 18,
        color: cs.onSurface,
        icon: Icon(icon),
      );
    }

    Widget labelWidget = Text(
      label,
      maxLines: 1,
      softWrap: false,
      overflow: TextOverflow.ellipsis,
    );
    if (maxLabelWidth != null) {
      labelWidget = ConstrainedBox(
        constraints: BoxConstraints(maxWidth: maxLabelWidth),
        child: labelWidget,
      );
    }

    final btn = TextButton.icon(
      key: buttonKey,
      onPressed: onPressed == null ? null : () => onPressed(),
      icon: Icon(icon, size: 16),
      label: labelWidget,
      style: TextButton.styleFrom(
        foregroundColor: cs.onSurface,
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
        textStyle: Theme.of(
          context,
        ).textTheme.labelLarge?.copyWith(fontSize: 12),
      ),
    );
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 2),
      child: tooltip == null ? btn : Tooltip(message: tooltip, child: btn),
    );
  }
}
