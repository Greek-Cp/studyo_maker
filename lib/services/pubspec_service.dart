import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:yaml/yaml.dart';
import 'package:yaml_edit/yaml_edit.dart';

/// Syncs the `flutter.assets` section of `pubspec.yaml` to include every
/// generated asset path produced by the editor.
class PubspecService {
  const PubspecService();

  /// Inserts the given asset paths into `pubspec.yaml`'s `flutter.assets`
  /// list. Existing entries are preserved and de-duplicated.
  Future<void> syncAssets(String projectRoot, Set<String> assetPaths) async {
    final file = File(p.join(projectRoot, 'pubspec.yaml'));
    if (!await file.exists()) return;

    final src = await file.readAsString();
    final editor = YamlEditor(src);
    final parsed = loadYaml(src);

    final existing = <String>{};
    if (parsed is Map && parsed['flutter'] is Map) {
      final flutter = parsed['flutter'] as Map;
      final assetsNode = flutter['assets'];
      if (assetsNode is List) {
        for (final a in assetsNode) {
          if (a is String) existing.add(a);
        }
      }
    }

    final merged = {...existing, ...assetPaths}.toList()..sort();

    // Ensure flutter node exists.
    if (parsed is! Map || parsed['flutter'] == null) {
      editor.update(['flutter'], {'assets': merged});
    } else {
      final flutter = parsed['flutter'];
      if (flutter is Map && flutter.containsKey('assets')) {
        editor.update(['flutter', 'assets'], merged);
      } else {
        editor.update(['flutter', 'assets'], merged);
      }
    }

    await file.writeAsString(editor.toString());
  }
}
