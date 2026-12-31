import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../models/scene_model.dart';
import '../../../renderer/scene_renderer.dart';
import '../../../services/export_service.dart';
import '../../../state/editor_state.dart';

/// Full-screen dialog that shows the generated Dart code (tabs per file)
/// side-by-side with a live runtime preview of the same scene.
class CodePreviewDialog extends ConsumerStatefulWidget {
  const CodePreviewDialog({super.key});

  static Future<void> show(BuildContext context) {
    return showDialog(
      context: context,
      barrierDismissible: true,
      builder: (_) => const CodePreviewDialog(),
    );
  }

  @override
  ConsumerState<CodePreviewDialog> createState() => _CodePreviewDialogState();
}

class _CodePreviewDialogState extends ConsumerState<CodePreviewDialog> {
  int _activeFileIndex = 0;
  bool _running = true;

  Map<String, String> _sources(SceneModel scene) =>
      const ExportService().previewSources(scene);

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(editorProvider);
    final scene = state.scene;
    final sources = _sources(scene);
    final filenames = sources.keys.toList();
    final safeIndex = _activeFileIndex.clamp(0, filenames.length - 1);
    final activeName = filenames[safeIndex];
    final activeCode = sources[activeName]!;
    final cs = Theme.of(context).colorScheme;

    return Dialog(
      insetPadding: const EdgeInsets.all(24),
      clipBehavior: Clip.antiAlias,
      child: SizedBox(
        width: 1100,
        height: 720,
        child: Column(
          children: [
            Container(
              height: 48,
              padding: const EdgeInsets.symmetric(horizontal: 12),
              decoration: BoxDecoration(
                color: cs.surfaceContainerHigh,
                border:
                    Border(bottom: BorderSide(color: cs.outlineVariant)),
              ),
              child: Row(
                children: [
                  const Icon(Icons.code, size: 18),
                  const SizedBox(width: 8),
                  const Text(
                    'Generated Code Preview',
                    style: TextStyle(
                      fontWeight: FontWeight.w700,
                      fontSize: 14,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      'Scene: ${scene.widgetClassName}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 12,
                        color: cs.onSurface.withValues(alpha: 0.6),
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  IconButton(
                    tooltip: 'Close',
                    onPressed: () => Navigator.of(context).pop(),
                    icon: const Icon(Icons.close),
                  ),
                ],
              ),
            ),
            Expanded(
              child: Row(
                children: [
                  // Code column.
                  Expanded(
                    flex: 5,
                    child: Column(
                      children: [
                        _buildFileTabs(filenames, cs),
                        Expanded(
                          child: _CodeView(
                            filename: activeName,
                            code: activeCode,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Container(width: 1, color: cs.outlineVariant),
                  // Preview column.
                  Expanded(
                    flex: 4,
                    child: Column(
                      children: [
                        Container(
                          height: 40,
                          padding:
                              const EdgeInsets.symmetric(horizontal: 12),
                          decoration: BoxDecoration(
                            color: cs.surfaceContainer,
                            border: Border(
                              bottom:
                                  BorderSide(color: cs.outlineVariant),
                            ),
                          ),
                          child: Row(
                            children: [
                              const Icon(Icons.play_circle_outline,
                                  size: 16),
                              const SizedBox(width: 6),
                              const Text(
                                'Live Preview',
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              const Spacer(),
                              Switch(
                                value: _running,
                                onChanged: (v) =>
                                    setState(() => _running = v),
                              ),
                              const SizedBox(width: 4),
                              Text(
                                _running ? 'Running' : 'Paused',
                                style: TextStyle(
                                  fontSize: 11,
                                  color: cs.onSurface
                                      .withValues(alpha: 0.65),
                                ),
                              ),
                            ],
                          ),
                        ),
                        Expanded(
                          child: Container(
                            color: cs.surfaceContainerLow,
                            alignment: Alignment.center,
                            child: Padding(
                              padding: const EdgeInsets.all(16),
                              child: FittedBox(
                                fit: BoxFit.contain,
                                child: Material(
                                  elevation: 1,
                                  child: _running
                                      ? SceneRenderer(
                                          key: ValueKey(
                                              'preview-${scene.widgetClassName}'),
                                          scene: scene,
                                          resolver: SceneAssetResolver(
                                              projectRoot:
                                                  state.projectRoot),
                                          interactive: true,
                                        )
                                      : SizedBox(
                                          width: scene.canvasWidth,
                                          height: scene.canvasHeight,
                                          child: ColoredBox(
                                            color: Color(
                                                scene.backgroundColor),
                                          ),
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
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildFileTabs(List<String> filenames, ColorScheme cs) {
    final safeIndex = _activeFileIndex.clamp(0, filenames.length - 1);
    return Container(
      height: 36,
      width: double.infinity,
      decoration: BoxDecoration(
        color: cs.surfaceContainer,
        border: Border(bottom: BorderSide(color: cs.outlineVariant)),
      ),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          children: [
            for (var i = 0; i < filenames.length; i++)
              Tooltip(
                message: filenames[i],
                child: InkWell(
                  onTap: () => setState(() => _activeFileIndex = i),
                  child: Container(
                    constraints: const BoxConstraints(maxWidth: 220),
                    padding: const EdgeInsets.symmetric(
                        horizontal: 12, vertical: 8),
                    decoration: BoxDecoration(
                      color: i == safeIndex
                          ? cs.surfaceContainerLow
                          : Colors.transparent,
                      border: Border(
                        bottom: BorderSide(
                          color: i == safeIndex
                              ? cs.primary
                              : Colors.transparent,
                          width: 2,
                        ),
                      ),
                    ),
                    child: Text(
                      filenames[i],
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 12,
                        fontFamily: 'monospace',
                        fontWeight: i == safeIndex
                            ? FontWeight.w600
                            : FontWeight.w400,
                        color: cs.onSurface,
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _CodeView extends StatelessWidget {
  const _CodeView({required this.filename, required this.code});
  final String filename;
  final String code;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      color: isDark ? const Color(0xFF0F0F0F) : const Color(0xFFFAFAFA),
      child: Column(
        children: [
          Expanded(
            child: Scrollbar(
              thumbVisibility: true,
              child: SingleChildScrollView(
                scrollDirection: Axis.vertical,
                padding: const EdgeInsets.all(14),
                child: SelectableText(
                  code,
                  style: TextStyle(
                    fontFamily: 'monospace',
                    fontSize: 11.5,
                    height: 1.45,
                    color: isDark
                        ? const Color(0xFFE5E5E5)
                        : const Color(0xFF111111),
                  ),
                ),
              ),
            ),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(
              color: cs.surfaceContainer,
              border: Border(top: BorderSide(color: cs.outlineVariant)),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                Text(
                  '${code.split('\n').length} lines · '
                  '${code.length} chars',
                  style: TextStyle(
                    fontSize: 11,
                    color: cs.onSurface.withValues(alpha: 0.6),
                  ),
                ),
                const SizedBox(width: 12),
                FilledButton.tonalIcon(
                  icon: const Icon(Icons.copy_all, size: 14),
                  label: const Text('Copy'),
                  style: FilledButton.styleFrom(
                    textStyle: Theme.of(
                      context,
                    ).textTheme.labelMedium?.copyWith(fontSize: 11),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 6,
                    ),
                  ),
                  onPressed: () async {
                    await Clipboard.setData(ClipboardData(text: code));
                    if (context.mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: Text('Copied $filename'),
                          duration: const Duration(seconds: 1),
                        ),
                      );
                    }
                  },
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
