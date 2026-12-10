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
      if (cur.isNotEmpty && cur == prev) {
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
      if (cur.isNotEmpty && cur == prev) {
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

class FrutasMatchScreen extends ConsumerStatefulWidget {
  final PetModel pet;
  final CoupleModel? couple;

  const FrutasMatchScreen({super.key, required this.pet, this.couple});

  @override
  ConsumerState<FrutasMatchScreen> createState() => _FrutasMatchScreenState();
}

class _FrutasMatchScreenState extends ConsumerState<FrutasMatchScreen> {
  static const int _grid = 6;
  static const int _maxMoves = 20;

  final Random _random = Random();
  late final Map<String, Uint8List> _fruits;

  List<String> _board = [];
  int? _selectedIdx;
  int _movesLeft = _maxMoves;
  int _score = 0;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _fruits = decodePetFruits(widget.pet);
    _reset();
  }

  void _reset() {
    _board = List.generate(_grid * _grid, (_) => _randomFruit());
    // Evitar matches iniciales gratis
    int guard = 0;
    while (findMatch3Cells(_board, _grid).isNotEmpty && guard < 30) {
      for (final idx in findMatch3Cells(_board, _grid)) {
        _board[idx] = _randomFruit();
      }
      guard++;
    }
    setState(() {
      _selectedIdx = null;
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

    final first = _selectedIdx!;
    setState(() {
      _selectedIdx = null;
      _busy = true;
      final tmp = _board[first];
      _board[first] = _board[idx];
      _board[idx] = tmp;
    });

    final matches = findMatch3Cells(_board, _grid);
    if (matches.isEmpty) {
      // Revertir si no formó trío
      await Future.delayed(const Duration(milliseconds: 170));
      if (!mounted) return;
      ref.read(audioServiceProvider).playTap();
      setState(() {
        final tmp = _board[first];
        _board[first] = _board[idx];
        _board[idx] = tmp;
        _busy = false;
      });
      return;
    }

    _movesLeft--;
    int combo = 1;
    Set<int> currentMatches = matches;

    while (currentMatches.isNotEmpty) {
      _score += currentMatches.length * 10 * combo;
      if (combo >= 2) {
        ref.read(audioServiceProvider).playWin();
      } else {
        ref.read(audioServiceProvider).playMerge();
      }

      // Colapsar columnas hacia abajo y rellenar arriba
      for (final m in currentMatches) {
        _board[m] = '';
      }
      setState(() {});
      await Future.delayed(const Duration(milliseconds: 160));
      if (!mounted) return;

      for (int c = 0; c < _grid; c++) {
        final col = <String>[];
        for (int r = _grid - 1; r >= 0; r--) {
          final val = _board[r * _grid + c];
          if (val.isNotEmpty) col.add(val);
        }
        while (col.length < _grid) {
          col.add(_randomFruit());
        }
        for (int r = _grid - 1; r >= 0; r--) {
          _board[r * _grid + c] = col[_grid - 1 - r];
        }
      }
      setState(() {});
      await Future.delayed(const Duration(milliseconds: 140));
      if (!mounted) return;

      currentMatches = findMatch3Cells(_board, _grid);
      combo++;
    }

    setState(() => _busy = false);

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
                      const Icon(Icons.swap_horiz_rounded, size: 17, color: GarabuTheme.primaryBrown),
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
                          child: GridView.builder(
                            physics: const NeverScrollableScrollPhysics(),
                            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                              crossAxisCount: _grid,
                              crossAxisSpacing: 5,
                              mainAxisSpacing: 5,
                            ),
                            itemCount: _grid * _grid,
                            itemBuilder: (context, idx) {
                              final fruitKey = _board[idx];
                              final isSel = _selectedIdx == idx;
                              return GestureDetector(
                                onTap: () => _onTapCell(idx),
                                child: AnimatedContainer(
                                  duration: const Duration(milliseconds: 140),
                                  decoration: BoxDecoration(
                                    color: isSel
                                        ? GarabuTheme.primaryBrown.withValues(alpha: 0.18)
                                        : GarabuTheme.paperWhite,
                                    borderRadius: BorderRadius.circular(12),
                                    border: Border.all(
                                      color: isSel
                                          ? GarabuTheme.primaryBrown
                                          : GarabuTheme.warmSand.withValues(alpha: 0.6),
                                      width: isSel ? 2.2 : 1.0,
                                    ),
                                  ),
                                  padding: const EdgeInsets.all(4),
                                  child: fruitKey.isEmpty
                                      ? const SizedBox.shrink()
                                      : GarabuFruitSprite(
                                          fruitKey: fruitKey,
                                          decodedFruits: _fruits,
                                          pet: widget.pet,
                                          size: 40,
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
              ),
            ],
          ),
        ),
      ),
    );
  }
}
