import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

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

    return Container(
      height: 48,
      decoration: BoxDecoration(
        color: cs.surfaceContainer,
        border: Border(bottom: BorderSide(color: cs.outlineVariant)),
      ),
      padding: const EdgeInsets.symmetric(horizontal: 8),
      child: Row(
        children: [
          const SizedBox(width: 4),
          IconButton(
            tooltip: 'Back to home',
            onPressed: onBack,
            iconSize: 18,
            icon: const Icon(Icons.home_outlined),
          ),
          const SizedBox(width: 4),
          Icon(Icons.movie_creation_outlined, size: 18, color: cs.onSurface),
          const SizedBox(width: 6),
          Text(
            'Studyo Maker',
            style: TextStyle(
              fontWeight: FontWeight.w700,
              fontSize: 13,
              color: cs.onSurface,
            ),
          ),
          const SizedBox(width: 12),
          Flexible(
            child: Text(
              '${state.scene.name}${state.dirty ? ' •' : ''}',
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 12,
                color: cs.onSurface.withValues(alpha: 0.65),
              ),
            ),
          ),
          const SizedBox(width: 16),
          _toolBtn(
            context,
            icon: Icons.folder_open,
            label: 'Open',
            onPressed: onOpen,
          ),
          _toolBtn(
            context,
            icon: Icons.save_outlined,
            label: 'Save',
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
            child: Icon(Icons.arrow_drop_down, size: 18, color: cs.onSurface),
          ),
          const VerticalDivider(width: 16),
          _toolBtn(
            context,
            icon: Icons.undo,
            label: 'Undo',
            onPressed: notifier.canUndo ? () async => notifier.undo() : null,
          ),
          _toolBtn(
            context,
            icon: Icons.redo,
            label: 'Redo',
            onPressed: notifier.canRedo ? () async => notifier.redo() : null,
          ),
          const VerticalDivider(width: 16),
          _toolBtn(
            context,
            icon: state.previewMode
                ? Icons.stop_circle_outlined
                : Icons.play_arrow,
            label: state.previewMode ? 'Stop' : 'Play',
            onPressed: () async => notifier.togglePreview(),
          ),
          const Spacer(),
          IconButton(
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
            icon: Icons.code,
            label: 'Preview Code',
            onPressed: onPreviewCode,
          ),
          _toolBtn(
            context,
            icon: Icons.folder_special_outlined,
            label: state.projectRoot == null ? 'Choose project' : 'Project…',
            onPressed: onPickProjectFolder,
          ),
          const SizedBox(width: 4),
          FilledButton.icon(
            onPressed: state.projectRoot == null ? null : onExport,
            icon: const Icon(Icons.ios_share, size: 16),
            label: const Text('Export Dart'),
            style: FilledButton.styleFrom(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              textStyle: const TextStyle(fontSize: 12),
            ),
          ),
        ],
      ),
    );
  }

  Widget _toolBtn(
    BuildContext context, {
    required IconData icon,
    required String label,
    required Future<void> Function()? onPressed,
  }) {
    final cs = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 2),
      child: TextButton.icon(
        onPressed: onPressed == null ? null : () => onPressed(),
        icon: Icon(icon, size: 16),
        label: Text(label),
        style: TextButton.styleFrom(
          foregroundColor: cs.onSurface,
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
          textStyle: const TextStyle(fontSize: 12),
        ),
      ),
    );
  }
}
