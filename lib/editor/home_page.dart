import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';

import '../models/scene_model.dart';
import '../renderer/scene_renderer.dart';
import '../services/project_storage_service.dart';
import '../services/scene_io_service.dart';
import '../state/editor_state.dart';
import '../state/theme_state.dart';
import 'editor_page.dart';

const _uuid = Uuid();

class HomePage extends ConsumerStatefulWidget {
  const HomePage({super.key});

  @override
  ConsumerState<HomePage> createState() => _HomePageState();
}

class _HomePageState extends ConsumerState<HomePage> {
  final _storage = ProjectStorageService();
  List<WidgetProjectEntry> _projects = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _loadProjects();
  }

  Future<void> _loadProjects() async {
    final projects = await _storage.loadProjects();
    // Sort by last modified (newest first).
    projects.sort((a, b) {
      final aDate = a.lastModifiedAt ?? a.createdAt;
      final bDate = b.lastModifiedAt ?? b.createdAt;
      return bDate.compareTo(aDate);
    });
    if (mounted) {
      setState(() {
        _projects = projects;
        _loading = false;
      });
    }
  }

  Future<void> _createNewWidget() async {
    final name = await _showNameDialog();
    if (name == null || name.trim().isEmpty) return;

    final sceneIo = const SceneIoService();
    // Ask user to pick save location.
    final savePath = await sceneIo.pickSaveLocation(
      suggestedName: '${name.trim().replaceAll(' ', '_').toLowerCase()}.json',
    );
    if (savePath == null) return;

    final scene = SceneModel(
      name: name.trim(),
      widgetClassName: _toClassName(name.trim()),
    );
    await sceneIo.save(scene, savePath);

    final entry = WidgetProjectEntry(
      id: _uuid.v4(),
      name: name.trim(),
      sceneFilePath: savePath,
      createdAt: DateTime.now(),
      lastModifiedAt: DateTime.now(),
    );
    await _storage.addProject(entry);

    if (!mounted) return;
    _openProject(entry, scene);
  }

  Future<void> _openExistingScene() async {
    final sceneIo = const SceneIoService();
    try {
      final path = await sceneIo.pickSceneFile();
      if (path == null) return;
      final scene = await sceneIo.load(path);

      // Check if already in project list.
      final existing = _projects.where((p) => p.sceneFilePath == path);
      WidgetProjectEntry entry;
      if (existing.isNotEmpty) {
        entry = existing.first;
        entry.lastModifiedAt = DateTime.now();
        await _storage.updateProject(entry);
      } else {
        entry = WidgetProjectEntry(
          id: _uuid.v4(),
          name: scene.name,
          sceneFilePath: path,
          createdAt: DateTime.now(),
          lastModifiedAt: DateTime.now(),
        );
        await _storage.addProject(entry);
      }

      if (!mounted) return;
      _openProject(entry, scene);
    } on FilePickerFailure catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(e.message)));
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Failed to open: $e')));
      }
    }
  }

  void _openProject(WidgetProjectEntry entry, SceneModel scene) {
    final notifier = ref.read(editorProvider.notifier);
    notifier.loadScene(scene, filePath: entry.sceneFilePath);
    if (entry.projectRoot != null) {
      notifier.setProjectRoot(entry.projectRoot!);
    }
    Navigator.of(context)
        .push(
          MaterialPageRoute(
            builder: (_) => EditorPage(
              projectEntry: entry,
              onSaved: (updatedEntry) async {
                await _storage.updateProject(updatedEntry);
              },
            ),
          ),
        )
        .then((_) => _loadProjects());
  }

  Future<void> _openProjectFromEntry(WidgetProjectEntry entry) async {
    final sceneIo = const SceneIoService();
    try {
      final file = File(entry.sceneFilePath);
      if (!file.existsSync()) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('File not found: ${entry.sceneFilePath}'),
              action: SnackBarAction(
                label: 'Remove',
                onPressed: () async {
                  await _storage.removeProject(entry.id);
                  _loadProjects();
                },
              ),
            ),
          );
        }
        return;
      }
      final scene = await sceneIo.load(entry.sceneFilePath);
      entry.lastModifiedAt = DateTime.now();
      await _storage.updateProject(entry);
      if (!mounted) return;
      _openProject(entry, scene);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Failed to open: $e')));
      }
    }
  }

  Future<void> _deleteProject(WidgetProjectEntry entry) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('Delete project?'),
        content: Text(
          'Remove "${entry.name}" from list?\n'
          'The scene file will NOT be deleted from disk.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Remove'),
          ),
        ],
      ),
    );
    if (confirm == true) {
      await _storage.removeProject(entry.id);
      _loadProjects();
    }
  }

  Future<String?> _showNameDialog() async {
    final controller = TextEditingController();
    return showDialog<String>(
      context: context,
      builder: (ctx) {
        return AlertDialog(
          title: const Text('Create Widget Animation'),
          content: SizedBox(
            width: 360,
            child: TextField(
              controller: controller,
              autofocus: true,
              decoration: const InputDecoration(
                labelText: 'Widget name',
                hintText: 'e.g. MyLogoAnimation',
                border: OutlineInputBorder(),
              ),
              onSubmitted: (v) => Navigator.pop(ctx, v),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, controller.text),
              child: const Text('Create'),
            ),
          ],
        );
      },
    );
  }

  String _toClassName(String name) {
    final words = name.replaceAll(RegExp(r'[^A-Za-z0-9\s]'), '').split(' ');
    final pascal = words
        .where((w) => w.isNotEmpty)
        .map((w) => w[0].toUpperCase() + w.substring(1).toLowerCase())
        .join();
    if (pascal.isEmpty) return 'GeneratedSceneWidget';
    return '${pascal}Widget';
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final themeMode = ref.watch(themeProvider);
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Scaffold(
      body: Column(
        children: [
          // Top bar.
          Container(
            height: 56,
            padding: const EdgeInsets.symmetric(horizontal: 20),
            decoration: BoxDecoration(
              color: cs.surfaceContainer,
              border: Border(bottom: BorderSide(color: cs.outlineVariant)),
            ),
            child: Row(
              children: [
                Icon(
                  Icons.movie_creation_outlined,
                  size: 22,
                  color: cs.primary,
                ),
                const SizedBox(width: 10),
                Text(
                  'Studyo Maker',
                  style: TextStyle(
                    fontWeight: FontWeight.w800,
                    fontSize: 16,
                    color: cs.onSurface,
                  ),
                ),
                const Spacer(),
                IconButton(
                  key: const Key('home-theme-toggle'),
                  tooltip: themeMode == AppThemeMode.light
                      ? 'Switch to dark'
                      : 'Switch to light',
                  onPressed: () => ref.read(themeProvider.notifier).toggle(),
                  icon: Icon(
                    themeMode == AppThemeMode.light
                        ? Icons.dark_mode_outlined
                        : Icons.light_mode_outlined,
                  ),
                ),
              ],
            ),
          ),
          // Body.
          Expanded(
            child: _loading
                ? const Center(child: CircularProgressIndicator())
                : _projects.isEmpty
                ? _buildEmptyState(cs, isDark)
                : _buildProjectGrid(cs, isDark),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _createNewWidget,
        icon: const Icon(Icons.add),
        label: const Text('Create Widget'),
      ),
    );
  }

  Widget _buildEmptyState(ColorScheme cs, bool isDark) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            Icons.animation,
            size: 72,
            color: cs.primary.withValues(alpha: 0.4),
          ),
          const SizedBox(height: 16),
          Text(
            'No widget animations yet',
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.w600,
              color: cs.onSurface.withValues(alpha: 0.7),
            ),
          ),
          const SizedBox(height: 8),
          Text(
            'Create a new widget animation or open an existing scene file.',
            style: TextStyle(
              fontSize: 13,
              color: cs.onSurface.withValues(alpha: 0.5),
            ),
          ),
          const SizedBox(height: 24),
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              FilledButton.icon(
                onPressed: _createNewWidget,
                icon: const Icon(Icons.add, size: 18),
                label: const Text('Create Widget'),
              ),
              const SizedBox(width: 12),
              OutlinedButton.icon(
                onPressed: _openExistingScene,
                icon: const Icon(Icons.folder_open, size: 18),
                label: const Text('Open Scene'),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildProjectGrid(ColorScheme cs, bool isDark) {
    return Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text(
                'My Widget Animations',
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                  color: cs.onSurface,
                ),
              ),
              const Spacer(),
              OutlinedButton.icon(
                onPressed: _openExistingScene,
                icon: const Icon(Icons.folder_open, size: 16),
                label: const Text('Open Scene File'),
              ),
            ],
          ),
          const SizedBox(height: 16),
          Expanded(
            child: GridView.builder(
              padding: const EdgeInsets.only(bottom: 72),
              gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                maxCrossAxisExtent: 520,
                mainAxisSpacing: 16,
                crossAxisSpacing: 16,
                childAspectRatio: 1.36,
              ),
              itemCount: _projects.length,
              itemBuilder: (_, i) => _ProjectCard(
                key: ValueKey('project-card-${_projects[i].id}'),
                entry: _projects[i],
                onTap: () => _openProjectFromEntry(_projects[i]),
                onDelete: () => _deleteProject(_projects[i]),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ProjectCard extends StatefulWidget {
  const _ProjectCard({
    super.key,
    required this.entry,
    required this.onTap,
    required this.onDelete,
  });

  final WidgetProjectEntry entry;
  final VoidCallback onTap;
  final VoidCallback onDelete;

  @override
  State<_ProjectCard> createState() => _ProjectCardState();
}

class _ProjectCardState extends State<_ProjectCard> {
  SceneModel? _scene;
  String? _loadedPath;
  DateTime? _loadedMtime;

  @override
  void initState() {
    super.initState();
    _loadSceneSync();
  }

  @override
  void didUpdateWidget(covariant _ProjectCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.entry.sceneFilePath != widget.entry.sceneFilePath ||
        oldWidget.entry.lastModifiedAt != widget.entry.lastModifiedAt) {
      _loadSceneSync();
    } else {
      _checkMtimeAndReload();
    }
  }

  void _checkMtimeAndReload() {
    final path = widget.entry.sceneFilePath;
    final file = File(path);
    if (!file.existsSync()) {
      if (_scene != null) {
        _scene = null;
        _loadedPath = path;
        _loadedMtime = null;
      }
      return;
    }
    final mtime = file.lastModifiedSync();
    if (_loadedPath != path || _loadedMtime != mtime) {
      _loadSceneSync();
    }
  }

  void _loadSceneSync() {
    final path = widget.entry.sceneFilePath;
    _loadedPath = path;
    final file = File(path);
    if (!file.existsSync()) {
      _scene = null;
      _loadedMtime = null;
      return;
    }
    try {
      _loadedMtime = file.lastModifiedSync();
      final raw = file.readAsStringSync();
      final json = jsonDecode(raw) as Map<String, dynamic>;
      _scene = SceneModel.fromJson(json);
    } catch (_) {
      _scene = null;
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final entry = widget.entry;
    final scene = _scene;
    final dateStr = _formatDate(entry.lastModifiedAt ?? entry.createdAt);
    final metaStr = scene == null
        ? dateStr
        : '${scene.canvasWidth.round()}×${scene.canvasHeight.round()} · '
            '${scene.layers.length} layer${scene.layers.length == 1 ? '' : 's'} · '
            '$dateStr';

    return Card(
      clipBehavior: Clip.antiAlias,
      elevation: 0,
      margin: EdgeInsets.zero,
      color: cs.surfaceContainerLow,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: cs.outlineVariant),
      ),
      child: InkWell(
        onTap: widget.onTap,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // First-frame scene preview.
            Expanded(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: cs.surfaceContainerHighest.withValues(alpha: 0.5),
                  border: Border(
                    bottom: BorderSide(color: cs.outlineVariant),
                  ),
                ),
                child: _buildPreview(cs, scene),
              ),
            ),
            // Info.
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 10, 4, 10),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          entry.name,
                          style: const TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                            height: 1.25,
                          ),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                        const SizedBox(height: 4),
                        Text(
                          metaStr,
                          style: TextStyle(
                            fontSize: 11,
                            color: cs.onSurface.withValues(alpha: 0.6),
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                    ),
                  ),
                  PopupMenuButton<String>(
                    iconSize: 18,
                    padding: EdgeInsets.zero,
                    onSelected: (v) {
                      if (v == 'delete') widget.onDelete();
                    },
                    itemBuilder: (_) => const [
                      PopupMenuItem(
                        value: 'delete',
                        child: Row(
                          children: [
                            Icon(Icons.delete_outline, size: 16),
                            SizedBox(width: 8),
                            Text('Remove'),
                          ],
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildPreview(ColorScheme cs, SceneModel? scene) {
    if (scene == null) {
      return Center(
        child: Icon(
          Icons.broken_image_outlined,
          size: 40,
          color: cs.onSurface.withValues(alpha: 0.25),
        ),
      );
    }

    // Small artboard on a neutral mat, so scenes keep their own edges.
    return Padding(
      padding: const EdgeInsets.all(14),
      child: Center(
        child: AspectRatio(
          aspectRatio: scene.canvasWidth / scene.canvasHeight,
          child: DecoratedBox(
            position: DecorationPosition.foreground,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(6),
              border: Border.all(color: cs.outlineVariant),
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(6),
              child: FittedBox(
                fit: BoxFit.contain,
                child: SceneRenderer(
                  key: ValueKey(
                    'card-preview-${widget.entry.id}-${scene.layers.length}',
                  ),
                  scene: scene,
                  resolver: SceneAssetResolver(
                    projectRoot: widget.entry.projectRoot,
                  ),
                  interactive: false,
                  playAllAutoPlay: false,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  String _formatDate(DateTime date) {
    final now = DateTime.now();
    final diff = now.difference(date);
    if (diff.inMinutes < 1) return 'Just now';
    if (diff.inHours < 1) return '${diff.inMinutes}m ago';
    if (diff.inDays < 1) return '${diff.inHours}h ago';
    if (diff.inDays < 7) return '${diff.inDays}d ago';
    return '${date.day}/${date.month}/${date.year}';
  }
}
