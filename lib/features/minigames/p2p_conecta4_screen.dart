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

class _P2PConecta4ScreenState extends ConsumerState<P2PConecta4Screen>
    with SingleTickerProviderStateMixin {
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
  Timer? _clackTimer;

  // Ficha arrastrable por encima del tablero + animación real de caída con rebote
  int _hoverCol = 3;
  bool _isDraggingChip = false;
  late final AnimationController _dropCtrl;
  int? _droppingRow;
  int? _droppingCol;
  int? _droppingPlayer;

  int get _myPlayerId => _room.isHost ? 1 : 2;
  int get _activePlayerId => _room.isLocalMode ? _turn : _myPlayerId;
  bool get _isDropping => _droppingRow != null;
  bool get _isMyTurn => _winner == 0 && !_isDropping && (_room.isLocalMode || _turn == _myPlayerId);

  @override
  void initState() {
    super.initState();
    _fruits = decodePetFruits(widget.pet);
    _dropCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 420),
    );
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
    _clackTimer?.cancel();
    _dropCtrl.dispose();
    _room.dispose();
    super.dispose();
  }

  void _resetBoard({bool resetScores = false}) {
    _botTimer?.cancel();
    _clackTimer?.cancel();
    _dropCtrl.stop();
    _room.resetRewardFlag();
    setState(() {
      _board = List.filled(_rows * _cols, 0);
      _turn = 1;
      _winner = 0;
      _winLine = [];
      _droppingRow = null;
      _droppingCol = null;
      _droppingPlayer = null;
      _isDraggingChip = false;
      _hoverCol = 3;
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

  void _commitColumnDrop(int col) {
    if (!_room.isReadyToPlay || !_isMyTurn) return;
    if (_findDropRow(col) == -1) return;
    final player = _activePlayerId;
    _room.send({'t': 'drop', 'c': col, 'p': player});
    _applyDrop(col: col, player: player);
  }

  int _findDropRow(int col) {
    if (col < 0 || col >= _cols) return -1;
    for (int r = _rows - 1; r >= 0; r--) {
      if (_board[r * _cols + col] == 0) return r;
    }
    return -1;
  }

  void _applyDrop({required int col, required int player}) {
    if (_winner != 0 || _turn != player || _isDropping) return;
    final row = _findDropRow(col);
    if (row == -1) return;

    final durationMs = 230 + row * 48;
    _dropCtrl.duration = Duration(milliseconds: durationMs);

    setState(() {
      _droppingRow = row;
      _droppingCol = col;
      _droppingPlayer = player;
      _hoverCol = col;
      _isDraggingChip = false;
    });

    // Sonido de dos plastiquitos al impactar la ficha en su casilla
    _clackTimer?.cancel();
    _clackTimer = Timer(Duration(milliseconds: (durationMs * 0.56).round()), () {
      if (mounted) {
        ref.read(audioServiceProvider).playClack();
      }
    });

    _dropCtrl.forward(from: 0.0).then((_) {
      if (!mounted || _droppingRow == null) return;
      final landedRow = _droppingRow!;
      final landedCol = _droppingCol!;
      final landedPlayer = _droppingPlayer!;
      setState(() {
        _droppingRow = null;
        _droppingCol = null;
        _droppingPlayer = null;
        _board[landedRow * _cols + landedCol] = landedPlayer;
        final winCells = findConnect4Winner(_board);
        if (winCells != null) {
          _winner = landedPlayer;
          _winLine = winCells;
          final iWon = landedPlayer == _myPlayerId;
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
          _turn = landedPlayer == 1 ? 2 : 1;
        }
      });

      if (_room.isBotMode && _winner == 0 && _turn == 2) {
        _scheduleBotMove();
      }
    });
  }

  void _scheduleBotMove() {
    _botTimer?.cancel();
    _botTimer = Timer(const Duration(milliseconds: 460), () {
      if (!mounted || !_room.isBotMode || _winner != 0 || _turn != 2 || _isDropping) return;
      final validCols = [for (int c = 0; c < _cols; c++) if (_findDropRow(c) != -1) c];
      if (validCols.isEmpty) return;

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

  Widget _buildChipToken(int player, double size, {bool isWin = false}) {
    final isP1 = player == 1;
    final fill = isP1 ? const Color(0xFFFFEBEE) : const Color(0xFFF3E5F5);
    final ring = isWin
        ? const Color(0xFFFFB300)
        : (isP1 ? const Color(0xFFE53935) : const Color(0xFF8E24AA));
    return Container(
      width: size,
      height: size,
      padding: EdgeInsets.all(size * 0.12),
      decoration: BoxDecoration(
        color: fill,
        shape: BoxShape.circle,
        border: Border.all(color: ring, width: isWin ? 3.2 : 2.2),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.16),
            blurRadius: 4,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: GarabuFruitSprite(
        fruitKey: isP1 ? 'manzana' : 'uva',
        decodedFruits: _fruits,
        pet: widget.pet,
        size: size * 0.72,
      ),
    );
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
                          _room.isLocalMode
                              ? 'Turno de ${_turn == 1 ? _room.myName : _room.rivalName}'
                              : (_isMyTurn
                                  ? 'Arrastra o toca una columna'
                                  : 'Turno de ${_room.rivalName}'),
                          style: const TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.bold,
                            color: GarabuTheme.deepEspresso,
                          ),
                        ),
                      ],
                    ),
                  ),

                  // Área interactiva con ficha deslizante arriba + tablero con caída animada real
                  Expanded(
                    child: Center(
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(14, 4, 14, 14),
                        child: LayoutBuilder(
                          builder: (context, constraints) {
                            const pad = 8.0;
                            final maxBoardW = constraints.maxWidth;
                            final maxBoardH = constraints.maxHeight - 54.0;
                            final boardW = min(maxBoardW, maxBoardH * (_cols / _rows));
                            final boardH = boardW * (_rows / _cols);
                            final innerW = boardW - pad * 2;
                            final innerH = boardH - pad * 2;
                            final cellW = innerW / _cols;
                            final cellH = innerH / _rows;
                            final chipSize = min(cellW, cellH) - 6;

                            int colFromDx(double dx) {
                              final rel = (dx - pad).clamp(0.0, innerW - 1);
                              return (rel / cellW).floor().clamp(0, _cols - 1);
                            }

                            return GestureDetector(
                              behavior: HitTestBehavior.opaque,
                              onTapDown: (d) {
                                if (!_isMyTurn) return;
                                final c = colFromDx(d.localPosition.dx);
                                setState(() => _hoverCol = c);
                              },
                              onTapUp: (d) {
                                if (!_isMyTurn) return;
                                final c = colFromDx(d.localPosition.dx);
                                _commitColumnDrop(c);
                              },
                              onPanStart: (d) {
                                if (!_isMyTurn) return;
                                final c = colFromDx(d.localPosition.dx);
                                setState(() {
                                  _isDraggingChip = true;
                                  _hoverCol = c;
                                });
                              },
                              onPanUpdate: (d) {
                                if (!_isMyTurn || !_isDraggingChip) return;
                                final c = colFromDx(d.localPosition.dx);
                                if (c != _hoverCol) {
                                  ref.read(audioServiceProvider).hapticSelection();
                                  setState(() => _hoverCol = c);
                                }
                              },
                              onPanEnd: (_) {
                                if (!_isDraggingChip) return;
                                final targetCol = _hoverCol;
                                setState(() => _isDraggingChip = false);
                                _commitColumnDrop(targetCol);
                              },
                              child: SizedBox(
                                width: boardW,
                                height: boardH + 50,
                                child: Stack(
                                  clipBehavior: Clip.none,
                                  children: [
                                    // Ficha flotante arriba del tablero lista para soltar
                                    if (_isMyTurn)
                                      AnimatedPositioned(
                                        duration: const Duration(milliseconds: 90),
                                        curve: Curves.easeOut,
                                        left: pad + _hoverCol * cellW + (cellW - chipSize) / 2,
                                        top: _isDraggingChip ? 0 : 4,
                                        child: Column(
                                          children: [
                                            _buildChipToken(_activePlayerId, chipSize),
                                            Icon(
                                              Icons.arrow_drop_down_rounded,
                                              size: 16,
                                              color: GarabuTheme.deepEspresso.withValues(alpha: 0.7),
                                            ),
                                          ],
                                        ),
                                      ),

                                    // Tablero 7×6 estilo madera de libreta
                                    Positioned(
                                      top: 48,
                                      left: 0,
                                      width: boardW,
                                      height: boardH,
                                      child: Container(
                                        padding: const EdgeInsets.all(pad),
                                        decoration: BoxDecoration(
                                          color: const Color(0xFF8D6E63),
                                          borderRadius: BorderRadius.circular(22),
                                          border: Border.all(
                                              color: GarabuTheme.deepEspresso, width: 3),
                                          boxShadow: [
                                            BoxShadow(
                                              color: Colors.black.withValues(alpha: 0.14),
                                              blurRadius: 12,
                                              offset: const Offset(0, 5),
                                            ),
                                          ],
                                        ),
                                        child: Stack(
                                          clipBehavior: Clip.none,
                                          children: [
                                            // Columna resaltada al arrastrar
                                            if (_isMyTurn && _isDraggingChip)
                                              Positioned(
                                                left: _hoverCol * cellW,
                                                top: 0,
                                                width: cellW,
                                                height: innerH,
                                                child: Container(
                                                  decoration: BoxDecoration(
                                                    color: Colors.white.withValues(alpha: 0.16),
                                                    borderRadius: BorderRadius.circular(12),
                                                  ),
                                                ),
                                              ),

                                            // Celdas y fichas colocadas
                                            for (int row = 0; row < _rows; row++)
                                              for (int col = 0; col < _cols; col++)
                                                Positioned(
                                                  left: col * cellW + (cellW - chipSize) / 2,
                                                  top: row * cellH + (cellH - chipSize) / 2,
                                                  child: _board[row * _cols + col] == 0
                                                      ? Container(
                                                          width: chipSize,
                                                          height: chipSize,
                                                          decoration: BoxDecoration(
                                                            color: GarabuTheme.paperWhite,
                                                            shape: BoxShape.circle,
                                                            border: Border.all(
                                                              color: GarabuTheme.deepEspresso
                                                                  .withValues(alpha: 0.35),
                                                              width: 1.6,
                                                            ),
                                                          ),
                                                        )
                                                      : _buildChipToken(
                                                          _board[row * _cols + col],
                                                          chipSize,
                                                          isWin: _winLine
                                                              .contains(row * _cols + col),
                                                        ),
                                                ),

                                            // Ficha animada cayendo con gravedad y rebote suave
                                            if (_droppingRow != null &&
                                                _droppingCol != null &&
                                                _droppingPlayer != null)
                                              AnimatedBuilder(
                                                animation: _dropCtrl,
                                                builder: (_, __) {
                                                  final t = Curves.bounceOut
                                                      .transform(_dropCtrl.value);
                                                  final startY = -cellH * 0.95;
                                                  final endY = _droppingRow! * cellH +
                                                      (cellH - chipSize) / 2;
                                                  final curY = startY + (endY - startY) * t;
                                                  return Positioned(
                                                    left: _droppingCol! * cellW +
                                                        (cellW - chipSize) / 2,
                                                    top: curY,
                                                    child: _buildChipToken(
                                                      _droppingPlayer!,
                                                      chipSize,
                                                    ),
                                                  );
                                                },
                                              ),
                                          ],
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            );
                          },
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
