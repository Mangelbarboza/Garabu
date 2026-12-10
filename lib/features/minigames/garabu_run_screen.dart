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

class _RunnerItem {
  double x; // 0..1.2
  final double yOffset; // altura sobre el suelo (0 = suelo)
  final bool isObstacle;
  final double height;
  final String? fruitKey;
  bool collected = false;

  _RunnerItem({
    required this.x,
    required this.yOffset,
    required this.isObstacle,
    this.height = 42,
    this.fruitKey,
  });
}

class GarabuRunScreen extends ConsumerStatefulWidget {
  final PetModel pet;
  final CoupleModel? couple;

  const GarabuRunScreen({super.key, required this.pet, this.couple});

  @override
  ConsumerState<GarabuRunScreen> createState() => _GarabuRunScreenState();
}

class _GarabuRunScreenState extends ConsumerState<GarabuRunScreen> {
  final Random _random = Random();
  late final Map<String, Uint8List> _fruits;

  Timer? _loop;
  bool _gameOver = false;
  int _score = 0;
  int _ticks = 0;

  double _petJumpY = 0.0; // altura sobre el suelo en px
  double _vy = 0.0;
  int _jumpsUsed = 0;
  final List<_RunnerItem> _items = [];
  int _nextSpawnTicks = 55;

  @override
  void initState() {
    super.initState();
    _fruits = decodePetFruits(widget.pet);
    _reset();
  }

  @override
  void dispose() {
    _loop?.cancel();
    super.dispose();
  }

  void _reset() {
    _loop?.cancel();
    setState(() {
      _gameOver = false;
      _score = 0;
      _ticks = 0;
      _petJumpY = 0.0;
      _vy = 0.0;
      _jumpsUsed = 0;
      _items.clear();
      _nextSpawnTicks = 55;
    });
    _loop = Timer.periodic(const Duration(milliseconds: 16), (_) => _tick());
  }

  void _jump() {
    if (_gameOver || _jumpsUsed >= 2) return;
    ref.read(audioServiceProvider).playTap();
    setState(() {
      _vy = _jumpsUsed == 0 ? 14.5 : 12.2;
      _jumpsUsed++;
    });
  }

  void _tick() {
    if (!mounted || _gameOver) return;
    _ticks++;
    if (_ticks % 10 == 0) _score++;

    // Física de salto
    _petJumpY += _vy;
    _vy -= 0.78;
    if (_petJumpY <= 0) {
      _petJumpY = 0;
      _vy = 0;
      _jumpsUsed = 0;
    }

    final speed = (0.011 + (_ticks / 12000.0)).clamp(0.011, 0.024);

    _nextSpawnTicks--;
    if (_nextSpawnTicks <= 0) {
      final spawnFruit = _random.nextDouble() < 0.42;
      if (spawnFruit) {
        _items.add(
          _RunnerItem(
            x: 1.12,
            yOffset: 45 + _random.nextDouble() * 90,
            isObstacle: false,
            fruitKey: kRequiredFruitGameKeys[_random.nextInt(kRequiredFruitGameKeys.length)],
          ),
        );
        _nextSpawnTicks = 28 + _random.nextInt(25);
      } else {
        _items.add(
          _RunnerItem(
            x: 1.12,
            yOffset: 0,
            isObstacle: true,
            height: 36 + _random.nextDouble() * 24,
          ),
        );
        _nextSpawnTicks = max(34, (64 - _ticks ~/ 220)) + _random.nextInt(32);
      }
    }

    const petX = 0.20;
    bool hit = false;

    for (final it in _items) {
      it.x -= speed;
      if (it.isObstacle) {
        if ((it.x - petX).abs() < 0.068 && _petJumpY < it.height - 6) {
          hit = true;
        }
      } else if (!it.collected) {
        if ((it.x - petX).abs() < 0.085 && (_petJumpY + 30 - it.yOffset).abs() < 38) {
          it.collected = true;
          _score += 15;
          ref.read(audioServiceProvider).playCoin();
        }
      }
    }

    _items.removeWhere((it) => it.x < -0.15 || it.collected);

    if (hit) {
      _endGame();
      return;
    }
    setState(() {});
  }

  void _endGame() {
    if (_gameOver) return;
    _gameOver = true;
    _loop?.cancel();
    ref.read(audioServiceProvider).playBomb();
    setState(() {});
    finishSoloMinigame(
      context: context,
      ref: ref,
      pet: widget.pet,
      couple: widget.couple,
      gameKey: 'garabu_run',
      score: _score,
      coins: max(8, (_score / 6).round()),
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
                  _loop?.cancel();
                  Navigator.of(context).pop();
                },
                score: _score,
                couple: widget.couple,
                gameKey: 'garabu_run',
              ),
              Expanded(
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTapDown: (_) => _jump(),
                  child: LayoutBuilder(
                    builder: (context, c) {
                      final w = c.maxWidth;
                      const groundBottom = 86.0;
                      final runBob = _petJumpY == 0 ? sin(_ticks * 0.45) * 3.0 : 0.0;

                      return Stack(
                        children: [
                          // Línea del suelo de libreta
                          Positioned(
                            left: 0,
                            right: 0,
                            bottom: groundBottom,
                            child: Container(
                              height: 3.5,
                              color: GarabuTheme.primaryBrown,
                            ),
                          ),

                          // Obstáculos (borradores/bloques) y frutas voladoras
                          for (final it in _items)
                            if (it.isObstacle)
                              Positioned(
                                left: it.x * w - 16,
                                bottom: groundBottom,
                                child: Container(
                                  width: 30,
                                  height: it.height,
                                  decoration: BoxDecoration(
                                    color: const Color(0xFF4E342E),
                                    borderRadius: const BorderRadius.vertical(top: Radius.circular(8)),
                                    border: Border.all(color: GarabuTheme.deepEspresso, width: 1.5),
                                  ),
                                  child: const Center(
                                    child: Icon(Icons.close_rounded, color: Colors.white54, size: 16),
                                  ),
                                ),
                              )
                            else
                              Positioned(
                                left: it.x * w - 19,
                                bottom: groundBottom + it.yOffset,
                                child: GarabuFruitSprite(
                                  fruitKey: it.fruitKey!,
                                  decodedFruits: _fruits,
                                  pet: widget.pet,
                                  size: 38,
                                ),
                              ),

                          // Garabu corriendo / saltando
                          Positioned(
                            left: 0.20 * w - 36,
                            bottom: groundBottom + _petJumpY + runBob,
                            child: Transform.rotate(
                              angle: _petJumpY > 4 ? -0.12 : 0.0,
                              child: GarabuPetAvatar(
                                pet: widget.pet,
                                size: 72,
                                emotion: _gameOver ? PetEmotion.sad : PetEmotion.happy,
                                mouthOpen: _petJumpY > 10,
                              ),
                            ),
                          ),
                        ],
                      );
                    },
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
