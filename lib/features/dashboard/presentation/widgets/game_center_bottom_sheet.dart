import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../core/services/audio_service.dart';
import '../../../../core/services/offline_sync_service.dart';
import '../../../../core/services/p2p_game_service.dart';
import '../../../../core/theme/garabu_theme.dart';
import '../../../auth/data/auth_repository.dart';
import '../../../canvas/presentation/fruit_canvas_screen.dart';
import '../../../lobby/data/lobby_repository.dart';
import '../../../lobby/domain/couple_model.dart';
import '../../../minigames/atrapa_garabutos_screen.dart';
import '../../../minigames/batalla_cosquillas_screen.dart';
import '../../../minigames/brinca_nubes_screen.dart';
import '../../../minigames/corta_frutas_screen.dart';
import '../../../minigames/dibuja_adivina_screen.dart';
import '../../../minigames/esquiva_lluvia_screen.dart';
import '../../../minigames/frutas_match_screen.dart';
import '../../../minigames/fusion_frutas_screen.dart';
import '../../../minigames/garabu_hockey_screen.dart';
import '../../../minigames/garabu_run_screen.dart';
import '../../../minigames/memoria_frutal_screen.dart';
import '../../../minigames/p2p_batalla_naval_screen.dart';
import '../../../minigames/p2p_conecta4_screen.dart';
import '../../../minigames/p2p_duelo_reflejos_screen.dart';
import '../../../minigames/p2p_futbol_chapas_screen.dart';
import '../../../minigames/p2p_memorama_duelo_screen.dart';
import '../../../minigames/p2p_othello_screen.dart';
import '../../../minigames/p2p_penales_screen.dart';
import '../../../minigames/p2p_pong_screen.dart';
import '../../../minigames/p2p_tiro_blanco_screen.dart';
import '../../../minigames/p2p_uno_frutal_screen.dart';
import '../../../minigames/salto_garabu_screen.dart';
import '../../../minigames/simon_garabu_screen.dart';
import '../../../minigames/tic_tac_toe_screen.dart';
import '../../../minigames/torre_garabu_screen.dart';
import '../../../minigames/trivia_pareja_screen.dart';
import '../../../minigames/vibora_frutal_screen.dart';
import '../../../minigames/widgets/game_custom_icon.dart';
import '../../../pet/data/pet_repository.dart';
import '../../../pet/domain/pet_model.dart';

class _GameCatalogEntry {
  final String id;
  final String title;
  final String howToPlay;
  final bool requires6Fruits;
  final bool requiresWater;
  final Widget Function(PetModel pet, CoupleModel? couple) builder;

  const _GameCatalogEntry({
    required this.id,
    required this.title,
    required this.howToPlay,
    this.requires6Fruits = false,
    this.requiresWater = false,
    required this.builder,
  });
}

class GameCenterBottomSheet extends ConsumerStatefulWidget {
  final PetModel pet;
  final CoupleModel? couple;

  const GameCenterBottomSheet({
    super.key,
    required this.pet,
    this.couple,
  });

  static void show(BuildContext context, PetModel pet, [CoupleModel? couple]) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => GameCenterBottomSheet(pet: pet, couple: couple),
    );
  }

  @override
  ConsumerState<GameCenterBottomSheet> createState() => _GameCenterBottomSheetState();
}

class _GameCenterBottomSheetState extends ConsumerState<GameCenterBottomSheet> {
  int _selectedTabIndex = 0; // 0: Solitario, 1: Pareja
  OverlayEntry? _activeInfoOverlay;
  Timer? _autoDismissTimer;

  static final List<_GameCatalogEntry> _soloCatalog = [
    _GameCatalogEntry(
      id: 'fusion_frutas',
      title: 'Fusión de Frutas',
      howToPlay: 'Deja caer frutas y junta dos iguales para hacerlas crecer hasta crear el Vaso de Agua.',
      requires6Fruits: true,
      requiresWater: true,
      builder: (pet, couple) => FusionFrutasScreen(pet: pet, couple: couple),
    ),
    _GameCatalogEntry(
      id: 'atrapa_garabutos',
      title: 'Atrapa Garabutos',
      howToPlay: 'Mantén presionado para mover a tu Garabu. Atrapa frutas y corazones, esquiva bombas (3 vidas).',
      requires6Fruits: true,
      builder: (pet, couple) => AtrapaGarabutosScreen(pet: pet, couple: couple),
    ),
    _GameCatalogEntry(
      id: 'batalla_cosquillas',
      title: 'Batalla de Cosquillas',
      howToPlay: 'Toca rápido las pulguitas sobre tu Garabu para llenar la barra de risas x2.',
      builder: (pet, couple) => BatallaCosquillasScreen(pet: pet, couple: couple),
    ),
    _GameCatalogEntry(
      id: 'salto_garabu',
      title: 'Salto Garabu',
      howToPlay: 'Toca la pantalla para impulsar a tu Garabu entre las columnas y recoger frutas.',
      builder: (pet, couple) => SaltoGarabuScreen(pet: pet, couple: couple),
    ),
    _GameCatalogEntry(
      id: 'garabu_run',
      title: 'Garabu Run',
      howToPlay: 'Toca para saltar obstáculos (permite doble salto) y atrapa frutas en el aire.',
      builder: (pet, couple) => GarabuRunScreen(pet: pet, couple: couple),
    ),
    _GameCatalogEntry(
      id: 'brinca_nubes',
      title: 'Brinca Nubes',
      howToPlay: 'Desliza de lado a lado para guiar a tu Garabu saltando cada vez más alto.',
      builder: (pet, couple) => BrincaNubesScreen(pet: pet, couple: couple),
    ),
    _GameCatalogEntry(
      id: 'torre_garabu',
      title: 'Torre Garabu',
      howToPlay: 'Toca en el instante exacto para apilar cada bloque y subir a tu Garabu lo más alto posible.',
      builder: (pet, couple) => TorreGarabuScreen(pet: pet, couple: couple),
    ),
    _GameCatalogEntry(
      id: 'esquiva_lluvia',
      title: 'Esquiva Lluvia',
      howToPlay: 'Arrastra a tu Garabu libremente por todo el cuaderno esquivando rayos y recogiendo estrellas.',
      builder: (pet, couple) => EsquivaLluviaScreen(pet: pet, couple: couple),
    ),
    _GameCatalogEntry(
      id: 'vibora_frutal',
      title: 'Víbora Frutal',
      howToPlay: 'Desliza para dirigir a tu Garabu comiendo frutas sin chocar contigo ni con los bordes.',
      requires6Fruits: true,
      builder: (pet, couple) => ViboraFrutalScreen(pet: pet, couple: couple),
    ),
    _GameCatalogEntry(
      id: 'frutas_match',
      title: 'Frutas Match-3',
      howToPlay: 'Intercambia frutas vecinas para alinear 3 o más iguales y crear combos en 20 movimientos.',
      requires6Fruits: true,
      builder: (pet, couple) => FrutasMatchScreen(pet: pet, couple: couple),
    ),
    _GameCatalogEntry(
      id: 'corta_frutas',
      title: 'Corta Frutas',
      howToPlay: 'Desliza el dedo para rebanar las frutas en el aire sin tocar las bombas (3 vidas).',
      requires6Fruits: true,
      builder: (pet, couple) => CortaFrutasScreen(pet: pet, couple: couple),
    ),
    _GameCatalogEntry(
      id: 'memoria_frutal',
      title: 'Memoria Frutal',
      howToPlay: 'Voltea cartas y encuentra todas las parejas de frutas y a tu Garabu en pocos intentos.',
      requires6Fruits: true,
      requiresWater: true,
      builder: (pet, couple) => MemoriaFrutalScreen(pet: pet, couple: couple),
    ),
    _GameCatalogEntry(
      id: 'simon_garabu',
      title: 'Simón Garabu',
      howToPlay: 'Observa qué frutas ilumina tu Garabu y repite la secuencia en el mismo orden.',
      requires6Fruits: true,
      builder: (pet, couple) => SimonGarabuScreen(pet: pet, couple: couple),
    ),
  ];

  @override
  void dispose() {
    _hideInfoOverlay();
    super.dispose();
  }

  void _showInfoOverlay(BuildContext anchorContext, String title, String howToPlay, {bool autoClose = false}) {
    _hideInfoOverlay();
    ref.read(audioServiceProvider).hapticSelection();

    final overlay = Overlay.of(context);
    final renderBox = anchorContext.findRenderObject() as RenderBox?;
    final screenSize = MediaQuery.of(context).size;
    final top = renderBox != null
        ? (renderBox.localToGlobal(Offset.zero).dy - 92).clamp(64.0, screenSize.height - 150.0)
        : screenSize.height * 0.35;

    _activeInfoOverlay = OverlayEntry(
      builder: (_) => Positioned(
        top: top,
        left: 24,
        right: 24,
        child: IgnorePointer(
          ignoring: !autoClose,
          child: GestureDetector(
            onTap: _hideInfoOverlay,
            child: Material(
              color: Colors.transparent,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                decoration: BoxDecoration(
                  color: GarabuTheme.deepEspresso.withValues(alpha: 0.95),
                  borderRadius: BorderRadius.circular(18),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.22),
                      blurRadius: 14,
                      offset: const Offset(0, 4),
                    ),
                  ],
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: const TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.bold,
                        color: Colors.white,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      howToPlay,
                      style: TextStyle(
                        fontSize: 12.5,
                        color: Colors.white.withValues(alpha: 0.9),
                        height: 1.35,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );

    overlay.insert(_activeInfoOverlay!);
    if (autoClose) {
      _autoDismissTimer = Timer(const Duration(seconds: 3), _hideInfoOverlay);
    }
  }

  void _hideInfoOverlay() {
    _autoDismissTimer?.cancel();
    _autoDismissTimer = null;
    _activeInfoOverlay?.remove();
    _activeInfoOverlay = null;
  }

  void _showMissingFruitsDialog(
    BuildContext context,
    PetModel livePet,
    List<FruitInfo> missingFruits,
    String gameTitle,
  ) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: GarabuTheme.paperWhite,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
        title: Row(
          children: [
            const Icon(Icons.brush_rounded, color: GarabuTheme.primaryBrown),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                gameTitle,
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                  color: GarabuTheme.deepEspresso,
                ),
              ),
            ),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Dibuja primero las frutas que faltan:',
              style: TextStyle(fontSize: 13, color: GarabuTheme.textSecondary),
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: missingFruits.map((fruit) {
                return ActionChip(
                  avatar: CircleAvatar(
                    backgroundColor: fruit.color.withValues(alpha: 0.2),
                    child: Icon(Icons.edit_rounded, size: 14, color: fruit.color),
                  ),
                  label: Text(
                    fruit.name,
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.bold,
                      color: GarabuTheme.deepEspresso,
                    ),
                  ),
                  backgroundColor: Colors.white,
                  side: BorderSide(color: fruit.color.withValues(alpha: 0.55)),
                  onPressed: () {
                    Navigator.of(ctx).pop();
                    Navigator.of(context).pop();
                    Navigator.of(context).push(
                      MaterialPageRoute(
                        builder: (_) => FruitCanvasScreen(pet: livePet, fruit: fruit),
                      ),
                    );
                  },
                );
              }).toList(),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Cerrar', style: TextStyle(color: GarabuTheme.primaryBrown)),
          ),
        ],
      ),
    );
  }

  void _launchSoloEntry(PetModel livePet, _GameCatalogEntry entry) {
    ref.read(audioServiceProvider).playTap();
    if (entry.requires6Fruits) {
      final missing = getMissingFruitsForGame(livePet, includeWater: entry.requiresWater);
      if (missing.isNotEmpty) {
        _showMissingFruitsDialog(context, livePet, missing, entry.title);
        return;
      }
    }
    Navigator.of(context).pop();
    Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => entry.builder(livePet, widget.couple)),
    );
  }

  @override
  Widget build(BuildContext context) {
    final livePet = ref.watch(currentPetProvider(widget.pet.id)).value ?? widget.pet;
    final liveCouple = widget.couple != null
        ? (ref.watch(currentCoupleProvider(widget.couple!.id)).value ?? widget.couple)
        : null;
    final isOnline = ref.watch(connectivityStatusProvider).value ?? true;
    final u1 = liveCouple?.user1Name ?? 'P1';
    final u2 = liveCouple?.user2Name ?? 'P2';

    return Container(
      decoration: const BoxDecoration(
        color: GarabuTheme.cardSurface,
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      padding: EdgeInsets.only(
        left: 18,
        right: 18,
        top: 14,
        bottom: MediaQuery.of(context).viewInsets.bottom + 20,
      ),
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: MediaQuery.of(context).size.height * 0.84),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 38,
              height: 4,
              decoration: BoxDecoration(
                color: GarabuTheme.warmSand,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            const SizedBox(height: 12),

            // Header limpio y minimalista
            Row(
              children: [
                const Icon(Icons.sports_esports_rounded, size: 24, color: GarabuTheme.primaryBrown),
                const SizedBox(width: 8),
                const Text(
                  'Juegos',
                  style: TextStyle(
                    fontSize: 19,
                    fontWeight: FontWeight.bold,
                    color: GarabuTheme.deepEspresso,
                  ),
                ),
                const Spacer(),
                IconButton(
                  icon: const Icon(Icons.close_rounded, color: GarabuTheme.textSecondary),
                  onPressed: () => Navigator.of(context).pop(),
                ),
              ],
            ),
            const SizedBox(height: 8),

            // Pestañas minimalistas: [Solitario] / [Pareja]
            Container(
              padding: const EdgeInsets.all(4),
              decoration: BoxDecoration(
                color: GarabuTheme.warmSand.withValues(alpha: 0.3),
                borderRadius: BorderRadius.circular(16),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: _buildTabButton(index: 0, icon: Icons.person_rounded, title: 'Solitario'),
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: _buildTabButton(index: 1, icon: Icons.favorite_rounded, title: 'Pareja'),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),

            // Lista compacta y limpia de juegos
            Flexible(
              child: _selectedTabIndex == 0
                  ? ListView.separated(
                      shrinkWrap: true,
                      physics: const BouncingScrollPhysics(),
                      itemCount: _soloCatalog.length,
                      separatorBuilder: (_, __) => const SizedBox(height: 10),
                      itemBuilder: (context, index) {
                        final entry = _soloCatalog[index];
                        final rec1 =
                            liveCouple?.gameRecords['${entry.id}_${liveCouple.user1Id}'] ?? 0;
                        final rec2 =
                            liveCouple?.gameRecords['${entry.id}_${liveCouple.user2Id}'] ?? 0;

                        String? recordStr;
                        if (liveCouple != null) {
                          if (liveCouple.isSoloMode) {
                            if (entry.id == 'atrapa_garabutos') {
                              final t1 = liveCouple.gameRecords[
                                      'atrapa_garabutos_time_${liveCouple.user1Id}'] ??
                                  0;
                              recordStr = '$u1 $rec1 (${formatStopwatchSeconds(t1)})';
                            } else {
                              recordStr = '$u1 $rec1';
                            }
                          } else if (entry.id == 'atrapa_garabutos') {
                            final t1 = liveCouple.gameRecords[
                                    'atrapa_garabutos_time_${liveCouple.user1Id}'] ??
                                0;
                            final t2 = liveCouple.gameRecords[
                                    'atrapa_garabutos_time_${liveCouple.user2Id}'] ??
                                0;
                            recordStr =
                                '$u1 $rec1 (${formatStopwatchSeconds(t1)}) · $u2 $rec2 (${formatStopwatchSeconds(t2)})';
                          } else {
                            recordStr = '$u1 $rec1 · $u2 $rec2';
                          }
                        }

                        final hasMissing = entry.requires6Fruits &&
                            getMissingFruitsForGame(livePet, includeWater: entry.requiresWater)
                                .isNotEmpty;

                        return _buildMinimalGameTile(
                          gameId: entry.id,
                          title: entry.title,
                          recordText: recordStr,
                          howToPlay: entry.howToPlay,
                          needsDrawingHint: hasMissing,
                          onPlay: () => _launchSoloEntry(livePet, entry),
                        );
                      },
                    )
                  : _buildCoupleList(livePet, liveCouple, u1, u2, isOnline),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildCoupleList(
    PetModel livePet,
    CoupleModel? liveCouple,
    String u1,
    String u2,
    bool isOnline,
  ) {
    final myUid = ref.read(currentUserProvider)?.id ??
        ref.read(authRepositoryProvider).currentUser?.id;
    final tttData = liveCouple?.activeTicTacToe;
    final isMyTttTurn =
        tttData != null && tttData['status'] == 'playing' && tttData['turnUserId'] == myUid;
    final p2pData = liveCouple?.activeP2PGame;

    bool isPartnerWaitingP2P(String key) =>
        myUid != null &&
        P2PGameSession.canJoinExistingOffer(
          activeP2P: p2pData,
          gameKey: key,
          myUserId: myUid,
        );

    final isSoloNoGuest =
        liveCouple != null && liveCouple.isSoloMode && !liveCouple.hasActiveGuestVisit();

    void showNoPartnerDialog() {
      ref.read(audioServiceProvider).playTap();
      showDialog(
        context: context,
        builder: (ctx) => AlertDialog(
          backgroundColor: GarabuTheme.paperWhite,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
          title: const Row(
            children: [
              Icon(Icons.people_outline_rounded, color: GarabuTheme.primaryBrown),
              SizedBox(width: 8),
              Expanded(
                child: Text(
                  'No tienes con quién jugar',
                  style: TextStyle(
                    fontSize: 16.5,
                    fontWeight: FontWeight.bold,
                    color: GarabuTheme.deepEspresso,
                  ),
                ),
              ),
            ],
          ),
          content: const Text(
            'Los juegos de pareja requieren otra persona real (sin bots). Puedes enlazar una pareja o enviar un pase de visita de 24 h desde Ajustes, o entrar al Parquecito para jugar con otros jugadores.',
            style: TextStyle(
              fontSize: 13.5,
              color: GarabuTheme.textSecondary,
              height: 1.4,
            ),
          ),
          actions: [
            ElevatedButton(
              onPressed: () => Navigator.of(ctx).pop(),
              style: ElevatedButton.styleFrom(
                backgroundColor: GarabuTheme.primaryBrown,
                foregroundColor: Colors.white,
                elevation: 0,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
              ),
              child: const Text('Entendido'),
            ),
          ],
        ),
      );
    }

    String? winsRecord(String key) {
      if (liveCouple == null) return null;
      if (isSoloNoGuest) return 'Requiere pareja o visita 24 h';
      final r1 = liveCouple.gameRecords['${key}_${liveCouple.user1Id}'] ?? 0;
      final r2 = liveCouple.gameRecords['${key}_${liveCouple.user2Id}'] ?? 0;
      return '$u1 $r1 · $u2 $r2';
    }

    final p2pEntries = <({String id, String title, String howToPlay, Widget Function() builder})>[
      (
        id: 'garabu_hockey',
        title: 'Garabu Hockey',
        howToPlay: 'Air Hockey en vivo P2P (0 Firebase en partida). Primero en llegar a 7 goles gana.',
        builder: () => GarabuHockeyScreen(pet: livePet, couple: liveCouple!),
      ),
      (
        id: 'p2p_uno_frutal',
        title: 'UNO Frutal',
        howToPlay: 'UNO en vivo con tus frutas, +2, salta y comodines de agua. ¡Queda sin cartas primero!',
        builder: () => P2PUnoFrutalScreen(pet: livePet, couple: liveCouple!),
      ),
      (
        id: 'p2p_conecta4',
        title: 'Conecta 4',
        howToPlay: 'Deja caer tus frutas y conecta 4 en línea horizontal, vertical o diagonal.',
        builder: () => P2PConecta4Screen(pet: livePet, couple: liveCouple!),
      ),
      (
        id: 'p2p_futbol_chapas',
        title: 'Fútbol Chapas',
        howToPlay: 'Arrastra tus 3 chapas de Garabu como resortera para meter la fruta en el arco rival.',
        builder: () => P2PFutbolChapasScreen(pet: livePet, couple: liveCouple!),
      ),
      (
        id: 'p2p_pong',
        title: 'Ping-Pong Garabu',
        howToPlay: 'Desliza tu paleta en vivo y devuelve la fruta cada vez más rápido (a 7 puntos).',
        builder: () => P2PPongScreen(pet: livePet, couple: liveCouple!),
      ),
      (
        id: 'p2p_penales',
        title: 'Penales Garabu',
        howToPlay: 'Alterna entre patear tu fruta y atajar lanzando a tu Garabu portero.',
        builder: () => P2PPenalesScreen(pet: livePet, couple: liveCouple!),
      ),
      (
        id: 'p2p_batalla_naval',
        title: 'Batalla Naval',
        howToPlay: 'Acomoda tu flota y hunde los 4 barcos ocultos de tu pareja antes que ella los tuyos.',
        builder: () => P2PBatallaNavalScreen(pet: livePet, couple: liveCouple!),
      ),
      (
        id: 'p2p_othello',
        title: 'Othello Frutal',
        howToPlay: 'Encierra las frutas rivales entre las tuyas para voltearlas y dominar el tablero 6×6.',
        builder: () => P2POthelloScreen(pet: livePet, couple: liveCouple!),
      ),
      (
        id: 'p2p_tiro_blanco',
        title: 'Tiro al Blanco',
        howToPlay: 'Toca cuando la mira pase por el centro para clavar 5 frutas-dardo en la diana.',
        builder: () => P2PTiroBlancoScreen(pet: livePet, couple: liveCouple!),
      ),
      (
        id: 'p2p_duelo_reflejos',
        title: 'Duelo de Reflejos',
        howToPlay: 'Espera a que aparezca la fruta y toca antes que tu pareja (¡no toques bombas!).',
        builder: () => P2PDueloReflejosScreen(pet: livePet, couple: liveCouple!),
      ),
      (
        id: 'p2p_memorama_duelo',
        title: 'Memorama Duelo',
        howToPlay: 'Destapen cartas en vivo por turnos con sus frutas y Garabu. Quien junte más pares gana.',
        builder: () => P2PMemoramaDueloScreen(pet: livePet, couple: liveCouple!),
      ),
    ];

    return ListView(
      shrinkWrap: true,
      physics: const BouncingScrollPhysics(),
      children: [
        if (isSoloNoGuest)
          Container(
            padding: const EdgeInsets.all(12),
            margin: const EdgeInsets.only(bottom: 10),
            decoration: BoxDecoration(
              color: const Color(0xFFFFF3E0),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: const Color(0xFFFFCC80)),
            ),
            child: const Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(Icons.people_outline_rounded, size: 19, color: Color(0xFFE65100)),
                SizedBox(width: 9),
                Expanded(
                  child: Text(
                    'No tienes con quién jugar en pareja todavía. Enlaza una pareja o envía un pase de visita de 24 h en Ajustes, o entra al Parquecito para retar a otras personas.',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: GarabuTheme.deepEspresso,
                      height: 1.35,
                    ),
                  ),
                ),
              ],
            ),
          )
        else if (!isOnline)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            margin: const EdgeInsets.only(bottom: 10),
            decoration: BoxDecoration(
              color: const Color(0xFFFFEBEE),
              borderRadius: BorderRadius.circular(14),
            ),
            child: const Row(
              children: [
                Icon(Icons.wifi_off_rounded, size: 17, color: Color(0xFFC62828)),
                SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Requiere conexión a internet',
                    style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: Color(0xFFB71C1C)),
                  ),
                ),
              ],
            ),
          ),
        for (final entry in p2pEntries) ...[
          _buildMinimalGameTile(
            gameId: entry.id,
            title: entry.title,
            recordText: winsRecord(entry.id),
            howToPlay: entry.howToPlay,
            showDotAlert: !isSoloNoGuest && isPartnerWaitingP2P(entry.id),
            isLocked: isSoloNoGuest,
            onPlay: isSoloNoGuest
                ? showNoPartnerDialog
                : ((isOnline && liveCouple != null)
                    ? () {
                        ref.read(audioServiceProvider).playTap();
                        Navigator.of(context).pop();
                        Navigator.of(context).push(
                          MaterialPageRoute(builder: (_) => entry.builder()),
                        );
                      }
                    : null),
          ),
          const SizedBox(height: 10),
        ],
        _buildMinimalGameTile(
          gameId: 'tic_tac_toe',
          title: 'Tic-Tac-Toe',
          recordText: isSoloNoGuest ? 'Requiere pareja o visita 24 h' : winsRecord('tic_tac_toe'),
          howToPlay: 'Gato clásico 3×3 por turnos con tu pareja.',
          showDotAlert: !isSoloNoGuest && isMyTttTurn,
          isLocked: isSoloNoGuest,
          onPlay: isSoloNoGuest
              ? showNoPartnerDialog
              : ((isOnline && liveCouple != null)
                  ? () {
                      ref.read(audioServiceProvider).playTap();
                      Navigator.of(context).pop();
                      Navigator.of(context).push(
                        MaterialPageRoute(
                          builder: (_) => TicTacToeScreen(pet: livePet, couple: liveCouple),
                        ),
                      );
                    }
                  : null),
        ),
        const SizedBox(height: 10),
        _buildMinimalGameTile(
          gameId: 'trivia_pareja',
          title: 'Trivia de Pareja',
          recordText: isSoloNoGuest ? 'Requiere pareja o visita 24 h' : winsRecord('trivia_pareja'),
          howToPlay: 'Responde preguntas y descubre cuántos match logran juntos.',
          isLocked: isSoloNoGuest,
          onPlay: isSoloNoGuest
              ? showNoPartnerDialog
              : (isOnline
                  ? () {
                      ref.read(audioServiceProvider).playTap();
                      Navigator.of(context).pop();
                      Navigator.of(context).push(
                        MaterialPageRoute(
                          builder: (_) => TriviaParejaScreen(pet: livePet, couple: liveCouple),
                        ),
                      );
                    }
                  : null),
        ),
        const SizedBox(height: 10),
        _buildMinimalGameTile(
          gameId: 'dibuja_adivina',
          title: 'Dibuja y Adivina',
          recordText: isSoloNoGuest ? 'Requiere pareja o visita 24 h' : winsRecord('dibuja_adivina'),
          howToPlay: 'Dibuja una palabra secreta para que tu pareja la adivine.',
          isLocked: isSoloNoGuest,
          onPlay: isSoloNoGuest
              ? showNoPartnerDialog
              : (isOnline
                  ? () {
                      ref.read(audioServiceProvider).playTap();
                      Navigator.of(context).pop();
                      Navigator.of(context).push(
                        MaterialPageRoute(
                          builder: (_) => DibujaAdivinaScreen(pet: livePet, couple: liveCouple),
                        ),
                      );
                    }
                  : null),
        ),
      ],
    );
  }

  Widget _buildTabButton({
    required int index,
    required IconData icon,
    required String title,
  }) {
    final isSelected = _selectedTabIndex == index;
    return InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: () {
        ref.read(audioServiceProvider).hapticSelection();
        setState(() => _selectedTabIndex = index);
      },
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: const EdgeInsets.symmetric(vertical: 9),
        decoration: BoxDecoration(
          color: isSelected ? Colors.white : Colors.transparent,
          borderRadius: BorderRadius.circular(12),
          boxShadow: isSelected
              ? [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.05),
                    blurRadius: 5,
                    offset: const Offset(0, 2),
                  ),
                ]
              : null,
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              icon,
              size: 16,
              color: isSelected
                  ? (index == 1 ? const Color(0xFFE91E63) : GarabuTheme.primaryBrown)
                  : GarabuTheme.textSecondary,
            ),
            const SizedBox(width: 6),
            Text(
              title,
              style: TextStyle(
                fontSize: 13,
                fontWeight: isSelected ? FontWeight.bold : FontWeight.w500,
                color: isSelected ? GarabuTheme.deepEspresso : GarabuTheme.textSecondary,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildMinimalGameTile({
    required String gameId,
    required String title,
    String? recordText,
    required String howToPlay,
    bool needsDrawingHint = false,
    bool showDotAlert = false,
    bool isLocked = false,
    required VoidCallback? onPlay,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: GarabuTheme.paperWhite,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: GarabuTheme.warmSand.withValues(alpha: 0.9), width: 1.3),
      ),
      child: Row(
        children: [
          // Ícono vectorial a medida del juego
          Stack(
            clipBehavior: Clip.none,
            children: [
              GameCustomIcon(gameId: gameId, size: 46),
              if (showDotAlert)
                Positioned(
                  top: -3,
                  right: -3,
                  child: Container(
                    width: 11,
                    height: 11,
                    decoration: BoxDecoration(
                      color: const Color(0xFF2E7D32),
                      shape: BoxShape.circle,
                      border: Border.all(color: Colors.white, width: 1.5),
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(width: 12),

          // Título + Récords compactos
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 14.5,
                    fontWeight: FontWeight.bold,
                    color: GarabuTheme.deepEspresso,
                  ),
                ),
                if (recordText != null) ...[
                  const SizedBox(height: 3),
                  Row(
                    children: [
                      const Icon(Icons.emoji_events_rounded, size: 13, color: Color(0xFFFFA000)),
                      const SizedBox(width: 4),
                      Expanded(
                        child: Text(
                          recordText,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w600,
                            color: GarabuTheme.textSecondary,
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ],
            ),
          ),

          // Botoncito "!" (mantener presionado para ver cómo se juega)
          Builder(
            builder: (btnContext) => GestureDetector(
              onLongPressStart: (_) => _showInfoOverlay(btnContext, title, howToPlay),
              onLongPressEnd: (_) => _hideInfoOverlay(),
              onLongPressCancel: _hideInfoOverlay,
              onTap: () => _showInfoOverlay(btnContext, title, howToPlay, autoClose: true),
              child: Container(
                width: 32,
                height: 32,
                decoration: BoxDecoration(
                  color: Colors.white,
                  shape: BoxShape.circle,
                  border: Border.all(color: GarabuTheme.warmSand, width: 1.4),
                ),
                child: const Center(
                  child: Text(
                    '!',
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w900,
                      color: GarabuTheme.primaryBrown,
                    ),
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(width: 8),

          // Botón minimalista solo de Play (▶) o Candado si no tiene pareja
          Material(
            color: (onPlay != null && !isLocked)
                ? (needsDrawingHint ? const Color(0xFFEF6C00) : GarabuTheme.primaryBrown)
                : GarabuTheme.warmSand,
            shape: const CircleBorder(),
            child: InkWell(
              customBorder: const CircleBorder(),
              onTap: onPlay,
              child: SizedBox(
                width: 40,
                height: 40,
                child: Icon(
                  isLocked
                      ? Icons.lock_outline_rounded
                      : (onPlay == null
                          ? Icons.wifi_off_rounded
                          : (needsDrawingHint ? Icons.brush_rounded : Icons.play_arrow_rounded)),
                  color: Colors.white,
                  size: isLocked || onPlay == null || needsDrawingHint ? 19 : 24,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
