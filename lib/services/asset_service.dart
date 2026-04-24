import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:path/path.dart' as p;
import 'package:uuid/uuid.dart';

import '../models/asset_model.dart';
import 'pubspec_service.dart';
import 'scene_io_service.dart';

/// Handles importing asset files into the host Flutter project's
/// `assets/generated/` folder and keeping `pubspec.yaml` in sync.
class AssetService {
  AssetService({PubspecService? pubspec})
      : _pubspec = pubspec ?? const PubspecService(),
        _uuid = const Uuid();

  final PubspecService _pubspec;
  final Uuid _uuid;

  static const String generatedDir = 'assets/generated';
  static const String imagesDir = 'assets/generated/images';
  static const String svgDir = 'assets/generated/svg';

  /// Opens a native file picker for images and SVGs. Returns a list of
  /// absolute file paths (empty on cancel).
  Future<List<String>> pickFiles() async {
    try {
      final result = await FilePicker.pickFiles(
        allowMultiple: true,
        type: FileType.custom,
        allowedExtensions: const [
          'png',
          'jpg',
          'jpeg',
          'webp',
          'gif',
          'svg',
        ],
      );
      if (result == null) return const [];
      return result.files
          .map((f) => f.path)
          .where((p) => p != null)
          .cast<String>()
          .toList();
    } catch (e) {
      throw FilePickerFailure(
        'Tidak dapat membuka file picker: $e\n\n'
        'Pada macOS jalankan: flutter clean && flutter run -d macos '
        'agar entitlements file-access diaplikasikan.',
      );
    }
  }

  /// Lets the user pick a folder (typically the Flutter project root).
  Future<String?> pickProjectRoot() async {
    try {
      return await FilePicker.getDirectoryPath(
        dialogTitle: 'Select Flutter project folder (with pubspec.yaml)',
      );
    } catch (e) {
      throw FilePickerFailure(
        'Tidak dapat memilih folder: $e\n\n'
        'Pada macOS, jalankan: flutter clean && flutter run -d macos.',
      );
    }
  }

  /// Copies [sourcePath] into the project's generated assets folder, picks a
  /// unique filename if there's a collision, and returns the registered
  /// [AssetEntry]. Also patches `pubspec.yaml`.
  Future<AssetEntry> importAsset({
    required String projectRoot,
    required String sourcePath,
    required Set<String> existingAssetPaths,
  }) async {
    final ext = p.extension(sourcePath).toLowerCase();
    final isSvg = ext == '.svg';
    final subDir = isSvg ? svgDir : imagesDir;
    final targetDirAbs = Directory(p.join(projectRoot, subDir));
    if (!await targetDirAbs.exists()) {
      await targetDirAbs.create(recursive: true);
    }

    final originalName = p.basenameWithoutExtension(sourcePath);
    final sanitized = _sanitize(originalName);
    var filename = '$sanitized$ext';
    var relPath = p.posix.join(subDir, filename);
    var counter = 1;
    while (await File(p.join(projectRoot, relPath)).exists() ||
        existingAssetPaths.contains(relPath)) {
      filename = '${sanitized}_$counter$ext';
      relPath = p.posix.join(subDir, filename);
      counter += 1;
    }

    await File(sourcePath).copy(p.join(projectRoot, relPath));

    final entry = AssetEntry(
      id: _uuid.v4(),
      sourcePath: sourcePath,
      assetPath: relPath,
      type: isSvg ? AssetType.svg : AssetType.image,
      displayName: '$sanitized$ext',
    );

    await _pubspec.syncAssets(projectRoot, {...existingAssetPaths, relPath});
    return entry;
  }

  /// Sync current known assets into pubspec.yaml (called on export).
  Future<void> ensurePubspecSync(
      String projectRoot, Set<String> assetPaths) async {
    await _pubspec.syncAssets(projectRoot, assetPaths);
  }

  String _sanitize(String name) {
    final s = name.replaceAll(RegExp(r'[^A-Za-z0-9_\-]'), '_');
    if (s.isEmpty) return 'asset';
    return s;
  }
}
