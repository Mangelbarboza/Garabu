import 'package:flutter_test/flutter_test.dart';
import 'package:garabu/core/services/offline_sync_service.dart';
import 'package:garabu/features/lobby/domain/couple_model.dart';
import 'package:garabu/features/minigames/atrapa_garabutos_screen.dart';
import 'package:garabu/features/minigames/fusion_frutas_screen.dart';
import 'package:garabu/features/minigames/tic_tac_toe_screen.dart';
import 'package:garabu/features/pet/domain/pet_model.dart';

void main() {
  group('Fase 2 — Minijuegos, Regla 6 Frutas y Offline', () {
    test('getMissingFruitsForGame exige las 6 frutas (y agua cuando includeWater=true)', () {
      final now = DateTime.now();
      final emptyPet = PetModel(
        id: 'p1',
        coupleId: 'c1',
        name: 'Garabu',
        bodyImageUrl: 'url',
        eyesConfig: const EyesConfig(
          leftEye: RelativePoint(x: 0.4, y: 0.4),
          rightEye: RelativePoint(x: 0.6, y: 0.4),
        ),
        drawnFruits: {'manzana': 'data:image/png;base64,abc', 'uva': 'data:image/png;base64,def'},
        createdAt: now,
        updatedAt: now,
      );

      final missing6 = getMissingFruitsForGame(emptyPet);
      expect(missing6.length, 4);
      expect(missing6.map((f) => f.key), containsAll(['banano', 'pera', 'naranja', 'pina']));

      final all6 = {
        for (final k in kRequiredFruitGameKeys) k: 'data:image/png;base64,ok',
      };
      final petWith6 = emptyPet.copyWith(drawnFruits: all6);
      expect(getMissingFruitsForGame(petWith6), isEmpty);

      final missingWater = getMissingFruitsForGame(petWith6, includeWater: true);
      expect(missingWater.length, 1);
      expect(missingWater.first.key, 'agua');

      final petWithAll7 = emptyPet.copyWith(drawnFruits: {...all6, 'agua': 'data:image/png;base64,w'});
      expect(getMissingFruitsForGame(petWithAll7, includeWater: true), isEmpty);
    });

    test('stepSuikaPhysics fusiona dos frutas iguales hasta llegar al Vaso de Agua', () {
      int idCounter = 1;
      final now = DateTime.now();

      // Dos Piñas (tier 5) tocándose -> deben fusionarse en Vaso de Agua (tier 6)
      final bodies = [
        SuikaFruitBody(id: idCounter++, tier: 5, x: 140, y: 300, spawnedAt: now),
        SuikaFruitBody(id: idCounter++, tier: 5, x: 180, y: 300, spawnedAt: now),
      ];

      final res = stepSuikaPhysics(
        bodies: bodies,
        boardWidth: 320,
        boardHeight: 440,
        dt: 0.016,
        nextId: () => idCounter++,
      );

      expect(res.createdWaterGlass, true);
      expect(res.pointsEarned, kSuikaTiers[6].mergePoints);
      expect(bodies.length, 1);
      expect(bodies.first.tier, 6);
      expect(kSuikaTiers[bodies.first.tier].key, 'agua');
    });

    test('evaluateTicTacToeBoard detecta victoria y empate correctamente', () {
      final winX = evaluateTicTacToeBoard(['X', 'X', 'X', 'O', 'O', '', '', '', '']);
      expect(winX.winnerSymbol, 'X');
      expect(winX.winningLine, [0, 1, 2]);
      expect(winX.isFinished, true);

      final draw = evaluateTicTacToeBoard(['X', 'O', 'X', 'X', 'O', 'O', 'O', 'X', 'X']);
      expect(draw.winnerSymbol, isNull);
      expect(draw.isDraw, true);
      expect(draw.isFinished, true);

      final ongoing = evaluateTicTacToeBoard(['X', '', 'O', '', '', '', '', '', '']);
      expect(ongoing.isFinished, false);
    });

    test('formatStopwatchSeconds formatea minutos y segundos correctamente', () {
      expect(formatStopwatchSeconds(0), '00:00');
      expect(formatStopwatchSeconds(65), '01:05');
      expect(formatStopwatchSeconds(125), '02:05');
    });

    test('PendingSoloReward y CoupleModel.activeTicTacToe serializan correctamente', () {
      final now = DateTime(2026, 12, 10, 12, 0);
      final reward = PendingSoloReward(
        petId: 'p1',
        coupleId: 'c1',
        userId: 'u1',
        gameKey: 'atrapa_garabutos',
        score: 240,
        extraRecordKey: 'atrapa_garabutos_time',
        extraRecordValue: 88,
        coins: 80,
        exp: 40,
        createdAt: now,
      );
      final roundtrip = PendingSoloReward.fromMap(reward.toMap());
      expect(roundtrip.coins, 80);
      expect(roundtrip.extraRecordValue, 88);

      final couple = CoupleModel(
        id: 'c1',
        user1Id: 'u1',
        user1Name: 'Angel',
        user2Id: 'u2',
        user2Name: 'Nicole',
        inviteCode: '123456',
        lastInteraction: now,
        status: 'ready',
        activeTicTacToe: {
          'board': ['X', '', '', '', 'O', '', '', '', ''],
          'turnUserId': 'u1',
          'status': 'playing',
        },
        createdAt: now,
      );
      final decoded = CoupleModel.fromMap(couple.toMap(), 'c1');
      expect(decoded.activeTicTacToe?['turnUserId'], 'u1');
      expect((decoded.activeTicTacToe?['board'] as List).first, 'X');
    });
  });
}
