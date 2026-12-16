import 'dart:async';
import 'dart:math';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/l10n/app_strings.dart';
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
  late final GameMusicHandle _music;

  @override
  void initState() {
    super.initState();
    _fruits = decodePetFruits(widget.pet);
    _music = GameMusicHandle.start(ref, GameMusicMode.chill);
    _reset();
  }

  @override
  void dispose() {
    _timer?.cancel();
    _music.dispose();
    super.dispose();
  }

  void _reset() {
    _timer?.cancel();
    _music.resetToInitial();
    setState(() {
      _gameOver = false;
      _score = 0;
      _snake = [const Point(5, 6), const Point(4, 6), const Point(3, 6)];
      _dir = const Point(1, 0);
      _nextDir = const Point(1, 0);
      _spawnFood();
    });
    _startTickTimer();
  }

  void _startTickTimer() {
    _timer?.cancel();
    final ms = max(78, 195 - (_score ~/ 30) * 5 - _music.chaosLevel * 8);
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

  void _setDirection(Point<int> d) {
    if (d.x == -_dir.x && d.y == -_dir.y) return;
    _nextDir = d;
  }

  void _step() {
    if (!mounted || _gameOver) return;
    _dir = _nextDir;
    final head = _snake.first;
    final next = Point(head.x + _dir.x, head.y + _dir.y);

    if (next.x < 0 || next.x >= _grid || next.y < 0 || next.y >= _grid) {
      _endGame();
      return;
    }

    final willEat = next == _food;
    final bodyToCheck = willEat ? _snake : _snake.sublist(0, _snake.length - 1);
    if (bodyToCheck.contains(next)) {
      _endGame();
      return;
    }

    setState(() {
      _snake.insert(0, next);
      if (willEat) {
        _score += 15;
        final s = ref.read(appStringsProvider);
        if (_snake.length >= 50) {
          _music.setChaosLevel(4, label: s.tr('Largo 50', 'Length 50'));
        } else if (_snake.length >= 36) {
          _music.setChaosLevel(3, label: s.tr('Largo 36', 'Length 36'));
        } else if (_snake.length >= 24) {
          _music.setChaosLevel(2, label: s.tr('Largo 24', 'Length 24'));
        } else if (_snake.length >= 14) {
          _music.setChaosLevel(1, label: s.tr('Largo 14', 'Length 14'));
        }
        if (_snake.length % 5 == 0) {
          ref.read(audioServiceProvider).playCombo();
        } else {
          ref.read(audioServiceProvider).playPop();
        }
        _spawnFood();
        _startTickTimer();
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
    final head = _snake.first;
    final isCloseToFood = (head.x - _food.x).abs() + (head.y - _food.y).abs() <= 2;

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
                            borderRadius: BorderRadius.circular(22),
                            border: Border.all(color: const Color(0xFF795548), width: 4),
                            boxShadow: [
                              BoxShadow(
                                color: Colors.black.withValues(alpha: 0.08),
                                blurRadius: 12,
                                offset: const Offset(0, 4),
                              ),
                            ],
                          ),
                          clipBehavior: Clip.antiAlias,
                          child: LayoutBuilder(
                            builder: (context, c) {
                              final cell = c.maxWidth / _grid;
                              return Stack(
                                clipBehavior: Clip.none,
                                children: [
                                  // Pradera de pasto estilo garabato con florecitas y briznas
                                  Positioned.fill(
                                    child: CustomPaint(
                                      painter: _MeadowBoardPainter(grid: _grid),
                                    ),
                                  ),

                                  // Fruta dibujada con sombrita sobre el pasto
                                  Positioned(
                                    left: _food.x * cell - 2,
                                    top: _food.y * cell - 2,
                                    child: Stack(
                                      alignment: Alignment.center,
                                      children: [
                                        Positioned(
                                          bottom: 1,
                                          child: Container(
                                            width: cell * 0.72,
                                            height: cell * 0.24,
                                            decoration: BoxDecoration(
                                              color: const Color(0xFF33691E).withValues(alpha: 0.22),
                                              borderRadius: BorderRadius.circular(10),
                                            ),
                                          ),
                                        ),
                                        GarabuFruitSprite(
                                          fruitKey: _foodKey,
                                          decodedFruits: _fruits,
                                          pet: widget.pet,
                                          size: cell + 4,
                                        ),
                                      ],
                                    ),
                                  ),

                                  // Cola de la víbora con aspecto acogedor de boceto
                                  for (int i = _snake.length - 1; i >= 1; i--)
                                    Positioned(
                                      left: _snake[i].x * cell + 2.5,
                                      top: _snake[i].y * cell + 2.5,
                                      child: Container(
                                        width: cell - 5,
                                        height: cell - 5,
                                        decoration: BoxDecoration(
                                          color: Color.lerp(
                                            const Color(0xFF66BB6A),
                                            const Color(0xFFAED581),
                                            (i / max(1, _snake.length)).clamp(0.0, 1.0),
                                          ),
                                          borderRadius: BorderRadius.circular(cell * 0.36),
                                          border: Border.all(
                                            color: const Color(0xFF2E5B2A),
                                            width: 1.5,
                                          ),
                                        ),
                                      ),
                                    ),

                                  // Cabeza de Garabu con ojos proporcionales mirando hacia donde avanza
                                  Positioned(
                                    left: head.x * cell - 5,
                                    top: head.y * cell - 5,
                                    child: GarabuPetAvatar(
                                      pet: widget.pet,
                                      size: cell + 10,
                                      emotion: _gameOver ? PetEmotion.sad : PetEmotion.happy,
                                      mouthOpen: isCloseToFood,
                                      eyesOpen: !_gameOver,
                                      lookDirection: Offset(_dir.x.toDouble(), _dir.y.toDouble()),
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
              // Controles D-pad minimalistas
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: Column(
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
    return Padding(
      padding: const EdgeInsets.all(2),
      child: Material(
        color: Colors.white.withValues(alpha: 0.92),
        shape: const CircleBorder(),
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: () {
            ref.read(audioServiceProvider).hapticLight();
            _setDirection(d);
          },
          child: Container(
            width: 46,
            height: 46,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              border: Border.all(color: GarabuTheme.warmSand, width: 1.5),
            ),
            child: Icon(icon, color: GarabuTheme.deepEspresso, size: 28),
          ),
        ),
      ),
    );
  }
}

class _MeadowBoardPainter extends CustomPainter {
  final int grid;

  _MeadowBoardPainter({required this.grid});

  @override
  void paint(Canvas canvas, Size size) {
    final cell = size.width / grid;
    final lightGrass = Paint()..color = const Color(0xFFE7F5D0);
    final softGrass = Paint()..color = const Color(0xFFDCEEC0);

    // Tablero suave de pasto a cuadros pastel
    for (int r = 0; r < grid; r++) {
      for (int c = 0; c < grid; c++) {
        canvas.drawRect(
          Rect.fromLTWH(c * cell, r * cell, cell + 0.5, cell + 0.5),
          (r + c).isEven ? lightGrass : softGrass,
        );
      }
    }

    // Briznas de pasto estilo garabato distribuidas de forma determinística
    final tuftPaint = Paint()
      ..color = const Color(0xFF7CB342).withValues(alpha: 0.45)
      ..strokeWidth = 1.3
      ..strokeCap = StrokeCap.round;

    for (int r = 0; r < grid; r++) {
      for (int c = 0; c < grid; c++) {
        final hash = (r * 31 + c * 17) % 7;
        if (hash == 0) {
          final gx = (c + 0.35) * cell;
          final gy = (r + 0.72) * cell;
          canvas.drawLine(Offset(gx, gy), Offset(gx - 2.5, gy - 5), tuftPaint);
          canvas.drawLine(Offset(gx, gy), Offset(gx + 0.5, gy - 6), tuftPaint);
          canvas.drawLine(Offset(gx, gy), Offset(gx + 3, gy - 4.5), tuftPaint);
        } else if (hash == 3) {
          // Florecita diminuta de boceto
          final fx = (c + 0.72) * cell;
          final fy = (r + 0.28) * cell;
          final petalColor = (r + c).isEven
              ? Colors.white.withValues(alpha: 0.75)
              : const Color(0xFFFFF59D).withValues(alpha: 0.8);
          canvas.drawCircle(Offset(fx, fy), 2.5, Paint()..color = petalColor);
          canvas.drawCircle(Offset(fx, fy), 1.0, Paint()..color = const Color(0xFFFFB300));
        }
      }
    }
  }

  @override
  bool shouldRepaint(covariant _MeadowBoardPainter oldDelegate) => oldDelegate.grid != grid;
}
