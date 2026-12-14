import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:garabu/core/l10n/app_strings.dart';
import 'package:garabu/features/minigames/widgets/p2p_game_shell.dart';
import 'package:garabu/features/park/data/beauty_contest_repository.dart';
import 'package:garabu/features/park/data/park_duel_repository.dart';
import 'package:garabu/features/park/data/park_friends_repository.dart';
import 'package:garabu/features/park/data/park_socket_service.dart';
import 'package:garabu/features/park/domain/park_pet.dart';
import 'package:garabu/features/park/presentation/widgets/park_2v2_lobby_overlay.dart';
import 'package:garabu/features/park/presentation/widgets/park_friends_drawer.dart';
import 'package:garabu/features/settings/data/park_chat_color_provider.dart';

void main() {
  group('Parquecito Comunal Tests', () {
    test('ParkDuelRepository guarda marcador permanente no reiniciable (5 a 1) entre dos mascotas', () async {
      final repo = ParkDuelRepository();
      final p1 = 'pet_alpha_${DateTime.now().millisecondsSinceEpoch}';
      final p2 = 'pet_beta_${DateTime.now().millisecondsSinceEpoch}';

      for (int i = 0; i < 5; i++) {
        await repo.recordDuelOutcome(
          myPetId: p1,
          myPetName: 'Saguate',
          opponentPetId: p2,
          opponentPetName: 'Michi',
          isHost: true,
          iWon: true,
        );
      }
      await repo.recordDuelOutcome(
        myPetId: p2,
        myPetName: 'Michi',
        opponentPetId: p1,
        opponentPetName: 'Saguate',
        isHost: false,
        iWon: true,
      );
      // El perdedor no debe duplicar ni reiniciar el marcador
      await repo.recordDuelOutcome(
        myPetId: p1,
        myPetName: 'Saguate',
        opponentPetId: p2,
        opponentPetName: 'Michi',
        isHost: true,
        iWon: false,
      );

      final rec = await repo.getRecord(p1, p2);
      expect(rec, isNotNull);
      expect(rec!.winsFor(p1), 5);
      expect(rec.lossesFor(p1), 1);
      expect(rec.winsFor(p2), 1);
      expect(rec.lossesFor(p2), 5);
    });

    test('ParkPet calcula corazoncitos para soltero, pareja (1 online) y pareja (2 online)', () {
      final solo = ParkPet(
        id: 'p_solo',
        name: 'Lulu',
        owners: 'Angel',
        level: 1,
        streak: 1,
        isCouple: false,
        onlineOwners: 1,
        x: 0.5,
        y: 0.5,
      );
      expect(solo.totalHearts, 1);
      expect(solo.litHearts, 1);

      final coupleOne = ParkPet(
        id: 'p_cpl1',
        name: 'Saguate',
        owners: 'Angel y Nicole',
        level: 4,
        streak: 10,
        isCouple: true,
        onlineOwners: 1,
        x: 0.5,
        y: 0.5,
      );
      expect(coupleOne.totalHearts, 2);
      expect(coupleOne.litHearts, 1);

      final coupleBoth = ParkPet(
        id: 'p_cpl2',
        name: 'Saguate',
        owners: 'Angel y Nicole',
        level: 4,
        streak: 10,
        isCouple: true,
        onlineOwners: 2,
        x: 0.5,
        y: 0.5,
      );
      expect(coupleBoth.totalHearts, 2);
      expect(coupleBoth.litHearts, 2);

      // Colores distintos por defecto para user1 y user2 si no han elegido en Ajustes
      final c1 = resolveParkBubbleColor(savedColor: null, isUser1: true);
      final c2 = resolveParkBubbleColor(savedColor: null, isUser1: false);
      expect(c1, isNot(c2));
      expect(resolveParkBubbleColor(savedColor: 0xFFD86C8A, isUser1: true), 0xFFD86C8A);
    });

    test('ParkPet camina saltando hacia el destino y se detiene al llegar', () {
      final now = DateTime.now();
      final pet = ParkPet(
        id: 'pet_1',
        name: 'Saguate',
        owners: 'Angel y Nicole',
        level: 4,
        streak: 10,
        isMe: true,
        x: 0.2,
        y: 0.5,
      );

      expect(pet.isMoving, false);
      expect(pet.hopOffsetY, 0.0);

      pet.setDestination(0.7, 0.5);
      expect(pet.isMoving, true);

      pet.step(0.1, now);
      expect(pet.x, greaterThan(0.2));
      expect(pet.facingLeft, false);
      expect(pet.hopOffsetY, lessThan(0.0)); // Saltando hacia arriba

      // Simular pasos hasta llegar al destino
      for (int i = 0; i < 40; i++) {
        pet.step(0.1, now);
      }
      expect(pet.x, closeTo(0.7, 0.01));
      expect(pet.isMoving, false);
      expect(pet.hopOffsetY, 0.0);
    });

    test('ParkPet muestra globo de chat estilo Club Penguin y expira automáticamente', () {
      final t0 = DateTime(2026, 12, 12, 17, 30, 0);
      final pet = ParkPet(
        id: 'pet_2',
        name: 'Michi',
        owners: 'Sofi',
        level: 2,
        streak: 3,
        x: 0.5,
        y: 0.5,
      );

      pet.showChat('¡Hola parque!', now: t0);
      expect(pet.chatText, '¡Hola parque!');

      // A los 3s sigue visible
      pet.step(0.016, t0.add(const Duration(seconds: 3)));
      expect(pet.chatText, '¡Hola parque!');

      // Después de 6s desaparece
      pet.step(0.016, t0.add(const Duration(seconds: 6)));
      expect(pet.chatText, isNull);
    });

    test('Mensajes de despertar del servidor son amigables y en español', () {
      expect(buildParkWakeupMessage(40), contains('puertas'));
      expect(buildParkWakeupMessage(25), contains('pasto'));
      expect(buildParkWakeupMessage(15), contains('fuente'));
      expect(buildParkWakeupMessage(5), contains('casi'));
      expect(buildParkWakeupMessage(0), contains('toques'));
    });

    test('parkWebSocketUriFromHttp convierte https a wss y http a ws', () {
      expect(
        parkWebSocketUriFromHttp('https://garabu-park.onrender.com').toString(),
        'wss://garabu-park.onrender.com/',
      );
      expect(
        parkWebSocketUriFromHttp('http://127.0.0.1:8080').toString(),
        'ws://127.0.0.1:8080/',
      );
    });

    testWidgets('5 reacciones garabato renderizan y P2PResultOverlay ya no muestra Revancha', (tester) async {
      P2PReactionType? picked;
      bool exited = false;

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Stack(
              children: [
                const SizedBox.expand(),
                P2PReactionPickerPill(onSelect: (r) => picked = r),
                P2PResultOverlay(
                  title: '¡Ganaste!',
                  scoreLine: '7 — 4',
                  iWon: true,
                  onExit: () => exited = true,
                ),
              ],
            ),
          ),
        ),
      );

      expect(P2PReactionType.values.length, 5);
      expect(parseP2PReaction('angry'), P2PReactionType.angry);
      expect(find.text('Revancha'), findsNothing);
      expect(find.text('Volver'), findsOneWidget);

      await tester.tap(find.text('Volver'));
      expect(exited, isTrue);

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: P2PReactionPickerPill(onSelect: (r) => picked = r),
          ),
        ),
      );
      await tester.tap(find.byType(GarabuReactionFace).at(1));
      expect(picked, P2PReactionType.angry);
    });

    test('Concurso Semanal, Amigos del Parque y Traducciones ES/EN funcionan correctamente', () async {
      // 1. Traducciones idiomáticas naturales
      const es = AppStrings(AppLanguage.es);
      const en = AppStrings(AppLanguage.en);
      expect(es.back, 'Volver');
      expect(en.back, 'Back');
      expect(en.closet, 'Wardrobe');
      expect(en.fashionContest, 'Fashion Contest');

      // 2. Concurso semanal (votación a ciegas sin voto duplicado)
      final contestRepo = BeautyContestRepository();
      const week = '2026-W99';
      await contestRepo.submitEntry(
        weekId: week,
        petId: 'pet_fashion_1',
        petName: 'Saguate',
        owners: 'Angel y Nicole',
        spriteBase64: '',
      );
      await contestRepo.castVote(
        weekId: week,
        entryPetId: 'pet_fashion_1',
        voterUid: 'voter_1',
        isLike: true,
      );
      // Voto duplicado del mismo usuario no debe sumar
      await contestRepo.castVote(
        weekId: week,
        entryPetId: 'pet_fashion_1',
        voterUid: 'voter_1',
        isLike: true,
      );
      final entries = await contestRepo.getEntries(week);
      expect(entries.first.likes, 1);

      // 3. Amistades del Parquecito
      final friendsRepo = ParkFriendsRepository();
      final pending = await friendsRepo.sendOrAcceptFriendRequest(
        myPetId: 'pet_f1',
        myPetName: 'Saguate',
        targetPetId: 'pet_f2',
        targetPetName: 'Michi',
      );
      expect(pending.isPending, isTrue);
      final accepted = await friendsRepo.sendOrAcceptFriendRequest(
        myPetId: 'pet_f2',
        myPetName: 'Michi',
        targetPetId: 'pet_f1',
        targetPetName: 'Saguate',
      );
      expect(accepted.isAccepted, isTrue);
    });

    test('Park2v2LobbyState exige 4/4 jugadores reales para iniciar y permite invitar espacios vacíos', () {
      final partial = Park2v2LobbyState.fromServerMap({
        'lobbyId': 'lob_1',
        'gameKey': 'p2p_2v2_hockey',
        'mySlot': 0,
        'isHost': true,
        'filledCount': 2,
        'canStart': false,
        'slots': [
          {'slot': 0, 'petId': 'p1', 'petName': 'Saguate', 'userId': 'u1', 'userName': 'Angel', 'isMe': true},
          null,
          {'slot': 2, 'petId': 'p2', 'petName': 'Michi', 'userId': 'u2', 'userName': 'Sofi', 'isMe': false},
          null,
        ],
        'pendingBySlot': {},
      });
      expect(partial.canStart, isFalse);
      expect(partial.canInviteSlot(1), isTrue);
      expect(partial.canInviteSlot(3), isTrue);
      expect(partial.canInviteSlot(2), isFalse);
    });

    testWidgets('ParkFriendsDrawer permite eliminar amigos aceptados con confirmación', (tester) async {
      ParkFriendship? removed;
      const friend = ParkFriendship(
        pairKey: 'pet_a__pet_b',
        petAId: 'pet_a',
        petAName: 'Saguate',
        petBId: 'pet_b',
        petBName: 'Michi',
        status: 'accepted',
        requestedByPetId: 'pet_a',
      );

      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            home: Scaffold(
              body: ParkFriendsDrawer(
                myPetId: 'pet_a',
                currentRoomNumber: 1,
                friendships: const [friend],
                onlineMap: const {},
                loading: false,
                onRefresh: () {},
                onJoinRoom: (_) {},
                onAcceptRequest: (_) async {},
                onRemoveFriendship: (f) async => removed = f,
              ),
            ),
          ),
        ),
      );

      expect(find.text('Michi'), findsOneWidget);
      expect(find.byIcon(Icons.person_remove_outlined), findsOneWidget);

      await tester.tap(find.byIcon(Icons.person_remove_outlined));
      await tester.pumpAndSettle();

      expect(find.text('Eliminar amigo'), findsOneWidget);
      await tester.tap(find.text('Eliminar'));
      await tester.pumpAndSettle();

      expect(removed?.pairKey, 'pet_a__pet_b');
    });
  });
}
