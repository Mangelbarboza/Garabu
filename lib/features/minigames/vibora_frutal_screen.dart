import 'dart:async';
import 'dart:math';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/services/audio_service.dart';
import '../../core/services/offline_sync_service.dart';
import '../../core/theme/garabu_theme.dart';
import '../../core/widgets/notebook_background.dart';
import '../canvas/presentation/widgets/eye_widget.dart';
import '../lobby/domain/couple_model.dart';
import '../pet/domain/pet_model.dart';
import 'widgets/garabu_minigame_widgets.dart';

class ViboraFrutalScreen extends ConsumerStatefulWidget {
  final PetModel pet;
  final CoupleModel? couple;

  const ViboraFrutalScreen({super.key, required this.pet, this.couple});

  @override
  ConsumerState<ViboraFrutalScreen> createState() => _ViboraFrutalScreenState();
}

class _ViboraFrutalScreenState extends ConsumerState<ViboraFrutalScreen> {
  static const int _grid = 13;
  final Random _random = Random();
  late final Map<String, Uint8List> _fruits;

  Timer? _timer;
  bool _gameOver = false;
  int _score = 0;

  List<Point<int>> _snake = [];
  Point<int> _dir = const Point(1, 0);
  Point<int> _nextDir = const Point(1, 0);
  Point<int> _food = const Point(8, 6);
  String _foodKey = 'manzana';

  @override
  void initState() {
    super.initState();
    _fruits = decodePetFruits(widget.pet);
    _reset();
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  void _reset() {
    _timer?.cancel();
    setState(() {
      _gameOver = false;
      _score = 0;
      _snake = [const Point(5, 6), const Point(4, 6), const Point(3, 6)];
      _dir = const Point(1, 0);
      _nextDir = const Point(1, 0);
      _spawnFood();
    });
    _scheduleTimer();
  }

  void _scheduleTimer() {
    _timer?.cancel();
    final ms = (200 - (_snake.length * 4)).clamp(95, 200);
    _timer = Timer.periodic(Duration(milliseconds: ms), (_) => _step());
  }

  void _spawnFood() {
    final occupied = _snake.toSet();
    final free = <Point<int>>[];
    for (int y = 0; y < _grid; y++) {
      for (int x = 0; x < _grid; x++) {
        final p = Point(x, y);
        if (!occupied.contains(p)) free.add(p);
      }
    }
    if (free.isEmpty) {
      _endGame();
      return;
    }
    _food = free[_random.nextInt(free.length)];
    _foodKey = kRequiredFruitGameKeys[_random.nextInt(kRequiredFruitGameKeys.length)];
  }

  void _setDirection(Point<int> candidate) {
    if (candidate.x + _dir.x == 0 && candidate.y + _dir.y == 0) return;
    _nextDir = candidate;
  }

  void _step() {
    if (!mounted || _gameOver) return;
    _dir = _nextDir;
    final head = _snake.first;
    final next = Point(head.x + _dir.x, head.y + _dir.y);

    if (next.x < 0 ||
        next.x >= _grid ||
        next.y < 0 ||
        next.y >= _grid ||
        _snake.contains(next)) {
      _endGame();
      return;
    }

    setState(() {
      _snake.insert(0, next);
      if (next == _food) {
        _score += 15;
        ref.read(audioServiceProvider).playEat();
        _spawnFood();
        _scheduleTimer();
      } else {
        _snake.removeLast();
      }
    });
  }

  void _endGame() {
    if (_gameOver) return;
    _gameOver = true;
    _timer?.cancel();
    ref.read(audioServiceProvider).playBomb();
    setState(() {});
    finishSoloMinigame(
      context: context,
      ref: ref,
      pet: widget.pet,
      couple: widget.couple,
      gameKey: 'vibora_frutal',
      score: _score,
      coins: max(8, (_score / 4).round()),
      exp: 35,
      onReplay: _reset,
    );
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
                onClose: () {
                  _timer?.cancel();
                  Navigator.of(context).pop();
                },
                score: _score,
                couple: widget.couple,
                gameKey: 'vibora_frutal',
              ),
              Expanded(
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onPanUpdate: (d) {
                    if (d.delta.distance < 4) return;
                    if (d.delta.dx.abs() > d.delta.dy.abs()) {
                      _setDirection(d.delta.dx > 0 ? const Point(1, 0) : const Point(-1, 0));
                    } else {
                      _setDirection(d.delta.dy > 0 ? const Point(0, 1) : const Point(0, -1));
                    }
                  },
                  child: Center(
                    child: Padding(
                      padding: const EdgeInsets.all(14),
                      child: AspectRatio(
                        aspectRatio: 1,
                        child: Container(
                          decoration: BoxDecoration(
                            color: GarabuTheme.paperWhite.withValues(alpha: 0.94),
                            borderRadius: BorderRadius.circular(22),
                            border: Border.all(color: GarabuTheme.primaryBrown, width: 2.2),
                          ),
                          clipBehavior: Clip.antiAlias,
                          child: LayoutBuilder(
                            builder: (context, c) {
                              final cell = c.maxWidth / _grid;
                              return Stack(
                                children: [
                                  // Fruta dibujada
                                  Positioned(
                                    left: _food.x * cell,
                                    top: _food.y * cell,
                                    child: GarabuFruitSprite(
                                      fruitKey: _foodKey,
                                      decodedFruits: _fruits,
                                      pet: widget.pet,
                                      size: cell,
                                    ),
                                  ),
                                  // Cuerpo de la víbora
                                  for (int i = _snake.length - 1; i >= 1; i--)
                                    Positioned(
                                      left: _snake[i].x * cell + 2,
                                      top: _snake[i].y * cell + 2,
                                      child: Container(
                                        width: cell - 4,
                                        height: cell - 4,
                                        decoration: BoxDecoration(
                                          color: GarabuTheme.primaryBrown.withValues(
                                            alpha: (0.9 - i * 0.03).clamp(0.35, 0.9),
                                          ),
                                          borderRadius: BorderRadius.circular(cell * 0.35),
                                        ),
                                      ),
                                    ),
                                  // Cabeza: ¡Tu Garabu!
                                  if (_snake.isNotEmpty)
                                    Positioned(
                                      left: _snake.first.x * cell - cell * 0.15,
                                      top: _snake.first.y * cell - cell * 0.15,
                                      child: GarabuPetAvatar(
                                        pet: widget.pet,
                                        size: cell * 1.3,
                                        emotion: _gameOver ? PetEmotion.sad : PetEmotion.happy,
                                      ),
                                    ),
                                ],
                              );
                            },
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              // Cruceta minimalista opcional abajo
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    _dirBtn(Icons.keyboard_arrow_up_rounded, const Point(0, -1)),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        _dirBtn(Icons.keyboard_arrow_left_rounded, const Point(-1, 0)),
                        const SizedBox(width: 44),
                        _dirBtn(Icons.keyboard_arrow_right_rounded, const Point(1, 0)),
                      ],
                    ),
                    _dirBtn(Icons.keyboard_arrow_down_rounded, const Point(0, 1)),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _dirBtn(IconData icon, Point<int> d) {
    return IconButton(
      onPressed: () {
        ref.read(audioServiceProvider).hapticSelection();
        _setDirection(d);
      },
      icon: Icon(icon, color: GarabuTheme.deepEspresso, size: 28),
      style: IconButton.styleFrom(
        backgroundColor: Colors.white.withValues(alpha: 0.9),
        side: const BorderSide(color: GarabuTheme.warmSand),
      ),
    );
  }
}
