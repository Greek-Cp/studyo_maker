import 'dart:convert';
import 'dart:io';

import 'package:file_picker/file_picker.dart';

import '../models/scene_model.dart';

/// Load / save the editor's internal scene JSON.
class SceneIoService {
  const SceneIoService();

  Future<String?> pickSceneFile() async {
    try {
      final result = await FilePicker.pickFiles(
        type: FileType.custom,
        allowedExtensions: const ['json'],
        dialogTitle: 'Open scene file',
      );
      if (result == null || result.files.isEmpty) return null;
      return result.files.single.path;
    } catch (e) {
      throw FilePickerFailure(
        'Tidak dapat membuka file picker: $e\n\n'
        'Jika di macOS, pastikan entitlements sudah diaplikasikan '
        '(jalankan: flutter clean && flutter run -d macos).',
      );
    }
  }

  Future<String?> pickSaveLocation({String? suggestedName}) async {
    try {
      return await FilePicker.saveFile(
        dialogTitle: 'Save scene',
        fileName: suggestedName ?? 'scene.json',
        type: FileType.custom,
        allowedExtensions: const ['json'],
      );
    } catch (e) {
      throw FilePickerFailure(
        'Tidak dapat menampilkan save dialog: $e\n\n'
        'Pada macOS: flutter clean && flutter run -d macos untuk '
        'memuat ulang entitlements.',
      );
    }
  }

  Future<SceneModel> load(String path) async {
    final raw = await File(path).readAsString();
    final json = jsonDecode(raw) as Map<String, dynamic>;
    return SceneModel.fromJson(json);
  }

  Future<void> save(SceneModel scene, String path) async {
    final encoder = const JsonEncoder.withIndent('  ');
    await File(path).writeAsString(encoder.convert(scene.toJson()));
  }
}

class FilePickerFailure implements Exception {
  FilePickerFailure(this.message);
  final String message;
  @override
  String toString() => message;
}
