import 'dart:math';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:garabu/features/daily_question/domain/daily_question_bank.dart';
import 'package:garabu/features/daily_question/presentation/daily_question_bottom_sheet.dart';
import 'package:garabu/features/lobby/data/lobby_repository.dart';
import 'package:garabu/features/lobby/domain/couple_model.dart';
import 'package:garabu/features/minigames/data/trivia_question_bank.dart';
import 'package:garabu/features/pet/domain/pet_model.dart';

void main() {
  group('Retención Estratégica: Widget Notitas, Pregunta Diaria, Trivia 150+ e Hitos', () {
    test('kDailyQuestionBank tiene 180 preguntas únicas y no repite durante 180 días seguidos', () {
      expect(kDailyQuestionBank.length, 180);
      final esSet = kDailyQuestionBank.map((q) => q.es).toSet();
      final enSet = kDailyQuestionBank.map((q) => q.en).toSet();
      expect(esSet.length, 180);
      expect(enSet.length, 180);

      final seenIndices = <int>{};
      final start = DateTime.utc(2026, 1, 1);
      for (int d = 0; d < 180; d++) {
        final dateKey = dailyQuestionDateKey(start.add(Duration(days: d)));
        seenIndices.add(dailyQuestionIndexFor('couple_abc', dateKey));
      }
      expect(seenIndices.length, 180);
    });

    test('Pregunta Diaria mantiene respuesta oculta hasta que ambos contesten y guarda historial', () async {
      final lobby = LobbyRepository();
      final inv = await lobby.createCoupleInvite(user1Id: 'u1', user1Name: 'Angel');
      final couple = await lobby.joinWithCode(
        code: inv.inviteCode,
        user2Id: 'u2',
        user2Name: 'Nicole',
      );
      final today = dailyQuestionDateKey();
      final qIdx = dailyQuestionIndexFor(couple.id, today);

      // Responde u1 -> aún no se revela
      final revealed1 = await lobby.submitDailyQuestionAnswer(
        coupleId: couple.id,
        dateKey: today,
        questionIndex: qIdx,
        userId: 'u1',
        userName: 'Angel',
        answerText: 'Azul marino',
      );
      expect(revealed1, false);

      // Responde u2 -> se destapa y guarda en historial
      final revealed2 = await lobby.submitDailyQuestionAnswer(
        coupleId: couple.id,
        dateKey: today,
        questionIndex: qIdx,
        userId: 'u2',
        userName: 'Nicole',
        answerText: 'Verde menta',
      );
      expect(revealed2, true);

      final updated = await lobby.getCouple(couple.id);
      expect(updated!.dailyQuestionHistory.length, 1);
      final answers = updated.dailyQuestion!['answers'] as Map;
      expect((answers['u1'] as Map)['text'], 'Azul marino');
      expect((answers['u2'] as Map)['text'], 'Verde menta');
    });

    test('Banco de Trivia tiene 150+ preguntas en 6 categorías y no repite entre rondas', () {
      expect(kTriviaQuestionBank.length, greaterThanOrEqualTo(150));
      final categories = kTriviaQuestionBank.map((q) => q.categoryEs).toSet();
      expect(categories.length, 6);

      final used = <int>[];
      final rng = Random(99);
      for (int round = 0; round < 20; round++) {
        final picked = pickUnseenTriviaIndices(usedIds: used, count: 5, random: rng);
        expect(picked.length, 5);
        for (final id in picked) {
          expect(used.contains(id), false);
        }
        used.addAll(picked);
      }
      expect(used.toSet().length, 100);
    });

    test('saveWidgetNote envía solo al receptor, sobrescribe y caduca a las 24h', () async {
      final lobby = LobbyRepository();
      final inv = await lobby.createCoupleInvite(user1Id: 'u1', user1Name: 'Angel');
      final couple = await lobby.joinWithCode(
        code: inv.inviteCode,
        user2Id: 'u2',
        user2Name: 'Nicole',
      );

      // u1 envía notita -> u2 la recibe, u1 NO la ve en su widget
      await lobby.saveWidgetNote(
        coupleId: couple.id,
        imageDataUrl: 'data:image/png;base64,AAAA',
        senderId: 'u1',
        senderName: 'Angel',
        caption: 'Te quiero',
        paperColor: 0xFFFFF9C4,
      );

      final afterFirst = await lobby.getCouple(couple.id);
      expect(afterFirst!.receivedWidgetNoteFor('u1'), isNull);
      expect(afterFirst.receivedWidgetNoteFor('u2')?['caption'], 'Te quiero');

      // u1 envía una segunda notita antes de 24h -> sobrescribe la anterior de u2
      await lobby.saveWidgetNote(
        coupleId: couple.id,
        imageDataUrl: 'data:image/png;base64,BBBB',
        senderId: 'u1',
        senderName: 'Angel',
        caption: 'Nueva nota',
      );
      final afterSecond = await lobby.getCouple(couple.id);
      expect(afterSecond!.receivedWidgetNoteFor('u2')?['caption'], 'Nueva nota');

      // Pasadas 25 horas, caduca automáticamente
      final in25h = DateTime.now().add(const Duration(hours: 25));
      expect(afterSecond.receivedWidgetNoteFor('u2', in25h), isNull);

      // Racha inicial es 1 -> no debe dejar reclamar Día 3
      final blocked = await lobby.claimStreakMilestone(coupleId: couple.id, milestoneDay: 3);
      expect(blocked, false);

      // Serialización redonda
      final roundTrip = CoupleModel.fromMap(afterSecond.toMap(), afterSecond.id);
      expect(roundTrip.receivedWidgetNoteFor('u2')?['caption'], 'Nueva nota');
    });

    testWidgets('DailyQuestionBottomSheet muestra tarjeta bloqueada si solo respondió la pareja', (tester) async {
      final now = DateTime.now();
      final today = dailyQuestionDateKey(now);
      final qIdx = dailyQuestionIndexFor('cpl_dq_ui', today);

      final couple = CoupleModel(
        id: 'cpl_dq_ui',
        user1Id: 'u1',
        user1Name: 'Angel',
        user2Id: 'u2',
        user2Name: 'Nicole',
        inviteCode: '123456',
        lastInteraction: now,
        status: 'ready',
        createdAt: now,
        dailyQuestion: {
          'date': today,
          'questionIndex': qIdx,
          'answers': {
            'u2': {
              'text': 'Secreto de Nicole',
              'name': 'Nicole',
              'answeredAt': now.toIso8601String(),
            },
          },
          'rewarded': false,
        },
      );

      final pet = PetModel(
        id: 'pet_dq',
        coupleId: 'cpl_dq_ui',
        name: 'Saguate',
        bodyImageUrl: '',
        eyesConfig: const EyesConfig(
          leftEye: RelativePoint(x: 0.4, y: 0.4),
          rightEye: RelativePoint(x: 0.6, y: 0.4),
        ),
        createdAt: now,
        updatedAt: now,
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            currentCoupleProvider('cpl_dq_ui').overrideWith((ref) => Stream.value(couple)),
          ],
          child: MaterialApp(
            home: Scaffold(
              body: DailyQuestionBottomSheet(couple: couple, pet: pet),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.textContaining('Nicole ya respondió'), findsOneWidget);
      expect(find.text('Enviar y destapar'), findsOneWidget);
      expect(find.text('Secreto de Nicole'), findsNothing);
      expect(tester.takeException(), isNull);
    });
  });
}
