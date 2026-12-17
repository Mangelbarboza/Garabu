import 'dart:math';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:garabu/core/services/offline_sync_service.dart';
import 'package:garabu/core/services/p2p_game_service.dart';
import 'package:garabu/features/canvas/presentation/widgets/eye_widget.dart';
import 'package:garabu/features/dashboard/presentation/widgets/game_center_bottom_sheet.dart';
import 'package:garabu/features/lobby/domain/couple_model.dart';
import 'package:garabu/features/minigames/frutas_match_screen.dart';
import 'package:garabu/features/minigames/fusion_frutas_screen.dart';
import 'package:garabu/features/minigames/garabu_colinas_screen.dart';
import 'package:garabu/features/minigames/garabu_hockey_screen.dart';
import 'package:garabu/features/minigames/p2p_batalla_naval_screen.dart';
import 'package:garabu/features/minigames/p2p_conecta4_screen.dart';
import 'package:garabu/features/minigames/p2p_othello_screen.dart';
import 'package:garabu/features/minigames/p2p_uno_frutal_screen.dart';
import 'package:garabu/features/minigames/widgets/game_custom_icon.dart';
import 'package:garabu/features/minigames/widgets/p2p_game_shell.dart';
import 'package:garabu/features/park/domain/park_pet.dart';
import 'package:garabu/features/pet/data/pet_repository.dart';
import 'package:garabu/features/pet/domain/pet_model.dart';

void main() {
  group('Arcade Minimalista y 10 Minijuegos Offline', () {
    test('findMatch3Cells detecta líneas horizontales, verticales y en L/T', () {
      // Tablero 4x4: fila 0 tiene 3 manzanas, col 3 tiene 3 uvas
      final board = [
        'manzana', 'manzana', 'manzana', 'uva',
        'pera', 'naranja', 'banano', 'uva',
        'banano', 'pera', 'naranja', 'uva',
        'naranja', 'banano', 'pera', 'pina',
      ];

      final matches = findMatch3Cells(board, 4);
      expect(matches, containsAll([0, 1, 2, 3, 7, 11]));
      expect(matches.length, 6);

      // Sin coincidencias
      final noMatch = [
        'a', 'b', 'a', 'b',
        'b', 'a', 'b', 'a',
        'a', 'b', 'a', 'b',
        'b', 'a', 'b', 'a',
      ];
      expect(findMatch3Cells(noMatch, 4), isEmpty);
    });

    testWidgets('GameCustomIcon renderiza todos los íconos vectoriales sin errores', (tester) async {
      const allIds = [
        'garabu_colinas',
        'fusion_frutas',
        'atrapa_garabutos',
        'batalla_cosquillas',
        'salto_garabu',
        'garabu_run',
        'brinca_nubes',
        'torre_garabu',
        'esquiva_lluvia',
        'vibora_frutal',
        'frutas_match',
        'corta_frutas',
        'memoria_frutal',
        'simon_garabu',
        'garabu_hockey',
        'p2p_uno_frutal',
        'p2p_conecta4',
        'p2p_batalla_naval',
        'p2p_othello',
        'p2p_memorama_duelo',
        'p2p_pong',
        'p2p_penales',
        'p2p_tiro_blanco',
        'p2p_duelo_reflejos',
        'p2p_futbol_chapas',
        'p2p_mini_golf',
        'p2p_billar',
        'p2p_puntos_cajas',
        'p2p_damas',
        'p2p_domino',
        'p2p_bingo',
        'p2p_disco_garabu',
        'tic_tac_toe',
        'trivia_pareja',
        'dibuja_adivina',
      ];

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Wrap(
              children: [
                for (final id in allIds) GameCustomIcon(gameId: id),
              ],
            ),
          ),
        ),
      );

      expect(find.byType(GameCustomIcon), findsNWidgets(35));
      expect(tester.takeException(), isNull);
    });

    testWidgets('GameCenterBottomSheet muestra diseño minimalista, récords y botón ! sin texto saturado', (tester) async {
      final now = DateTime(2026, 12, 10);
      final allFruits = {
        for (final k in kRequiredFruitGameKeys) k: 'data:image/png;base64,ok',
        'agua': 'data:image/png;base64,w',
      };
      final pet = PetModel(
        id: 'pet1',
        coupleId: 'c1',
        name: 'Saguate',
        bodyImageUrl: '',
        eyesConfig: const EyesConfig(
          leftEye: RelativePoint(x: 0.4, y: 0.4),
          rightEye: RelativePoint(x: 0.6, y: 0.4),
        ),
        drawnFruits: allFruits,
        createdAt: now,
        updatedAt: now,
      );
      final couple = CoupleModel(
        id: 'c1',
        user1Id: 'u1',
        user1Name: 'Angel',
        user2Id: 'u2',
        user2Name: 'Nicole',
        inviteCode: '123456',
        lastInteraction: now,
        status: 'ready',
        gameRecords: {
          'fusion_frutas_u1': 420,
          'fusion_frutas_u2': 380,
        },
        createdAt: now,
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            connectivityStatusProvider.overrideWith((ref) => Stream.value(true)),
            currentPetProvider('pet1').overrideWith((ref) => Stream.value(pet)),
          ],
          child: MaterialApp(
            home: Scaffold(
              body: SizedBox(
                height: 760,
                child: GameCenterBottomSheet(pet: pet, couple: couple),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Títulos visibles y botones minimalistas
      expect(find.text('Garabu Colinas'), findsOneWidget);
      expect(find.text('Fusión de Frutas'), findsOneWidget);
      expect(find.text('Angel 420 · Nicole 380'), findsOneWidget);
      expect(find.text('!'), findsWidgets);
      expect(find.byIcon(Icons.play_arrow_rounded), findsWidgets);

      // Sin textos verbosos ni etiquetas de ruido
      expect(find.textContaining('OFFLINE OK'), findsNothing);
      expect(find.textContaining('+40 EXP'), findsNothing);
      expect(find.textContaining('Jugar Atrapa Garabutos'), findsNothing);

      // Al tocar "!" del primer juego (Garabu Colinas) aparece el recuadro flotante de cómo jugar
      await tester.tap(find.text('!').first);
      await tester.pump();
      expect(find.textContaining('colinas'), findsOneWidget);

      // Esperamos que el timer de auto-cierre se limpie
      await tester.pump(const Duration(seconds: 5));
      expect(tester.takeException(), isNull);
    });

    test('StaticEyeOverlay.proportionalEyeSize escala ojos proporcionalmente en todos los tamaños', () {
      final dashboardEye = StaticEyeOverlay.proportionalEyeSize(const Size(340, 340));
      final atrapaEye = StaticEyeOverlay.proportionalEyeSize(const Size(92, 92));
      final miniPetEye = StaticEyeOverlay.proportionalEyeSize(const Size(44, 44));

      expect(dashboardEye, closeTo(30.0, 0.1));
      expect(atrapaEye, closeTo(8.1, 0.2));
      expect(miniPetEye, closeTo(3.9, 0.2));
      expect(miniPetEye, lessThan(atrapaEye));
      expect(atrapaEye, lessThan(dashboardEye));
    });

    test('Fusión de Frutas evoluciona después del Vaso de Agua sin desaparecer', () {
      int idCounter = 1;
      final now = DateTime.now();
      final bodies = [
        SuikaFruitBody(id: idCounter++, tier: 6, x: 140, y: 300, spawnedAt: now),
        SuikaFruitBody(id: idCounter++, tier: 6, x: 185, y: 300, spawnedAt: now),
      ];

      final res = stepSuikaPhysics(
        bodies: bodies,
        boardWidth: 360,
        boardHeight: 460,
        dt: 0.016,
        nextId: () => idCounter++,
      );

      expect(res.createdWaterGlass, true);
      expect(bodies.length, 1);
      expect(bodies.first.tier, 7);
      expect(kSuikaTiers[bodies.first.tier].label, 'Vaso Dorado');
    });

    test('Garabu Hockey P2P: física detecta golpe de mazo y gol, y señalización valida frescura', () {
      final hockey = AirHockeyState()..resetMatch('manzana');
      hockey.puckX = 0.5;
      hockey.puckY = 0.74;
      hockey.hostX = 0.5;
      hockey.hostY = 0.80;
      hockey.hostVy = -0.025;

      final hitEv = stepAirHockeyPhysics(hockey);
      expect(hitEv.malletHit, true);
      expect(hockey.puckVy, lessThan(0));

      // Gol del Host en portería superior
      hockey.puckX = 0.5;
      hockey.puckY = -0.01;
      hockey.puckVy = -0.03;
      final goalEv = stepAirHockeyPhysics(hockey);
      expect(goalEv.goalScoredBy, 1);
      expect(hockey.hostScore, 1);

      // Validación de señalización P2P (fresca vs vencida vs propia)
      final now = DateTime(2026, 12, 10, 14, 0);
      final freshOffer = {
        'gameKey': 'garabu_hockey',
        'status': 'waiting_peer',
        'hostId': 'u1',
        'offerSdp': 'v=0...',
        'updatedAt': now.subtract(const Duration(seconds: 15)).toIso8601String(),
      };
      expect(
        P2PGameSession.canJoinExistingOffer(
          activeP2P: freshOffer,
          gameKey: 'garabu_hockey',
          myUserId: 'u2',
          now: now,
        ),
        true,
      );
      expect(
        P2PGameSession.canJoinExistingOffer(
          activeP2P: freshOffer,
          gameKey: 'garabu_hockey',
          myUserId: 'u1',
          now: now,
        ),
        false,
      );
      final staleOffer = {
        ...freshOffer,
        'updatedAt': now.subtract(const Duration(minutes: 5)).toIso8601String(),
      };
      expect(
        P2PGameSession.canJoinExistingOffer(
          activeP2P: staleOffer,
          gameKey: 'garabu_hockey',
          myUserId: 'u2',
          now: now,
        ),
        false,
      );

      // Desempate simétrico anti-choque cuando ambos entran al mismo tiempo
      final aYields = P2PGameSession.shouldYieldHostToPartner(myUserId: 'uid_a', partnerHostId: 'uid_b');
      final bYields = P2PGameSession.shouldYieldHostToPartner(myUserId: 'uid_b', partnerHostId: 'uid_a');
      expect(aYields != bYields, true);

      // Protección anti-answerSdp viejo heredado de una partida anterior
      expect(
        P2PGameSession.canApplyAnswerForSession(
          activeP2P: {
            'sessionId': 'u1_200',
            'status': 'waiting_peer',
            'answerSdp': 'v=0 stale answer from old match',
          },
          sessionId: 'u1_200',
        ),
        false,
      );
      expect(
        P2PGameSession.canApplyAnswerForSession(
          activeP2P: {
            'sessionId': 'u1_200',
            'status': 'connected_handshake',
            'answerSessionId': 'u1_100',
            'answerSdp': 'v=0 mismatched session',
          },
          sessionId: 'u1_200',
        ),
        false,
      );
      expect(
        P2PGameSession.canApplyAnswerForSession(
          activeP2P: {
            'sessionId': 'u1_200',
            'status': 'connected_handshake',
            'answerSessionId': 'u1_200',
            'answerSdp': 'v=0 fresh answer',
          },
          sessionId: 'u1_200',
        ),
        true,
      );
    });

    test('Nuevos juegos P2P Plato: UNO Frutal, Conecta 4, Batalla Naval y Othello', () {
      // UNO Frutal
      final deck = buildUnoFruitDeck(Random(42));
      expect(deck.length, 108); // Baraja oficial completa: 4 palos * (0 + 2x1..9 + 2 skip + 2 rev + 2 +2) + 8 comodines
      const top = UnoFruitCard(suit: 'manzana', value: '5');
      expect(const UnoFruitCard(suit: 'manzana', value: '2').canPlayOn(top, 'manzana'), true);
      expect(const UnoFruitCard(suit: 'uva', value: '5').canPlayOn(top, 'manzana'), true);
      expect(const UnoFruitCard(suit: 'wild', value: '+4').canPlayOn(top, 'manzana'), true);
      expect(const UnoFruitCard(suit: 'pera', value: '3').canPlayOn(top, 'manzana'), false);

      // Conecta 4
      final c4 = List.filled(42, 0);
      c4[5 * 7 + 1] = 1;
      c4[5 * 7 + 2] = 1;
      c4[5 * 7 + 3] = 1;
      c4[5 * 7 + 4] = 1;
      expect(findConnect4Winner(c4), hasLength(4));

      // Batalla Naval (4 barcos: 3 + 2 + 2 + 1 = 8 casillas)
      final fleet = generateSeaBattleFleet(Random(7));
      expect(fleet.where((c) => c != 0).length, 8);

      // Othello 6×6 posición inicial
      final oth = List.filled(36, 0);
      oth[2 * 6 + 2] = 2;
      oth[2 * 6 + 3] = 1;
      oth[3 * 6 + 2] = 1;
      oth[3 * 6 + 3] = 2;
      expect(getOthelloFlips(oth, 2 * 6 + 1, 1), [2 * 6 + 2]);
      expect(getOthelloFlips(oth, 0, 1), isEmpty);
    });

    testWidgets('GarabuColinasScreen renderiza carrito, pedales y avanza al acelerar sin errores', (tester) async {
      final now = DateTime(2026, 12, 14);
      final pet = PetModel(
        id: 'pet_hills',
        coupleId: 'c1',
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
          child: MaterialApp(
            home: GarabuColinasScreen(pet: pet, couple: null),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 50));

      expect(tester.takeException(), isNull);
      expect(find.text('GAS'), findsOneWidget);
      expect(find.text('FRENO'), findsOneWidget);
      expect(find.text('0m'), findsOneWidget);

      // Mantener presionado GAS debe avanzar el carrito por las colinas
      final gasCenter = tester.getCenter(find.text('GAS'));
      final gesture = await tester.startGesture(gasCenter);
      for (int i = 0; i < 30; i++) {
        await tester.pump(const Duration(milliseconds: 32));
      }
      await gesture.up();
      await tester.pump(const Duration(milliseconds: 32));

      expect(tester.takeException(), isNull);
      expect(find.text('0m'), findsNothing);
    });

    test('Garabu Colinas tiene 10 biomas con degradado suave cada 1000m, ping badge y ParkPet.inGame', () {
      expect(kHillBiomes.length, 10);
      final b0 = HillBiomeBlend.forMeters(200);
      expect(b0.current.index, 0);
      expect(b0.t, 0.0);

      // En 910m está en transición difuminada hacia Desierto (bioma 1)
      final bFade = HillBiomeBlend.forMeters(910);
      expect(bFade.current.index, 0);
      expect(bFade.next.index, 1);
      expect(bFade.t, greaterThan(0.0));
      expect(bFade.t, lessThan(1.0));

      final b9 = HillBiomeBlend.forMeters(9500);
      expect(b9.current.index, 9);

      // Colores del indicador de ping
      expect(P2PPingBadge.colorForPing(42, connected: true), const Color(0xFF2E7D32));
      expect(P2PPingBadge.colorForPing(130, connected: true), const Color(0xFFEF6C00));
      expect(P2PPingBadge.colorForPing(260, connected: true), const Color(0xFFD32F2F));

      // Estado inGame de ParkPet para espaditas animadas en el Parque
      final p = ParkPet.fromServerMap({'id': 'p1', 'name': 'Milo', 'inGame': true});
      expect(p.inGame, true);
    });
  });
}
