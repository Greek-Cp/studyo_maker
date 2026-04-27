import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:studyo_maker/editor/widgets/canvas/artboard_controller.dart';
import 'package:studyo_maker/editor/widgets/canvas/canvas_geometry.dart';
import 'package:studyo_maker/editor/widgets/canvas/canvas_models.dart';
import 'package:studyo_maker/editor/widgets/canvas/hit_test_engine.dart';
import 'package:studyo_maker/editor/widgets/canvas/transform_controller.dart';
import 'package:studyo_maker/editor/widgets/canvas/viewport_controller.dart';
import 'package:studyo_maker/models/layer_model.dart';
import 'package:studyo_maker/models/scene_model.dart';

void main() {
  group('CanvasViewportController', () {
    test('zoomAtPoint keeps the world position under the pointer stable', () {
      final viewport = CanvasViewportController(
        initialState: const CanvasViewportState(
          zoom: 1.5,
          pan: Offset(20, 40),
          viewportSize: Size(800, 600),
        ),
      );
      const pointer = Offset(320, 240);
      final before = viewport.screenToWorld(pointer);

      viewport.zoomAtPoint(pointer, 2.75);

      final after = viewport.screenToWorld(pointer);
      expect(after.dx, moreOrLessEquals(before.dx, epsilon: 0.0001));
      expect(after.dy, moreOrLessEquals(before.dy, epsilon: 0.0001));
    });

    test('world and canvas conversions roundtrip with artboard origin', () {
      final viewport = CanvasViewportController(
        initialState: const CanvasViewportState(zoom: 2, pan: Offset(10, 20)),
      );
      const artboard = CanvasArtboardModel(
        x: 100,
        y: 80,
        width: 400,
        height: 300,
        backgroundColor: 0xFFFFFFFF,
      );

      const canvasPoint = Offset(24, 36);
      final world = viewport.canvasToWorld(canvasPoint, artboard);
      final screen = viewport.worldToScreen(world);

      expect(viewport.worldToCanvas(world, artboard), canvasPoint);
      expect(viewport.screenToWorld(screen), world);
    });
  });

  group('TransformController', () {
    const transform = TransformController();

    test('moveObject applies canvas-space delta without offset', () {
      const object = CanvasObjectModel(
        id: 'rect',
        type: CanvasObjectType.rectangle,
        x: 10,
        y: 20,
        width: 100,
        height: 80,
        rotation: 0,
        opacity: 1,
        visible: true,
        locked: false,
      );

      final moved = transform.moveObject(object, const Offset(7, -3));

      expect(moved.x, 17);
      expect(moved.y, 17);
      expect(moved.width, 100);
      expect(moved.height, 80);
    });

    test('resizeObject from left keeps the opposite side stable', () {
      const object = CanvasObjectModel(
        id: 'rect',
        type: CanvasObjectType.rectangle,
        x: 10,
        y: 20,
        width: 100,
        height: 80,
        rotation: 0,
        opacity: 1,
        visible: true,
        locked: false,
      );

      final next = transform.resizeObject(
        start: object,
        handle: CanvasResizeHandle.left,
        startPointerCanvas: const Offset(10, 60),
        currentPointerCanvas: const Offset(40, 60),
      );

      expect(next.x, moreOrLessEquals(40));
      expect(next.width, moreOrLessEquals(70));
      expect(next.x + next.width, moreOrLessEquals(110));
      expect(next.height, 80);
    });

    test(
      'resizeObject clamps at minimum size and avoids negative dimensions',
      () {
        const object = CanvasObjectModel(
          id: 'rect',
          type: CanvasObjectType.rectangle,
          x: 10,
          y: 20,
          width: 100,
          height: 80,
          rotation: 0,
          opacity: 1,
          visible: true,
          locked: false,
        );

        final next = transform.resizeObject(
          start: object,
          handle: CanvasResizeHandle.left,
          startPointerCanvas: const Offset(10, 60),
          currentPointerCanvas: const Offset(300, 60),
        );

        expect(next.width, minObjectSize);
        expect(next.x + next.width, moreOrLessEquals(110));
      },
    );

    test('rotateObject rotates around object center', () {
      const object = CanvasObjectModel(
        id: 'rect',
        type: CanvasObjectType.rectangle,
        x: 0,
        y: 0,
        width: 100,
        height: 100,
        rotation: 0,
        opacity: 1,
        visible: true,
        locked: false,
      );

      final next = transform.rotateObject(
        start: object,
        startPointerCanvas: const Offset(50, 0),
        currentPointerCanvas: const Offset(100, 50),
      );

      expect(next.rotation, moreOrLessEquals(1.57079632679, epsilon: 0.0001));
      expect(next.center, object.center);
    });
  });

  group('ArtboardController', () {
    test('resizeArtboard from top left updates origin and clamps size', () {
      const controller = ArtboardController();
      const artboard = CanvasArtboardModel(
        x: 0,
        y: 0,
        width: 120,
        height: 100,
        backgroundColor: 0xFFFFFFFF,
      );

      final next = controller.resizeArtboard(
        start: artboard,
        handle: CanvasResizeHandle.topLeft,
        startPointerWorld: Offset.zero,
        currentPointerWorld: const Offset(30, 20),
      );

      expect(next.x, 30);
      expect(next.y, 20);
      expect(next.width, 90);
      expect(next.height, 80);
    });
  });

  group('HitTestEngine', () {
    test('hitTestObject ignores hidden and locked layers', () {
      const engine = HitTestEngine();
      const layers = [
        LayerModel(
          id: 'visible',
          name: 'Visible',
          type: LayerType.rectangle,
          x: 0,
          y: 0,
          width: 100,
          height: 100,
        ),
        LayerModel(
          id: 'hidden',
          name: 'Hidden',
          type: LayerType.rectangle,
          x: 0,
          y: 0,
          width: 100,
          height: 100,
          visible: false,
        ),
        LayerModel(
          id: 'locked',
          name: 'Locked',
          type: LayerType.rectangle,
          x: 0,
          y: 0,
          width: 100,
          height: 100,
          locked: true,
        ),
      ];

      final hit = engine.hitTestObject(layers, const Offset(40, 40));

      expect(hit?.id, 'visible');
    });

    test('selected resize handles hit-test in screen-consistent size', () {
      const engine = HitTestEngine();
      const scene = SceneModel(
        canvasX: 100,
        canvasY: 80,
        layers: [
          LayerModel(
            id: 'rect',
            name: 'Rect',
            type: LayerType.rectangle,
            x: 20,
            y: 30,
            width: 100,
            height: 80,
          ),
        ],
      );
      final artboard = CanvasArtboardModel.fromScene(scene);
      final object = CanvasObjectModel.fromLayer(scene.layers.first);
      final topLeftCanvas = objectResizeHandleCenters(
        object,
      )[CanvasResizeHandle.topLeft]!;
      final worldPoint = artboard.origin + topLeftCanvas;

      final hit = engine.hitTest(
        scene: scene,
        artboard: artboard,
        worldPoint: worldPoint + const Offset(3, 3),
        zoom: 2,
        selectedObjectIds: const ['rect'],
        artboardSelected: false,
      );

      expect(hit.type, CanvasHitTargetType.objectResizeHandle);
      expect(hit.objectId, 'rect');
      expect(hit.handle, CanvasResizeHandle.topLeft);
    });
  });
}
