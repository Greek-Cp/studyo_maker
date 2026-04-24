import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;

/// Metadata about a saved widget project shown on the home page.
class WidgetProjectEntry {
  WidgetProjectEntry({
    required this.id,
    required this.name,
    required this.sceneFilePath,
    required this.createdAt,
    this.lastModifiedAt,
    this.projectRoot,
    this.thumbnailPath,
  });

  final String id;
  String name;
  String sceneFilePath;
  final DateTime createdAt;
  DateTime? lastModifiedAt;
  String? projectRoot;
  String? thumbnailPath;

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'sceneFilePath': sceneFilePath,
    'createdAt': createdAt.toIso8601String(),
    'lastModifiedAt': lastModifiedAt?.toIso8601String(),
    'projectRoot': projectRoot,
    'thumbnailPath': thumbnailPath,
  };

  factory WidgetProjectEntry.fromJson(Map<String, dynamic> json) {
    return WidgetProjectEntry(
      id: json['id'] as String,
      name: json['name'] as String? ?? 'Untitled',
      sceneFilePath: json['sceneFilePath'] as String,
      createdAt:
          DateTime.tryParse(json['createdAt'] as String? ?? '') ??
          DateTime.now(),
      lastModifiedAt: json['lastModifiedAt'] == null
          ? null
          : DateTime.tryParse(json['lastModifiedAt'] as String),
      projectRoot: json['projectRoot'] as String?,
      thumbnailPath: json['thumbnailPath'] as String?,
    );
  }
}

/// Persists widget project list to a local JSON file alongside the app data.
class ProjectStorageService {
  ProjectStorageService({String? storagePath}) : _customPath = storagePath;

  final String? _customPath;
  static const _storageDirName = '.studyo_maker';
  static const _legacyStorageDirName = '.lib_animation_studyo';

  File get _storageFile {
    if (_customPath != null) return File(_customPath);
    final home =
        Platform.environment['HOME'] ??
        Platform.environment['USERPROFILE'] ??
        '.';
    final dir = Directory(p.join(home, _storageDirName));
    if (!dir.existsSync()) {
      final legacyFile = File(
        p.join(home, _legacyStorageDirName, 'projects.json'),
      );
      dir.createSync(recursive: true);
      final nextFile = File(p.join(dir.path, 'projects.json'));
      if (legacyFile.existsSync() && !nextFile.existsSync()) {
        legacyFile.copySync(nextFile.path);
      }
      return nextFile;
    }
    return File(p.join(dir.path, 'projects.json'));
  }

  Future<List<WidgetProjectEntry>> loadProjects() async {
    final file = _storageFile;
    if (!file.existsSync()) return [];
    try {
      final raw = await file.readAsString();
      final list = jsonDecode(raw) as List;
      return list
          .map((e) => WidgetProjectEntry.fromJson(e as Map<String, dynamic>))
          .toList();
    } catch (_) {
      return [];
    }
  }

  Future<void> saveProjects(List<WidgetProjectEntry> projects) async {
    final file = _storageFile;
    final encoder = const JsonEncoder.withIndent('  ');
    await file.writeAsString(
      encoder.convert(projects.map((p) => p.toJson()).toList()),
    );
  }

  Future<void> addProject(WidgetProjectEntry entry) async {
    final projects = await loadProjects();
    projects.add(entry);
    await saveProjects(projects);
  }

  Future<void> updateProject(WidgetProjectEntry entry) async {
    final projects = await loadProjects();
    final idx = projects.indexWhere((p) => p.id == entry.id);
    if (idx >= 0) {
      projects[idx] = entry;
    } else {
      projects.add(entry);
    }
    await saveProjects(projects);
  }

  Future<void> removeProject(String id) async {
    final projects = await loadProjects();
    projects.removeWhere((p) => p.id == id);
    await saveProjects(projects);
  }
}
