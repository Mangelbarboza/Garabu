import 'dart:async';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/services/audio_service.dart';
import '../../core/theme/garabu_theme.dart';
import '../../core/widgets/notebook_background.dart';
import '../lobby/domain/couple_model.dart';
import '../pet/domain/pet_model.dart';
import 'widgets/garabu_minigame_widgets.dart';
import 'widgets/p2p_game_shell.dart';

/// Devuelve los índices de fichas rivales que se voltearían si [player] juega en [index] (tablero 6×6).
List<int> getOthelloFlips(List<int> board, int index, int player, {int size = 6}) {
  if (index < 0 || index >= size * size || board[index] != 0) return const [];
  final opponent = player == 1 ? 2 : 1;
  final r0 = index ~/ size;
  final c0 = index % size;
  final flips = <int>[];

  for (int dr = -1; dr <= 1; dr++) {
    for (int dc = -1; dc <= 1; dc++) {
      if (dr == 0 && dc == 0) continue;
      final line = <int>[];
      int r = r0 + dr;
      int c = c0 + dc;
      while (r >= 0 && r < size && c >= 0 && c < size) {
        final idx = r * size + c;
        if (board[idx] == opponent) {
          line.add(idx);
        } else if (board[idx] == player) {
          if (line.isNotEmpty) flips.addAll(line);
          break;
        } else {
          break;
        }
        r += dr;
        c += dc;
      }
    }
  }
  return flips;
}

class P2POthelloScreen extends ConsumerStatefulWidget {
  final PetModel pet;
  final CoupleModel couple;

  const P2POthelloScreen({super.key, required this.pet, required this.couple});

  @override
  ConsumerState<P2POthelloScreen> createState() => _P2POthelloScreenState();
}

class _P2POthelloScreenState extends ConsumerState<P2POthelloScreen> {
  static const int _size = 6;
  late final Map<String, Uint8List> _fruits;
  late final P2PRoomController _room;

  List<int> _board = [];
  int _turn = 1; // 1 = Host (manzana), 2 = Guest (pera)
  bool _finished = false;
  Timer? _botTimer;

  int get _myId => _room.isHost ? 1 : 2;
  int get _activePlayerId => _room.isLocalMode ? _turn : _myId;
  bool get _isMyTurn => !_finished && (_room.isLocalMode || _turn == _myId);

  int _countFor(int p) => _board.where((e) => e == p).length;

  Set<int> _validMoves(int p) {
    final out = <int>{};
    for (int i = 0; i < _size * _size; i++) {
      if (getOthelloFlips(_board, i, p).isNotEmpty) out.add(i);
    }
    return out;
  }

  @override
  void initState() {
    super.initState();
    _fruits = decodePetFruits(widget.pet);
    _initBoard();
    _room = P2PRoomController(
      ref: ref,
      couple: widget.couple,
      pet: widget.pet,
      gameKey: 'p2p_othello',
      onChanged: () {
        if (mounted) setState(() {});
      },
      onMessage: _onP2PMessage,
      onLiveConnected: _resetMatch,
      onStartBot: _resetMatch,
    );
    _room.connect();
  }

  @override
  void dispose() {
    _botTimer?.cancel();
    _room.dispose();
    super.dispose();
  }

  void _initBoard() {
    _board = List.filled(_size * _size, 0);
    _board[2 * _size + 2] = 2;
    _board[2 * _size + 3] = 1;
    _board[3 * _size + 2] = 1;
    _board[3 * _size + 3] = 2;
  }

  void _resetMatch() {
    _botTimer?.cancel();
    _room.resetRewardFlag();
    setState(() {
      _initBoard();
      _turn = 1;
      _finished = false;
    });
  }

  void _onP2PMessage(Map<String, dynamic> msg) {
    final t = msg['t'];
    if (t == 'move') {
      final idx = (msg['i'] as num?)?.toInt() ?? -1;
      final p = (msg['p'] as num?)?.toInt() ?? 0;
      _applyMove(idx, p);
    } else if (t == 'rematch') {
      _resetMatch();
    }
  }

  void _onTapCell(int idx) {
    if (!_room.isReadyToPlay || !_isMyTurn) return;
    final p = _activePlayerId;
    if (getOthelloFlips(_board, idx, p).isEmpty) return;
    _room.send({'t': 'move', 'i': idx, 'p': p});
    _applyMove(idx, p);
  }

  void _applyMove(int idx, int player) {
    if (_finished || _turn != player) return;
    final flips = getOthelloFlips(_board, idx, player);
    if (flips.isEmpty) return;

    ref.read(audioServiceProvider).playClack();
    setState(() {
      _board[idx] = player;
      for (final f in flips) {
        _board[f] = player;
      }

      final nextP = player == 1 ? 2 : 1;
      if (_validMoves(nextP).isNotEmpty) {
        _turn = nextP;
      } else if (_validMoves(player).isNotEmpty) {
        // Rival sin movimientos válidos -> repites turno
        _turn = player;
      } else {
        _finished = true;
        final myC = _countFor(_myId);
        final rivalC = _countFor(_myId == 1 ? 2 : 1);
        final iWon = myC > rivalC;
        final isDraw = myC == rivalC;
        if (iWon) ref.read(audioServiceProvider).playWin();
        _room.claimMatchReward(iWon: iWon, isDraw: isDraw);
      }
    });

    if (_room.isBotMode && !_finished && _turn == 2) {
      _scheduleBotMove();
    }
  }

  void _scheduleBotMove() {
    _botTimer?.cancel();
    _botTimer = Timer(const Duration(milliseconds: 520), () {
      if (!mounted || !_room.isBotMode || _finished || _turn != 2) return;
      final moves = _validMoves(2).toList();
      if (moves.isEmpty) return;

      // Bot prioriza esquinas y máxima cantidad de fichas volteadas
      const corners = {0, 5, 30, 35};
      int best = moves.first;
      int bestScore = -1;
      for (final m in moves) {
        final score = getOthelloFlips(_board, m, 2).length + (corners.contains(m) ? 10 : 0);
        if (score > bestScore) {
          bestScore = score;
          best = m;
        }
      }
      _applyMove(best, 2);
    });
  }

  @override
  Widget build(BuildContext context) {
    final myCount = _countFor(_myId);
    final rivalCount = _countFor(_myId == 1 ? 2 : 1);
    final valid = _isMyTurn ? _validMoves(_activePlayerId) : const <int>{};
    final iWon = myCount > rivalCount;
    final isDraw = myCount == rivalCount;

    return Scaffold(
      backgroundColor: GarabuTheme.background,
      body: NotebookBackground(
        child: SafeArea(
          child: Stack(
            children: [
              Column(
                children: [
                  P2PTopBar(
                    room: _room,
                    onClose: () => Navigator.of(context).pop(),
                    myScore: myCount,
                    rivalScore: rivalCount,
                  ),
                  const SizedBox(height: 6),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.94),
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(
                        color: _isMyTurn ? const Color(0xFF2E7D32) : GarabuTheme.warmSand,
                        width: 1.5,
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        GarabuFruitSprite(
                          fruitKey: _turn == 1 ? 'manzana' : 'pera',
                          decodedFruits: _fruits,
                          pet: widget.pet,
                          size: 20,
                        ),
                        const SizedBox(width: 8),
                        Text(
                          _room.isLocalMode
                              ? 'Turno de ${_turn == 1 ? _room.myName : _room.rivalName}'
                              : (_isMyTurn ? 'Tu turno' : 'Turno de ${_room.rivalName}'),
                          style: const TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.bold,
                            color: GarabuTheme.deepEspresso,
                          ),
                        ),
                      ],
                    ),
                  ),

                  Expanded(
                    child: Center(
                      child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: AspectRatio(
                          aspectRatio: 1,
                          child: Container(
                            padding: const EdgeInsets.all(8),
                            decoration: BoxDecoration(
                              color: const Color(0xFF4CAF50),
                              borderRadius: BorderRadius.circular(22),
                              border: Border.all(color: const Color(0xFF2E5B2A), width: 3),
                              boxShadow: [
                                BoxShadow(
                                  color: Colors.black.withValues(alpha: 0.12),
                                  blurRadius: 12,
                                  offset: const Offset(0, 5),
                                ),
                              ],
                            ),
                            child: GridView.builder(
                              physics: const NeverScrollableScrollPhysics(),
                              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                                crossAxisCount: _size,
                                crossAxisSpacing: 4,
                                mainAxisSpacing: 4,
                              ),
                              itemCount: _size * _size,
                              itemBuilder: (context, i) {
                                final cell = _board[i];
                                final isHint = valid.contains(i);
                                return GestureDetector(
                                  onTap: () => _onTapCell(i),
                                  child: Container(
                                    decoration: BoxDecoration(
                                      color: const Color(0xFF66BB6A),
                                      borderRadius: BorderRadius.circular(10),
                                      border: Border.all(
                                        color: const Color(0xFF2E7D32).withValues(alpha: 0.5),
                                      ),
                                    ),
                                    child: Center(
                                      child: cell != 0
                                          ? AnimatedContainer(
                                              duration: const Duration(milliseconds: 200),
                                              width: 42,
                                              height: 42,
                                              decoration: BoxDecoration(
                                                color: cell == 1
                                                    ? const Color(0xFFFFEBEE)
                                                    : const Color(0xFFF1F8E9),
                                                shape: BoxShape.circle,
                                                border: Border.all(
                                                  color: cell == 1
                                                      ? const Color(0xFFE53935)
                                                      : const Color(0xFF558B2F),
                                                  width: 2.2,
                                                ),
                                              ),
                                              padding: const EdgeInsets.all(5),
                                              child: GarabuFruitSprite(
                                                fruitKey: cell == 1 ? 'manzana' : 'pera',
                                                decodedFruits: _fruits,
                                                pet: widget.pet,
                                                size: 28,
                                              ),
                                            )
                                          : (isHint
                                              ? Container(
                                                  width: 12,
                                                  height: 12,
                                                  decoration: BoxDecoration(
                                                    color: Colors.white.withValues(alpha: 0.72),
                                                    shape: BoxShape.circle,
                                                  ),
                                                )
                                              : null),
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
                ],
              ),

              if (!_room.isReadyToPlay) P2PWaitingOverlay(room: _room),
              if (_finished)
                P2PResultOverlay(
                  title: isDraw
                      ? '¡Empate!'
                      : (iWon ? '¡Dominaste el Tablero!' : '¡Ganó ${_room.rivalName}!'),
                  scoreLine: '$myCount — $rivalCount',
                  iWon: iWon,
                  isDraw: isDraw,
                  onRematch: () {
                    _room.send({'t': 'rematch'});
                    _resetMatch();
                  },
                  onExit: () => Navigator.of(context).pop(),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
