import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../core/services/offline_sync_service.dart';
import '../../../../core/theme/garabu_theme.dart';
import '../../../auth/data/auth_repository.dart';
import '../../../canvas/presentation/fruit_canvas_screen.dart';
import '../../../lobby/domain/couple_model.dart';
import '../../../minigames/atrapa_garabutos_screen.dart';
import '../../../minigames/batalla_cosquillas_screen.dart';
import '../../../minigames/dibuja_adivina_screen.dart';
import '../../../minigames/fusion_frutas_screen.dart';
import '../../../minigames/tic_tac_toe_screen.dart';
import '../../../minigames/trivia_pareja_screen.dart';
import '../../../pet/data/pet_repository.dart';
import '../../../pet/domain/pet_model.dart';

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
  int _selectedTabIndex = 0; // 0: En Solitario, 1: En Pareja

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
                'Dibuja tus frutas para $gameTitle',
                style: const TextStyle(
                  fontSize: 16.5,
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
              'Este minijuego usa los garabatos reales de tu pareja. Dibuja primero lo que falta:',
              style: TextStyle(fontSize: 13, color: GarabuTheme.textSecondary, height: 1.35),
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
            child: const Text('Entendido', style: TextStyle(color: GarabuTheme.primaryBrown)),
          ),
        ],
      ),
    );
  }

  void _launchFruitGame({
    required PetModel livePet,
    required String gameTitle,
    required bool includeWater,
    required WidgetBuilder screenBuilder,
  }) {
    final missing = getMissingFruitsForGame(livePet, includeWater: includeWater);
    if (missing.isNotEmpty) {
      _showMissingFruitsDialog(context, livePet, missing, gameTitle);
      return;
    }
    Navigator.of(context).pop();
    Navigator.of(context).push(MaterialPageRoute(builder: screenBuilder));
  }

  @override
  Widget build(BuildContext context) {
    final livePet = ref.watch(currentPetProvider(widget.pet.id)).value ?? widget.pet;
    final isOnline = ref.watch(connectivityStatusProvider).value ?? true;
    final u1 = widget.couple?.user1Name ?? 'Uno';
    final u2 = widget.couple?.user2Name ?? 'El otro';

    return Container(
      decoration: const BoxDecoration(
        color: GarabuTheme.cardSurface,
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      padding: EdgeInsets.only(
        left: 20,
        right: 20,
        top: 16,
        bottom: MediaQuery.of(context).viewInsets.bottom + 28,
      ),
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: MediaQuery.of(context).size.height * 0.85),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: GarabuTheme.warmSand,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              const SizedBox(height: 16),

              // Encabezado
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(8),
                        decoration: BoxDecoration(
                          color: GarabuTheme.primaryBrown.withValues(alpha: 0.1),
                          shape: BoxShape.circle,
                        ),
                        child: const Icon(
                          Icons.sports_esports_rounded,
                          size: 26,
                          color: GarabuTheme.primaryBrown,
                        ),
                      ),
                      const SizedBox(width: 10),
                      const Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Sala de Juegos',
                            style: TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.bold,
                              color: GarabuTheme.deepEspresso,
                            ),
                          ),
                          Text(
                            '¡Gana Monedas, EXP y sube la diversión!',
                            style: TextStyle(
                              fontSize: 12,
                              color: GarabuTheme.textSecondary,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                  IconButton(
                    icon: const Icon(Icons.close_rounded, color: GarabuTheme.textSecondary),
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                ],
              ),
              const SizedBox(height: 14),

              // Aviso sutil si el dispositivo está sin internet
              if (!isOnline) ...[
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  decoration: BoxDecoration(
                    color: const Color(0xFFE1F5FE),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: const Color(0xFF81D4FA)),
                  ),
                  child: const Row(
                    children: [
                      Icon(Icons.wifi_off_rounded, size: 18, color: Color(0xFF0277BD)),
                      SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'Sin conexión: los juegos en solitario funcionan y sincronizan tus monedas al volver la red.',
                          style: TextStyle(fontSize: 11.5, color: Color(0xFF01579B), fontWeight: FontWeight.w600),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
              ],

              // Selector de Pestañas: [En Solitario] / [En Pareja]
              Container(
                padding: const EdgeInsets.all(4),
                decoration: BoxDecoration(
                  color: GarabuTheme.warmSand.withValues(alpha: 0.35),
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: _buildTabButton(
                        index: 0,
                        icon: Icons.person_rounded,
                        title: 'En Solitario',
                      ),
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: _buildTabButton(
                        index: 1,
                        icon: Icons.favorite_rounded,
                        title: 'En Pareja',
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),

              if (_selectedTabIndex == 0)
                _buildSoloGames(livePet, u1, u2)
              else
                _buildCoupleGames(livePet, u1, u2, isOnline),
            ],
          ),
        ),
      ),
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
      onTap: () => setState(() => _selectedTabIndex = index),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: const EdgeInsets.symmetric(vertical: 10),
        decoration: BoxDecoration(
          color: isSelected ? Colors.white : Colors.transparent,
          borderRadius: BorderRadius.circular(12),
          boxShadow: isSelected
              ? [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.06),
                    blurRadius: 6,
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
              size: 17,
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
                color: isSelected
                    ? (index == 1 ? const Color(0xFFE91E63) : GarabuTheme.deepEspresso)
                    : GarabuTheme.textSecondary,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSoloGames(PetModel livePet, String u1, String u2) {
    final recAtrapaU1 = widget.couple?.gameRecords['atrapa_garabutos_${widget.couple?.user1Id}'] ?? 0;
    final recAtrapaU2 = widget.couple?.gameRecords['atrapa_garabutos_${widget.couple?.user2Id}'] ?? 0;
    final timeAtrapaU1 = widget.couple?.gameRecords['atrapa_garabutos_time_${widget.couple?.user1Id}'] ?? 0;
    final timeAtrapaU2 = widget.couple?.gameRecords['atrapa_garabutos_time_${widget.couple?.user2Id}'] ?? 0;

    final recFusionU1 = widget.couple?.gameRecords['fusion_frutas_${widget.couple?.user1Id}'] ?? 0;
    final recFusionU2 = widget.couple?.gameRecords['fusion_frutas_${widget.couple?.user2Id}'] ?? 0;

    final recCosquillasU1 = widget.couple?.gameRecords['batalla_cosquillas_${widget.couple?.user1Id}'] ?? 0;
    final recCosquillasU2 = widget.couple?.gameRecords['batalla_cosquillas_${widget.couple?.user2Id}'] ?? 0;

    final missing6Fruits = getMissingFruitsForGame(livePet);
    final missingSuika = getMissingFruitsForGame(livePet, includeWater: true);

    return Column(
      children: [
        // 1. Atrapa Garabutos (3 vidas + cronómetro + frutas dibujadas)
        _buildGameCard(
          tag: '3 VIDAS · OFFLINE OK',
          tagBg: const Color(0xFFE8F5E9),
          tagColor: const Color(0xFF2E7D32),
          expLabel: '+40 EXP',
          accentColor: GarabuTheme.primaryBrown,
          iconBg: const Color(0xFFFFF8E1),
          iconBorder: const Color(0xFFFFD54F),
          icon: Icons.star_rounded,
          iconColor: const Color(0xFFFFA000),
          title: 'Atrapa Garabutos',
          description:
              'Empieza lento y aguanta con 3 vidas. Esquiva bombas, recoge corazones y atrapa las frutas que dibujaron.',
          recordsText: widget.couple != null
              ? '$u1: $recAtrapaU1 pts (${formatStopwatchSeconds(timeAtrapaU1)})  |  $u2: $recAtrapaU2 pts (${formatStopwatchSeconds(timeAtrapaU2)})'
              : null,
          warningText: missing6Fruits.isNotEmpty
              ? 'Faltan ${missing6Fruits.length} frutas por dibujar en la tienda.'
              : null,
          buttonLabel: 'Jugar Atrapa Garabutos',
          onPlay: () => _launchFruitGame(
            livePet: livePet,
            gameTitle: 'Atrapa Garabutos',
            includeWater: false,
            screenBuilder: (_) => AtrapaGarabutosScreen(pet: livePet, couple: widget.couple),
          ),
        ),
        const SizedBox(height: 14),

        // 2. Nuevo Juego: Fusión de Frutas (Estilo Suika -> Vaso de Agua)
        _buildGameCard(
          tag: 'NUEVO · FÍSICA 2D · OFFLINE OK',
          tagBg: const Color(0xFFE1F5FE),
          tagColor: const Color(0xFF0277BD),
          expLabel: '+50 EXP',
          accentColor: const Color(0xFF0288D1),
          iconBg: const Color(0xFFE1F5FE),
          iconBorder: const Color(0xFF81D4FA),
          icon: Icons.water_drop_rounded,
          iconColor: const Color(0xFF0288D1),
          title: 'Fusión de Frutas',
          description:
              'Deja caer y combina dos frutas iguales para hacerlas crecer hasta conseguir el Vaso de Agua.',
          recordsText: widget.couple != null
              ? 'Récords: $u1 ($recFusionU1 pts)  |  $u2 ($recFusionU2 pts)'
              : null,
          warningText: missingSuika.isNotEmpty
              ? 'Faltan ${missingSuika.length} dibujos (6 frutas + agua) en la tienda.'
              : null,
          buttonLabel: 'Jugar Fusión de Frutas',
          onPlay: () => _launchFruitGame(
            livePet: livePet,
            gameTitle: 'Fusión de Frutas',
            includeWater: true,
            screenBuilder: (_) => FusionFrutasScreen(pet: livePet, couple: widget.couple),
          ),
        ),
        const SizedBox(height: 14),

        // 3. Batalla de Cosquillas
        _buildGameCard(
          tag: 'FIEBRE DE RISAS · OFFLINE OK',
          tagBg: const Color(0xFFFCE4EC),
          tagColor: const Color(0xFFC2185B),
          expLabel: '+45 EXP',
          accentColor: const Color(0xFFE91E63),
          iconBg: const Color(0xFFFCE4EC),
          iconBorder: const Color(0xFFF48FB1),
          icon: Icons.mood_rounded,
          iconColor: const Color(0xFFE91E63),
          title: 'Batalla de Cosquillas',
          description:
              '¡Toca rápido las garabu-pulguitas y activa la Fiebre de Carcajadas x2!',
          recordsText: widget.couple != null
              ? 'Récords: $u1 ($recCosquillasU1 pts)  |  $u2 ($recCosquillasU2 pts)'
              : null,
          buttonLabel: 'Jugar Batalla de Cosquillas',
          onPlay: () {
            Navigator.of(context).pop();
            Navigator.of(context).push(
              MaterialPageRoute(
                builder: (_) => BatallaCosquillasScreen(pet: livePet, couple: widget.couple),
              ),
            );
          },
        ),
      ],
    );
  }

  Widget _buildCoupleGames(PetModel livePet, String u1, String u2, bool isOnline) {
    final recTriviaU1 = widget.couple?.gameRecords['trivia_pareja_${widget.couple?.user1Id}'] ?? 0;
    final recTriviaU2 = widget.couple?.gameRecords['trivia_pareja_${widget.couple?.user2Id}'] ?? 0;

    final winsTttU1 = widget.couple?.gameRecords['tic_tac_toe_${widget.couple?.user1Id}'] ?? 0;
    final winsTttU2 = widget.couple?.gameRecords['tic_tac_toe_${widget.couple?.user2Id}'] ?? 0;

    final myUid = ref.read(currentUserProvider)?.id;
    final tttData = widget.couple?.activeTicTacToe;
    final isMyTttTurn = tttData != null &&
        tttData['status'] == 'playing' &&
        tttData['turnUserId'] == myUid;

    return Column(
      children: [
        if (!isOnline) ...[
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(14),
            margin: const EdgeInsets.only(bottom: 14),
            decoration: BoxDecoration(
              color: const Color(0xFFFFEBEE),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: const Color(0xFFEF9A9A)),
            ),
            child: const Row(
              children: [
                Icon(Icons.cloud_off_rounded, color: Color(0xFFC62828), size: 22),
                SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'Los juegos en pareja requieren internet para sincronizar los turnos con tu pareja.',
                    style: TextStyle(fontSize: 12.5, color: Color(0xFFB71C1C), fontWeight: FontWeight.w600),
                  ),
                ),
              ],
            ),
          ),
        ],

        // 1. Nuevo: Tic-Tac-Toe (Gato) por turnos
        _buildGameCard(
          tag: isMyTttTurn ? '¡ES TU TURNO!' : 'NUEVO · POR TURNOS',
          tagBg: isMyTttTurn ? const Color(0xFFE8F5E9) : const Color(0xFFFFF3E0),
          tagColor: isMyTttTurn ? const Color(0xFF2E7D32) : const Color(0xFFE65100),
          expLabel: '+45 EXP',
          accentColor: const Color(0xFFEF6C00),
          iconBg: const Color(0xFFFFF3E0),
          iconBorder: const Color(0xFFFFCC80),
          icon: Icons.grid_3x3_rounded,
          iconColor: const Color(0xFFEF6C00),
          title: 'Tic-Tac-Toe (Gato)',
          description:
              'Jueguen una partida clásica 3×3 por turnos sin prisa y acumulen victorias de pareja.',
          recordsText: widget.couple != null
              ? 'Victorias: $u1 ($winsTttU1)  |  $u2 ($winsTttU2)'
              : null,
          buttonLabel: isOnline ? 'Jugar Tic-Tac-Toe' : 'Requiere conexión',
          onPlay: (isOnline && widget.couple != null)
              ? () {
                  Navigator.of(context).pop();
                  Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) => TicTacToeScreen(pet: livePet, couple: widget.couple!),
                    ),
                  );
                }
              : null,
        ),
        const SizedBox(height: 14),

        // 2. Trivia de Pareja
        _buildGameCard(
          tag: 'COOPERATIVO DE PAREJA',
          tagBg: const Color(0xFFFCE4EC),
          tagColor: const Color(0xFFC2185B),
          expLabel: '+50 EXP',
          accentColor: const Color(0xFFE91E63),
          iconBg: const Color(0xFFFCE4EC),
          iconBorder: const Color(0xFFF48FB1),
          icon: Icons.favorite_rounded,
          iconColor: const Color(0xFFE91E63),
          title: 'Trivia de Pareja',
          description:
              'Responde las preguntas y descubre cuántos match hacen cuando responda tu pareja.',
          recordsText: widget.couple != null
              ? 'Récords: $u1 ($recTriviaU1 pts)  |  $u2 ($recTriviaU2 pts)'
              : null,
          buttonLabel: isOnline ? 'Jugar Trivia en Pareja' : 'Requiere conexión',
          onPlay: isOnline
              ? () {
                  Navigator.of(context).pop();
                  Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) => TriviaParejaScreen(pet: livePet, couple: widget.couple),
                    ),
                  );
                }
              : null,
        ),
        const SizedBox(height: 14),

        // 3. Dibuja y Adivina
        _buildGameCard(
          tag: 'CREATIVIDAD POR TURNOS',
          tagBg: const Color(0xFFEDE7F6),
          tagColor: const Color(0xFF512DA8),
          expLabel: '+60 EXP',
          accentColor: const Color(0xFF673AB7),
          iconBg: const Color(0xFFEDE7F6),
          iconBorder: const Color(0xFFB39DDB),
          icon: Icons.palette_rounded,
          iconColor: const Color(0xFF673AB7),
          title: 'Dibuja y Adivina',
          description:
              'Uno dibuja una palabra secreta en el lienzo y su pareja intenta adivinarla.',
          buttonLabel: isOnline ? 'Jugar Dibuja y Adivina' : 'Requiere conexión',
          onPlay: isOnline
              ? () {
                  Navigator.of(context).pop();
                  Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) => DibujaAdivinaScreen(pet: livePet, couple: widget.couple),
                    ),
                  );
                }
              : null,
        ),
      ],
    );
  }

  Widget _buildGameCard({
    required String tag,
    required Color tagBg,
    required Color tagColor,
    required String expLabel,
    required Color accentColor,
    required Color iconBg,
    required Color iconBorder,
    required IconData icon,
    required Color iconColor,
    required String title,
    required String description,
    String? recordsText,
    String? warningText,
    required String buttonLabel,
    required VoidCallback? onPlay,
  }) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: GarabuTheme.paperWhite,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: accentColor, width: 1.8),
        boxShadow: [
          BoxShadow(
            color: accentColor.withValues(alpha: 0.07),
            blurRadius: 8,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: tagBg,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  tag,
                  style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: tagColor),
                ),
              ),
              const Spacer(),
              const Icon(Icons.star_rounded, color: Color(0xFF2E7D32), size: 15),
              const SizedBox(width: 3),
              Text(
                expLabel,
                style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: Color(0xFF2E7D32)),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Container(
                width: 48,
                height: 48,
                decoration: BoxDecoration(
                  color: iconBg,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: iconBorder),
                ),
                child: Center(child: Icon(icon, color: iconColor, size: 28)),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                        color: GarabuTheme.deepEspresso,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      description,
                      style: const TextStyle(fontSize: 12, color: GarabuTheme.textSecondary),
                    ),
                  ],
                ),
              ),
            ],
          ),
          if (recordsText != null) ...[
            const SizedBox(height: 10),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
              decoration: BoxDecoration(
                color: iconBg.withValues(alpha: 0.65),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Row(
                children: [
                  Icon(Icons.emoji_events_rounded, size: 15, color: iconColor),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      recordsText,
                      style: const TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        color: GarabuTheme.deepEspresso,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
          if (warningText != null) ...[
            const SizedBox(height: 8),
            Row(
              children: [
                const Icon(Icons.brush_outlined, size: 14, color: Color(0xFFE65100)),
                const SizedBox(width: 5),
                Expanded(
                  child: Text(
                    warningText,
                    style: const TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w600,
                      color: Color(0xFFE65100),
                    ),
                  ),
                ),
              ],
            ),
          ],
          const SizedBox(height: 12),
          SizedBox(
            width: double.infinity,
            child: ElevatedButton.icon(
              onPressed: onPlay,
              icon: Icon(onPlay != null ? Icons.play_arrow_rounded : Icons.wifi_off_rounded, size: 20),
              label: Text(buttonLabel, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
              style: ElevatedButton.styleFrom(
                backgroundColor: accentColor,
                foregroundColor: Colors.white,
                disabledBackgroundColor: GarabuTheme.warmSand,
                disabledForegroundColor: Colors.white,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                padding: const EdgeInsets.symmetric(vertical: 12),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
