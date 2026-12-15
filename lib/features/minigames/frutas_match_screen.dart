import 'dart:math';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/services/audio_service.dart';
import '../../core/services/offline_sync_service.dart';
import '../../core/theme/garabu_theme.dart';
import '../../core/widgets/notebook_background.dart';
import '../lobby/domain/couple_model.dart';
import '../pet/domain/pet_model.dart';
import 'widgets/garabu_minigame_widgets.dart';

/// Encuentra todos los índices (0..size*size-1) que forman 3 o más frutas iguales en fila o columna.
Set<int> findMatch3Cells(List<String> board, int gridSize) {
  final matched = <int>{};

  for (int r = 0; r < gridSize; r++) {
    int run = 1;
    for (int c = 1; c < gridSize; c++) {
      final cur = board[r * gridSize + c];
      final prev = board[r * gridSize + c - 1];
      if (cur.isNotEmpty && cur != 'rainbow' && cur == prev) {
        run++;
      } else {
        if (run >= 3) {
          for (int k = 0; k < run; k++) {
            matched.add(r * gridSize + (c - 1 - k));
          }
        }
        run = 1;
      }
    }
    if (run >= 3) {
      for (int k = 0; k < run; k++) {
        matched.add(r * gridSize + (gridSize - 1 - k));
      }
    }
  }

  for (int c = 0; c < gridSize; c++) {
    int run = 1;
    for (int r = 1; r < gridSize; r++) {
      final cur = board[r * gridSize + c];
      final prev = board[(r - 1) * gridSize + c];
      if (cur.isNotEmpty && cur != 'rainbow' && cur == prev) {
        run++;
      } else {
        if (run >= 3) {
          for (int k = 0; k < run; k++) {
            matched.add((r - 1 - k) * gridSize + c);
          }
        }
        run = 1;
      }
    }
    if (run >= 3) {
      for (int k = 0; k < run; k++) {
        matched.add((gridSize - 1 - k) * gridSize + c);
      }
    }
  }

  return matched;
}

enum _TilePower { none, stripedH, stripedV, rainbow }

class _MatchBurst {
  final int index;
  final Color color;
  _MatchBurst({required this.index, required this.color});
}

class FrutasMatchScreen extends ConsumerStatefulWidget {
  final PetModel pet;
  final CoupleModel? couple;

  const FrutasMatchScreen({super.key, required this.pet, this.couple});

  @override
  ConsumerState<FrutasMatchScreen> createState() => _FrutasMatchScreenState();
}

class _FrutasMatchScreenState extends ConsumerState<FrutasMatchScreen>
    with TickerProviderStateMixin {
  static const int _grid = 6;
  static const int _maxMoves = 22;

  final Random _random = Random();
  late final Map<String, Uint8List> _fruits;

  late AnimationController _swapController;
  late AnimationController _burstController;

  List<String> _board = [];
  List<_TilePower> _powers = [];
  int? _selectedIdx;
  int? _swapA;
  int? _swapB;
  final List<_MatchBurst> _bursts = [];
  String? _comboBanner;

  int _movesLeft = _maxMoves;
  int _score = 0;
  bool _busy = false;

  Offset? _panStartPos;
  int? _panStartIdx;
  bool _panSwapped = false;
  late final GameMusicHandle _music;

  @override
  void initState() {
    super.initState();
    _fruits = decodePetFruits(widget.pet);
    _music = GameMusicHandle.start(ref, GameMusicMode.chill);
    _swapController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 165),
    );
    _burstController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 240),
    );
    _reset();
  }

  @override
  void dispose() {
    _swapController.dispose();
    _burstController.dispose();
    _music.dispose();
    super.dispose();
  }

  void _reset() {
    _board = List.generate(_grid * _grid, (_) => _randomFruit());
    _powers = List.generate(_grid * _grid, (_) => _TilePower.none);
    int guard = 0;
    while (findMatch3Cells(_board, _grid).isNotEmpty && guard < 30) {
      for (final idx in findMatch3Cells(_board, _grid)) {
        _board[idx] = _randomFruit();
      }
      guard++;
    }
    setState(() {
      _selectedIdx = null;
      _swapA = null;
      _swapB = null;
      _bursts.clear();
      _comboBanner = null;
      _movesLeft = _maxMoves;
      _score = 0;
      _busy = false;
    });
  }

  String _randomFruit() =>
      kRequiredFruitGameKeys[_random.nextInt(kRequiredFruitGameKeys.length)];

  bool _areAdjacent(int a, int b) {
    final ra = a ~/ _grid, ca = a % _grid;
    final rb = b ~/ _grid, cb = b % _grid;
    return (ra - rb).abs() + (ca - cb).abs() == 1;
  }

  /// Detecta corridas horizontales y verticales para crear poderes Candy Crush (4 = Rayada, 5+ = Bomba Arcoíris).
  ({Set<int> matched, Map<int, ({String fruit, _TilePower power})> spawnedPowers}) _analyzeMatches(
    int? preferredCenterA,
    int? preferredCenterB,
  ) {
    final matched = <int>{};
    final runs = <({List<int> cells, bool horizontal, String fruit})>[];

    for (int r = 0; r < _grid; r++) {
      int start = 0;
      for (int c = 1; c <= _grid; c++) {
        final same = c < _grid &&
            _board[r * _grid + c].isNotEmpty &&
            _board[r * _grid + c] != 'rainbow' &&
            _board[r * _grid + c] == _board[r * _grid + start];
        if (!same) {
          final len = c - start;
          if (len >= 3 && _board[r * _grid + start].isNotEmpty && _board[r * _grid + start] != 'rainbow') {
            final cells = [for (int k = start; k < c; k++) r * _grid + k];
            matched.addAll(cells);
            runs.add((cells: cells, horizontal: true, fruit: _board[r * _grid + start]));
          }
          start = c;
        }
      }
    }

    for (int c = 0; c < _grid; c++) {
      int start = 0;
      for (int r = 1; r <= _grid; r++) {
        final same = r < _grid &&
            _board[r * _grid + c].isNotEmpty &&
            _board[r * _grid + c] != 'rainbow' &&
            _board[r * _grid + c] == _board[start * _grid + c];
        if (!same) {
          final len = r - start;
          if (len >= 3 && _board[start * _grid + c].isNotEmpty && _board[start * _grid + c] != 'rainbow') {
            final cells = [for (int k = start; k < r; k++) k * _grid + c];
            matched.addAll(cells);
            runs.add((cells: cells, horizontal: false, fruit: _board[start * _grid + c]));
          }
          start = r;
        }
      }
    }

    final spawned = <int, ({String fruit, _TilePower power})>{};
    for (final run in runs) {
      if (run.cells.length >= 5) {
        final anchor = run.cells.contains(preferredCenterB)
            ? preferredCenterB!
            : (run.cells.contains(preferredCenterA) ? preferredCenterA! : run.cells[2]);
        spawned[anchor] = (fruit: 'rainbow', power: _TilePower.rainbow);
      } else if (run.cells.length == 4) {
        final anchor = run.cells.contains(preferredCenterB)
            ? preferredCenterB!
            : (run.cells.contains(preferredCenterA) ? preferredCenterA! : run.cells[1]);
        spawned.putIfAbsent(
          anchor,
          () => (
            fruit: run.fruit,
            power: run.horizontal ? _TilePower.stripedV : _TilePower.stripedH,
          ),
        );
      }
    }

    return (matched: matched, spawnedPowers: spawned);
  }

  /// Expande poderes existentes dentro de las celdas que van a explotar (filas/columnas enteras).
  Set<int> _expandTriggeredPowers(Set<int> initial) {
    final result = <int>{...initial};
    final queue = List<int>.from(initial);
    final processed = <int>{};

    while (queue.isNotEmpty) {
      final idx = queue.removeLast();
      if (processed.contains(idx)) continue;
      processed.add(idx);
      final p = _powers[idx];
      if (p == _TilePower.stripedH) {
        final row = idx ~/ _grid;
        for (int c = 0; c < _grid; c++) {
          final target = row * _grid + c;
          if (result.add(target)) queue.add(target);
        }
      } else if (p == _TilePower.stripedV) {
        final col = idx % _grid;
        for (int r = 0; r < _grid; r++) {
          final target = r * _grid + col;
          if (result.add(target)) queue.add(target);
        }
      }
    }
    return result;
  }

  Future<void> _trySwap(int first, int second) async {
    if (_busy || _movesLeft <= 0 || !_areAdjacent(first, second)) return;

    setState(() {
      _selectedIdx = null;
      _busy = true;
      _swapA = first;
      _swapB = second;
    });
    ref.read(audioServiceProvider).playWhoosh();

    // 1. Animación real de intercambio deslizándose las dos fichitas
    await _swapController.forward(from: 0.0);
    if (!mounted) return;

    // Intercambiar datos
    final tmpF = _board[first];
    _board[first] = _board[second];
    _board[second] = tmpF;
    final tmpP = _powers[first];
    _powers[first] = _powers[second];
    _powers[second] = tmpP;

    setState(() {
      _swapA = null;
      _swapB = null;
    });

    // ¿Combinación con Bomba Arcoíris (match de 5)?
    final isRainbowA = _powers[first] == _TilePower.rainbow;
    final isRainbowB = _powers[second] == _TilePower.rainbow;
    Set<int> initialClear = {};
    Map<int, ({String fruit, _TilePower power})> spawnedPowers = {};

    if (isRainbowA || isRainbowB) {
      final targetFruit = isRainbowA ? _board[second] : _board[first];
      initialClear.add(first);
      initialClear.add(second);
      for (int i = 0; i < _board.length; i++) {
        if (targetFruit == 'rainbow' || _board[i] == targetFruit) {
          initialClear.add(i);
        }
      }
      _comboBanner = '¡Bomba Frutal!';
    } else {
      final analysis = _analyzeMatches(first, second);
      initialClear = analysis.matched;
      spawnedPowers = analysis.spawnedPowers;
    }

    if (initialClear.isEmpty) {
      // Animar rebote regresando las fichas a su posición original
      ref.read(audioServiceProvider).playTap();
      setState(() {
        _swapA = first;
        _swapB = second;
      });
      await _swapController.forward(from: 0.0);
      if (!mounted) return;
      setState(() {
        final backF = _board[first];
        _board[first] = _board[second];
        _board[second] = backF;
        final backP = _powers[first];
        _powers[first] = _powers[second];
        _powers[second] = backP;
        _swapA = null;
        _swapB = null;
        _busy = false;
      });
      return;
    }

    _movesLeft--;
    int combo = 1;
    Set<int> currentClear = initialClear;
    Map<int, ({String fruit, _TilePower power})> currentSpawned = spawnedPowers;

    while (currentClear.isNotEmpty) {
      final expanded = _expandTriggeredPowers(currentClear);
      final bonus = expanded.length > currentClear.length ? 30 : 0;
      _score += expanded.length * 12 * combo + bonus;

      if (currentSpawned.isNotEmpty) {
        ref.read(audioServiceProvider).playPowerUp();
      } else if (combo >= 2 || expanded.length >= 5) {
        ref.read(audioServiceProvider).playCombo();
        ref.read(audioServiceProvider).hapticMedium();
      } else {
        ref.read(audioServiceProvider).playPop();
        ref.read(audioServiceProvider).hapticSelection();
      }

      if (currentSpawned.values.any((e) => e.power == _TilePower.rainbow)) {
        _comboBanner = '¡Combo x5!';
      } else if (currentSpawned.isNotEmpty) {
        _comboBanner = '¡Poder x4!';
      } else if (combo >= 2) {
        _comboBanner = '¡Combo x$combo!';
      }

      // Explosión visual sobre las celdas eliminadas
      _bursts
        ..clear()
        ..addAll(expanded.map((idx) => _MatchBurst(
              index: idx,
              color: _board[idx] == 'rainbow'
                  ? const Color(0xFFFFA000)
                  : GarabuFruitSprite.colorForKey(_board[idx]),
            )));

      for (final m in expanded) {
        if (currentSpawned.containsKey(m)) {
          _board[m] = currentSpawned[m]!.fruit;
          _powers[m] = currentSpawned[m]!.power;
        } else {
          _board[m] = '';
          _powers[m] = _TilePower.none;
        }
      }
      setState(() {});
      await _burstController.forward(from: 0.0);
      if (!mounted) return;
      _bursts.clear();

      // Gravedad: caer columnas hacia abajo y rellenar arriba
      for (int c = 0; c < _grid; c++) {
        final colF = <String>[];
        final colP = <_TilePower>[];
        for (int r = _grid - 1; r >= 0; r--) {
          final val = _board[r * _grid + c];
          if (val.isNotEmpty) {
            colF.add(val);
            colP.add(_powers[r * _grid + c]);
          }
        }
        while (colF.length < _grid) {
          colF.add(_randomFruit());
          colP.add(_TilePower.none);
        }
        for (int r = _grid - 1; r >= 0; r--) {
          _board[r * _grid + c] = colF[_grid - 1 - r];
          _powers[r * _grid + c] = colP[_grid - 1 - r];
        }
      }
      setState(() {});
      await Future.delayed(const Duration(milliseconds: 130));
      if (!mounted) return;

      final nextAnalysis = _analyzeMatches(null, null);
      currentClear = nextAnalysis.matched;
      currentSpawned = nextAnalysis.spawnedPowers;
      combo++;
    }

    setState(() {
      _busy = false;
      _comboBanner = null;
    });

    if (_movesLeft <= 0) {
      finishSoloMinigame(
        context: context,
        ref: ref,
        pet: widget.pet,
        couple: widget.couple,
        gameKey: 'frutas_match',
        score: _score,
        coins: max(12, (_score / 18).round()),
        exp: 45,
        onReplay: _reset,
      );
    }
  }

  Future<void> _onTapCell(int idx) async {
    if (_busy || _movesLeft <= 0) return;

    if (_selectedIdx == null) {
      ref.read(audioServiceProvider).hapticSelection();
      setState(() => _selectedIdx = idx);
      return;
    }
    if (_selectedIdx == idx) {
      setState(() => _selectedIdx = null);
      return;
    }
    if (!_areAdjacent(_selectedIdx!, idx)) {
      ref.read(audioServiceProvider).hapticSelection();
      setState(() => _selectedIdx = idx);
      return;
    }
    await _trySwap(_selectedIdx!, idx);
  }

  void _onTilePanStart(int idx, DragStartDetails details) {
    if (_busy || _movesLeft <= 0) return;
    _panStartIdx = idx;
    _panStartPos = details.localPosition;
    _panSwapped = false;
  }

  void _onTilePanUpdate(DragUpdateDetails details) {
    if (_busy || _panSwapped || _panStartIdx == null || _panStartPos == null) return;
    final delta = details.localPosition - _panStartPos!;
    if (delta.distance < 16.0) return;

    final start = _panStartIdx!;
    final r = start ~/ _grid;
    final c = start % _grid;
    int? target;
    if (delta.dx.abs() >= delta.dy.abs()) {
      if (delta.dx > 0 && c + 1 < _grid) target = r * _grid + (c + 1);
      if (delta.dx < 0 && c - 1 >= 0) target = r * _grid + (c - 1);
    } else {
      if (delta.dy > 0 && r + 1 < _grid) target = (r + 1) * _grid + c;
      if (delta.dy < 0 && r - 1 >= 0) target = (r - 1) * _grid + c;
    }

    if (target != null) {
      _panSwapped = true;
      _trySwap(start, target);
    }
  }

  Offset _swapOffsetFor(int idx, double cellStep) {
    if (_swapA == null || _swapB == null) return Offset.zero;
    if (idx != _swapA && idx != _swapB) return Offset.zero;
    final other = idx == _swapA ? _swapB! : _swapA!;
    final dr = (other ~/ _grid) - (idx ~/ _grid);
    final dc = (other % _grid) - (idx % _grid);
    final t = Curves.easeInOutCubic.transform(_swapController.value);
    return Offset(dc * cellStep * t, dr * cellStep * t);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: GarabuTheme.background,
      body: NotebookBackground(
        child: SafeArea(
          child: Column(
            children: [
              MinigameHudBar(
                onClose: () => Navigator.of(context).pop(),
                score: _score,
                centerPill: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.92),
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: GarabuTheme.warmSand),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(Icons.swap_horiz_rounded,
                          size: 17, color: GarabuTheme.primaryBrown),
                      const SizedBox(width: 4),
                      Text(
                        '$_movesLeft',
                        style: const TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.bold,
                          color: GarabuTheme.deepEspresso,
                        ),
                      ),
                    ],
                  ),
                ),
                couple: widget.couple,
                gameKey: 'frutas_match',
              ),
              SizedBox(
                height: 28,
                child: Center(
                  child: AnimatedOpacity(
                    opacity: _comboBanner != null ? 1.0 : 0.0,
                    duration: const Duration(milliseconds: 140),
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 3),
                      decoration: BoxDecoration(
                        color: const Color(0xFFFFF8E1),
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: const Color(0xFFFFB300)),
                      ),
                      child: Text(
                        _comboBanner ?? '',
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w900,
                          color: Color(0xFFE65100),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              Expanded(
                child: Center(
                  child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 380, maxHeight: 380),
                      child: AspectRatio(
                        aspectRatio: 1,
                        child: Container(
                          padding: const EdgeInsets.all(8),
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: 0.94),
                            borderRadius: BorderRadius.circular(24),
                            border: Border.all(color: GarabuTheme.primaryBrown, width: 2),
                          ),
                          child: LayoutBuilder(
                            builder: (ctx, c) {
                              const spacing = 5.0;
                              final cellSize = (c.maxWidth - spacing * (_grid - 1)) / _grid;
                              final cellStep = cellSize + spacing;

                              return AnimatedBuilder(
                                animation: Listenable.merge([_swapController, _burstController]),
                                builder: (context, _) {
                                  return Stack(
                                    clipBehavior: Clip.none,
                                    children: [
                                      // Celdas de fondo y fichas deslizables
                                      for (int idx = 0; idx < _grid * _grid; idx++)
                                        Positioned(
                                          left: (idx % _grid) * cellStep,
                                          top: (idx ~/ _grid) * cellStep,
                                          width: cellSize,
                                          height: cellSize,
                                          child: GestureDetector(
                                            behavior: HitTestBehavior.opaque,
                                            onTap: () => _onTapCell(idx),
                                            onPanStart: (d) => _onTilePanStart(idx, d),
                                            onPanUpdate: _onTilePanUpdate,
                                            onPanEnd: (_) {
                                              _panStartIdx = null;
                                              _panStartPos = null;
                                              _panSwapped = false;
                                            },
                                            child: Container(
                                              decoration: BoxDecoration(
                                                color: _selectedIdx == idx
                                                    ? GarabuTheme.primaryBrown
                                                        .withValues(alpha: 0.18)
                                                    : GarabuTheme.paperWhite,
                                                borderRadius: BorderRadius.circular(12),
                                                border: Border.all(
                                                  color: _selectedIdx == idx
                                                      ? GarabuTheme.primaryBrown
                                                      : GarabuTheme.warmSand
                                                          .withValues(alpha: 0.55),
                                                  width: _selectedIdx == idx ? 2.2 : 1.0,
                                                ),
                                              ),
                                              child: _board[idx].isEmpty
                                                  ? null
                                                  : Transform.translate(
                                                      offset: _swapOffsetFor(idx, cellStep),
                                                      child: _buildTileContent(
                                                        _board[idx],
                                                        _powers[idx],
                                                        cellSize,
                                                      ),
                                                    ),
                                            ),
                                          ),
                                        ),

                                      // Explosiones y chispas satisfactorias al romper combos
                                      for (final b in _bursts)
                                        Positioned(
                                          left: (b.index % _grid) * cellStep,
                                          top: (b.index ~/ _grid) * cellStep,
                                          width: cellSize,
                                          height: cellSize,
                                          child: IgnorePointer(
                                            child: CustomPaint(
                                              painter: _BurstPainter(
                                                color: b.color,
                                                progress: _burstController.value,
                                              ),
                                            ),
                                          ),
                                        ),
                                    ],
                                  );
                                },
                              );
                            },
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildTileContent(String fruitKey, _TilePower power, double cellSize) {
    if (power == _TilePower.rainbow || fruitKey == 'rainbow') {
      return Center(
        child: Container(
          width: cellSize * 0.80,
          height: cellSize * 0.80,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            gradient: const SweepGradient(
              colors: [
                Color(0xFFE53935),
                Color(0xFFFFB300),
                Color(0xFF43A047),
                Color(0xFF1E88E5),
                Color(0xFF8E24AA),
                Color(0xFFE53935),
              ],
            ),
            border: Border.all(color: Colors.white, width: 2.2),
            boxShadow: [
              BoxShadow(
                color: const Color(0xFFFFA000).withValues(alpha: 0.45),
                blurRadius: 8,
              ),
            ],
          ),
          child: const Icon(Icons.auto_awesome_rounded, color: Colors.white, size: 22),
        ),
      );
    }

    return Stack(
      alignment: Alignment.center,
      children: [
        if (power == _TilePower.stripedH || power == _TilePower.stripedV)
          Container(
            width: cellSize * 0.84,
            height: cellSize * 0.84,
            decoration: BoxDecoration(
              color: const Color(0xFFFFF8E1),
              shape: BoxShape.circle,
              border: Border.all(color: const Color(0xFFFFA000), width: 2.2),
            ),
          ),
        Padding(
          padding: const EdgeInsets.all(4),
          child: GarabuFruitSprite(
            fruitKey: fruitKey,
            decodedFruits: _fruits,
            pet: widget.pet,
            size: cellSize * 0.72,
          ),
        ),
        if (power == _TilePower.stripedH)
          const Positioned(
            bottom: 1,
            child: Icon(Icons.swap_horiz_rounded, size: 14, color: Color(0xFFE65100)),
          )
        else if (power == _TilePower.stripedV)
          const Positioned(
            right: 1,
            child: Icon(Icons.swap_vert_rounded, size: 14, color: Color(0xFFE65100)),
          ),
      ],
    );
  }
}

class _BurstPainter extends CustomPainter {
  final Color color;
  final double progress;

  const _BurstPainter({required this.color, required this.progress});

  @override
  void paint(Canvas canvas, Size size) {
    final c = Offset(size.width / 2, size.height / 2);
    final alpha = (1.0 - progress).clamp(0.0, 1.0);
    final r = size.width * (0.22 + progress * 0.48);

    canvas.drawCircle(
      c,
      r,
      Paint()
        ..color = color.withValues(alpha: alpha * 0.7)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3.0 * alpha,
    );

    final dotPaint = Paint()..color = color.withValues(alpha: alpha);
    for (int i = 0; i < 6; i++) {
      final a = i * (pi / 3) + progress * 0.5;
      final d = size.width * (0.18 + progress * 0.46);
      canvas.drawCircle(
        Offset(c.dx + cos(a) * d, c.dy + sin(a) * d),
        (3.5 * alpha).clamp(0.5, 4.0),
        dotPaint,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _BurstPainter oldDelegate) =>
      oldDelegate.progress != progress || oldDelegate.color != color;
}
