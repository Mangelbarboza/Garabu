import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../core/l10n/app_strings.dart';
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
import '../../../minigames/garabu_colinas_screen.dart';
import '../../../minigames/garabu_hockey_screen.dart';
import '../../../minigames/garabu_run_screen.dart';
import '../../../minigames/memoria_frutal_screen.dart';
import '../../../minigames/p2p_batalla_naval_screen.dart';
import '../../../minigames/p2p_billar_screen.dart';
import '../../../minigames/p2p_bingo_screen.dart';
import '../../../minigames/p2p_conecta4_screen.dart';
import '../../../minigames/p2p_damas_screen.dart';
import '../../../minigames/p2p_disco_garabu_screen.dart';
import '../../../minigames/p2p_domino_screen.dart';
import '../../../minigames/p2p_duelo_reflejos_screen.dart';
import '../../../minigames/p2p_futbol_chapas_screen.dart';
import '../../../minigames/p2p_memorama_duelo_screen.dart';
import '../../../minigames/p2p_mini_golf_screen.dart';
import '../../../minigames/p2p_othello_screen.dart';
import '../../../minigames/p2p_penales_screen.dart';
import '../../../minigames/p2p_pong_screen.dart';
import '../../../minigames/p2p_puntos_cajas_screen.dart';
import '../../../minigames/p2p_tiro_blanco_screen.dart';
import '../../../minigames/p2p_uno_frutal_screen.dart';
import '../../../minigames/salto_garabu_screen.dart';
import '../../../minigames/simon_garabu_screen.dart';
import '../../../minigames/tic_tac_toe_screen.dart';
import '../../../minigames/torre_garabu_screen.dart';
import '../../../minigames/trivia_pareja_screen.dart';
import '../../../minigames/vibora_frutal_screen.dart';
import '../../../minigames/widgets/game_custom_icon.dart';
import '../../../minigames/widgets/p2p_game_shell.dart';
import '../../../pet/data/pet_repository.dart';
import '../../../pet/domain/pet_model.dart';

/// Construye directamente la pantalla de un juego P2P dado su `gameKey`
/// (usado por el banner en vivo del Dashboard para unirse con 1 toque).
Widget? buildCoupleGameScreenByKey(String gameKey, PetModel pet, CoupleModel couple) {
  switch (gameKey) {
    case 'garabu_hockey':
      return GarabuHockeyScreen(pet: pet, couple: couple);
    case 'p2p_uno_frutal':
      return P2PUnoFrutalScreen(pet: pet, couple: couple);
    case 'p2p_conecta4':
      return P2PConecta4Screen(pet: pet, couple: couple);
    case 'p2p_futbol_chapas':
      return P2PFutbolChapasScreen(pet: pet, couple: couple);
    case 'p2p_pong':
      return P2PPongScreen(pet: pet, couple: couple);
    case 'p2p_penales':
      return P2PPenalesScreen(pet: pet, couple: couple);
    case 'p2p_batalla_naval':
      return P2PBatallaNavalScreen(pet: pet, couple: couple);
    case 'p2p_othello':
      return P2POthelloScreen(pet: pet, couple: couple);
    case 'p2p_tiro_blanco':
      return P2PTiroBlancoScreen(pet: pet, couple: couple);
    case 'p2p_duelo_reflejos':
      return P2PDueloReflejosScreen(pet: pet, couple: couple);
    case 'p2p_memorama_duelo':
      return P2PMemoramaDueloScreen(pet: pet, couple: couple);
    case 'p2p_mini_golf':
      return P2PMiniGolfScreen(pet: pet, couple: couple);
    case 'p2p_billar':
      return P2PBillarScreen(pet: pet, couple: couple);
    case 'p2p_puntos_cajas':
      return P2PPuntosCajasScreen(pet: pet, couple: couple);
    case 'p2p_damas':
      return P2PDamasScreen(pet: pet, couple: couple);
    case 'p2p_domino':
      return P2PDominoScreen(pet: pet, couple: couple);
    case 'p2p_bingo':
      return P2PBingoScreen(pet: pet, couple: couple);
    case 'p2p_disco_garabu':
      return P2PDiscoGarabuScreen(pet: pet, couple: couple);
    case 'tic_tac_toe':
      return TicTacToeScreen(pet: pet, couple: couple);
    default:
      return null;
  }
}

class _GameCatalogEntry {
  final String id;
  final String titleEs;
  final String titleEn;
  final String howToPlayEs;
  final String howToPlayEn;
  final bool requires6Fruits;
  final bool requiresWater;
  final Widget Function(PetModel pet, CoupleModel? couple) builder;

  const _GameCatalogEntry({
    required this.id,
    required this.titleEs,
    required this.titleEn,
    required this.howToPlayEs,
    required this.howToPlayEn,
    this.requires6Fruits = false,
    this.requiresWater = false,
    required this.builder,
  });

  String title(AppStrings s) => s.isEn ? titleEn : titleEs;
  String howToPlay(AppStrings s) => s.isEn ? howToPlayEn : howToPlayEs;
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
      id: 'garabu_colinas',
      titleEs: 'Garabu Colinas',
      titleEn: 'Garabu Hills',
      howToPlayEs: 'Conduce tu carrito por colinas, junta gasolina y frutas, y haz vueltas en el aire sin volcarte.',
      howToPlayEn: 'Drive over hills, collect fuel and fruits, and pull off mid-air flips without flipping over.',
      builder: (pet, couple) => GarabuColinasScreen(pet: pet, couple: couple),
    ),
    _GameCatalogEntry(
      id: 'fusion_frutas',
      titleEs: 'Fusión de Frutas',
      titleEn: 'Fruit Merge',
      howToPlayEs: 'Deja caer frutas y junta dos iguales para hacerlas crecer hasta crear el Vaso de Agua.',
      howToPlayEn: 'Drop fruits and merge matching ones to grow them all the way to the Water Glass.',
      requires6Fruits: true,
      requiresWater: true,
      builder: (pet, couple) => FusionFrutasScreen(pet: pet, couple: couple),
    ),
    _GameCatalogEntry(
      id: 'atrapa_garabutos',
      titleEs: 'Atrapa Garabutos',
      titleEn: 'Fruit Catcher',
      howToPlayEs: 'Mantén presionado para mover a tu Garabu. Atrapa frutas y corazones, esquiva bombas (3 vidas).',
      howToPlayEn: 'Hold and drag to move your Garabu. Catch fruits and hearts, dodge bombs (3 lives).',
      requires6Fruits: true,
      builder: (pet, couple) => AtrapaGarabutosScreen(pet: pet, couple: couple),
    ),
    _GameCatalogEntry(
      id: 'batalla_cosquillas',
      titleEs: 'Batalla de Cosquillas',
      titleEn: 'Tickle Battle',
      howToPlayEs: 'Toca rápido las pulguitas sobre tu Garabu para llenar la barra de risas x2.',
      howToPlayEn: 'Tap fleas quickly on your Garabu to fill the x2 giggle fever bar.',
      builder: (pet, couple) => BatallaCosquillasScreen(pet: pet, couple: couple),
    ),
    _GameCatalogEntry(
      id: 'salto_garabu',
      titleEs: 'Salto Garabu',
      titleEn: 'Garabu Flap',
      howToPlayEs: 'Toca la pantalla para impulsar a tu Garabu entre las columnas y recoger frutas.',
      howToPlayEn: 'Tap the screen to fly between columns and collect fruits.',
      builder: (pet, couple) => SaltoGarabuScreen(pet: pet, couple: couple),
    ),
    _GameCatalogEntry(
      id: 'garabu_run',
      titleEs: 'Garabu Run',
      titleEn: 'Garabu Run',
      howToPlayEs: 'Toca para saltar obstáculos, desliza abajo para agacharte y junta corazones.',
      howToPlayEn: 'Tap to jump obstacles, swipe down to duck, and grab hearts.',
      builder: (pet, couple) => GarabuRunScreen(pet: pet, couple: couple),
    ),
    _GameCatalogEntry(
      id: 'brinca_nubes',
      titleEs: 'Brinca Nubes',
      titleEn: 'Cloud Jumper',
      howToPlayEs: 'Desliza de lado a lado para guiar a tu Garabu desde el pasto hasta el espacio.',
      howToPlayEn: 'Slide side to side to bounce your Garabu from the meadow all the way to space.',
      builder: (pet, couple) => BrincaNubesScreen(pet: pet, couple: couple),
    ),
    _GameCatalogEntry(
      id: 'torre_garabu',
      titleEs: 'Torre Garabu',
      titleEn: 'Garabu Tower',
      howToPlayEs: 'Toca en el instante exacto para apilar cada bloque y subir lo más alto posible.',
      howToPlayEn: 'Tap at the exact moment to stack blocks and climb as high as possible.',
      builder: (pet, couple) => TorreGarabuScreen(pet: pet, couple: couple),
    ),
    _GameCatalogEntry(
      id: 'esquiva_lluvia',
      titleEs: 'Esquiva Lluvia',
      titleEn: 'Storm Dodge',
      howToPlayEs: 'Arrastra a tu Garabu por el cuaderno esquivando rayos y recogiendo estrellas.',
      howToPlayEn: 'Drag your Garabu freely to dodge lightning bolts and collect stars.',
      builder: (pet, couple) => EsquivaLluviaScreen(pet: pet, couple: couple),
    ),
    _GameCatalogEntry(
      id: 'vibora_frutal',
      titleEs: 'Víbora Frutal',
      titleEn: 'Fruit Snake',
      howToPlayEs: 'Desliza para dirigir a tu Garabu comiendo frutas sin chocar contigo ni los bordes.',
      howToPlayEn: 'Swipe to guide your Garabu eating fruits without hitting walls or yourself.',
      requires6Fruits: true,
      builder: (pet, couple) => ViboraFrutalScreen(pet: pet, couple: couple),
    ),
    _GameCatalogEntry(
      id: 'frutas_match',
      titleEs: 'Frutas Match-3',
      titleEn: 'Fruit Match-3',
      howToPlayEs: 'Desliza frutas vecinas para alinear 3, 4 o 5 iguales y activar poderes.',
      howToPlayEn: 'Swipe neighboring fruits to match 3, 4, or 5 in a row and unleash power-ups.',
      requires6Fruits: true,
      builder: (pet, couple) => FrutasMatchScreen(pet: pet, couple: couple),
    ),
    _GameCatalogEntry(
      id: 'corta_frutas',
      titleEs: 'Corta Frutas',
      titleEn: 'Fruit Slicer',
      howToPlayEs: 'Desliza el dedo para rebanar las frutas en el aire sin tocar las bombas (3 vidas).',
      howToPlayEn: 'Swipe across the screen to slice flying fruits and avoid bombs (3 lives).',
      requires6Fruits: true,
      builder: (pet, couple) => CortaFrutasScreen(pet: pet, couple: couple),
    ),
    _GameCatalogEntry(
      id: 'memoria_frutal',
      titleEs: 'Memoria Frutal',
      titleEn: 'Fruit Memory',
      howToPlayEs: 'Voltea cartas y encuentra todas las parejas de frutas y a tu Garabu.',
      howToPlayEn: 'Flip cards to match all pairs of fruits and your Garabu.',
      requires6Fruits: true,
      requiresWater: true,
      builder: (pet, couple) => MemoriaFrutalScreen(pet: pet, couple: couple),
    ),
    _GameCatalogEntry(
      id: 'simon_garabu',
      titleEs: 'Simón Garabu',
      titleEn: 'Garabu Simon',
      howToPlayEs: 'Observa qué frutas ilumina tu Garabu y repite la secuencia en el mismo orden.',
      howToPlayEn: 'Watch which fruits light up and repeat the sequence in the same order.',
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
    final s = ref.read(appStringsProvider);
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
            Text(
              s.tr(
                'Dibuja primero las frutas que faltan:',
                'Draw the missing fruits first:',
              ),
              style: const TextStyle(fontSize: 13, color: GarabuTheme.textSecondary),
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
                    fruit.localizedName(isEn: s.isEn),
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
            child: Text(s.close, style: const TextStyle(color: GarabuTheme.primaryBrown)),
          ),
        ],
      ),
    );
  }

  bool _ensureAwakeAndEnergized(PetModel livePet) {
    final s = ref.read(appStringsProvider);
    if (livePet.isSleeping) {
      showDialog(
        context: context,
        builder: (ctx) => AlertDialog(
          backgroundColor: GarabuTheme.paperWhite,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
          title: Row(
            children: [
              const Icon(Icons.nightlight_round, color: Color(0xFF5C6BC0)),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  s.tr('${livePet.name} está durmiendo', '${livePet.name} is sleeping'),
                  style: const TextStyle(
                    fontSize: 16.5,
                    fontWeight: FontWeight.bold,
                    color: GarabuTheme.deepEspresso,
                  ),
                ),
              ),
            ],
          ),
          content: Text(
            s.tr(
              'Despiértalo encendiendo la luz para poder jugar.',
              'Wake it up by turning on the light before playing.',
            ),
            style: const TextStyle(fontSize: 13.5, color: GarabuTheme.textSecondary),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: Text(s.close, style: const TextStyle(color: GarabuTheme.textSecondary)),
            ),
            ElevatedButton.icon(
              onPressed: () async {
                Navigator.of(ctx).pop();
                ref.read(audioServiceProvider).setSleepingDuck(false);
                await ref.read(petRepositoryProvider).toggleSleep(
                      petId: livePet.id,
                      isSleeping: false,
                      currentPet: livePet,
                    );
              },
              icon: const Icon(Icons.lightbulb_rounded, size: 17),
              label: Text(s.tr('Despertar', 'Wake up')),
              style: ElevatedButton.styleFrom(
                backgroundColor: GarabuTheme.primaryBrown,
                foregroundColor: Colors.white,
                elevation: 0,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
              ),
            ),
          ],
        ),
      );
      return false;
    }
    if (livePet.energyAt(DateTime.now()) <= 0.055) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            s.tr(
              '${livePet.name} está muy cansado. Déjalo dormir o dale una Poción.',
              '${livePet.name} is too tired. Let it sleep or give it a Potion.',
            ),
          ),
          duration: const Duration(seconds: 2),
        ),
      );
      return false;
    }
    return true;
  }

  void _showPlayModePicker({
    required PetModel livePet,
    required CoupleModel? liveCouple,
    required String gameId,
    required String title,
    required bool isOnline,
    required bool isSoloNoGuest,
    required bool partnerWaiting,
    required Widget Function() builder,
  }) {
    final s = ref.read(appStringsProvider);
    ref.read(audioServiceProvider).playTap();
    if (!_ensureAwakeAndEnergized(livePet)) return;
    if (liveCouple == null) return;

    final canOnline = isOnline && !isSoloNoGuest;
    final supportsLocal = p2pSupportsLocalTwoPlayer(gameId);

    void launchWith(P2PPlayMode mode) {
      ref.read(audioServiceProvider).playTap();
      P2PLaunchBridge.setNextMode(gameId, mode);
      Navigator.of(context).pop(); // close dialog
      Navigator.of(context).pop(); // close GameCenterBottomSheet
      Navigator.of(context).push(MaterialPageRoute(builder: (_) => builder()));
    }

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: GarabuTheme.paperWhite,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
        titlePadding: const EdgeInsets.fromLTRB(20, 18, 16, 4),
        contentPadding: const EdgeInsets.fromLTRB(18, 10, 18, 18),
        title: Row(
          children: [
            GameCustomIcon(gameId: gameId, size: 34),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 16.5,
                  fontWeight: FontWeight.bold,
                  color: GarabuTheme.deepEspresso,
                ),
              ),
            ),
            IconButton(
              icon: const Icon(Icons.close_rounded, size: 20, color: GarabuTheme.textSecondary),
              onPressed: () => Navigator.of(ctx).pop(),
            ),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            _buildModeOptionButton(
              icon: Icons.favorite_rounded,
              color: const Color(0xFFE91E63),
              title: s.tr('Jugar con la pareja', 'Play with partner'),
              subtitle: partnerWaiting
                  ? s.tr('¡Tu pareja ya te espera!', 'Your partner is waiting!')
                  : (isSoloNoGuest
                      ? s.tr('Enlaza una pareja en Ajustes', 'Link a partner in Settings')
                      : (!isOnline
                          ? s.tr('Requiere internet', 'Requires internet')
                          : null)),
              highlightBadge: partnerWaiting,
              enabled: canOnline,
              onTap: canOnline ? () => launchWith(P2PPlayMode.online) : null,
            ),
            if (supportsLocal) ...[
              const SizedBox(height: 10),
              _buildModeOptionButton(
                icon: Icons.people_alt_rounded,
                color: const Color(0xFF7B1FA2),
                title: s.tr('Jugar en local (2P)', 'Play local (2P)'),
                subtitle: s.tr('Dos personas en este teléfono', 'Two players on this device'),
                enabled: true,
                onTap: () => launchWith(P2PPlayMode.local),
              ),
            ],
            const SizedBox(height: 10),
            _buildModeOptionButton(
              icon: Icons.smart_toy_rounded,
              color: const Color(0xFFFF8F00),
              title: s.tr('Jugar con Bot', 'Play vs Bot'),
              subtitle: s.tr('Práctica al instante sin conexión', 'Instant offline practice'),
              enabled: true,
              onTap: () => launchWith(P2PPlayMode.bot),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildModeOptionButton({
    required IconData icon,
    required Color color,
    required String title,
    String? subtitle,
    bool highlightBadge = false,
    required bool enabled,
    required VoidCallback? onTap,
  }) {
    return Material(
      color: enabled ? Colors.white : GarabuTheme.warmSand.withValues(alpha: 0.2),
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: highlightBadge
                  ? const Color(0xFF2E7D32)
                  : (enabled ? color.withValues(alpha: 0.45) : GarabuTheme.warmSand),
              width: highlightBadge ? 2.0 : 1.3,
            ),
          ),
          child: Row(
            children: [
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  color: (enabled ? color : GarabuTheme.textSecondary).withValues(alpha: 0.14),
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  icon,
                  color: enabled ? color : GarabuTheme.textSecondary,
                  size: 20,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.bold,
                        color: enabled ? GarabuTheme.deepEspresso : GarabuTheme.textSecondary,
                      ),
                    ),
                    if (subtitle != null) ...[
                      const SizedBox(height: 2),
                      Text(
                        subtitle,
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: highlightBadge ? FontWeight.w700 : FontWeight.w500,
                          color: highlightBadge
                              ? const Color(0xFF2E7D32)
                              : GarabuTheme.textSecondary,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              Icon(
                enabled ? Icons.chevron_right_rounded : Icons.lock_outline_rounded,
                color: enabled ? color : GarabuTheme.textSecondary,
                size: 20,
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _launchSoloEntry(PetModel livePet, _GameCatalogEntry entry) {
    final s = ref.read(appStringsProvider);
    ref.read(audioServiceProvider).playTap();
    if (!_ensureAwakeAndEnergized(livePet)) return;
    if (entry.requires6Fruits) {
      final missing = getMissingFruitsForGame(livePet, includeWater: entry.requiresWater);
      if (missing.isNotEmpty) {
        _showMissingFruitsDialog(context, livePet, missing, entry.title(s));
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
    final s = ref.watch(appStringsProvider);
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
                Text(
                  s.games,
                  style: const TextStyle(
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
                    child: _buildTabButton(
                      index: 0,
                      icon: Icons.person_rounded,
                      title: s.tr('Solitario', 'Solo'),
                    ),
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: _buildTabButton(
                      index: 1,
                      icon: Icons.favorite_rounded,
                      title: s.tr('Pareja', 'Couple'),
                    ),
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
                          title: entry.title(s),
                          recordText: recordStr,
                          howToPlay: entry.howToPlay(s),
                          needsDrawingHint: hasMissing,
                          onPlay: () => _launchSoloEntry(livePet, entry),
                        );
                      },
                    )
                  : _buildCoupleList(livePet, liveCouple, u1, u2, isOnline, s),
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
    AppStrings s,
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
          title: Row(
            children: [
              const Icon(Icons.people_outline_rounded, color: GarabuTheme.primaryBrown),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  s.tr('No tienes con quién jugar', 'No one to play with yet'),
                  style: const TextStyle(
                    fontSize: 16.5,
                    fontWeight: FontWeight.bold,
                    color: GarabuTheme.deepEspresso,
                  ),
                ),
              ),
            ],
          ),
          content: Text(
            s.tr(
              'Enlaza una pareja o envía un pase de visita 24 h en Ajustes, o reta a otros en el Parquecito.',
              'Link a partner or send a 24h guest pass in Settings, or challenge others in the Park.',
            ),
            style: const TextStyle(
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
              child: Text(s.tr('Entendido', 'Got it')),
            ),
          ],
        ),
      );
    }

    String? winsRecord(String key) {
      if (liveCouple == null) return null;
      if (isSoloNoGuest) return null;
      final r1 = liveCouple.gameRecords['${key}_${liveCouple.user1Id}'] ?? 0;
      final r2 = liveCouple.gameRecords['${key}_${liveCouple.user2Id}'] ?? 0;
      return '$u1 $r1 · $u2 $r2';
    }

    final p2pEntries = <({String id, String title, String howToPlay, Widget Function() builder})>[
      (
        id: 'p2p_disco_garabu',
        title: s.tr('Disco Garabu', 'Garabu Disc-O'),
        howToPlay: s.tr(
          'Desliza 8 discos de 3 tamaños con peso real. Empuja al rival y puntúa en tu zona (+1) o en el círculo 2X.',
          'Flick 8 weighted discs in 3 sizes. Knock rivals out and score in your far zone (+1) or the 2X ring.',
        ),
        builder: () => P2PDiscoGarabuScreen(pet: livePet, couple: liveCouple!),
      ),
      (
        id: 'p2p_mini_golf',
        title: s.tr('Mini Golf Garabu', 'Mini Golf'),
        howToPlay: s.tr(
          'Elige tu fruta y 5 o 10 hoyos generados al azar. Arrastra para apuntar y emboca en menos tiros.',
          'Pick your fruit and 5 or 10 procedural holes. Drag to aim and sink in fewer strokes.',
        ),
        builder: () => P2PMiniGolfScreen(pet: livePet, couple: liveCouple!),
      ),
      (
        id: 'p2p_billar',
        title: s.tr('Billar 8-Ball', '8-Ball Pool'),
        howToPlay: s.tr(
          'Apunta con el taco arrastrando. Mete tus lisas o rayadas y al final la bola 8 para ganar.',
          'Drag the cue to aim. Sink your solids or stripes and then the 8-ball to win.',
        ),
        builder: () => P2PBillarScreen(pet: livePet, couple: liveCouple!),
      ),
      (
        id: 'p2p_puntos_cajas',
        title: s.tr('Puntos y Cajas', 'Dots & Boxes'),
        howToPlay: s.tr(
          'Elige tablero 4×4, 5×5 o 6×6. Toca líneas para cerrar cajitas con tu fruta y ganar turno extra.',
          'Choose 4×4, 5×5, or 6×6 board. Tap lines to close boxes with your fruit for an extra turn.',
        ),
        builder: () => P2PPuntosCajasScreen(pet: livePet, couple: liveCouple!),
      ),
      (
        id: 'p2p_damas',
        title: s.tr('Damas Frutales', 'Fruit Checkers'),
        howToPlay: s.tr(
          'Damas 8×8 con tus frutas y 3 poderes: Escudo, Salto Fantasma y Congelar rival.',
          '8×8 checkers with your fruits and 3 power-ups: Shield, Ghost Jump, and Freeze.',
        ),
        builder: () => P2PDamasScreen(pet: livePet, couple: liveCouple!),
      ),
      (
        id: 'p2p_domino',
        title: s.tr('Dominó Garabu', 'Garabu Dominoes'),
        howToPlay: s.tr(
          'Arrastra tus fichas a los extremos de la cadena o roba del pozo hasta quedarte sin fichas.',
          'Drag your dominoes onto either glowing chain end or draw from the boneyard to empty your hand.',
        ),
        builder: () => P2PDominoScreen(pet: livePet, couple: liveCouple!),
      ),
      (
        id: 'p2p_bingo',
        title: s.tr('Bingo Frutal', 'Fruit Bingo'),
        howToPlay: s.tr(
          'Marca los números cantados con tu fruta y presiona ¡BINGO! al completar línea o diagonal.',
          'Stamp called numbers with your fruit and hit BINGO! when you complete a row, column, or diagonal.',
        ),
        builder: () => P2PBingoScreen(pet: livePet, couple: liveCouple!),
      ),
      (
        id: 'garabu_hockey',
        title: s.tr('Garabu Hockey', 'Garabu Hockey'),
        howToPlay: s.tr(
          'Air Hockey en vivo P2P. Primero en llegar a 7 goles gana.',
          'Live P2P Air Hockey. First to 7 goals wins.',
        ),
        builder: () => GarabuHockeyScreen(pet: livePet, couple: liveCouple!),
      ),
      (
        id: 'p2p_uno_frutal',
        title: s.tr('UNO Frutal', 'Fruit UNO'),
        howToPlay: s.tr(
          'UNO en vivo con tus frutas, +2, salta y comodines de agua. ¡Queda sin cartas primero!',
          'Live UNO with your fruits, +2, skips, and water wildcards. Empty your hand first!',
        ),
        builder: () => P2PUnoFrutalScreen(pet: livePet, couple: liveCouple!),
      ),
      (
        id: 'p2p_conecta4',
        title: s.tr('Conecta 4', 'Connect 4'),
        howToPlay: s.tr(
          'Deja caer tus frutas y conecta 4 en línea horizontal, vertical o diagonal.',
          'Drop your fruits to connect 4 horizontally, vertically, or diagonally.',
        ),
        builder: () => P2PConecta4Screen(pet: livePet, couple: liveCouple!),
      ),
      (
        id: 'p2p_futbol_chapas',
        title: s.tr('Fútbol Chapas', 'Flick Soccer'),
        howToPlay: s.tr(
          'Arrastra tus 3 chapas de Garabu como resortera para meter la fruta en el arco rival.',
          'Slingshot your 3 Garabu discs to knock the fruit into your rival goal.',
        ),
        builder: () => P2PFutbolChapasScreen(pet: livePet, couple: liveCouple!),
      ),
      (
        id: 'p2p_pong',
        title: s.tr('Ping-Pong Garabu', 'Garabu Pong'),
        howToPlay: s.tr(
          'Desliza tu paleta en vivo y devuelve la fruta cada vez más rápido (a 7 puntos).',
          'Slide your paddle live and return the fruit faster and faster (first to 7).',
        ),
        builder: () => P2PPongScreen(pet: livePet, couple: liveCouple!),
      ),
      (
        id: 'p2p_penales',
        title: s.tr('Penales Garabu', 'Penalty Kicks'),
        howToPlay: s.tr(
          'Alterna entre patear tu fruta y atajar lanzando a tu Garabu portero.',
          'Take turns shooting fruits and diving as the Garabu goalkeeper.',
        ),
        builder: () => P2PPenalesScreen(pet: livePet, couple: liveCouple!),
      ),
      (
        id: 'p2p_batalla_naval',
        title: s.tr('Batalla Naval', 'Battleship'),
        howToPlay: s.tr(
          'Acomoda tu flota y hunde los 4 barcos ocultos de tu pareja antes que ella los tuyos.',
          'Place your fleet and sink all 4 hidden ships before your partner sinks yours.',
        ),
        builder: () => P2PBatallaNavalScreen(pet: livePet, couple: liveCouple!),
      ),
      (
        id: 'p2p_othello',
        title: s.tr('Othello Frutal', 'Fruit Othello'),
        howToPlay: s.tr(
          'Encierra las frutas rivales entre las tuyas para voltearlas y dominar el tablero 6×6.',
          'Trap rival fruits between yours to flip them and dominate the 6×6 board.',
        ),
        builder: () => P2POthelloScreen(pet: livePet, couple: liveCouple!),
      ),
      (
        id: 'p2p_tiro_blanco',
        title: s.tr('Tiro al Blanco', 'Bullseye Darts'),
        howToPlay: s.tr(
          'Toca cuando la mira pase por el centro para clavar 5 frutas-dardo en la diana.',
          'Tap when the crosshair crosses the bullseye to throw 5 fruit darts.',
        ),
        builder: () => P2PTiroBlancoScreen(pet: livePet, couple: liveCouple!),
      ),
      (
        id: 'p2p_duelo_reflejos',
        title: s.tr('Duelo de Reflejos', 'Reflex Duel'),
        howToPlay: s.tr(
          'Espera a que aparezca la fruta y toca antes que tu pareja (¡no toques bombas!).',
          'Wait for the fruit to appear and tap before your partner (avoid bombs!).',
        ),
        builder: () => P2PDueloReflejosScreen(pet: livePet, couple: liveCouple!),
      ),
      (
        id: 'p2p_memorama_duelo',
        title: s.tr('Memorama Duelo', 'Memory Duel'),
        howToPlay: s.tr(
          'Destapen cartas en vivo por turnos con sus frutas y Garabu. Quien junte más pares gana.',
          'Flip cards turn-by-turn live. Most matched pairs wins.',
        ),
        builder: () => P2PMemoramaDueloScreen(pet: livePet, couple: liveCouple!),
      ),
    ];

    return ListView(
      shrinkWrap: true,
      physics: const BouncingScrollPhysics(),
      children: [
        if (!isSoloNoGuest && !isOnline)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            margin: const EdgeInsets.only(bottom: 10),
            decoration: BoxDecoration(
              color: const Color(0xFFFFEBEE),
              borderRadius: BorderRadius.circular(14),
            ),
            child: Row(
              children: [
                const Icon(Icons.wifi_off_rounded, size: 17, color: Color(0xFFC62828)),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    s.tr('Requiere conexión a internet', 'Internet connection required'),
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: Color(0xFFB71C1C),
                    ),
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
            onPlay: liveCouple != null
                ? () => _showPlayModePicker(
                      livePet: livePet,
                      liveCouple: liveCouple,
                      gameId: entry.id,
                      title: entry.title,
                      isOnline: isOnline,
                      isSoloNoGuest: isSoloNoGuest,
                      partnerWaiting: !isSoloNoGuest && isPartnerWaitingP2P(entry.id),
                      builder: entry.builder,
                    )
                : null,
          ),
          const SizedBox(height: 10),
        ],
        _buildMinimalGameTile(
          gameId: 'tic_tac_toe',
          title: 'Tic-Tac-Toe',
          recordText: winsRecord('tic_tac_toe'),
          howToPlay: s.tr(
            'Gato clásico 3×3 por turnos con tu pareja, en local o contra el Bot.',
            'Classic 3×3 turn-based Tic-Tac-Toe with your partner, local, or vs Bot.',
          ),
          showDotAlert: !isSoloNoGuest && isMyTttTurn,
          onPlay: liveCouple != null
              ? () => _showPlayModePicker(
                    livePet: livePet,
                    liveCouple: liveCouple,
                    gameId: 'tic_tac_toe',
                    title: 'Tic-Tac-Toe',
                    isOnline: isOnline,
                    isSoloNoGuest: isSoloNoGuest,
                    partnerWaiting: !isSoloNoGuest && isMyTttTurn,
                    builder: () => TicTacToeScreen(pet: livePet, couple: liveCouple),
                  )
              : null,
        ),
        const SizedBox(height: 10),
        _buildMinimalGameTile(
          gameId: 'trivia_pareja',
          title: s.tr('Trivia de Pareja', 'Couple Trivia'),
          recordText: winsRecord('trivia_pareja'),
          howToPlay: s.tr(
            'Responde preguntas y descubre cuántos match logran juntos.',
            'Answer questions and see how many matches you get together.',
          ),
          isLocked: isSoloNoGuest,
          onPlay: isSoloNoGuest
              ? showNoPartnerDialog
              : (isOnline
                  ? () {
                      ref.read(audioServiceProvider).playTap();
                      if (!_ensureAwakeAndEnergized(livePet)) return;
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
          title: s.tr('Dibuja y Adivina', 'Draw & Guess'),
          recordText: winsRecord('dibuja_adivina'),
          howToPlay: s.tr(
            'Dibuja una palabra secreta para que tu pareja la adivine.',
            'Draw a secret word for your partner to guess.',
          ),
          isLocked: isSoloNoGuest,
          onPlay: isSoloNoGuest
              ? showNoPartnerDialog
              : (isOnline
                  ? () {
                      ref.read(audioServiceProvider).playTap();
                      if (!_ensureAwakeAndEnergized(livePet)) return;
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
