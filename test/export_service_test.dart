import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:studyo_maker/models/animation_model.dart';
import 'package:studyo_maker/models/asset_model.dart';
import 'package:studyo_maker/models/layer_model.dart';
import 'package:studyo_maker/models/scene_model.dart';
import 'package:studyo_maker/models/trigger_model.dart';
import 'package:studyo_maker/services/export_service.dart';
import 'package:path/path.dart' as p;

void main() {
  group('ExportService', () {
    late Directory tempProject;

    setUp(() async {
      tempProject = await Directory.systemTemp.createTemp('studyo_export_test');
      // Minimal pubspec.yaml so the asset sync has something to edit.
      await File(p.join(tempProject.path, 'pubspec.yaml')).writeAsString('''
name: demo
environment:
  sdk: ^3.0.0
dependencies:
  flutter:
    sdk: flutter
flutter:
  uses-material-design: true
''');
    });

    tearDown(() async {
      if (await tempProject.exists()) {
        await tempProject.delete(recursive: true);
      }
    });

    test('produces three generated files with expected widget class', () async {
      final scene = const SceneModel(
        widgetClassName: 'MyHeroScene',
        canvasWidth: 400,
        canvasHeight: 300,
        assets: AssetManifestModel(
          entries: [
            AssetEntry(
              id: 'a1',
              sourcePath: '',
              assetPath: 'assets/generated/images/bg.png',
              type: AssetType.image,
              displayName: 'bg.png',
            ),
          ],
        ),
        layers: [
          LayerModel(
            id: 'L1',
            name: 'Square',
            type: LayerType.rectangle,
            x: 10,
            y: 20,
            width: 100,
            height: 100,
            animations: [
              AnimationTrack(
                id: 'abc123',
                name: 'Wiggle',
                preset: AnimationPreset.wiggle,
                durationMs: 500,
              ),
              AnimationTrack(
                id: 'def456',
                name: 'Slide',
                preset: AnimationPreset.translate,
                durationMs: 800,
                translateX: 30,
                translateY: 10,
                loop: true,
              ),
              AnimationTrack(
                id: 'ghi789',
                name: 'Blink',
                preset: AnimationPreset.colorFlash,
                durationMs: 500,
                colorFrom: 0xFFFF0000,
                colorTo: 0xFF0000FF,
                autoPlay: true,
                loop: true,
              ),
            ],
          ),
          LayerModel(
            id: 'L2',
            name: 'Hero image',
            type: LayerType.image,
            assetPath: 'assets/generated/images/bg.png',
            x: 40,
            y: 60,
            width: 140,
            height: 90,
            frameFit: LayerFrameFit.cover,
            frameAlignment: LayerFrameAlignment.bottomRight,
          ),
        ],
        triggers: [
          TriggerModel(
            id: 'T1',
            event: TriggerEvent.onTap,
            targetLayerId: 'L1',
            animationId: 'abc123',
          ),
        ],
      );

      final result = await const ExportService().export(
        scene: scene,
        projectRoot: tempProject.path,
      );

      expect(result.files, hasLength(3));

      // New modular structure: lib/<widget_dir>/scene/<scene_name>.dart
      final sceneFile = File(
        p.join(
          tempProject.path,
          'lib',
          'my_hero_scene',
          'scene',
          'untitled_scene.dart',
        ),
      );
      expect(await sceneFile.exists(), isTrue);
      final src = await sceneFile.readAsString();
      expect(src, contains('class MyHeroScene extends StatefulWidget'));
      expect(src, contains('AnimationController'));
      expect(src, contains('onTap:'));
      // Translate preset emits translate deltas based on translateX/Y.
      expect(src, contains('30.0 * math.sin'));
      // Color presets emit Color.lerp with the configured endpoints.
      expect(src, contains('Color.lerp(Color(0xFFFF0000), Color(0xFF0000FF)'));
      // Autoplay animations that loop should call repeat().
      expect(src, contains('.repeat();'));
      // Responsive layout support.
      expect(src, contains('SceneScaleMode'));
      expect(src, contains('LayoutBuilder'));
      expect(src, contains('FittedBox'));
      expect(
        src,
        contains(
          "Image.asset('assets/studyo_collection/untitled_scene/bg.png'",
        ),
      );
      expect(src, contains('fit: BoxFit.cover'));
      expect(src, contains('alignment: Alignment.bottomRight'));

      // Controller file.
      final ctrlFile = File(
        p.join(
          tempProject.path,
          'lib',
          'my_hero_scene',
          'scene',
          'controller.dart',
        ),
      );
      expect(await ctrlFile.exists(), isTrue);
      final ctrlSrc = await ctrlFile.readAsString();
      expect(ctrlSrc, contains('MyHeroSceneController'));

      // Assets file.
      final assetsFile = File(
        p.join(
          tempProject.path,
          'lib',
          'my_hero_scene',
          'scene',
          'untitled_scene_assets.dart',
        ),
      );
      expect(await assetsFile.exists(), isTrue);
    });
  });
}
