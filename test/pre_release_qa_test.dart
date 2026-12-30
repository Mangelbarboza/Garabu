import 'dart:math';
import 'dart:typed_data';
import 'package:flutter_test/flutter_test.dart';
import 'package:garabu/core/l10n/app_strings.dart';
import 'package:garabu/core/services/p2p_game_service.dart';
import 'package:garabu/features/auth/domain/user_model.dart';
import 'package:garabu/features/auth/presentation/auth_screen.dart';
import 'package:garabu/features/lobby/data/lobby_repository.dart';
import 'package:garabu/features/minigames/p2p_bingo_screen.dart';
import 'package:garabu/features/minigames/p2p_disco_garabu_screen.dart';
import 'package:garabu/features/minigames/p2p_domino_screen.dart';
import 'package:garabu/features/minigames/p2p_mini_golf_screen.dart';
import 'package:garabu/features/minigames/widgets/p2p_game_shell.dart';
import 'package:garabu/features/park/data/beauty_contest_repository.dart';
import 'package:garabu/features/park/data/park_friends_repository.dart';
import 'package:garabu/features/park/domain/park_pet.dart';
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

  group('RC2 Fixes — 2 Globos, Empate Concurso, Amistad en vivo y 3 Modos P2P', () {
    test('ParkPet mantiene 2 globos independientes por remitente y caduca por separado', () {
      final t0 = DateTime(2026, 12, 17, 12, 0, 0);
      final pet = ParkPet(
        id: 'pet_1',
        name: 'Mochi',
        owners: 'Ana y Luis',
        level: 3,
        streak: 5,
        isCouple: true,
        onlineOwners: 2,
        x: 0.5,
        y: 0.5,
      );

      pet.showChat('¡Hola!', bubbleColor: 0xFF8D5B4C, senderId: 'u1', now: t0);
      pet.showChat('¡Hey!', bubbleColor: 0xFF2E86AB, senderId: 'u2', now: t0.add(const Duration(seconds: 2)));
      expect(pet.chatBubbles.length, 2);
      expect(pet.chatBubbles[0].text, '¡Hola!');
      expect(pet.chatBubbles[1].text, '¡Hey!');

      // Al pasar 6s caduca el primero pero sigue el segundo
      pet.step(0.016, t0.add(const Duration(seconds: 6)));
      expect(pet.chatBubbles.length, 1);
      expect(pet.chatBubbles.first.text, '¡Hey!');
    });

    test('BeautyContestRepository.computeWinners desempata por dislikes y corona co-ganadores en empate exacto', () {
      const a = ContestEntry(
        petId: 'pA',
        petName: 'A',
        owners: 'uA',
        spriteBase64: '',
        likes: 10,
        dislikes: 1,
        prizeClaimed: false,
      );
      const b = ContestEntry(
        petId: 'pB',
        petName: 'B',
        owners: 'uB',
        spriteBase64: '',
        likes: 10,
        dislikes: 3,
        prizeClaimed: false,
      );
      const c = ContestEntry(
        petId: 'pC',
        petName: 'C',
        owners: 'uC',
        spriteBase64: '',
        likes: 10,
        dislikes: 1,
        prizeClaimed: false,
      );

      // A y C empatan con 10 likes / 1 dislike (ganan a B que tiene 3 dislikes)
      final winners = BeautyContestRepository.computeWinners([b, c, a]);
      expect(winners.length, 2);
      expect(winners.map((w) => w.petId), containsAll(['pA', 'pC']));
    });

    test('ParkFriendsRepository bloquea auto-solicitud y emite cambios por watchFriendships', () async {
      final repo = ParkFriendsRepository();
      expect(
        () => repo.sendOrAcceptFriendRequest(
          myPetId: 'pet_self',
          myPetName: 'Yo',
          targetPetId: 'pet_self',
          targetPetName: 'Yo',
        ),
        throwsArgumentError,
      );

      final updates = <List<ParkFriendship>>[];
      final sub = repo.watchFriendships('pet_alpha').listen(updates.add);
      await repo.sendOrAcceptFriendRequest(
        myPetId: 'pet_alpha',
        myPetName: 'Alpha',
        targetPetId: 'pet_beta',
        targetPetName: 'Beta',
      );
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(updates.any((l) => l.any((f) => f.otherPetId('pet_alpha') == 'pet_beta')), isTrue);
      await sub.cancel();
    });

    test('P2PLaunchBridge y findPartnerWaitingGameKey gestionan los 3 modos y la alerta en vivo', () {
      P2PLaunchBridge.clear();
      P2PLaunchBridge.setNextMode('garabu_hockey', P2PPlayMode.local);
      expect(P2PLaunchBridge.consumeMode('p2p_pong'), isNull);
      expect(P2PLaunchBridge.consumeMode('garabu_hockey'), P2PPlayMode.local);
      expect(P2PLaunchBridge.consumeMode('garabu_hockey'), isNull);

      expect(p2pSupportsLocalTwoPlayer('garabu_hockey'), isTrue);
      expect(p2pSupportsLocalTwoPlayer('p2p_pong'), isTrue);
      expect(p2pSupportsLocalTwoPlayer('p2p_uno_frutal'), isFalse);
      expect(p2pSupportsLocalTwoPlayer('p2p_batalla_naval'), isFalse);

      final now = DateTime.utc(2026, 12, 17, 12, 0, 0);
      final waiting = {
        'gameKey': 'p2p_conecta4',
        'status': 'waiting_peer',
        'hostId': 'u1',
        'offerSdp': 'ws_relay',
        'updatedAt': now.toIso8601String(),
      };
      expect(
        P2PGameSession.findPartnerWaitingGameKey(activeP2P: waiting, myUserId: 'u2', now: now),
        'p2p_conecta4',
      );
      expect(
        P2PGameSession.findPartnerWaitingGameKey(activeP2P: waiting, myUserId: 'u1', now: now),
        isNull,
      );
    });
  });

  group('RC5 — 6 Juegos Nuevos (Mini Golf, Billar, Puntos y Cajas, Damas, Dominó, Bingo)', () {
    test('generateMiniGolfHole es determinista y genera 10 hoyos con diversidad de 10 obstáculos', () {
      final seenKinds = <MiniGolfZoneKind>{};
      bool hasWalls = false;
      bool hasBumpers = false;
      bool hasPortals = false;
      bool hasMoving = false;
      for (int h = 0; h < 10; h++) {
        final a = generateMiniGolfHole(12345, h);
        final b = generateMiniGolfHole(12345, h);
        expect(a.tee, b.tee);
        expect(a.cup, b.cup);
        expect(a.walls.length, b.walls.length);
        expect((a.cup - a.tee).distance, greaterThan(0.28));
        expect(a.cup.dx, inInclusiveRange(0.12, 0.88));
        expect(a.cup.dy, inInclusiveRange(0.08, 0.92));
        for (final z in a.hazards) {
          if (z.zoneKind != null) seenKinds.add(z.zoneKind!);
        }
        if (a.walls.isNotEmpty) hasWalls = true;
        if (a.bumpers.isNotEmpty) hasBumpers = true;
        if (a.portals.isNotEmpty) hasPortals = true;
        if (a.movingWalls.isNotEmpty) hasMoving = true;
      }
      // Debe cubrir las 7 zonas (lava, arena, barro, hielo, turbo, viento, pendiente) + muros + bumpers + portales + barreras móviles
      expect(seenKinds, containsAll(MiniGolfZoneKind.values));
      expect(hasWalls, isTrue);
      expect(hasBumpers, isTrue);
      expect(hasPortals, isTrue);
      expect(hasMoving, isTrue);
    });

    test('generateBingoCard crea cartón 5x5 válido y detecta línea ganadora y falta-1', () {
      final card = generateBingoCard(Random(777));
      expect(card.length, 25);
      expect(card[12], 0); // Centro FREE
      final nums = card.where((n) => n != 0).toSet();
      expect(nums.length, 24); // Todos distintos

      // Marcar fila 0 excepto el último -> falta 1
      final almost = List<bool>.filled(25, false);
      almost[12] = true;
      almost[0] = true;
      almost[1] = true;
      almost[2] = true;
      almost[3] = true;
      expect(hasCompletedBingoLine(almost), isFalse);
      expect(minMissingForBingo(almost), 1);

      // Completar fila 0 -> ¡BINGO!
      almost[4] = true;
      expect(hasCompletedBingoLine(almost), isTrue);
      expect(minMissingForBingo(almost), 0);
      expect(bingoBallLabel(1), 'B-1');
      expect(bingoBallLabel(75), 'O-75');
    });

    test('DominoTile verifica emparejamiento y soporte local de los 6 nuevos juegos', () {
      const tile = DominoTile(3, 5);
      expect(tile.matches(3), isTrue);
      expect(tile.matches(5), isTrue);
      expect(tile.matches(2), isFalse);
      expect(tile.sum, 8);
      expect(tile.isDouble, isFalse);

      expect(p2pSupportsLocalTwoPlayer('p2p_mini_golf'), isTrue);
      expect(p2pSupportsLocalTwoPlayer('p2p_billar'), isTrue);
      expect(p2pSupportsLocalTwoPlayer('p2p_puntos_cajas'), isTrue);
      expect(p2pSupportsLocalTwoPlayer('p2p_damas'), isTrue);
      expect(p2pSupportsLocalTwoPlayer('p2p_bingo'), isTrue);
      expect(p2pSupportsLocalTwoPlayer('p2p_disco_garabu'), isTrue);
      expect(p2pSupportsLocalTwoPlayer('p2p_domino'), isFalse);
    });

    test('Disco Garabu: peso real por tamaño (grande empuja fuerte al chico) y zonas +1 / 2X', () {
      final q = generateDiscoQueue(42, 1);
      expect(q.length, 8);
      expect(q.where((s) => s == DiscoSize.large).length, 2);
      expect(q.where((s) => s == DiscoSize.medium).length, 3);
      expect(q.where((s) => s == DiscoSize.small).length, 3);

      // Disco grande choca contra disco chico quieto -> el chico sale disparado mucho más rápido
      final big = DiscoPiece(id: 1, owner: 1, size: DiscoSize.large, x: 0.50, y: 0.50, vx: 0, vy: -1.0);
      final small = DiscoPiece(id: 2, owner: 2, size: DiscoSize.small, x: 0.50, y: 0.44, vx: 0, vy: 0.0);
      final hit = resolveDiscoCollision(big, small);
      expect(hit, isTrue);
      expect(small.vy.abs(), greaterThan(big.vy.abs() * 1.5));

      // Puntaje: J1 en mitad superior vale 1, en mitad inferior vale 0, en 2X vale 2
      const bonus = Offset(0.35, 0.50);
      final pTop = DiscoPiece(id: 3, owner: 1, size: DiscoSize.medium, x: 0.75, y: 0.30);
      final pBot = DiscoPiece(id: 4, owner: 1, size: DiscoSize.medium, x: 0.75, y: 0.70);
      final p2x = DiscoPiece(id: 5, owner: 1, size: DiscoSize.small, x: 0.35, y: 0.52);
      expect(scoreForDiscoPiece(piece: pTop, bonusCenter: bonus, bonusRadius: 0.135, bonusMultiplier: 2), 1);
      expect(scoreForDiscoPiece(piece: pBot, bonusCenter: bonus, bonusRadius: 0.135, bonusMultiplier: 2), 0);
      expect(scoreForDiscoPiece(piece: p2x, bonusCenter: bonus, bonusRadius: 0.135, bonusMultiplier: 2), 2);
    });
  });

  group('RC9 Senior QA — Guardería en Pausa, UTC y Concurso Año Nuevo', () {
    test('UserModel persiste y limpia datos de Guardería en Pausa', () {
      final base = UserModel(
        id: 'u_solo',
        name: 'Angel',
        age: 24,
        email: 'angel@garabu.app',
        coupleId: 'solo_couple_1',
        createdAt: DateTime.utc(2026, 12, 1),
      );
      expect(base.hasArchivedSoloPet, isFalse);

      final archived = base.copyWith(
        coupleId: 'shared_couple_2',
        archivedSoloCoupleId: 'solo_couple_1',
        archivedSoloPetId: 'pet_solo_1',
        archivedSoloPetName: 'Mochi',
      );
      expect(archived.hasArchivedSoloPet, isTrue);

      final roundTrip = UserModel.fromMap(archived.toMap(), archived.id);
      expect(roundTrip.coupleId, 'shared_couple_2');
      expect(roundTrip.archivedSoloCoupleId, 'solo_couple_1');
      expect(roundTrip.archivedSoloPetId, 'pet_solo_1');
      expect(roundTrip.archivedSoloPetName, 'Mochi');
      expect(roundTrip.hasArchivedSoloPet, isTrue);

      final restored = roundTrip.copyWith(
        coupleId: roundTrip.archivedSoloCoupleId,
        clearArchivedSolo: true,
      );
      expect(restored.coupleId, 'solo_couple_1');
      expect(restored.hasArchivedSoloPet, isFalse);
    });

    test('PetModel.isArchivedPaused congela totalmente el desgaste de vitales', () {
      final t0 = DateTime.utc(2026, 12, 1, 12, 0);
      final tLater = t0.add(const Duration(days: 15));
      final paused = PetModel(
        id: 'pet_paused',
        coupleId: 'solo_c1',
        name: 'Mochi',
        bodyImageUrl: '',
        eyesConfig: testEyes,
        hungerValue: 0.82,
        thirstValue: 0.74,
        energyValue: 0.91,
        happinessValue: 0.88,
        lastFedAt: t0,
        lastWateredAt: t0,
        lastSleptAt: t0,
        lastPettedAt: t0,
        isArchivedPaused: true,
        createdAt: t0,
        updatedAt: t0,
      );

      expect(paused.hungerAt(tLater), closeTo(0.82, 0.0001));
      expect(paused.thirstAt(tLater), closeTo(0.74, 0.0001));
      expect(paused.energyAt(tLater), closeTo(0.91, 0.0001));
      expect(paused.happinessAt(tLater), closeTo(0.88, 0.0001));

      final mapRoundTrip = PetModel.fromMap(paused.toMap(), paused.id);
      expect(mapRoundTrip.isArchivedPaused, isTrue);
      expect(mapRoundTrip.hungerAt(tLater), closeTo(0.82, 0.0001));
    });

    test('PetModel calcula vitales en UTC de forma idéntica sin desfase de zona horaria', () {
      final utcAnchor = DateTime.utc(2026, 12, 29, 18, 0);
      final pet = PetModel(
        id: 'pet_utc',
        coupleId: 'c_utc',
        name: 'Toby',
        bodyImageUrl: '',
        eyesConfig: testEyes,
        hungerValue: 1.0,
        thirstValue: 1.0,
        energyValue: 1.0,
        happinessValue: 1.0,
        lastFedAt: utcAnchor,
        lastWateredAt: utcAnchor,
        lastSleptAt: utcAnchor,
        lastPettedAt: utcAnchor,
        createdAt: utcAnchor,
        updatedAt: utcAnchor,
      );

      final checkUtc = utcAnchor.add(const Duration(hours: 6));
      final checkLocal = checkUtc.toLocal();
      expect(pet.hungerAt(checkUtc), closeTo(pet.hungerAt(checkLocal), 0.0001));
      expect(pet.thirstAt(checkUtc), closeTo(pet.thirstAt(checkLocal), 0.0001));
      expect(pet.energyAt(checkUtc), closeTo(pet.energyAt(checkLocal), 0.0001));
      expect(pet.happinessAt(checkUtc), closeTo(pet.happinessAt(checkLocal), 0.0001));
    });

    test('BeautyContestRepository.weekIdFor no divide el concurso al cruzar Año Nuevo', () {
      // Lunes 28 Dic 2026 (mediodía UTC-6 = 18:00 UTC) .. Domingo 3 Ene 2027 (6 PM UTC-6 = 00:00 UTC del 4 Ene)
      final dec31 = DateTime.utc(2026, 12, 31, 18, 0);
      final jan01 = DateTime.utc(2027, 1, 1, 18, 0);
      final jan03Evening = DateTime.utc(2027, 1, 3, 23, 0); // 5 PM UTC-6

      expect(BeautyContestRepository.weekIdFor(dec31), '2026-12-28');
      expect(BeautyContestRepository.weekIdFor(jan01), '2026-12-28');
      expect(BeautyContestRepository.weekIdFor(jan03Evening), '2026-12-28');
      expect(BeautyContestRepository.previousWeekIdFor(jan01), '2026-12-21');
    });

    test('RC10 Offline-First: PetModel.fromMap jamás muestra monedas ni inventario negativo tras deltas concurrentes', () {
      final pet = PetModel.fromMap({
        'coupleId': 'c1',
        'name': 'Mochi',
        'bodyImageUrl': '',
        'coins': -45,
        'foodInventory': {'manzana': -2, 'banano': 3},
        'createdAt': DateTime.utc(2026, 12, 29).toIso8601String(),
        'updatedAt': DateTime.utc(2026, 12, 29).toIso8601String(),
      }, 'p_neg');

      expect(pet.coins, 0);
      expect(pet.foodInventory['manzana'], 0);
      expect(pet.foodInventory['banano'], 3);
    });

    test('RC10 Offline-First: luz, comida, tienda y minijuegos funcionan al instante sin bloqueo', () async {
      final repo = PetRepository();
      final pet = await repo.createPet(
        coupleId: 'qa_offline_1',
        name: 'Koko',
        bodyBytes: Uint8List.fromList([7, 8, 9]),
        eyesConfig: testEyes,
      );

      // Apagar y encender luz
      await repo.toggleSleep(petId: pet.id, isSleeping: true, currentPet: pet);
      expect((await repo.getPet(pet.id))?.isSleeping, isTrue);
      await repo.toggleSleep(petId: pet.id, isSleeping: false);
      expect((await repo.getPet(pet.id))?.isSleeping, isFalse);

      // Ganar monedas en minijuego y gastarlas de inmediato en tienda + alimentar
      await repo.applyMinigameOutcome(petId: pet.id, coinsDelta: 80, expDelta: 40);
      expect((await repo.getPet(pet.id))?.coins, 200);
      final bought = await repo.buyFoodBatch(
        petId: pet.id,
        quantities: const {'manzana': 2},
        totalCost: 20,
      );
      expect(bought, isTrue);
      expect((await repo.getPet(pet.id))?.coins, 180);
      expect((await repo.getPet(pet.id))?.foodInventory['manzana'], 2);

      final fed = await repo.feedPet(petId: pet.id, fruitKey: 'manzana');
      expect(fed, isTrue);
      expect((await repo.getPet(pet.id))?.foodInventory['manzana'], 1);
    });
  });
}
