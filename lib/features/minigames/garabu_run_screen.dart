import 'dart:async';
import 'dart:math';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/l10n/app_strings.dart';
import '../../core/services/audio_service.dart';
import '../../core/services/offline_sync_service.dart';
import '../../core/theme/garabu_theme.dart';
import '../canvas/presentation/widgets/eye_widget.dart';
import '../lobby/domain/couple_model.dart';
import '../pet/domain/pet_model.dart';
import 'widgets/garabu_minigame_widgets.dart';

enum _RunObstacleKind { cactus, rock, fence, bird }

class _RunnerItem {
  double x; // 0..1.25
  final double yOffset; // px sobre el suelo
  final bool isObstacle;
  final _RunObstacleKind? obstacleKind;
  final double width;
  final double height;
  final String? fruitKey;
  final bool isHeart;
  bool collected = false;

  _RunnerItem({
    required this.x,
    required this.yOffset,
    required this.isObstacle,
    this.obstacleKind,
    this.width = 36,
    this.height = 42,
    this.fruitKey,
    this.isHeart = false,
  });
}

class _DustParticle {
  double x;
  double y;
  double vx;
  double vy;
  double r;
  double life = 1.0;

  _DustParticle({
    required this.x,
    required this.y,
    required this.vx,
    required this.vy,
    required this.r,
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
  Timer? _swipeDuckTimer;
  static const int _maxLives = 3;
  int _lives = _maxLives;
  int _invulnTicks = 0;
  bool _gameOver = false;
  int _score = 0;
  int _ticks = 0;
  double _scroll = 0.0;

  double _petJumpY = 0.0; // px sobre el suelo
  double _vy = 0.0;
  int _jumpsUsed = 0;
  bool _isDuckButtonHeld = false;
  bool _isSwipeDucking = false;

  bool get _isDucking => (_isDuckButtonHeld || _isSwipeDucking) && _petJumpY <= 2.0;

  final List<_RunnerItem> _items = [];
  final List<_DustParticle> _dust = [];
  int _nextSpawnTicks = 50;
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
    _loop?.cancel();
    _swipeDuckTimer?.cancel();
    _music.dispose();
    super.dispose();
  }

  void _reset() {
    _loop?.cancel();
    _swipeDuckTimer?.cancel();
    _music.resetToInitial();
    setState(() {
      _lives = _maxLives;
      _invulnTicks = 0;
      _gameOver = false;
      _score = 0;
      _ticks = 0;
      _scroll = 0.0;
      _petJumpY = 0.0;
      _vy = 0.0;
      _jumpsUsed = 0;
      _isDuckButtonHeld = false;
      _isSwipeDucking = false;
      _items.clear();
      _dust.clear();
      _nextSpawnTicks = 48;
    });
    _loop = Timer.periodic(const Duration(milliseconds: 16), (_) => _tick());
  }

  void _jump() {
    if (_gameOver || _jumpsUsed >= 2) return;
    _isSwipeDucking = false;
    _swipeDuckTimer?.cancel();
    ref.read(audioServiceProvider).playJump();
    _spawnDustBurst(count: 4, isJump: true);
    setState(() {
      _vy = _jumpsUsed == 0 ? 15.2 : 12.6;
      _jumpsUsed++;
    });
  }

  void _triggerSwipeDuck() {
    if (_gameOver) return;
    ref.read(audioServiceProvider).playWhoosh();
    if (_petJumpY > 4.0) {
      // Caída rápida si desliza abajo en el aire
      _vy = min(_vy, -14.0);
    }
    _swipeDuckTimer?.cancel();
    setState(() => _isSwipeDucking = true);
    _swipeDuckTimer = Timer(const Duration(milliseconds: 620), () {
      if (mounted) setState(() => _isSwipeDucking = false);
    });
  }

  void _spawnDustBurst({int count = 3, bool isJump = false}) {
    for (int i = 0; i < count; i++) {
      _dust.add(
        _DustParticle(
          x: 0.17 + (_random.nextDouble() - 0.5) * 0.04,
          y: 4 + _random.nextDouble() * 6,
          vx: -0.005 - _random.nextDouble() * 0.006,
          vy: isJump ? (1.2 + _random.nextDouble() * 1.8) : (0.5 + _random.nextDouble() * 0.8),
          r: 4.5 + _random.nextDouble() * 3.5,
        ),
      );
    }
  }

  void _spawnWave() {
    final speedFactor = (_ticks / 1200.0).clamp(0.0, 1.0);
    final roll = _random.nextDouble();

    // Ocasionalmente aparece un corazón flotando si le faltan vidas
    if (_lives < _maxLives && _random.nextDouble() < 0.16) {
      _items.add(
        _RunnerItem(
          x: 1.16,
          yOffset: 78,
          isObstacle: false,
          isHeart: true,
        ),
      );
      return;
    }

    // A partir de 150 ticks aparecen pájaros aéreos para agacharse
    if (_ticks > 150 && roll < (0.28 + speedFactor * 0.12)) {
      final flyHeight = _random.nextDouble() < 0.72 ? 44.0 : 84.0;
      _items.add(
        _RunnerItem(
          x: 1.18,
          yOffset: flyHeight,
          isObstacle: true,
          obstacleKind: _RunObstacleKind.bird,
          width: 46,
          height: 30,
        ),
      );
      // Fruta bajita debajo del pájaro para premiar agacharse
      if (flyHeight <= 52 && _random.nextDouble() < 0.75) {
        _items.add(
          _RunnerItem(
            x: 1.18,
            yOffset: 6,
            isObstacle: false,
            fruitKey: kRequiredFruitGameKeys[_random.nextInt(kRequiredFruitGameKeys.length)],
          ),
        );
      }
      return;
    }

    if (roll < 0.78) {
      // Obstáculo de suelo variado
      final groundKinds = [
        _RunObstacleKind.cactus,
        _RunObstacleKind.rock,
        _RunObstacleKind.fence,
      ];
      final kind = groundKinds[_random.nextInt(groundKinds.length)];
      final h = kind == _RunObstacleKind.rock
          ? 34.0
          : (kind == _RunObstacleKind.fence ? 44.0 : 48.0 + _random.nextDouble() * 14.0);
      final w = kind == _RunObstacleKind.rock ? 44.0 : 34.0;

      _items.add(
        _RunnerItem(
          x: 1.16,
          yOffset: 0,
          isObstacle: true,
          obstacleKind: kind,
          width: w,
          height: h,
        ),
      );
      // Fruta flotando sobre el obstáculo para invitar al salto
      if (_random.nextDouble() < 0.65) {
        _items.add(
          _RunnerItem(
            x: 1.16,
            yOffset: h + 46,
            isObstacle: false,
            fruitKey: kRequiredFruitGameKeys[_random.nextInt(kRequiredFruitGameKeys.length)],
          ),
        );
      }
    } else {
      // Arco de 3 frutas en el cielo
      final fk = kRequiredFruitGameKeys[_random.nextInt(kRequiredFruitGameKeys.length)];
      for (int i = 0; i < 3; i++) {
        _items.add(
          _RunnerItem(
            x: 1.12 + i * 0.10,
            yOffset: i == 1 ? 105 : 72,
            isObstacle: false,
            fruitKey: fk,
          ),
        );
      }
    }
  }

  void _checkChaosEscalation() {
    final s = ref.read(appStringsProvider);
    if (_score >= 2000) {
      _music.setChaosLevel(4, label: s.tr('2,000 pts · Velocidad Luz', '2,000 pts · Light Speed'));
    } else if (_score >= 1300) {
      _music.setChaosLevel(3, label: s.tr('1,300 pts · Extremo', '1,300 pts · Extreme'));
    } else if (_score >= 750) {
      _music.setChaosLevel(2, label: s.tr('750 pts · Turbo', '750 pts · Turbo'));
    } else if (_score >= 350) {
      _music.setChaosLevel(1, label: s.tr('350 pts · Sprint', '350 pts · Sprint'));
    }
  }

  void _tick() {
    if (!mounted || _gameOver) return;
    _ticks++;

    if (_ticks % 12 == 0) {
      _score++;
      _checkChaosEscalation();
    }

    final wasAirborne = _petJumpY > 0.0;
    // Gravedad más rápida si se mantiene agachar en el aire
    final gravity = _isDuckButtonHeld ? 1.45 : 0.84;
    _vy -= gravity;
    _petJumpY += _vy;
    if (_petJumpY <= 0.0) {
      _petJumpY = 0.0;
      _vy = 0.0;
      _jumpsUsed = 0;
      if (wasAirborne) {
        _spawnDustBurst(count: 4);
      }
    }

    // Polvito al correr o deslizarse agachado
    if (_petJumpY == 0 && _ticks % (_isDucking ? 5 : 10) == 0) {
      _spawnDustBurst(count: 1);
    }

    final chaos = _music.chaosLevel;
    final speed = (0.011 + (_ticks * 0.0000038) + chaos * 0.0016).clamp(0.011, 0.0265);
    _scroll += speed * 430;

    _nextSpawnTicks--;
    if (_nextSpawnTicks <= 0) {
      _spawnWave();
      final minGap = max(25, 60 - (_ticks ~/ 140) - chaos * 4);
      _nextSpawnTicks = minGap + _random.nextInt(24);
    }

    const petX = 0.20;
    final petHeight = _isDucking ? 34.0 : 62.0;
    final petBottom = _petJumpY;
    final petTop = _petJumpY + petHeight;
    bool hit = false;

    if (_invulnTicks > 0) _invulnTicks--;

    for (final it in _items) {
      final itemSpeed = it.obstacleKind == _RunObstacleKind.bird ? speed * 1.14 : speed;
      it.x -= itemSpeed;

      final dx = (it.x - petX).abs();
      if (it.isObstacle) {
        if (_invulnTicks == 0) {
          final hitHalfX = it.obstacleKind == _RunObstacleKind.bird ? 0.056 : 0.048;
          if (dx < hitHalfX) {
            final obsBottom = it.yOffset + 4;
            final obsTop = it.yOffset + it.height - 5;
            if (petTop > obsBottom && petBottom < obsTop) {
              hit = true;
            }
          }
        }
      } else if (!it.collected) {
        if (dx < 0.075 &&
            petTop > it.yOffset - 8 &&
            petBottom < it.yOffset + 38) {
          it.collected = true;
          if (it.isHeart) {
            _lives = min(_maxLives, _lives + 1);
            ref.read(audioServiceProvider).playPowerUp();
          } else {
            _score += 15;
            _checkChaosEscalation();
            ref.read(audioServiceProvider).playCoin();
          }
        }
      }
    }

    for (final d in _dust) {
      d.x += d.vx;
      d.y += d.vy;
      d.r += 0.14;
      d.life -= 0.055;
    }
    _dust.removeWhere((d) => d.life <= 0);
    _items.removeWhere((it) => it.x < -0.22 || it.collected);

    if (hit) {
      _lives--;
      if (_lives <= 0) {
        _endGame();
        return;
      } else {
        _invulnTicks = 75; // ~1.2s de inmunidad al golpe
        ref.read(audioServiceProvider).playBomb();
      }
    }

    setState(() {});
  }

  void _endGame() {
    if (_gameOver) return;
    _gameOver = true;
    _loop?.cancel();
    _swipeDuckTimer?.cancel();
    ref.read(audioServiceProvider).playBomb();
    setState(() {});
    finishSoloMinigame(
      context: context,
      ref: ref,
      pet: widget.pet,
      couple: widget.couple,
      gameKey: 'garabu_run',
      score: _score,
      coins: max(8, (_score / 4).round()),
      exp: 35,
      onReplay: _reset,
    );
  }

  @override
  Widget build(BuildContext context) {
    // Ciclo climático lento y suave (0..5): Día -> Atardecer -> Noche estrellada -> Tormenta/Lluvia -> Amanecer
    final weatherPhase = ((_scroll / 3400.0) % 5.0);
    Color skyTop;
    Color skyBottom;
    if (weatherPhase < 1.0) {
      final t = weatherPhase;
      skyTop = Color.lerp(const Color(0xFFCCE8FF), const Color(0xFFFFCC80), t * 0.65)!;
      skyBottom = Color.lerp(const Color(0xFFFFFDF8), const Color(0xFFFFE0B2), t * 0.65)!;
    } else if (weatherPhase < 2.0) {
      final t = weatherPhase - 1.0;
      skyTop = Color.lerp(const Color(0xFFFFB74D), const Color(0xFF1A237E), t)!;
      skyBottom = Color.lerp(const Color(0xFFFFAB91), const Color(0xFF283593), t)!;
    } else if (weatherPhase < 3.0) {
      final t = weatherPhase - 2.0;
      skyTop = Color.lerp(const Color(0xFF1A237E), const Color(0xFF263238), t * 0.7)!;
      skyBottom = Color.lerp(const Color(0xFF283593), const Color(0xFF455A64), t * 0.7)!;
    } else if (weatherPhase < 4.0) {
      final t = weatherPhase - 3.0;
      skyTop = Color.lerp(const Color(0xFF37474F), const Color(0xFF5C6BC0), t)!;
      skyBottom = Color.lerp(const Color(0xFF607D8B), const Color(0xFFF8BBD0), t)!;
    } else {
      final t = weatherPhase - 4.0;
      skyTop = Color.lerp(const Color(0xFF5C6BC0), const Color(0xFFCCE8FF), t)!;
      skyBottom = Color.lerp(const Color(0xFFF8BBD0), const Color(0xFFFFFDF8), t)!;
    }

    return Scaffold(
      backgroundColor: skyBottom,
      body: Container(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [skyTop, skyBottom],
          ),
        ),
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
                centerPill: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.92),
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(color: GarabuTheme.warmSand),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: List.generate(_maxLives, (i) {
                      final alive = i < _lives;
                      return Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 2),
                        child: Icon(
                          alive ? Icons.favorite_rounded : Icons.favorite_border_rounded,
                          size: 18,
                          color: alive ? const Color(0xFFE91E63) : GarabuTheme.warmSand,
                        ),
                      );
                    }),
                  ),
                ),
              ),
              Expanded(
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTapDown: (_) => _jump(),
                  onVerticalDragUpdate: (details) {
                    if (details.delta.dy > 8) {
                      _triggerSwipeDuck();
                    } else if (details.delta.dy < -8) {
                      _jump();
                    }
                  },
                  child: LayoutBuilder(
                    builder: (context, c) {
                      final w = c.maxWidth;
                      const groundBottom = 112.0;
                      final runBob = (_petJumpY == 0 && !_isDucking) ? sin(_ticks * 0.48) * 3.0 : 0.0;

                      return Stack(
                        clipBehavior: Clip.hardEdge,
                        children: [
                          // Paisaje parallax a mano alzada con día, noche, lluvia, tormenta y amanecer
                          Positioned.fill(
                            child: CustomPaint(
                              painter: _RunSceneryPainter(
                                scroll: _scroll,
                                groundBottom: groundBottom,
                                weatherPhase: weatherPhase,
                                ticks: _ticks,
                              ),
                            ),
                          ),

                          // Partículas de polvo al correr / saltar / agacharse
                          for (final d in _dust)
                            Positioned(
                              left: d.x * w - d.r,
                              bottom: groundBottom + d.y,
                              child: Opacity(
                                opacity: (d.life * 0.55).clamp(0.0, 1.0),
                                child: Container(
                                  width: d.r * 2,
                                  height: d.r * 2,
                                  decoration: const BoxDecoration(
                                    color: GarabuTheme.warmSand,
                                    shape: BoxShape.circle,
                                  ),
                                ),
                              ),
                            ),

                          // Obstáculos estilo boceto y frutas dibujadas
                          for (final it in _items)
                            Positioned(
                              left: it.x * w - (it.isObstacle ? it.width / 2 : 18),
                              bottom: groundBottom + it.yOffset,
                              child: it.isObstacle
                                  ? SizedBox(
                                      width: it.width,
                                      height: it.height,
                                      child: CustomPaint(
                                        painter: _SketchRunObstaclePainter(
                                          kind: it.obstacleKind ?? _RunObstacleKind.cactus,
                                          ticks: _ticks,
                                        ),
                                      ),
                                    )
                                  : it.isHeart
                                      ? Container(
                                          width: 36,
                                          height: 36,
                                          decoration: BoxDecoration(
                                            color: const Color(0xFFFFEBEE),
                                            shape: BoxShape.circle,
                                            border: Border.all(
                                              color: const Color(0xFFE91E63),
                                              width: 2,
                                            ),
                                          ),
                                          child: const Icon(
                                            Icons.favorite_rounded,
                                            color: Color(0xFFE91E63),
                                            size: 20,
                                          ),
                                        )
                                      : GarabuFruitSprite(
                                          fruitKey: it.fruitKey ?? 'manzana',
                                          decodedFruits: _fruits,
                                          pet: widget.pet,
                                          size: 36,
                                        ),
                            ),

                          // Garabu corriendo, saltando o agachándose (parpadea brevemente al recibir daño)
                          Positioned(
                            left: 0.20 * w - 34,
                            bottom: groundBottom + _petJumpY + runBob,
                            child: Opacity(
                              opacity: (_invulnTicks > 0 && (_invulnTicks ~/ 5).isEven) ? 0.35 : 1.0,
                              child: AnimatedScale(
                                scale: 1.0,
                                duration: const Duration(milliseconds: 90),
                                child: Transform(
                                  alignment: Alignment.bottomCenter,
                                  transform: Matrix4.diagonal3Values(
                                    _isDucking ? 1.24 : 1.0,
                                    _isDucking ? 0.56 : 1.0,
                                    1.0,
                                  ),
                                  child: GarabuPetAvatar(
                                    pet: widget.pet,
                                    size: 68,
                                    emotion: (_gameOver || _invulnTicks > 40)
                                        ? PetEmotion.sad
                                        : PetEmotion.happy,
                                    mouthOpen: _petJumpY > 18 || _isDucking,
                                    eyesOpen: !_gameOver,
                                  ),
                                ),
                              ),
                            ),
                          ),

                          // Botones minimalistas táctiles abajo: Agachar (↓) y Saltar (↑)
                          Positioned(
                            left: 20,
                            bottom: 20,
                            child: Listener(
                              onPointerDown: (_) {
                                if (_petJumpY > 4.0) {
                                  _vy = min(_vy, -14.0);
                                }
                                setState(() => _isDuckButtonHeld = true);
                              },
                              onPointerUp: (_) => setState(() => _isDuckButtonHeld = false),
                              onPointerCancel: (_) => setState(() => _isDuckButtonHeld = false),
                              child: AnimatedContainer(
                                duration: const Duration(milliseconds: 90),
                                width: 62,
                                height: 62,
                                decoration: BoxDecoration(
                                  color: _isDucking
                                      ? GarabuTheme.primaryBrown
                                      : Colors.white.withValues(alpha: 0.92),
                                  shape: BoxShape.circle,
                                  border: Border.all(color: GarabuTheme.primaryBrown, width: 2),
                                  boxShadow: [
                                    BoxShadow(
                                      color: Colors.black.withValues(alpha: 0.1),
                                      blurRadius: 8,
                                      offset: const Offset(0, 3),
                                    ),
                                  ],
                                ),
                                child: Icon(
                                  Icons.keyboard_arrow_down_rounded,
                                  size: 34,
                                  color: _isDucking ? Colors.white : GarabuTheme.primaryBrown,
                                ),
                              ),
                            ),
                          ),
                          Positioned(
                            right: 20,
                            bottom: 20,
                            child: Listener(
                              onPointerDown: (_) => _jump(),
                              child: Container(
                                width: 62,
                                height: 62,
                                decoration: BoxDecoration(
                                  color: Colors.white.withValues(alpha: 0.92),
                                  shape: BoxShape.circle,
                                  border: Border.all(color: GarabuTheme.primaryBrown, width: 2),
                                  boxShadow: [
                                    BoxShadow(
                                      color: Colors.black.withValues(alpha: 0.1),
                                      blurRadius: 8,
                                      offset: const Offset(0, 3),
                                    ),
                                  ],
                                ),
                                child: const Icon(
                                  Icons.keyboard_arrow_up_rounded,
                                  size: 34,
                                  color: GarabuTheme.primaryBrown,
                                ),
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

class _SketchRunObstaclePainter extends CustomPainter {
  final _RunObstacleKind kind;
  final int ticks;

  _SketchRunObstaclePainter({required this.kind, required this.ticks});

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final ink = Paint()
      ..color = GarabuTheme.deepEspresso
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.0
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    switch (kind) {
      case _RunObstacleKind.cactus:
        final fill = Paint()..color = const Color(0xFF81C784);
        final trunk = RRect.fromRectAndRadius(
          Rect.fromLTWH(w * 0.34, 4, w * 0.32, h - 4),
          const Radius.circular(8),
        );
        final leftArm = RRect.fromRectAndRadius(
          Rect.fromLTWH(2, h * 0.32, w * 0.35, h * 0.22),
          const Radius.circular(6),
        );
        final rightArm = RRect.fromRectAndRadius(
          Rect.fromLTWH(w * 0.62, h * 0.22, w * 0.35, h * 0.22),
          const Radius.circular(6),
        );
        canvas.drawRRect(leftArm, fill);
        canvas.drawRRect(rightArm, fill);
        canvas.drawRRect(trunk, fill);
        canvas.drawRRect(leftArm, ink);
        canvas.drawRRect(rightArm, ink);
        canvas.drawRRect(trunk, ink);
        // Espinitas de garabato
        canvas.drawLine(Offset(w * 0.5, 4), Offset(w * 0.5, 0), ink..strokeWidth = 1.4);
        canvas.drawLine(Offset(w * 0.34, h * 0.2), Offset(w * 0.26, h * 0.16), ink);
        canvas.drawLine(Offset(w * 0.66, h * 0.55), Offset(w * 0.74, h * 0.52), ink);
        break;

      case _RunObstacleKind.rock:
        final rock = Path()
          ..moveTo(4, h)
          ..lineTo(8, h * 0.42)
          ..lineTo(w * 0.35, h * 0.14)
          ..lineTo(w * 0.72, h * 0.22)
          ..lineTo(w - 4, h * 0.56)
          ..lineTo(w - 2, h)
          ..close();
        canvas.drawPath(rock, Paint()..color = const Color(0xFFBCAAA4));
        canvas.drawPath(rock, ink);
        // Rayitas de textura
        canvas.drawLine(Offset(w * 0.28, h * 0.52), Offset(w * 0.46, h * 0.44), ink..strokeWidth = 1.3);
        canvas.drawLine(Offset(w * 0.56, h * 0.68), Offset(w * 0.74, h * 0.64), ink);
        break;

      case _RunObstacleKind.fence:
        final wood = Paint()..color = const Color(0xFFD7A86E);
        final post1 = RRect.fromRectAndRadius(Rect.fromLTWH(4, 4, 10, h - 4), const Radius.circular(3));
        final post2 = RRect.fromRectAndRadius(Rect.fromLTWH(w - 14, 4, 10, h - 4), const Radius.circular(3));
        final bar1 = Rect.fromLTWH(2, h * 0.30, w - 4, 7);
        final bar2 = Rect.fromLTWH(2, h * 0.64, w - 4, 7);
        canvas.drawRRect(post1, wood);
        canvas.drawRRect(post2, wood);
        canvas.drawRect(bar1, wood);
        canvas.drawRect(bar2, wood);
        canvas.drawRRect(post1, ink);
        canvas.drawRRect(post2, ink);
        canvas.drawRect(bar1, ink);
        canvas.drawRect(bar2, ink);
        break;

      case _RunObstacleKind.bird:
        final wingY = sin(ticks * 0.38) * 9.0;
        // Cuerpo de pájaro garabato volando hacia la izquierda
        final body = Rect.fromCenter(center: Offset(w * 0.48, h * 0.56), width: w * 0.58, height: h * 0.52);
        canvas.drawOval(body, Paint()..color = const Color(0xFF5C6BC0));
        canvas.drawOval(body, ink);
        // Pico naranja apuntando a la izquierda
        final beak = Path()
          ..moveTo(w * 0.20, h * 0.52)
          ..lineTo(2, h * 0.58)
          ..lineTo(w * 0.22, h * 0.68)
          ..close();
        canvas.drawPath(beak, Paint()..color = const Color(0xFFFFA726));
        canvas.drawPath(beak, ink..strokeWidth = 1.6);
        // Ojito
        canvas.drawCircle(Offset(w * 0.34, h * 0.48), 2.8, Paint()..color = Colors.white);
        canvas.drawCircle(Offset(w * 0.33, h * 0.48), 1.4, Paint()..color = GarabuTheme.deepEspresso);
        // Ala batiendo
        final wing = Path()
          ..moveTo(w * 0.42, h * 0.50)
          ..quadraticBezierTo(w * 0.60, h * 0.18 + wingY, w * 0.86, h * 0.38 + wingY);
        canvas.drawPath(wing, ink..strokeWidth = 2.4);
        break;
    }
  }

  @override
  bool shouldRepaint(covariant _SketchRunObstaclePainter oldDelegate) =>
      oldDelegate.kind != kind || (kind == _RunObstacleKind.bird && oldDelegate.ticks != ticks);
}

class _RunSceneryPainter extends CustomPainter {
  final double scroll;
  final double groundBottom;
  final double weatherPhase; // 0..5: Día -> Atardecer -> Noche -> Tormenta -> Amanecer
  final int ticks;

  _RunSceneryPainter({
    required this.scroll,
    required this.groundBottom,
    required this.weatherPhase,
    required this.ticks,
  });

  Path _fluffyCloud(double cx, double cy, double scale) {
    final w = 66.0 * scale;
    final h = 26.0 * scale;
    final l = cx - w / 2;
    final b = cy + h * 0.35;
    return Path()
      ..moveTo(l + w * 0.16, b)
      ..cubicTo(l - w * 0.02, b, l - w * 0.02, b - h * 0.55, l + w * 0.18, b - h * 0.52)
      ..cubicTo(l + w * 0.20, b - h * 0.96, l + w * 0.45, b - h * 1.06, l + w * 0.54, b - h * 0.78)
      ..cubicTo(l + w * 0.66, b - h * 1.00, l + w * 0.88, b - h * 0.84, l + w * 0.85, b - h * 0.50)
      ..cubicTo(l + w * 1.02, b - h * 0.48, l + w * 1.02, b, l + w * 0.84, b)
      ..close();
  }

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final groundY = h - groundBottom;

    // Intensidad nocturna y de lluvia/tormenta (transiciones suaves)
    double nightAlpha = 0.0;
    if (weatherPhase >= 1.2 && weatherPhase < 2.0) {
      nightAlpha = (weatherPhase - 1.2) / 0.8;
    } else if (weatherPhase >= 2.0 && weatherPhase < 3.4) {
      nightAlpha = 1.0;
    } else if (weatherPhase >= 3.4 && weatherPhase < 4.2) {
      nightAlpha = 1.0 - (weatherPhase - 3.4) / 0.8;
    }
    nightAlpha = nightAlpha.clamp(0.0, 1.0);

    double rainAlpha = 0.0;
    if (weatherPhase >= 2.6 && weatherPhase < 3.0) {
      rainAlpha = (weatherPhase - 2.6) / 0.4;
    } else if (weatherPhase >= 3.0 && weatherPhase < 3.7) {
      rainAlpha = 1.0;
    } else if (weatherPhase >= 3.7 && weatherPhase < 4.1) {
      rainAlpha = 1.0 - (weatherPhase - 3.7) / 0.4;
    }
    rainAlpha = rainAlpha.clamp(0.0, 1.0);

    // Relámpago sutil en tormenta
    if (rainAlpha > 0.75 && (ticks % 190 == 0 || ticks % 190 == 3)) {
      canvas.drawRect(
        Rect.fromLTWH(0, 0, w, groundY),
        Paint()..color = Colors.white.withValues(alpha: 0.24),
      );
    }

    // Estrellas de noche (cuando no está tapado por lluvia intensa)
    final starVis = (nightAlpha * (1.0 - rainAlpha * 0.7)).clamp(0.0, 1.0);
    if (starVis > 0.05) {
      for (int i = 0; i < 22; i++) {
        final sx = (i * 67.3 + scroll * 0.02) % w;
        final sy = 18.0 + ((i * 41.7) % (groundY * 0.55));
        final tw = 0.55 + 0.45 * sin(ticks * 0.08 + i);
        canvas.drawCircle(
          Offset(sx, sy),
          i % 3 == 0 ? 1.9 : 1.2,
          Paint()..color = Colors.white.withValues(alpha: starVis * tw * 0.9),
        );
      }
    }

    // Líneas de libreta suaves
    final linePaint = Paint()
      ..color = Color.lerp(GarabuTheme.warmSand, Colors.white, nightAlpha)!
          .withValues(alpha: 0.13)
      ..strokeWidth = 1;
    for (double y = 24; y < groundY; y += 26) {
      canvas.drawLine(Offset(0, y), Offset(w, y), linePaint);
    }

    // Sol bajando suavemente en el horizonte
    final sunAlpha = (1.0 - nightAlpha * 1.25).clamp(0.0, 1.0);
    if (sunAlpha > 0.02) {
      final sunY = weatherPhase < 2.0
          ? 46.0 + (weatherPhase / 2.0) * (groundY * 0.42)
          : 46.0 + ((5.0 - weatherPhase).clamp(0.0, 1.0)) * (groundY * 0.34);
      final sunC = Offset(w * 0.82, sunY);
      canvas.drawCircle(
        sunC,
        20,
        Paint()..color = const Color(0xFFFFD54F).withValues(alpha: 0.88 * sunAlpha),
      );
      canvas.drawCircle(
        sunC,
        20,
        Paint()
          ..color = const Color(0xFFFB8C00).withValues(alpha: 0.65 * sunAlpha)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.6,
      );
    }

    // Luna creciente de noche
    if (starVis > 0.08) {
      final moonC = Offset(w * 0.80, 56.0);
      final moon = Path.combine(
        PathOperation.difference,
        Path()..addOval(Rect.fromCircle(center: moonC, radius: 18)),
        Path()..addOval(Rect.fromCircle(center: Offset(moonC.dx + 7, moonC.dy - 4), radius: 15)),
      );
      canvas.drawPath(moon, Paint()..color = const Color(0xFFFFF9C4).withValues(alpha: starVis * 0.92));
    }

    // Nubes reales parallax (se tornan grises con la lluvia/tormenta)
    final cloudBaseColor = Color.lerp(
      Color.lerp(Colors.white, const Color(0xFF7986CB), nightAlpha * 0.45)!,
      const Color(0xFF607D8B),
      rainAlpha * 0.8,
    )!;
    final cloudFill = Paint()..color = cloudBaseColor.withValues(alpha: 0.9);
    final cloudInk = Paint()
      ..color = GarabuTheme.primaryBrown.withValues(alpha: 0.32)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.4;
    for (int i = 0; i < 4; i++) {
      final cx = w - ((scroll * 0.18 + i * (w * 0.38)) % (w + 150)) + 75;
      final cy = 48.0 + (i % 2) * 36.0;
      final p = _fluffyCloud(cx, cy, 0.85 + (i % 2) * 0.22);
      canvas.drawPath(p, cloudFill);
      canvas.drawPath(p, cloudInk);
    }

    // Montañas lejanas de boceto
    final mtnPaint = Paint()
      ..color = Color.lerp(const Color(0xFFD7CCC8), const Color(0xFF3949AB), nightAlpha * 0.55)!
          .withValues(alpha: 0.52);
    final mtnStroke = Paint()
      ..color = GarabuTheme.primaryBrown.withValues(alpha: 0.25)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5;
    final mtn = Path()..moveTo(0, groundY);
    for (double x = 0; x <= w + 60; x += 60) {
      final wx = x + scroll * 0.16;
      final peak = ((wx / 90).floor().isEven ? 74.0 : 46.0) + sin(wx * 0.015) * 18;
      mtn.lineTo(x, groundY - peak);
    }
    mtn
      ..lineTo(w, groundY)
      ..close();
    canvas.drawPath(mtn, mtnPaint);
    canvas.drawPath(mtn, mtnStroke);

    // Pinitos de boceto en segundo plano
    final pinePaint = Paint()
      ..color = Color.lerp(const Color(0xFFA5D6A7), const Color(0xFF2E7D32), nightAlpha * 0.5)!
          .withValues(alpha: 0.72);
    final pineInk = Paint()
      ..color = const Color(0xFF4E6E46).withValues(alpha: 0.55)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.3;
    const pineStep = 110.0;
    final pOff = (scroll * 0.45) % pineStep;
    for (double x = -pOff; x < w + pineStep; x += pineStep) {
      final tree = Path()
        ..moveTo(x, groundY - 28)
        ..lineTo(x - 11, groundY - 4)
        ..lineTo(x + 11, groundY - 4)
        ..close();
      canvas.drawPath(tree, pinePaint);
      canvas.drawPath(tree, pineInk);
    }

    // Gotitas de lluvia diagonales en clima lluvioso/tormenta
    if (rainAlpha > 0.05) {
      final rainPaint = Paint()
        ..color = const Color(0xFFB3E5FC).withValues(alpha: rainAlpha * 0.65)
        ..strokeWidth = 1.4
        ..strokeCap = StrokeCap.round;
      for (int i = 0; i < 28; i++) {
        final rx = (i * 37.3 + w - (ticks * 5.2 % w)) % w;
        final ry = (i * 53.7 + ticks * 9.5) % groundY;
        canvas.drawLine(Offset(rx, ry), Offset(rx - 5, ry + 12), rainPaint);
      }
    }

    // Suelo de pradera + tierra
    canvas.drawRect(Rect.fromLTWH(0, groundY, w, groundBottom), Paint()..color = const Color(0xFFEFE4D4));
    canvas.drawRect(
      Rect.fromLTWH(0, groundY, w, 12),
      Paint()..color = Color.lerp(const Color(0xFFAED581), const Color(0xFF558B2F), nightAlpha * 0.45)!,
    );
    canvas.drawLine(
      Offset(0, groundY),
      Offset(w, groundY),
      Paint()
        ..color = GarabuTheme.deepEspresso
        ..strokeWidth = 2.2,
    );

    final grassInk = Paint()
      ..color = const Color(0xFF558B2F)
      ..strokeWidth = 1.5
      ..strokeCap = StrokeCap.round;
    final pebbleInk = Paint()..color = GarabuTheme.primaryBrown.withValues(alpha: 0.35);
    const step = 36.0;
    final offset = scroll % step;
    for (double x = -offset; x < w + step; x += step) {
      canvas.drawLine(Offset(x, groundY), Offset(x - 3, groundY - 6), grassInk);
      canvas.drawLine(Offset(x + 4, groundY), Offset(x + 7, groundY - 5), grassInk);
      canvas.drawCircle(Offset(x + 14, groundY + 24), 2.2, pebbleInk);
      canvas.drawCircle(Offset(x + 26, groundY + 42), 1.6, pebbleInk);
    }
  }

  @override
  bool shouldRepaint(covariant _RunSceneryPainter oldDelegate) =>
      oldDelegate.scroll != scroll ||
      oldDelegate.weatherPhase != weatherPhase ||
      oldDelegate.ticks != ticks;
}
