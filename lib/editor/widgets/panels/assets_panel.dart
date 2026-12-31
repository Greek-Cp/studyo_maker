import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:path/path.dart' as p;

import '../../../models/asset_model.dart';
import '../../../services/asset_service.dart';
import '../../../services/scene_io_service.dart';
import '../../../state/editor_state.dart';

final _assetServiceProvider = Provider<AssetService>((_) => AssetService());

class AssetsPanel extends ConsumerWidget {
  const AssetsPanel({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(editorProvider);
    final notifier = ref.read(editorProvider.notifier);
    final service = ref.read(_assetServiceProvider);

    Future<void> importFlow() async {
      try {
        if (state.projectRoot == null) {
          final root = await service.pickProjectRoot();
          if (root == null) return;
          notifier.setProjectRoot(root);
        }
      } on FilePickerFailure catch (e) {
        if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(e.message),
              duration: const Duration(seconds: 5),
            ),
          );
        }
        return;
      }
      final projectRoot = ref.read(editorProvider).projectRoot!;
      List<String> paths;
      try {
        paths = await service.pickFiles();
      } on FilePickerFailure catch (e) {
        if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(e.message),
              duration: const Duration(seconds: 5),
            ),
          );
        }
        return;
      }
      if (paths.isEmpty) return;

      final existing =
          ref.read(editorProvider).scene.assets.entries.map((e) => e.assetPath).toSet();

      for (final path in paths) {
        try {
          final entry = await service.importAsset(
            projectRoot: projectRoot,
            sourcePath: path,
            existingAssetPaths: existing,
          );
          existing.add(entry.assetPath);
          notifier.registerAsset(entry);
        } catch (e) {
          if (context.mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(content: Text('Failed to import ${p.basename(path)}: $e')),
            );
          }
        }
      }
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Assets imported. Run "flutter pub get" for the first import.',
            ),
            duration: Duration(seconds: 3),
          ),
        );
      }
    }

    final cs = Theme.of(context).colorScheme;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          padding: const EdgeInsets.fromLTRB(12, 10, 4, 10),
          decoration: BoxDecoration(
            border: Border(bottom: BorderSide(color: cs.outlineVariant)),
          ),
          child: Row(
            children: [
              const Text(
                'Assets',
                style:
                    TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
              ),
              const Spacer(),
              IconButton(
                tooltip: 'Import image/SVG',
                iconSize: 16,
                onPressed: importFlow,
                icon: const Icon(Icons.file_upload_outlined),
              ),
            ],
          ),
        ),
        if (state.projectRoot == null)
          Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'No project folder set yet. Pick a Flutter project (the folder that contains pubspec.yaml) so assets can be copied into it.',
                  style: TextStyle(
                    fontSize: 12,
                    color: cs.onSurface.withValues(alpha: 0.65),
                  ),
                ),
                const SizedBox(height: 8),
                OutlinedButton.icon(
                  onPressed: () async {
                    try {
                      final root = await service.pickProjectRoot();
                      if (root != null) notifier.setProjectRoot(root);
                    } on FilePickerFailure catch (e) {
                      if (context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(content: Text(e.message)),
                        );
                      }
                    }
                  },
                  icon: const Icon(Icons.folder_open, size: 16),
                  label: const Text('Choose project folder'),
                ),
              ],
            ),
          )
        else
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
            child: Text(
              'Project: ${p.basename(state.projectRoot!)}',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 10,
                color: cs.onSurface.withValues(alpha: 0.6),
              ),
            ),
          ),
        Expanded(
          child: state.scene.assets.entries.isEmpty
              ? const _EmptyAssetsHint()
              : GridView.builder(
                  padding: const EdgeInsets.all(8),
                  gridDelegate:
                      const SliverGridDelegateWithMaxCrossAxisExtent(
                    maxCrossAxisExtent: 90,
                    mainAxisSpacing: 8,
                    crossAxisSpacing: 8,
                    childAspectRatio: 0.85,
                  ),
                  itemCount: state.scene.assets.entries.length,
                  itemBuilder: (context, i) {
                    final entry = state.scene.assets.entries[i];
                    return _AssetTile(entry: entry);
                  },
                ),
        ),
      ],
    );
  }
}

class _EmptyAssetsHint extends StatelessWidget {
  const _EmptyAssetsHint();

  @override
  Widget build(BuildContext context) {
    return const Center(
      child: Padding(
        padding: EdgeInsets.all(16),
        child: Text(
          'No assets yet.\nUse the upload icon to import images or SVGs.',
          textAlign: TextAlign.center,
          style: TextStyle(color: Colors.grey, fontSize: 11),
        ),
      ),
    );
  }
}

class _AssetTile extends ConsumerWidget {
  const _AssetTile({required this.entry});
  final AssetEntry entry;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(editorProvider);
    final notifier = ref.read(editorProvider.notifier);
    final rootPath = state.projectRoot;
    final absPath = rootPath == null ? null : p.join(rootPath, entry.assetPath);

    final cs = Theme.of(context).colorScheme;
    return Draggable<AssetEntry>(
      data: entry,
      feedback: Material(
        elevation: 6,
        borderRadius: BorderRadius.circular(6),
        child: Container(
          width: 64,
          height: 64,
          padding: const EdgeInsets.all(6),
          decoration: BoxDecoration(
            color: cs.surfaceContainerHigh,
            borderRadius: BorderRadius.circular(6),
            border: Border.all(color: cs.outlineVariant),
          ),
          child: _thumb(absPath),
        ),
      ),
      childWhenDragging: Opacity(
        opacity: 0.3,
        child: _tileBody(context, absPath, notifier),
      ),
      child: Tooltip(
        message: entry.assetPath,
        child: GestureDetector(
          onDoubleTap: () {
            if (entry.type == AssetType.image) {
              notifier.addImageLayer(
                assetPath: entry.assetPath,
                displayName: entry.displayName,
              );
            } else {
              notifier.addSvgLayer(
                assetPath: entry.assetPath,
                displayName: entry.displayName,
              );
            }
          },
          child: _tileBody(context, absPath, notifier),
        ),
      ),
    );
  }

  Widget _tileBody(
      BuildContext context, String? absPath, dynamic notifier) {
    final cs = Theme.of(context).colorScheme;
    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: cs.surfaceContainerLow,
        border: Border.all(color: cs.outlineVariant),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Column(
        children: [
          Expanded(
            child: Padding(
              padding: const EdgeInsets.all(6),
              child: _thumb(absPath),
            ),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
            decoration: BoxDecoration(
              color: cs.surfaceContainerHigh,
              border: Border(top: BorderSide(color: cs.outlineVariant)),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    entry.displayName,
                    style: TextStyle(fontSize: 9, color: cs.onSurface),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                InkWell(
                  onTap: () => notifier.removeAsset(entry.assetPath),
                  child: Icon(
                    Icons.close,
                    size: 11,
                    color: cs.onSurface.withValues(alpha: 0.7),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _thumb(String? absPath) {
    if (absPath == null) {
      return const Icon(Icons.broken_image_outlined,
          color: Colors.grey, size: 24);
    }
    final file = File(absPath);
    if (!file.existsSync()) {
      return const Icon(Icons.help_outline, color: Colors.grey, size: 24);
    }
    if (entry.type == AssetType.svg) {
      return SvgPicture.file(file);
    }
    return Image.file(file, fit: BoxFit.contain);
  }
}
