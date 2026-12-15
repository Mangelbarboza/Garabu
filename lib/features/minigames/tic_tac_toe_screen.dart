import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/services/audio_service.dart';
import '../../core/theme/garabu_theme.dart';
import '../../core/widgets/notebook_background.dart';
import '../auth/data/auth_repository.dart';
import '../lobby/data/lobby_repository.dart';
import '../lobby/domain/couple_model.dart';
import '../pet/data/pet_repository.dart';
import '../pet/domain/pet_model.dart';

class TicTacToeEvaluation {
  final String? winnerSymbol; // 'X', 'O' o null
  final List<int> winningLine;
  final bool isDraw;

  const TicTacToeEvaluation({
    this.winnerSymbol,
    this.winningLine = const [],
    this.isDraw = false,
  });

  bool get isFinished => winnerSymbol != null || isDraw;
}

const List<List<int>> _kWinningLines = [
  [0, 1, 2],
  [3, 4, 5],
  [6, 7, 8],
  [0, 3, 6],
  [1, 4, 7],
  [2, 5, 8],
  [0, 4, 8],
  [2, 4, 6],
];

TicTacToeEvaluation evaluateTicTacToeBoard(List<String> board) {
  if (board.length != 9) return const TicTacToeEvaluation();
  for (final line in _kWinningLines) {
    final a = board[line[0]];
    if (a.isNotEmpty && a == board[line[1]] && a == board[line[2]]) {
      return TicTacToeEvaluation(winnerSymbol: a, winningLine: line);
    }
  }
  final full = board.every((cell) => cell.isNotEmpty);
  return TicTacToeEvaluation(isDraw: full);
}

class TicTacToeScreen extends ConsumerStatefulWidget {
  final PetModel pet;
  final CoupleModel couple;

  const TicTacToeScreen({
    super.key,
    required this.pet,
    required this.couple,
  });

  @override
  ConsumerState<TicTacToeScreen> createState() => _TicTacToeScreenState();
}

class _TicTacToeScreenState extends ConsumerState<TicTacToeScreen> {
  bool _isSubmitting = false;
  late final GameMusicHandle _music;

  @override
  void initState() {
    super.initState();
    _music = GameMusicHandle.start(ref, GameMusicMode.chill);
  }

  @override
  void dispose() {
    _music.dispose();
    super.dispose();
  }

  Map<String, dynamic> _buildFreshMatch(CoupleModel couple, {int round = 1, bool swapStarter = false}) {
    final u1 = couple.user1Id;
    final u2 = couple.user2Id ?? 'partner';
    final xUser = swapStarter ? u2 : u1;
    final oUser = swapStarter ? u1 : u2;
    return {
      'board': List<String>.filled(9, ''),
      'xUserId': xUser,
      'oUserId': oUser,
      'turnUserId': xUser,
      'status': 'playing',
      'winnerId': null,
      'winningLine': <int>[],
      'round': round,
      'updatedAt': DateTime.now().toIso8601String(),
    };
  }

  Future<void> _playCell(CoupleModel couple, Map<String, dynamic> match, int index, String myUserId) async {
    if (_isSubmitting) return;
    final board = List<String>.from((match['board'] as List<dynamic>? ?? List.filled(9, '')));
    final status = match['status'] as String? ?? 'playing';
    final turnUserId = match['turnUserId'] as String?;

    if (status != 'playing' || turnUserId != myUserId || board[index].isNotEmpty) {
      return;
    }

    setState(() => _isSubmitting = true);
    try {
      final xUserId = match['xUserId'] as String? ?? couple.user1Id;
      final oUserId = match['oUserId'] as String? ?? (couple.user2Id ?? 'partner');
      final mySymbol = myUserId == xUserId ? 'X' : 'O';
      final partnerId = myUserId == xUserId ? oUserId : xUserId;

      board[index] = mySymbol;
      final eval = evaluateTicTacToeBoard(board);
      if (eval.winnerSymbol != null) {
        ref.read(audioServiceProvider).playWin();
      } else {
        ref.read(audioServiceProvider).playTick();
      }

      String newStatus = 'playing';
      String? winnerId;
      if (eval.winnerSymbol != null) {
        newStatus = 'won';
        winnerId = eval.winnerSymbol == 'X' ? xUserId : oUserId;
      } else if (eval.isDraw) {
        newStatus = 'draw';
      }

      final updatedMatch = {
        ...match,
        'board': board,
        'turnUserId': eval.isFinished ? turnUserId : partnerId,
        'status': newStatus,
        'winnerId': winnerId,
        'winningLine': eval.winningLine,
        'lastMovedBy': myUserId,
        'updatedAt': DateTime.now().toIso8601String(),
      };

      final lobbyRepo = ref.read(lobbyRepositoryProvider);
      await lobbyRepo.updateActiveTicTacToe(
        coupleId: couple.id,
        ticTacToeData: updatedMatch,
      );
      await lobbyRepo.recordUserInteraction(
        coupleId: couple.id,
        userId: myUserId,
      );

      if (eval.isFinished) {
        final petRepo = ref.read(petRepositoryProvider);
        if (winnerId != null) {
          final currentWins = couple.gameRecords['tic_tac_toe_$winnerId'] ?? 0;
          await lobbyRepo.recordGameScore(
            coupleId: couple.id,
            gameKey: 'tic_tac_toe',
            userId: winnerId,
            score: currentWins + 1,
          );
          await petRepo.addCoins(petId: widget.pet.id, amount: 25);
          await petRepo.addExperience(petId: widget.pet.id, expDelta: 45);
          await petRepo.petAnimal(petId: widget.pet.id);
        } else {
          await petRepo.addCoins(petId: widget.pet.id, amount: 10);
          await petRepo.addExperience(petId: widget.pet.id, expDelta: 20);
        }
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error al registrar jugada: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _isSubmitting = false);
    }
  }

  Future<void> _startNewRound(CoupleModel couple, Map<String, dynamic>? previous) async {
    if (_isSubmitting) return;
    setState(() => _isSubmitting = true);
    try {
      final nextRound = ((previous?['round'] as num?)?.toInt() ?? 0) + 1;
      final swap = nextRound.isEven;
      final fresh = _buildFreshMatch(couple, round: nextRound, swapStarter: swap);
      await ref.read(lobbyRepositoryProvider).updateActiveTicTacToe(
            coupleId: couple.id,
            ticTacToeData: fresh,
          );
    } finally {
      if (mounted) setState(() => _isSubmitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final coupleAsync = ref.watch(currentCoupleProvider(widget.couple.id));
    final currentCouple = coupleAsync.value ?? widget.couple;
    final myUserId = ref.read(currentUserProvider)?.id ?? currentCouple.user1Id;

    final match = currentCouple.activeTicTacToe ?? _buildFreshMatch(currentCouple);
    final board = List<String>.from(match['board'] as List<dynamic>? ?? List.filled(9, ''));
    final status = match['status'] as String? ?? 'playing';
    final turnUserId = match['turnUserId'] as String? ?? currentCouple.user1Id;
    final xUserId = match['xUserId'] as String? ?? currentCouple.user1Id;
    final winnerId = match['winnerId'] as String?;
    final winningLine =
        (match['winningLine'] as List<dynamic>? ?? const []).map((e) => (e as num).toInt()).toList();
    final round = (match['round'] as num?)?.toInt() ?? 1;

    final isMyTurn = status == 'playing' && turnUserId == myUserId;
    final mySymbol = myUserId == xUserId ? 'X' : 'O';
    final u1Name = currentCouple.user1Name;
    final u2Name = currentCouple.user2Name ?? 'Pareja';
    final u1Wins = currentCouple.gameRecords['tic_tac_toe_${currentCouple.user1Id}'] ?? 0;
    final u2Wins = currentCouple.gameRecords['tic_tac_toe_${currentCouple.user2Id}'] ?? 0;

    String partnerName = myUserId == currentCouple.user1Id ? u2Name : u1Name;
    String statusTitle;
    Color statusColor;

    if (status == 'won') {
      final winnerName = winnerId == currentCouple.user1Id ? u1Name : u2Name;
      statusTitle = winnerId == myUserId
          ? '¡Ganaste la Ronda #$round! (+25 monedas)'
          : '$winnerName ganó la Ronda #$round';
      statusColor = const Color(0xFF2E7D32);
    } else if (status == 'draw') {
      statusTitle = '¡Empate en la Ronda #$round! (+10 monedas)';
      statusColor = const Color(0xFFF57C00);
    } else if (isMyTurn) {
      statusTitle = 'Tu turno — Juegas con "$mySymbol"';
      statusColor = GarabuTheme.primaryBrown;
    } else {
      statusTitle = 'Esperando jugada de $partnerName...';
      statusColor = GarabuTheme.textSecondary;
    }

    return Scaffold(
      backgroundColor: GarabuTheme.background,
      body: NotebookBackground(
        child: SafeArea(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
            child: Column(
              children: [
                // Header
                Row(
                  children: [
                    IconButton(
                      icon: const Icon(Icons.arrow_back_ios_new_rounded, color: GarabuTheme.deepEspresso),
                      onPressed: () => Navigator.of(context).pop(),
                    ),
                    const Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Tic-Tac-Toe en Pareja',
                            style: TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.bold,
                              color: GarabuTheme.deepEspresso,
                            ),
                          ),
                          Text(
                            'Por turnos · 1 jugada a la vez',
                            style: TextStyle(fontSize: 11.5, color: GarabuTheme.textSecondary),
                          ),
                        ],
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: GarabuTheme.warmSand),
                      ),
                      child: Text(
                        'Ronda #$round',
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.bold,
                          color: GarabuTheme.primaryBrown,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),

                // Marcador de Victorias
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.94),
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: GarabuTheme.warmSand),
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: _buildScoreBadge(
                          name: u1Name,
                          symbol: xUserId == currentCouple.user1Id ? 'X' : 'O',
                          wins: u1Wins,
                          isActiveTurn: status == 'playing' && turnUserId == currentCouple.user1Id,
                        ),
                      ),
                      const Padding(
                        padding: EdgeInsets.symmetric(horizontal: 10),
                        child: Text(
                          'VS',
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w900,
                            color: GarabuTheme.warmSand,
                          ),
                        ),
                      ),
                      Expanded(
                        child: _buildScoreBadge(
                          name: u2Name,
                          symbol: xUserId == currentCouple.user2Id ? 'X' : 'O',
                          wins: u2Wins,
                          isActiveTurn: status == 'playing' && turnUserId == currentCouple.user2Id,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),

                // Indicador de Turno / Resultado
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                  decoration: BoxDecoration(
                    color: statusColor.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: statusColor.withValues(alpha: 0.45)),
                  ),
                  child: Text(
                    statusTitle,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.bold,
                      color: statusColor,
                    ),
                  ),
                ),

                // Tablero 3x3
                Expanded(
                  child: Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 340, maxHeight: 340),
                      child: AspectRatio(
                        aspectRatio: 1,
                        child: Container(
                          padding: const EdgeInsets.all(14),
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(26),
                            border: Border.all(color: GarabuTheme.warmSand, width: 2),
                            boxShadow: [
                              BoxShadow(
                                color: Colors.black.withValues(alpha: 0.06),
                                blurRadius: 14,
                                offset: const Offset(0, 5),
                              ),
                            ],
                          ),
                          child: GridView.builder(
                            physics: const NeverScrollableScrollPhysics(),
                            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                              crossAxisCount: 3,
                              crossAxisSpacing: 10,
                              mainAxisSpacing: 10,
                            ),
                            itemCount: 9,
                            itemBuilder: (context, index) {
                              final cell = board[index];
                              final isWinCell = winningLine.contains(index);
                              final canTap = isMyTurn && cell.isEmpty && !_isSubmitting;

                              return InkWell(
                                borderRadius: BorderRadius.circular(18),
                                onTap: canTap
                                    ? () => _playCell(currentCouple, match, index, myUserId)
                                    : null,
                                child: AnimatedContainer(
                                  duration: const Duration(milliseconds: 180),
                                  decoration: BoxDecoration(
                                    color: isWinCell
                                        ? const Color(0xFFE8F5E9)
                                        : GarabuTheme.paperWhite,
                                    borderRadius: BorderRadius.circular(18),
                                    border: Border.all(
                                      color: isWinCell
                                          ? const Color(0xFF43A047)
                                          : (canTap
                                              ? GarabuTheme.primaryBrown.withValues(alpha: 0.45)
                                              : GarabuTheme.warmSand),
                                      width: isWinCell ? 2.4 : 1.4,
                                    ),
                                  ),
                                  child: Center(
                                    child: Text(
                                      cell,
                                      style: TextStyle(
                                        fontSize: 40,
                                        fontWeight: FontWeight.w900,
                                        color: cell == 'X'
                                            ? GarabuTheme.primaryBrown
                                            : const Color(0xFFE91E63),
                                      ),
                                    ),
                                  ),
                                ),
                              );
                            },
                          ),
                        ),
                      ),
                    ),
                  ),
                ),

                // Botón de Nueva Ronda cuando la partida termina (o para iniciar si nunca se ha jugado)
                if (status != 'playing')
                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton.icon(
                      onPressed: _isSubmitting
                          ? null
                          : () => _startNewRound(currentCouple, match),
                      icon: const Icon(Icons.replay_rounded),
                      label: const Text(
                        'Jugar Nueva Ronda',
                        style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
                      ),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: GarabuTheme.primaryBrown,
                        foregroundColor: Colors.white,
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                        padding: const EdgeInsets.symmetric(vertical: 14),
                      ),
                    ),
                  )
                else
                  const Text(
                    'Puedes salir y volver cuando tu pareja juegue su turno.',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 12, color: GarabuTheme.textSecondary),
                  ),
                const SizedBox(height: 8),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildScoreBadge({
    required String name,
    required String symbol,
    required int wins,
    required bool isActiveTurn,
  }) {
    final symbolColor = symbol == 'X' ? GarabuTheme.primaryBrown : const Color(0xFFE91E63);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: isActiveTurn ? symbolColor.withValues(alpha: 0.1) : GarabuTheme.paperWhite,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: isActiveTurn ? symbolColor : GarabuTheme.warmSand,
          width: isActiveTurn ? 1.8 : 1.0,
        ),
      ),
      child: Column(
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text(
                symbol,
                style: TextStyle(fontSize: 15, fontWeight: FontWeight.w900, color: symbolColor),
              ),
              const SizedBox(width: 5),
              Flexible(
                child: Text(
                  name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.bold,
                    color: GarabuTheme.deepEspresso,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 2),
          Text(
            '$wins victorias',
            style: const TextStyle(fontSize: 11.5, color: GarabuTheme.textSecondary),
          ),
        ],
      ),
    );
  }
}
