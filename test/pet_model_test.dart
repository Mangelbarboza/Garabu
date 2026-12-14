import 'dart:typed_data';
import 'package:flutter_test/flutter_test.dart';
import 'package:garabu/features/lobby/data/lobby_repository.dart';
import 'package:garabu/features/lobby/domain/couple_model.dart';
import 'package:garabu/features/minigames/widgets/garabu_minigame_widgets.dart';
import 'package:garabu/features/pet/data/pet_repository.dart';
import 'package:garabu/features/pet/domain/food_catalog.dart';
import 'package:garabu/features/pet/domain/pet_model.dart';

void main() {
  group('Pet & Couple Models Tests', () {
    test('EyesConfig serializa y deserializa coordenadas relativas correctamente', () {
      const config = EyesConfig(
        leftEye: RelativePoint(x: 0.35, y: 0.40),
        rightEye: RelativePoint(x: 0.65, y: 0.40),
        color: 0xFF123456,
        hasEyelashes: true,
      );

      final map = config.toMap();
      final recreated = EyesConfig.fromMap(map);

      expect(recreated.leftEye.x, 0.35);
      expect(recreated.leftEye.y, 0.40);
      expect(recreated.rightEye.x, 0.65);
      expect(recreated.rightEye.y, 0.40);
      expect(recreated.color, 0xFF123456);
      expect(recreated.hasEyelashes, true);
    });

    test('CoupleModel maneja la racha y estados correctamente', () {
      final now = DateTime.now();
      final couple = CoupleModel(
        id: 'cpl_1',
        user1Id: 'u1',
        user1Name: 'Angel',
        inviteCode: '839201',
        streak: 5,
        lastInteraction: now,
        status: 'waiting_partner',
        createdAt: now,
      );

      final updated = couple.copyWith(
        user2Id: 'u2',
        user2Name: 'Pareja',
        status: 'drawing_body',
      );

      expect(updated.user2Name, 'Pareja');
      expect(updated.status, 'drawing_body');
      expect(updated.streak, 5);
    });

    test('PetModel maneja clóset de 5 slots y frutas dibujadas', () {
      final now = DateTime.now();
      final pet = PetModel(
        id: 'pet_1',
        coupleId: 'cpl_1',
        name: 'Garabito',
        bodyImageUrl: 'data:image/png;base64,body',
        clothesImageUrl: 'data:image/png;base64,cloth1',
        eyesConfig: const EyesConfig(
          leftEye: RelativePoint(x: 0.4, y: 0.4),
          rightEye: RelativePoint(x: 0.6, y: 0.4),
        ),
        closet: [
          GarmentItem(
            id: 'g1',
            name: 'Sombrero',
            imageUrl: 'data:image/png;base64,hat',
            createdAt: now,
          ),
        ],
        activeGarmentId: 'g1',
        drawnFruits: {
          'manzana': 'data:image/png;base64,apple',
          'banano': 'data:image/png;base64,banana',
        },
        createdAt: now,
        updatedAt: now,
      );

      final map = pet.toMap();
      final fromMap = PetModel.fromMap(map, 'pet_1');

      expect(fromMap.closet.length, 1);
      expect(fromMap.closet.first.name, 'Sombrero');
      expect(fromMap.activeGarmentId, 'g1');
      expect(fromMap.drawnFruits.length, 2);
      expect(fromMap.drawnFruits['manzana'], 'data:image/png;base64,apple');
      expect(fromMap.drawnFruits['banano'], 'data:image/png;base64,banana');
    });

    test('PetModel migra automáticamente primera prenda a slot 1 si closet está vacío', () {
      final rawMap = {
        'coupleId': 'cpl_1',
        'name': 'Bicho',
        'bodyImageUrl': 'data:image/png;base64,body',
        'clothesImageUrl': 'data:image/png;base64,first_garment',
        'eyesConfig': {
          'leftEye': {'x': 0.4, 'y': 0.4},
          'rightEye': {'x': 0.6, 'y': 0.4},
        },
      };

      final pet = PetModel.fromMap(rawMap, 'pet_2');

      expect(pet.closet.length, 1);
      expect(pet.closet.first.id, 'initial_garment');
      expect(pet.closet.first.imageUrl, 'data:image/png;base64,first_garment');
      expect(pet.activeGarmentId, 'initial_garment');
    });

    test('CoupleModel maneja slots de personaje correctamente', () {
      final now = DateTime.now();
      final couple = CoupleModel(
        id: 'cpl_1',
        user1Id: 'u1',
        user1Name: 'Angel',
        user2Id: 'u2',
        user2Name: 'Maria',
        inviteCode: '123456',
        streak: 2,
        lastInteraction: now,
        petId: 'pet_user1',
        user1PetId: 'pet_user1',
        user2PetId: 'pet_user2',
        activePetId: 'pet_user1',
        status: 'ready',
        createdAt: now,
      );

      expect(couple.resolvedUser1PetId, 'pet_user1');
      expect(couple.resolvedActivePetId, 'pet_user1');

      final switched = couple.copyWith(activePetId: 'pet_user2');
      expect(switched.resolvedActivePetId, 'pet_user2');

      final map = switched.toMap();
      final fromMap = CoupleModel.fromMap(map, 'cpl_1');
      expect(fromMap.user1PetId, 'pet_user1');
      expect(fromMap.user2PetId, 'pet_user2');
      expect(fromMap.activePetId, 'pet_user2');
    });

    test('PetModel maneja niveles y experiencia acumulada correctamente', () {
      final now = DateTime.now();
      final petLvl1 = PetModel(
        id: 'pet_exp',
        coupleId: 'cpl_1',
        name: 'Garabu',
        bodyImageUrl: 'url',
        eyesConfig: const EyesConfig(
          leftEye: RelativePoint(x: 0.4, y: 0.4),
          rightEye: RelativePoint(x: 0.6, y: 0.4),
        ),
        level: 1,
        experience: 50,
        createdAt: now,
        updatedAt: now,
      );

      expect(petLvl1.level, 1);
      expect(petLvl1.experience, 50);
      expect(petLvl1.maxExperienceForLevel, 100);
      expect(petLvl1.levelProgress, 0.5);

      final petLvl3 = petLvl1.copyWith(level: 3, experience: 90);
      expect(petLvl3.maxExperienceForLevel, 300); // 3 * 100
      expect((petLvl3.levelProgress * 100).round(), 30);
    });

    test('PetModel soporta equipar hasta 5 prendas simultáneas con offsets', () {
      final now = DateTime.now();
      final pet = PetModel(
        id: 'pet_closet_5',
        coupleId: 'cpl_1',
        name: 'Garabu Fashion',
        bodyImageUrl: 'url',
        eyesConfig: const EyesConfig(
          leftEye: RelativePoint(x: 0.4, y: 0.4),
          rightEye: RelativePoint(x: 0.6, y: 0.4),
        ),
        equippedGarmentIds: ['g1', 'g2', 'g3', 'g4', 'g5'],
        createdAt: now,
        updatedAt: now,
        closet: List.generate(
          5,
          (i) => GarmentItem(
            id: 'g${i + 1}',
            name: 'Prenda ${i + 1}',
            imageUrl: 'cloth_$i',
            createdAt: now,
            offsetX: i * 5.0,
            offsetY: -i * 10.0,
          ),
        ),
      );

      expect(pet.resolvedEquippedGarmentIds.length, 5);
      expect(pet.resolvedEquippedGarmentIds, ['g1', 'g2', 'g3', 'g4', 'g5']);

      final map = pet.toMap();
      final fromMap = PetModel.fromMap(map, 'pet_closet_5');
      expect(fromMap.resolvedEquippedGarmentIds.length, 5);
      expect(fromMap.closet[2].offsetY, -20.0);
    });

    test('CoupleModel maneja records de minijuegos para ambos usuarios', () {
      final now = DateTime.now();
      final couple = CoupleModel(
        id: 'cpl_records',
        user1Id: 'u1',
        user1Name: 'Angel',
        user2Id: 'u2',
        user2Name: 'Maria',
        inviteCode: '112233',
        streak: 3,
        lastInteraction: now,
        status: 'ready',
        createdAt: now,
        gameRecords: {
          'atrapa_garabutos_u1': 140,
          'atrapa_garabutos_u2': 180,
          'trivia_pareja_u1': 120,
        },
      );

      expect(couple.gameRecords['atrapa_garabutos_u1'], 140);
      expect(couple.gameRecords['atrapa_garabutos_u2'], 180);
      expect(couple.gameRecords['trivia_pareja_u1'], 120);

      final map = couple.toMap();
      final fromMap = CoupleModel.fromMap(map, 'cpl_records');
      expect(fromMap.gameRecords['atrapa_garabutos_u2'], 180);
    });

    test('GarmentItem soporta escala y rotacion persistentes', () {
      final now = DateTime.now();
      final garment = GarmentItem(
        id: 'g_transform',
        name: 'Lentes Cool',
        imageUrl: 'lentes_img',
        createdAt: now,
        offsetX: 12.5,
        offsetY: -8.0,
        scale: 1.45,
        rotation: 0.35,
      );

      final map = garment.toMap();
      final recreated = GarmentItem.fromMap(map);

      expect(recreated.id, 'g_transform');
      expect(recreated.scale, 1.45);
      expect(recreated.rotation, 0.35);
      expect(recreated.offsetX, 12.5);
      expect(recreated.offsetY, -8.0);
    });

    test('PetModel calcula vitales continuos equilibrados (12h sueño, 8h hambre, 7h sed y desaceleración al dormir)', () {
      final now = DateTime.now();
      final petAwake = PetModel(
        id: 'pet_energy',
        coupleId: 'cpl_1',
        name: 'Garabu Dormilon',
        bodyImageUrl: 'url',
        eyesConfig: const EyesConfig(
          leftEye: RelativePoint(x: 0.4, y: 0.4),
          rightEye: RelativePoint(x: 0.6, y: 0.4),
        ),
        isSleeping: false,
        hungerValue: 1.0,
        thirstValue: 1.0,
        energyValue: 1.0,
        lastFedAt: now.subtract(const Duration(hours: 2)), // 2h sin comer -> 1.0 - 2/8 = 0.75
        lastWateredAt: now.subtract(const Duration(hours: 2)), // 2h sin agua -> 1.0 - 2/7 = 0.714
        lastSleptAt: now.subtract(const Duration(hours: 6)), // 6h despierto -> 1.0 - 6/12 = 0.50
        createdAt: now,
        updatedAt: now,
      );

      expect(petAwake.hunger, closeTo(0.75, 0.02));
      expect(petAwake.thirst, closeTo(0.714, 0.02));
      expect(petAwake.energy, closeTo(0.50, 0.015));

      // Al dormir 3 horas: energía recarga +3/7.5 = +0.40, hambre baja 3× más lento (3h/3 = 1h -> 1.0 - 1/8 = 0.875)
      final petSleeping = petAwake.copyWith(
        isSleeping: true,
        hungerValue: 1.0,
        thirstValue: 1.0,
        energyValue: 0.45,
        lastFedAt: now.subtract(const Duration(hours: 3)),
        lastWateredAt: now.subtract(const Duration(hours: 3)),
        sleepStartedAt: now.subtract(const Duration(hours: 3)),
      );
      expect(petSleeping.energy, closeTo(0.85, 0.015));
      expect(petSleeping.hunger, closeTo(0.875, 0.015));
      expect(petSleeping.isFullyRested, false);

      // Si duerme 8 horas queda 100% descansado
      final petRested = petAwake.copyWith(
        isSleeping: true,
        energyValue: 0.20,
        sleepStartedAt: now.subtract(const Duration(hours: 8)),
      );
      expect(petRested.energy, closeTo(1.0, 0.01));
      expect(petRested.isFullyRested, true);

      final map = petSleeping.toMap();
      final fromMap = PetModel.fromMap(map, 'pet_energy');
      expect(fromMap.energyValue, 0.45);
      expect(fromMap.isSleeping, true);
    });

    test('PetRepository.applyMinigameOutcome gasta suavemente (-3% hambre, -4% sed, -3% energía)', () async {
      final repo = PetRepository();
      final pet = await repo.createPet(
        coupleId: 'cpl_game_vitals',
        name: 'Jugueton',
        bodyBytes: Uint8List.fromList([1, 2, 3]),
        eyesConfig: const EyesConfig(
          leftEye: RelativePoint(x: 0.4, y: 0.4),
          rightEye: RelativePoint(x: 0.6, y: 0.4),
        ),
      );

      expect(pet.coins, 120);

      await repo.applyMinigameOutcome(
        petId: pet.id,
        coinsDelta: 20,
        expDelta: 40,
      );

      final updated = await repo.getPet(pet.id);
      expect(updated, isNotNull);
      expect(updated!.coins, 140);
      expect(updated.experience, 40);
      expect(updated.hunger, closeTo(0.97, 0.015));
      expect(updated.thirst, closeTo(0.96, 0.015));
      expect(updated.energy, closeTo(0.97, 0.015));
      expect(updated.happiness, closeTo(1.0, 0.015));
    });

    test('Catálogo de comida separa 7 principales, 3 comida rápida, 3 bebidas y pociones y rebalancea economía', () async {
      expect(kAvailableFruits.length, 7);
      expect(kFastFoodItems.length, 3);
      expect(kDrinkItems.length, 3);
      expect(kPotionItems.length, 1);
      expect(kSpecialFoodItems.length, 6);
      expect(kAllFoodItems.length, 14);
      expect(kSpecialFoodItems.where((f) => f.isDrink).length, 3);
      expect(kSpecialFoodItems.where((f) => !f.isDrink).length, 3);
      expect(findFoodInfoByKey('malteada')?.isDrink, true);
      expect(findFoodInfoByKey('ramen')?.restoreAmount, 0.70);
      expect(findFoodInfoByKey('pocion_energia')?.isEnergyPotion, true);
      expect(findFoodInfoByKey('pocion_energia')?.restoreAmount, 1.0);
      expect(balanceSoloGameCoins(500), 25);
      expect(balanceSoloGameCoins(14), 14);

      final repo = PetRepository();
      final pet = await repo.createPet(
        coupleId: 'cpl_econ',
        name: 'Ahorrador',
        bodyBytes: Uint8List.fromList([1, 2, 3]),
        eyesConfig: const EyesConfig(
          leftEye: RelativePoint(x: 0.4, y: 0.4),
          rightEye: RelativePoint(x: 0.6, y: 0.4),
        ),
      );
      // No permite comprar algo más caro que las monedas actuales
      await repo.buyFruit(petId: pet.id, fruitKey: 'ramen', quantity: 1, price: 999);
      final afterBlocked = await repo.getPet(pet.id);
      expect(afterBlocked!.coins, 120);
      expect(afterBlocked.foodInventory['ramen'], isNull);

      // Sí permite comprar dentro del presupuesto
      await repo.buyFruit(petId: pet.id, fruitKey: 'malteada', quantity: 1, price: 56);
      final afterBought = await repo.getPet(pet.id);
      expect(afterBought!.coins, 64);
      expect(afterBought.foodInventory['malteada'], 1);

      // Compra rápida por lote (buyFoodBatch) descuenta y acumula inventario
      await repo.buyFoodBatch(petId: pet.id, quantities: {'manzana': 3}, totalCost: 45);
      final afterBatch = await repo.getPet(pet.id);
      expect(afterBatch!.coins, 19);
      expect(afterBatch.foodInventory['manzana'], 3);

      // Bebida energética restaura sueño al 100%
      await repo.addCoins(petId: pet.id, amount: 200);
      await repo.buyFoodBatch(petId: pet.id, quantities: {'pocion_energia': 1}, totalCost: 180);
      await repo.feedPet(petId: pet.id, fruitKey: 'pocion_energia');
      final afterPotion = await repo.getPet(pet.id);
      expect(afterPotion!.energyValue, 1.0);
      expect(afterPotion.isSleeping, false);
      expect(afterPotion.foodInventory['pocion_energia'], 0);
    });

    test('Modo solitario, pase de visita 24h y sistema de custodia única funcionan de extremo a extremo', () async {
      final lobby = LobbyRepository();

      // 1) Modo solitario + pase de visita 24h + expiración
      final solo = await lobby.createSoloProfile(user1Id: 'u_solo', user1Name: 'Angel');
      expect(solo.isSoloMode, true);
      expect(solo.isSoloOrigin, true);
      expect(solo.status, 'drawing_body');

      final pass = await lobby.createGuestVisitPass(solo.id);
      final joinedGuest = await lobby.joinWithCode(
        code: pass.code,
        user2Id: 'u_guest',
        user2Name: 'Visita',
      );
      expect(joinedGuest.isGuestVisitor('u_guest'), true);
      expect(joinedGuest.hasAccessForUser('u_guest'), true);
      // Después de 25 horas la visita expira automáticamente
      final in25h = DateTime.now().add(const Duration(hours: 25));
      expect(joinedGuest.isGuestVisitor('u_guest', in25h), false);
      expect(joinedGuest.hasAccessForUser('u_guest', in25h), false);

      // 2) Pareja de origen conjunto -> solicitud de custodia -> rechazo -> disputa -> decisión automática por cuidado
      final invite = await lobby.createCoupleInvite(user1Id: 'u1', user1Name: 'Angel');
      final linked = await lobby.joinWithCode(
        code: invite.inviteCode,
        user2Id: 'u2',
        user2Name: 'Nicole',
      );
      expect(linked.isCoupleOrigin, true);

      // u2 acumula más puntos de cuidado
      await lobby.recordUserInteraction(coupleId: linked.id, userId: 'u2');
      await lobby.recordGameScore(coupleId: linked.id, gameKey: 'salto_garabu', userId: 'u2', score: 50);

      await lobby.requestCustody(
        coupleId: linked.id,
        requesterId: 'u1',
        requesterName: 'Angel',
      );
      var state = await lobby.getCouple(linked.id);
      expect(state!.activeCustodyRequest?['status'], 'pending');
      expect(state.activeCustodyRequest?['frozenUser2Score'], greaterThan(state.activeCustodyRequest?['frozenUser1Score']));

      await lobby.rejectCustodyRequest(coupleId: linked.id, rejecterId: 'u2');
      state = await lobby.getCouple(linked.id);
      expect(state!.activeCustodyRequest?['status'], 'disputed');

      final winnerId = await lobby.resolveCustodyAutomatically(linked.id);
      expect(winnerId, 'u2');

      final resolved = await lobby.getCouple(linked.id);
      expect(resolved!.user1Id, 'u2');
      expect(resolved.user2Id, isNull);
      expect(resolved.isSoloMode, true);
      expect(resolved.isSoloOrigin, true);
      expect(resolved.hasAccessForUser('u2'), true);
      expect(resolved.hasAccessForUser('u1'), false);
    });

    test('CoupleModel serializa y deserializa activeTrivia y activePinturillo', () {
      final now = DateTime.now();
      final couple = CoupleModel(
        id: 'cpl_active_games',
        user1Id: 'u1',
        user1Name: 'Angel',
        user2Id: 'u2',
        user2Name: 'Maria',
        inviteCode: '777888',
        streak: 1,
        lastInteraction: now,
        status: 'ready',
        createdAt: now,
        activeTrivia: {
          'initiatorId': 'u1',
          'roundId': 'rnd_1',
          'user1Answers': [0, 1, 2, 0, 3],
        },
        activePinturillo: {
          'artistId': 'u1',
          'word': 'CORAZON',
          'category': 'Amor',
        },
      );

      final map = couple.toMap();
      final fromMap = CoupleModel.fromMap(map, 'cpl_active_games');

      expect(fromMap.activeTrivia?['initiatorId'], 'u1');
      expect(fromMap.activeTrivia?['roundId'], 'rnd_1');
      expect(fromMap.activePinturillo?['word'], 'CORAZON');
      expect(fromMap.activePinturillo?['category'], 'Amor');
    });

    test('CoupleModel gestiona interacciones individuales y presencia en linea', () {
      final now = DateTime.now();
      final todayStr = '${now.year}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}';

      final couple = CoupleModel(
        id: 'cpl_presence',
        user1Id: 'u1',
        user1Name: 'Angel',
        user2Id: 'u2',
        user2Name: 'Maria',
        inviteCode: '999888',
        streak: 4,
        lastInteraction: now,
        status: 'ready',
        user1LastInteractionDate: todayStr,
        user2LastInteractionDate: null,
        user1LastSeen: now.subtract(const Duration(seconds: 30)), // En línea (hace 30s)
        user2LastSeen: now.subtract(const Duration(minutes: 10)), // Desconectado (hace 10m)
        createdAt: now,
      );

      // Verificación de interacción individual de hoy
      expect(couple.hasUser1InteractedToday(now), true);
      expect(couple.hasUser2InteractedToday(now), false);
      expect(couple.hasBothInteractedToday(now), false);

      // Verificación de presencia en línea
      expect(couple.isUser1Online(now), true);
      expect(couple.isUser2Online(now), false);

      // Al interactuar u2 hoy
      final updated = couple.copyWith(
        user2LastInteractionDate: todayStr,
        user2LastSeen: now,
      );
      expect(updated.hasUser2InteractedToday(now), true);
      expect(updated.hasBothInteractedToday(now), true);
      expect(updated.isUser2Online(now), true);

      // Serialización y deserialización
      final map = updated.toMap();
      final fromMap = CoupleModel.fromMap(map, 'cpl_presence');
      expect(fromMap.user1LastInteractionDate, todayStr);
      expect(fromMap.user2LastInteractionDate, todayStr);
      expect(fromMap.hasBothInteractedToday(now), true);
      expect(fromMap.isUser1Online(now), true);
    });
  });
}
