import 'dart:typed_data';
import 'package:flutter_test/flutter_test.dart';
import 'package:garabu/core/l10n/app_strings.dart';
import 'package:garabu/features/auth/presentation/auth_screen.dart';
import 'package:garabu/features/lobby/data/lobby_repository.dart';
import 'package:garabu/features/pet/data/pet_repository.dart';
import 'package:garabu/features/pet/domain/pet_model.dart';

void main() {
  const es = AppStrings(AppLanguage.es);
  const testEyes = EyesConfig(
    leftEye: RelativePoint(x: 0.4, y: 0.4),
    rightEye: RelativePoint(x: 0.6, y: 0.4),
  );

  group('Pre-Release QA — AuthValidators (Registro blindado)', () {
    test('rechaza nombres inválidos, solo números, símbolos o URLs', () {
      expect(AuthValidators.validateName('', es), isNotNull);
      expect(AuthValidators.validateName('   ', es), isNotNull);
      expect(AuthValidators.validateName('a', es), isNotNull);
      expect(AuthValidators.validateName('12345', es), isNotNull);
      expect(AuthValidators.validateName('---', es), isNotNull);
      expect(AuthValidators.validateName('www.spam.com', es), isNotNull);
      expect(AuthValidators.validateName('Angel <script>', es), isNotNull);

      expect(AuthValidators.validateName('Ángel', es), isNull);
      expect(AuthValidators.validateName('Ana María 23', es), isNull);
    });

    test('exige edad mínima 13 años consistente con Política de Privacidad', () {
      expect(AuthValidators.validateAge('', es), isNotNull);
      expect(AuthValidators.validateAge('8', es), isNotNull);
      expect(AuthValidators.validateAge('12', es), isNotNull);
      expect(AuthValidators.validateAge('111', es), isNotNull);
      expect(AuthValidators.validateAge('13', es), isNull);
      expect(AuthValidators.validateAge('25', es), isNull);
    });

    test('valida correos malformados y espacios en contraseñas', () {
      expect(AuthValidators.validateEmail('a..b@mail.com', es), isNotNull);
      expect(AuthValidators.validateEmail('.abc@mail.com', es), isNotNull);
      expect(AuthValidators.validateEmail('abc@mail.c', es), isNotNull);
      expect(AuthValidators.validateEmail('angel@garabu.app', es), isNull);

      expect(AuthValidators.validatePassword(' abc123', es, isRegister: true), isNotNull);
      expect(AuthValidators.validatePassword('abcdef', es, isRegister: true), isNotNull);
      expect(AuthValidators.validatePassword('123456', es, isRegister: true), isNotNull);
      expect(AuthValidators.validatePassword('garabu12', es, isRegister: true), isNull);
      expect(
        AuthValidators.validateConfirmPassword('otra12', 'garabu12', es),
        isNotNull,
      );
      expect(
        AuthValidators.validateConfirmPassword('garabu12', 'garabu12', es),
        isNull,
      );
    });
  });

  group('Pre-Release QA — Concurrencia 2 jugadores, economía y clóset', () {
    test('feedPet rechaza segundo intento simultáneo cuando el inventario llega a 0', () async {
      final repo = PetRepository();
      final pet = await repo.createPet(
        coupleId: 'qa_couple_feed',
        name: 'Mochi',
        bodyBytes: Uint8List.fromList([1, 2, 3]),
        eyesConfig: testEyes,
      );

      final bought = await repo.buyFruit(
        petId: pet.id,
        fruitKey: 'manzana',
        quantity: 1,
        price: 10,
      );
      expect(bought, isTrue);

      final firstFeed = await repo.feedPet(petId: pet.id, fruitKey: 'manzana');
      final secondFeed = await repo.feedPet(petId: pet.id, fruitKey: 'manzana');
      expect(firstFeed, isTrue);
      expect(secondFeed, isFalse);

      final updated = await repo.getPet(pet.id);
      expect(updated?.foodInventory['manzana'], 0);
    });

    test('buyFoodBatch no entrega comida gratis si faltan monedas', () async {
      final repo = PetRepository();
      final pet = await repo.createPet(
        coupleId: 'qa_couple_batch',
        name: 'Toby',
        bodyBytes: Uint8List.fromList([1, 2, 3]),
        eyesConfig: testEyes,
      );
      // Pet inicia con 120 monedas
      final ok = await repo.buyFoodBatch(
        petId: pet.id,
        quantities: const {'manzana': 20},
        totalCost: 500,
      );
      expect(ok, isFalse);
      final updated = await repo.getPet(pet.id);
      expect(updated?.coins, 120);
      expect(updated?.foodInventory['manzana'] ?? 0, 0);
    });

    test('hito de +2 slots permite llegar a 22 prendas y awardPrizeCoins no drena vitales', () async {
      final repo = PetRepository();
      final pet = await repo.createPet(
        coupleId: 'qa_couple_closet',
        name: 'Nube',
        bodyBytes: Uint8List.fromList([1, 2, 3]),
        eyesConfig: testEyes,
      );

      for (int i = 0; i < 22; i++) {
        await repo.addGarment(
          petId: pet.id,
          coupleId: 'qa_couple_closet',
          clothesBytes: Uint8List.fromList([i]),
          name: 'Prenda $i',
          maxSlots: 22,
        );
      }

      expect(
        () => repo.addGarment(
          petId: pet.id,
          coupleId: 'qa_couple_closet',
          clothesBytes: Uint8List.fromList([99]),
          name: 'Excedida',
          maxSlots: 22,
        ),
        throwsException,
      );

      final before = (await repo.getPet(pet.id))!;
      await repo.awardPrizeCoins(petId: pet.id, coinsDelta: 5000, expDelta: 120);
      final after = (await repo.getPet(pet.id))!;
      expect(after.coins, before.coins + 5000);
      expect(after.hungerValue, before.hungerValue);
      expect(after.thirstValue, before.thirstValue);
      expect(after.energyValue, before.energyValue);
    });

    test('verifyAndUpdateDailyStreak no sube racha al abrir; hitos, pregunta diaria y trivia evitan doble cobro', () async {
      final lobby = LobbyRepository();
      final couple = await lobby.createCoupleInvite(user1Id: 'u1', user1Name: 'Ana');
      final joined = await lobby.joinWithCode(
        code: couple.inviteCode,
        user2Id: 'u2',
        user2Name: 'Luis',
      );

      // Abrir la app NO debe auto-subir racha sin interacción
      await lobby.verifyAndUpdateDailyStreak(joined.id);
      final afterOpen = (await lobby.getCouple(joined.id))!;
      expect(afterOpen.lastStreakDate, isNull);

      // Ambos responden Pregunta Diaria -> solo el 2do dispara revelación/premio
      final r1 = await lobby.submitDailyQuestionAnswer(
        coupleId: joined.id,
        dateKey: '2026-12-16',
        questionIndex: 0,
        userId: 'u1',
        userName: 'Ana',
        answerText: 'Café',
      );
      final r2 = await lobby.submitDailyQuestionAnswer(
        coupleId: joined.id,
        dateKey: '2026-12-16',
        questionIndex: 0,
        userId: 'u2',
        userName: 'Luis',
        answerText: 'Matcha',
      );
      final r3 = await lobby.submitDailyQuestionAnswer(
        coupleId: joined.id,
        dateKey: '2026-12-16',
        questionIndex: 0,
        userId: 'u2',
        userName: 'Luis',
        answerText: 'Matcha',
      );
      expect(r1, isFalse);
      expect(r2, isTrue);
      expect(r3, isFalse);

      // Ambos envían Trivia -> preserva ambas respuestas y calcula matches una sola vez
      final fallbackRound = {
        'roundId': 'r_qa',
        'questionIndices': [0, 1, 2, 3, 4],
        'answers': <String, dynamic>{},
        'status': 'active',
      };
      final t1 = await lobby.submitTriviaRoundAnswers(
        coupleId: joined.id,
        fallbackRound: fallbackRound,
        userId: 'u1',
        partnerUserId: 'u2',
        answers: [0, 1, 2, 0, 1],
      );
      final t2 = await lobby.submitTriviaRoundAnswers(
        coupleId: joined.id,
        fallbackRound: fallbackRound,
        userId: 'u2',
        partnerUserId: 'u1',
        answers: [0, 1, 3, 0, 2],
      );
      expect(t1, isNull);
      expect(t2, 3);
    });
  });
}
