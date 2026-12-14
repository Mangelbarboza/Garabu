import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:garabu/features/canvas/presentation/fruit_canvas_screen.dart';
import 'package:garabu/features/canvas/presentation/widgets/drawing_canvas.dart';
import 'package:garabu/features/pet/data/pet_repository.dart';
import 'package:garabu/features/pet/domain/pet_model.dart';

void main() {
  group('Interactive Feed & Drawing Canvas Tests', () {
    test('kAvailableFruits contiene los 7 items solicitados (6 frutas + agua)', () {
      expect(kAvailableFruits.length, 7);
      final fruitKeys = kAvailableFruits.map((f) => f.key).toList();
      expect(fruitKeys, containsAll(['manzana', 'naranja', 'pera', 'pina', 'banano', 'uva', 'agua']));
    });

    test('EyesConfig resolvedMouth calcula default y respeta mouth personalizado', () {
      const configWithDefault = EyesConfig(
        leftEye: RelativePoint(x: 0.4, y: 0.4),
        rightEye: RelativePoint(x: 0.6, y: 0.4),
      );
      expect(configWithDefault.resolvedMouth.x, 0.5);
      expect(configWithDefault.resolvedMouth.y, closeTo(0.48, 0.01));

      const configWithCustom = EyesConfig(
        leftEye: RelativePoint(x: 0.4, y: 0.4),
        rightEye: RelativePoint(x: 0.6, y: 0.4),
        mouth: RelativePoint(x: 0.52, y: 0.55),
      );
      expect(configWithCustom.resolvedMouth.x, 0.52);
      expect(configWithCustom.resolvedMouth.y, 0.55);
    });

    test('PetModel serializa y deserializa foodInventory, mouth, coins y customPhrases correctamente', () {
      final pet = PetModel(
        id: 'test_pet',
        coupleId: 'couple_1',
        name: 'Garabito',
        coins: 120,
        customPhrases: ['¡Hola amor!', '¡Tengo hambre!'],
        bodyImageUrl: 'http://example.com/body.png',
        eyesConfig: const EyesConfig(
          leftEye: RelativePoint(x: 0.35, y: 0.4),
          rightEye: RelativePoint(x: 0.65, y: 0.4),
          mouth: RelativePoint(x: 0.5, y: 0.52),
        ),
        foodInventory: {'manzana': 3, 'uva': 1, 'agua': 2},
        lastPettedAt: DateTime(2026, 9, 21, 12, 0),
        createdAt: DateTime(2026, 9, 21),
        updatedAt: DateTime(2026, 9, 21),
      );

      final map = pet.toMap();
      final fromMapPet = PetModel.fromMap(map, 'test_pet');

      expect(fromMapPet.eyesConfig.mouth?.x, 0.5);
      expect(fromMapPet.eyesConfig.mouth?.y, 0.52);
      expect(fromMapPet.foodInventory['manzana'], 3);
      expect(fromMapPet.foodInventory['uva'], 1);
      expect(fromMapPet.foodInventory['agua'], 2);
      expect(fromMapPet.coins, 120);
      expect(fromMapPet.customPhrases, containsAll(['¡Hola amor!', '¡Tengo hambre!']));
      expect(fromMapPet.lastPettedAt, isNotNull);
    });

    testWidgets('DrawingCanvas invoca onDrawingStarted al iniciar trazo', (tester) async {
      bool drawingStarted = false;

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: DrawingCanvas(
              canvasSize: const Size(200, 200),
              onDrawingStarted: () {
                drawingStarted = true;
              },
            ),
          ),
        ),
      );

      expect(drawingStarted, false);

      // Simular trazo de dibujo
      await tester.drag(find.byType(DrawingCanvas), const Offset(40, 40));
      await tester.pump();
      expect(drawingStarted, true);
    });

    test('stabilizeStrokePoint suaviza progresivamente según nivel 0..3', () {
      const prev = Offset(0, 0);
      const target = Offset(100, 0);

      final lvl0 = stabilizeStrokePoint(previous: prev, target: target, level: 0);
      final lvl1 = stabilizeStrokePoint(previous: prev, target: target, level: 1);
      final lvl2 = stabilizeStrokePoint(previous: prev, target: target, level: 2);
      final lvl3 = stabilizeStrokePoint(previous: prev, target: target, level: 3);

      expect(lvl0.dx, 100.0);
      expect(lvl1.dx, lessThan(lvl0.dx));
      expect(lvl2.dx, lessThan(lvl1.dx));
      expect(lvl3.dx, lessThan(lvl2.dx));
      expect(lvl3.dx, greaterThan(0.0));
    });

    test('buildVectorShapePath genera geometria valida para cuadrado, triangulo, hexagono y circulo', () {
      for (final type in CanvasShapeType.values) {
        final path = buildVectorShapePath(type, const Offset(100, 100), 40, 0);
        final bounds = path.getBounds();
        expect(bounds.width, greaterThan(50));
        expect(bounds.height, greaterThan(50));
      }
    });

    testWidgets('DrawingCanvas soporta puntitos con tap, figuras vectoriales y zoom', (tester) async {
      DrawingCanvasController? controller;
      bool tapped = false;

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: DrawingCanvas(
              canvasSize: const Size(240, 240),
              onDrawingStarted: () => tapped = true,
              onControllerReady: (c) => controller = c,
            ),
          ),
        ),
      );

      // Tap sencillo genera un punto y dispara onDrawingStarted
      await tester.tapAt(const Offset(100, 100));
      await tester.pump();
      expect(tapped, true);

      // Zoom funciona y se resetea
      expect(controller!.zoomScale, 1.0);
      controller!.zoomIn();
      await tester.pump();
      expect(controller!.zoomScale, greaterThan(1.0));
      controller!.resetZoom();
      await tester.pump();
      expect(controller!.zoomScale, 1.0);

      // Figuras interactivas aparecen en el centro y se fijan sin avisos
      controller!.spawnShape(CanvasShapeType.hexagon, isFilled: true);
      await tester.pump();
      expect(controller!.hasPendingShape, true);
      controller!.commitPendingShape();
      await tester.pump();
      expect(controller!.hasPendingShape, false);

      // Deshacer (undo) y Adelantar (redo) funcionan y restauran trazos
      expect(controller!.canUndo, true);
      expect(controller!.canRedo, false);
      controller!.undo();
      await tester.pump();
      expect(controller!.canRedo, true);
      controller!.redo();
      await tester.pump();
      expect(controller!.canRedo, false);
      expect(controller!.canUndo, true);

      // Incluso tras limpiar el lienzo se puede deshacer y rehacer
      controller!.clear();
      await tester.pump();
      expect(controller!.canUndo, true);
      controller!.undo();
      await tester.pump();
      expect(controller!.canRedo, true);
    });

    test('kMaxClosetSlots es 20', () {
      expect(kMaxClosetSlots, 20);
    });
  });
}
