import 'dart:async';
import 'dart:math';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/l10n/app_strings.dart';
import '../../core/services/audio_service.dart';
import '../../core/theme/garabu_theme.dart';
import '../../core/widgets/notebook_background.dart';
import '../lobby/domain/couple_model.dart';
import '../pet/domain/pet_model.dart';
import 'widgets/garabu_minigame_widgets.dart';
import 'widgets/p2p_game_shell.dart';

class P2PPuntosCajasScreen extends ConsumerStatefulWidget {
  final PetModel pet;
  final CoupleModel couple;

  const P2PPuntosCajasScreen({super.key, required this.pet, required this.couple});

  @override
  ConsumerState<P2PPuntosCajasScreen> createState() => _P2PPuntosCajasScreenState();
}

class _P2PPuntosCajasScreenState extends ConsumerState<P2PPuntosCajasScreen> {
  final Random _rng = Random();
  late final Map<String, Uint8List> _fruits;
  late final P2PRoomController _room;

  bool _inSetup = true;
  int _gridSize = 4; // 4x4, 5x5 o 6x6 cajas

  // Aristas horizontales: (gridSize + 1) filas x gridSize columnas
  // Aristas verticales: gridSize filas x (gridSize + 1) columnas
  List<int> _hEdges = [];
  List<int> _vEdges = [];
  List<int> _boxes = []; // 0 vacío, 1 Host/J1, 2 Guest/J2

  int _turn = 1;
  int _p1Score = 0;
  int _p2Score = 0;
  bool _finished = false;
  int? _lastEdgeH;
  int? _lastEdgeV;
  Timer? _botTimer;

  int get _myId => _room.isHost ? 1 : 2;
  int get _activePlayer => _room.isLocalMode ? _turn : _myId;
  bool get _isMyTurn =>
      _room.isReadyToPlay && !_inSetup && !_finished && (_room.isLocalMode || _turn == _myId);

  @override
  void initState() {
    super.initState();
    _fruits = decodePetFruits(widget.pet);
    _initBoard(4);
    _room = P2PRoomController(
      ref: ref,
      couple: widget.couple,
      pet: widget.pet,
      gameKey: 'p2p_puntos_cajas',
      onChanged: () {
        if (mounted) setState(() {});
      },
      onMessage: _onP2PMessage,
      onLiveConnected: _resetToSetup,
      onStartBot: _resetToSetup,
      onStartLocal: _resetToSetup,
    );
    _room.connect();
  }

  @override
  void dispose() {
    _botTimer?.cancel();
    _room.dispose();
    super.dispose();
  }

  void _initBoard(int size) {
    _gridSize = size;
    _hEdges = List.filled((size + 1) * size, 0);
    _vEdges = List.filled(size * (size + 1), 0);
    _boxes = List.filled(size * size, 0);
    _turn = 1;
    _p1Score = 0;
    _p2Score = 0;
    _finished = false;
    _lastEdgeH = null;
    _lastEdgeV = null;
  }

  void _resetToSetup() {
    _botTimer?.cancel();
    _room.resetRewardFlag();
    _room.resetMusic();
    setState(() {
      _inSetup = true;
      _initBoard(_gridSize);
    });
  }

  void _startWithSize(int size, {bool broadcast = true}) {
    ref.read(audioServiceProvider).playWin();
    if (broadcast && _room.isLiveP2P) {
      _room.send({'t': 'start', 'sz': size});
    }
    setState(() {
      _inSetup = false;
      _initBoard(size);
    });
  }

  void _onP2PMessage(Map<String, dynamic> msg) {
    final t = msg['t'];
    if (t == 'start') {
      final sz = ((msg['sz'] as num?)?.toInt() ?? 4).clamp(4, 6);
      _startWithSize(sz, broadcast: false);
    } else if (t == 'edge') {
      final isH = msg['h'] == 1;
      final idx = (msg['i'] as num?)?.toInt() ?? -1;
      final p = (msg['p'] as num?)?.toInt() ?? 1;
      _applyEdge(isHorizontal: isH, index: idx, player: p);
    }
  }

  int _boxEdgeCount(int r, int c) {
    int count = 0;
    if (_hEdges[r * _gridSize + c] != 0) count++;
    if (_hEdges[(r + 1) * _gridSize + c] != 0) count++;
    if (_vEdges[r * (_gridSize + 1) + c] != 0) count++;
    if (_vEdges[r * (_gridSize + 1) + (c + 1)] != 0) count++;
    return count;
  }

  void _commitEdge({required bool isHorizontal, required int index}) {
    if (!_isMyTurn) return;
    if (isHorizontal && _hEdges[index] != 0) return;
    if (!isHorizontal && _vEdges[index] != 0) return;
    final p = _activePlayer;
    if (_room.isLiveP2P) {
      _room.send({'t': 'edge', 'h': isHorizontal ? 1 : 0, 'i': index, 'p': p});
    }
    _applyEdge(isHorizontal: isHorizontal, index: index, player: p);
  }

  void _applyEdge({required bool isHorizontal, required int index, required int player}) {
    if (_finished || _turn != player) return;
    if (isHorizontal) {
      if (index < 0 || index >= _hEdges.length || _hEdges[index] != 0) return;
      _hEdges[index] = player;
      _lastEdgeH = index;
      _lastEdgeV = null;
    } else {
      if (index < 0 || index >= _vEdges.length || _vEdges[index] != 0) return;
      _vEdges[index] = player;
      _lastEdgeV = index;
      _lastEdgeH = null;
    }

    int completedNow = 0;
    for (int r = 0; r < _gridSize; r++) {
      for (int c = 0; c < _gridSize; c++) {
        final bIdx = r * _gridSize + c;
        if (_boxes[bIdx] == 0 && _boxEdgeCount(r, c) == 4) {
          _boxes[bIdx] = player;
          completedNow++;
          if (player == 1) {
            _p1Score++;
          } else {
            _p2Score++;
          }
        }
      }
    }

    if (completedNow > 0) {
      ref.read(audioServiceProvider).playCombo();
    } else {
      ref.read(audioServiceProvider).playTap();
      _turn = player == 1 ? 2 : 1;
    }

    final totalBoxes = _gridSize * _gridSize;
    final filled = _p1Score + _p2Score;
    final s = ref.read(appStringsProvider);
    if (filled >= totalBoxes) {
      _finished = true;
      final myS = _myId == 1 ? _p1Score : _p2Score;
      final rivS = _myId == 1 ? _p2Score : _p1Score;
      final iWon = myS > rivS;
      if (iWon) ref.read(audioServiceProvider).playWin();
      _room.claimMatchReward(iWon: iWon, isDraw: myS == rivS);
    } else {
      final ratio = filled / totalBoxes;
      if (ratio >= 0.84) {
        _room.setChaosLevel(2, label: s.tr('¡Últimas Cajas!', 'Final Boxes!'));
      } else if (ratio >= 0.62) {
        _room.setChaosLevel(1, label: s.tr('¡Cierre Intenso!', 'Intense Finish!'));
      }
    }

    setState(() {});

    if (_room.isBotMode && !_finished && _turn == 2) {
      _scheduleBotMove();
    }
  }

  void _scheduleBotMove() {
    _botTimer?.cancel();
    _botTimer = Timer(const Duration(milliseconds: 420), () {
      if (!mounted || !_room.isBotMode || _finished || _turn != 2) return;

      final moves = <({bool isH, int idx})>[
        for (int i = 0; i < _hEdges.length; i++)
          if (_hEdges[i] == 0) (isH: true, idx: i),
        for (int i = 0; i < _vEdges.length; i++)
          if (_vEdges[i] == 0) (isH: false, idx: i),
      ];
      if (moves.isEmpty) return;

      bool completesBox(({bool isH, int idx}) m) {
        for (final b in _adjacentBoxes(m.isH, m.idx)) {
          if (_boxEdgeCount(b.$1, b.$2) == 3) return true;
        }
        return false;
      }

      bool createsThirdSide(({bool isH, int idx}) m) {
        for (final b in _adjacentBoxes(m.isH, m.idx)) {
          if (_boxEdgeCount(b.$1, b.$2) == 2) return true;
        }
        return false;
      }

      // 1. Cerrar caja disponible
      final scoring = moves.where(completesBox).toList();
      if (scoring.isNotEmpty) {
        final pick = scoring[_rng.nextInt(scoring.length)];
        _applyEdge(isHorizontal: pick.isH, index: pick.idx, player: 2);
        return;
      }

      // 2. Evitar regalar cajas de 3 lados
      final safe = moves.where((m) => !createsThirdSide(m)).toList();
      final pick = safe.isNotEmpty
          ? safe[_rng.nextInt(safe.length)]
          : moves[_rng.nextInt(moves.length)];
      _applyEdge(isHorizontal: pick.isH, index: pick.idx, player: 2);
    });
  }

  List<(int, int)> _adjacentBoxes(bool isH, int idx) {
    final out = <(int, int)>[];
    if (isH) {
      final r = idx ~/ _gridSize;
      final c = idx % _gridSize;
      if (r > 0) out.add((r - 1, c));
      if (r < _gridSize) out.add((r, c));
    } else {
      final r = idx ~/ (_gridSize + 1);
      final c = idx % (_gridSize + 1);
      if (c > 0) out.add((r, c - 1));
      if (c < _gridSize) out.add((r, c));
    }
    return out;
  }

  void _handleBoardTap(Offset local, double boardPx) {
    if (!_isMyTurn) return;
    final pad = boardPx * 0.08;
    final usable = boardPx - pad * 2;
    final cell = usable / _gridSize;

    double bestDist = cell * 0.42;
    bool? bestIsH;
    int? bestIdx;

    // Revisar todas las aristas horizontales libres
    for (int r = 0; r <= _gridSize; r++) {
      for (int c = 0; c < _gridSize; c++) {
        final idx = r * _gridSize + c;
        if (_hEdges[idx] != 0) continue;
        final mid = Offset(pad + (c + 0.5) * cell, pad + r * cell);
        final d = (local - mid).distance;
        if (d < bestDist) {
          bestDist = d;
          bestIsH = true;
          bestIdx = idx;
        }
      }
    }

    // Revisar todas las aristas verticales libres
    for (int r = 0; r < _gridSize; r++) {
      for (int c = 0; c <= _gridSize; c++) {
        final idx = r * (_gridSize + 1) + c;
        if (_vEdges[idx] != 0) continue;
        final mid = Offset(pad + c * cell, pad + (r + 0.5) * cell);
        final d = (local - mid).distance;
        if (d < bestDist) {
          bestDist = d;
          bestIsH = false;
          bestIdx = idx;
        }
      }
    }

    if (bestIsH != null && bestIdx != null) {
      _commitEdge(isHorizontal: bestIsH, index: bestIdx);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = ref.watch(appStringsProvider);
    final myScore = _myId == 1 ? _p1Score : _p2Score;
    final rivalScore = _myId == 1 ? _p2Score : _p1Score;
    final iWon = myScore > rivalScore;
    final isDraw = myScore == rivalScore;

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
                    myScore: myScore,
                    rivalScore: rivalScore,
                  ),
                  if (!_inSetup)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 6),
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 5),
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.94),
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(
                            color: _turn == 1 ? GarabuTheme.primaryBrown : const Color(0xFFD81B60),
                            width: 1.5,
                          ),
                        ),
                        child: Text(
                          _room.isLocalMode
                              ? s.tr(
                                  'Turno de ${_turn == 1 ? _room.myName : _room.rivalName}',
                                  '${_turn == 1 ? _room.myName : _room.rivalName}\'s turn',
                                )
                              : (_isMyTurn
                                  ? s.tr('Tu turno · toca entre 2 puntos', 'Your turn · tap between dots')
                                  : s.tr('Turno de ${_room.rivalName}', '${_room.rivalName}\'s turn')),
                          style: const TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.bold,
                            color: GarabuTheme.deepEspresso,
                          ),
                        ),
                      ),
                    ),
                  Expanded(
                    child: _inSetup ? _buildSizePicker(s) : _buildBoard(),
                  ),
                ],
              ),
              if (!_room.isReadyToPlay) P2PWaitingOverlay(room: _room),
              if (_finished)
                P2PResultOverlay(
                  title: isDraw
                      ? s.tr('¡Empate!', 'Draw!')
                      : (iWon
                          ? s.tr('¡Ganaste Puntos y Cajas!', 'You Won Dots & Boxes!')
                          : s.tr('¡Ganó ${_room.rivalName}!', '${_room.rivalName} Won!')),
                  scoreLine: '$myScore — $rivalScore',
                  iWon: iWon,
                  isDraw: isDraw,
                  onExit: () => Navigator.of(context).pop(),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildSizePicker(AppStrings s) {
    final canPick = _room.isHost || _room.isBotMode || _room.isLocalMode;
    return Center(
      child: Container(
        margin: const EdgeInsets.all(22),
        padding: const EdgeInsets.all(22),
        constraints: const BoxConstraints(maxWidth: 340),
        decoration: BoxDecoration(
          color: GarabuTheme.paperWhite,
          borderRadius: BorderRadius.circular(26),
          border: Border.all(color: GarabuTheme.warmSand, width: 1.8),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.grid_4x4_rounded, size: 36, color: GarabuTheme.primaryBrown),
            const SizedBox(height: 8),
            Text(
              s.tr('Tamaño del tablero', 'Board size'),
              style: const TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w900,
                color: GarabuTheme.deepEspresso,
              ),
            ),
            const SizedBox(height: 16),
            Row(
              children: [4, 5, 6].map((sz) {
                final sel = _gridSize == sz;
                return Expanded(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 4),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(14),
                      onTap: canPick
                          ? () {
                              ref.read(audioServiceProvider).hapticSelection();
                              setState(() => _gridSize = sz);
                            }
                          : null,
                      child: Container(
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        decoration: BoxDecoration(
                          color: sel ? GarabuTheme.primaryBrown : Colors.white,
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(
                            color: sel ? GarabuTheme.primaryBrown : GarabuTheme.warmSand,
                            width: 1.6,
                          ),
                        ),
                        child: Text(
                          '$sz×$sz',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w900,
                            color: sel ? Colors.white : GarabuTheme.deepEspresso,
                          ),
                        ),
                      ),
                    ),
                  ),
                );
              }).toList(),
            ),
            const SizedBox(height: 18),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton.icon(
                onPressed: canPick ? () => _startWithSize(_gridSize) : null,
                icon: const Icon(Icons.play_arrow_rounded),
                label: Text(
                  canPick
                      ? s.tr('Empezar partida', 'Start match')
                      : s.tr('Esperando al anfitrión...', 'Waiting for host...'),
                  style: const TextStyle(fontWeight: FontWeight.bold),
                ),
                style: ElevatedButton.styleFrom(
                  backgroundColor: GarabuTheme.primaryBrown,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 13),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildBoard() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: AspectRatio(
          aspectRatio: 1.0,
          child: LayoutBuilder(
            builder: (context, c) {
              final size = c.maxWidth;
              final pad = size * 0.08;
              final cell = (size - pad * 2) / _gridSize;

              return GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTapUp: (d) => _handleBoardTap(d.localPosition, size),
                child: Container(
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.96),
                    borderRadius: BorderRadius.circular(24),
                    border: Border.all(color: GarabuTheme.warmSand, width: 2),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.06),
                        blurRadius: 12,
                        offset: const Offset(0, 4),
                      ),
                    ],
                  ),
                  child: Stack(
                    children: [
                      // Frutas dentro de las cajas ya cerradas
                      for (int r = 0; r < _gridSize; r++)
                        for (int cIdx = 0; cIdx < _gridSize; cIdx++)
                          if (_boxes[r * _gridSize + cIdx] != 0)
                            Positioned(
                              left: pad + cIdx * cell + cell * 0.14,
                              top: pad + r * cell + cell * 0.14,
                              width: cell * 0.72,
                              height: cell * 0.72,
                              child: Center(
                                child: GarabuFruitSprite(
                                  fruitKey: _boxes[r * _gridSize + cIdx] == 1 ? 'manzana' : 'uva',
                                  decodedFruits: _fruits,
                                  pet: widget.pet,
                                  size: cell * 0.56,
                                ),
                              ),
                            ),
                      Positioned.fill(
                        child: CustomPaint(
                          painter: _DotsBoxesPainter(
                            gridSize: _gridSize,
                            hEdges: _hEdges,
                            vEdges: _vEdges,
                            boxes: _boxes,
                            lastEdgeH: _lastEdgeH,
                            lastEdgeV: _lastEdgeV,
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
    );
  }
}

class _DotsBoxesPainter extends CustomPainter {
  final int gridSize;
  final List<int> hEdges;
  final List<int> vEdges;
  final List<int> boxes;
  final int? lastEdgeH;
  final int? lastEdgeV;

  _DotsBoxesPainter({
    required this.gridSize,
    required this.hEdges,
    required this.vEdges,
    required this.boxes,
    this.lastEdgeH,
    this.lastEdgeV,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final pad = size.width * 0.08;
    final cell = (size.width - pad * 2) / gridSize;

    // Fondo sutil de cajas completadas
    for (int r = 0; r < gridSize; r++) {
      for (int c = 0; c < gridSize; c++) {
        final owner = boxes[r * gridSize + c];
        if (owner == 0) continue;
        final rect = Rect.fromLTWH(pad + c * cell + 3, pad + r * cell + 3, cell - 6, cell - 6);
        final col = owner == 1
            ? GarabuTheme.primaryBrown.withValues(alpha: 0.13)
            : const Color(0xFFD81B60).withValues(alpha: 0.13);
        canvas.drawRRect(
          RRect.fromRectAndRadius(rect, const Radius.circular(8)),
          Paint()..color = col,
        );
      }
    }

    final guidePaint = Paint()
      ..color = GarabuTheme.warmSand.withValues(alpha: 0.42)
      ..strokeWidth = 2.0
      ..strokeCap = StrokeCap.round;

    // Aristas horizontales
    for (int r = 0; r <= gridSize; r++) {
      for (int c = 0; c < gridSize; c++) {
        final idx = r * gridSize + c;
        final p1 = Offset(pad + c * cell, pad + r * cell);
        final p2 = Offset(pad + (c + 1) * cell, pad + r * cell);
        final owner = hEdges[idx];
        if (owner == 0) {
          canvas.drawLine(p1, p2, guidePaint);
        } else {
          final isLast = lastEdgeH == idx;
          canvas.drawLine(
            p1,
            p2,
            Paint()
              ..color = owner == 1 ? GarabuTheme.primaryBrown : const Color(0xFFD81B60)
              ..strokeWidth = isLast ? 6.2 : 4.6
              ..strokeCap = StrokeCap.round,
          );
        }
      }
    }

    // Aristas verticales
    for (int r = 0; r < gridSize; r++) {
      for (int c = 0; c <= gridSize; c++) {
        final idx = r * (gridSize + 1) + c;
        final p1 = Offset(pad + c * cell, pad + r * cell);
        final p2 = Offset(pad + c * cell, pad + (r + 1) * cell);
        final owner = vEdges[idx];
        if (owner == 0) {
          canvas.drawLine(p1, p2, guidePaint);
        } else {
          final isLast = lastEdgeV == idx;
          canvas.drawLine(
            p1,
            p2,
            Paint()
              ..color = owner == 1 ? GarabuTheme.primaryBrown : const Color(0xFFD81B60)
              ..strokeWidth = isLast ? 6.2 : 4.6
              ..strokeCap = StrokeCap.round,
          );
        }
      }
    }

    // Puntos oscuros encima
    final dotPaint = Paint()..color = GarabuTheme.deepEspresso;
    final dotR = (cell * 0.11).clamp(4.0, 6.5);
    for (int r = 0; r <= gridSize; r++) {
      for (int c = 0; c <= gridSize; c++) {
        canvas.drawCircle(Offset(pad + c * cell, pad + r * cell), dotR, dotPaint);
      }
    }
  }

  @override
  bool shouldRepaint(covariant _DotsBoxesPainter oldDelegate) => true;
}
