import 'dart:async';
import 'dart:math';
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

/// Detecta si existe una línea ganadora de 4 fichas iguales en un tablero 6×7 (filas×cols).
List<int>? findConnect4Winner(List<int> board, {int rows = 6, int cols = 7}) {
  const dirs = [
    [0, 1],
    [1, 0],
    [1, 1],
    [1, -1],
  ];
  for (int r = 0; r < rows; r++) {
    for (int c = 0; c < cols; c++) {
      final p = board[r * cols + c];
      if (p == 0) continue;
      for (final d in dirs) {
        final cells = <int>[r * cols + c];
        for (int step = 1; step < 4; step++) {
          final nr = r + d[0] * step;
          final nc = c + d[1] * step;
          if (nr < 0 || nr >= rows || nc < 0 || nc >= cols) break;
          if (board[nr * cols + nc] != p) break;
          cells.add(nr * cols + nc);
        }
        if (cells.length == 4) return cells;
      }
    }
  }
  return null;
}

class P2PConecta4Screen extends ConsumerStatefulWidget {
  final PetModel pet;
  final CoupleModel couple;

  const P2PConecta4Screen({super.key, required this.pet, required this.couple});

  @override
  ConsumerState<P2PConecta4Screen> createState() => _P2PConecta4ScreenState();
}

class _P2PConecta4ScreenState extends ConsumerState<P2PConecta4Screen> {
  static const int _rows = 6;
  static const int _cols = 7;

  final Random _rng = Random();
  late final Map<String, Uint8List> _fruits;
  late final P2PRoomController _room;

  List<int> _board = List.filled(_rows * _cols, 0); // 0 vacío, 1 Host, 2 Guest
  int _turn = 1;
  int _winner = 0; // 0 jugando, 1 Host, 2 Guest, 3 Empate
  List<int> _winLine = [];
  int _myWins = 0;
  int _rivalWins = 0;
  Timer? _botTimer;

  int get _myPlayerId => _room.isHost ? 1 : 2;
  bool get _isMyTurn => _winner == 0 && _turn == _myPlayerId;

  @override
  void initState() {
    super.initState();
    _fruits = decodePetFruits(widget.pet);
    _room = P2PRoomController(
      ref: ref,
      couple: widget.couple,
      pet: widget.pet,
      gameKey: 'p2p_conecta4',
      onChanged: () {
        if (mounted) setState(() {});
      },
      onMessage: _onP2PMessage,
      onLiveConnected: () => _resetBoard(resetScores: true),
      onStartBot: () => _resetBoard(resetScores: true),
    );
    _room.connect();
  }

  @override
  void dispose() {
    _botTimer?.cancel();
    _room.dispose();
    super.dispose();
  }

  void _resetBoard({bool resetScores = false}) {
    _botTimer?.cancel();
    _room.resetRewardFlag();
    setState(() {
      _board = List.filled(_rows * _cols, 0);
      _turn = 1;
      _winner = 0;
      _winLine = [];
      if (resetScores) {
        _myWins = 0;
        _rivalWins = 0;
      }
    });
  }

  void _onP2PMessage(Map<String, dynamic> msg) {
    final t = msg['t'];
    if (t == 'drop') {
      final col = (msg['c'] as num?)?.toInt() ?? -1;
      final player = (msg['p'] as num?)?.toInt() ?? 0;
      _applyDrop(col: col, player: player);
    } else if (t == 'rematch') {
      _resetBoard();
    }
  }

  void _onTapColumn(int col) {
    if (!_room.isReadyToPlay || !_isMyTurn) return;
    if (_findDropRow(col) == -1) return;
    _room.send({'t': 'drop', 'c': col, 'p': _myPlayerId});
    _applyDrop(col: col, player: _myPlayerId);
  }

  int _findDropRow(int col) {
    if (col < 0 || col >= _cols) return -1;
    for (int r = _rows - 1; r >= 0; r--) {
      if (_board[r * _cols + col] == 0) return r;
    }
    return -1;
  }

  void _applyDrop({required int col, required int player}) {
    if (_winner != 0 || _turn != player) return;
    final row = _findDropRow(col);
    if (row == -1) return;

    ref.read(audioServiceProvider).playTap();
    setState(() {
      _board[row * _cols + col] = player;
      final winCells = findConnect4Winner(_board);
      if (winCells != null) {
        _winner = player;
        _winLine = winCells;
        final iWon = player == _myPlayerId;
        if (iWon) {
          _myWins++;
          ref.read(audioServiceProvider).playWin();
        } else {
          _rivalWins++;
          ref.read(audioServiceProvider).playBomb();
        }
        _room.claimMatchReward(iWon: iWon);
      } else if (!_board.contains(0)) {
        _winner = 3;
        _room.claimMatchReward(iWon: false, isDraw: true);
      } else {
        _turn = player == 1 ? 2 : 1;
      }
    });

    if (_room.isBotMode && _winner == 0 && _turn == 2) {
      _scheduleBotMove();
    }
  }

  void _scheduleBotMove() {
    _botTimer?.cancel();
    _botTimer = Timer(const Duration(milliseconds: 520), () {
      if (!mounted || !_room.isBotMode || _winner != 0 || _turn != 2) return;
      final validCols = [for (int c = 0; c < _cols; c++) if (_findDropRow(c) != -1) c];
      if (validCols.isEmpty) return;

      // 1. Ganar si puede; 2. Bloquear al jugador; 3. Preferir centro
      int? pick;
      for (final targetPlayer in [2, 1]) {
        for (final c in validCols) {
          final r = _findDropRow(c);
          final test = List<int>.from(_board);
          test[r * _cols + c] = targetPlayer;
          if (findConnect4Winner(test) != null) {
            pick = c;
            break;
          }
        }
        if (pick != null) break;
      }
      pick ??= validCols.contains(3) && _rng.nextDouble() < 0.45
          ? 3
          : validCols[_rng.nextInt(validCols.length)];
      _applyDrop(col: pick, player: 2);
    });
  }

  @override
  Widget build(BuildContext context) {
    final iWon = _winner == _myPlayerId;
    final isDraw = _winner == 3;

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
                    myScore: _myWins,
                    rivalScore: _rivalWins,
                  ),
                  const SizedBox(height: 6),
                  // Indicador de turno con la fruta de cada jugador
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.94),
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(
                        color: _isMyTurn ? GarabuTheme.primaryBrown : const Color(0xFFD81B60),
                        width: 1.6,
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        GarabuFruitSprite(
                          fruitKey: _turn == 1 ? 'manzana' : 'uva',
                          decodedFruits: _fruits,
                          pet: widget.pet,
                          size: 20,
                        ),
                        const SizedBox(width: 8),
                        Text(
                          _isMyTurn ? 'Tu turno' : 'Turno de ${_room.rivalName}',
                          style: const TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.bold,
                            color: GarabuTheme.deepEspresso,
                          ),
                        ),
                      ],
                    ),
                  ),

                  // Tablero 7×6 estilo madera de libreta
                  Expanded(
                    child: Center(
                      child: Padding(
                        padding: const EdgeInsets.all(14),
                        child: AspectRatio(
                          aspectRatio: _cols / _rows,
                          child: Container(
                            padding: const EdgeInsets.all(8),
                            decoration: BoxDecoration(
                              color: const Color(0xFF8D6E63),
                              borderRadius: BorderRadius.circular(22),
                              border: Border.all(color: GarabuTheme.deepEspresso, width: 3),
                              boxShadow: [
                                BoxShadow(
                                  color: Colors.black.withValues(alpha: 0.14),
                                  blurRadius: 12,
                                  offset: const Offset(0, 5),
                                ),
                              ],
                            ),
                            child: Row(
                              children: List.generate(_cols, (col) {
                                return Expanded(
                                  child: GestureDetector(
                                    behavior: HitTestBehavior.opaque,
                                    onTap: () => _onTapColumn(col),
                                    child: Column(
                                      children: List.generate(_rows, (row) {
                                        final idx = row * _cols + col;
                                        final cell = _board[idx];
                                        final isWinCell = _winLine.contains(idx);
                                        return Expanded(
                                          child: Container(
                                            margin: const EdgeInsets.all(3),
                                            decoration: BoxDecoration(
                                              color: cell == 0
                                                  ? GarabuTheme.paperWhite
                                                  : (cell == 1
                                                      ? const Color(0xFFFFEBEE)
                                                      : const Color(0xFFF3E5F5)),
                                              shape: BoxShape.circle,
                                              border: Border.all(
                                                color: isWinCell
                                                    ? const Color(0xFFFFB300)
                                                    : (cell == 1
                                                        ? const Color(0xFFE53935)
                                                        : (cell == 2
                                                            ? const Color(0xFF8E24AA)
                                                            : GarabuTheme.deepEspresso.withValues(alpha: 0.35))),
                                                width: isWinCell ? 3.2 : 1.8,
                                              ),
                                            ),
                                            padding: const EdgeInsets.all(4),
                                            child: cell == 0
                                                ? null
                                                : GarabuFruitSprite(
                                                    fruitKey: cell == 1 ? 'manzana' : 'uva',
                                                    decodedFruits: _fruits,
                                                    pet: widget.pet,
                                                    size: 32,
                                                  ),
                                          ),
                                        );
                                      }),
                                    ),
                                  ),
                                );
                              }),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),

              if (!_room.isReadyToPlay) P2PWaitingOverlay(room: _room),
              if (_winner != 0)
                P2PResultOverlay(
                  title: isDraw
                      ? '¡Empate!'
                      : (iWon ? '¡4 en línea!' : '¡Ganó ${_room.rivalName}!'),
                  scoreLine: '$_myWins — $_rivalWins',
                  iWon: iWon,
                  isDraw: isDraw,
                  onRematch: () {
                    _room.send({'t': 'rematch'});
                    _resetBoard();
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
