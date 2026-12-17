import 'dart:async';
import 'dart:math';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/services/audio_service.dart';
import '../../core/services/offline_sync_service.dart';
import '../../core/theme/garabu_theme.dart';
import '../canvas/presentation/widgets/eye_widget.dart';
import '../lobby/domain/couple_model.dart';
import '../pet/domain/pet_model.dart';
import 'widgets/garabu_minigame_widgets.dart';

enum _CloudKind { normal, moving, fragile, boost }

class _CloudPlatform {
  double x; // 0.12..0.88
  double y; // 0..1 (1 = fondo)
  final _CloudKind kind;
  double vx;
  bool broken = false;
  double breakFall = 0.0;
  final String? fruitKey;
  bool fruitCollected = false;
  final bool hasHeart;
  bool heartCollected = false;

  _CloudPlatform({
    required this.x,
    required this.y,
    this.kind = _CloudKind.normal,
    this.vx = 0.0,
    this.fruitKey,
    this.hasHeart = false,
  });
}

class _SkyHazard {
  double x; // 0.12..0.88
  double y; // 0..1
  double vx;
  final bool isSpaceMine;

  _SkyHazard({
    required this.x,
    required this.y,
    required this.vx,
    required this.isSpaceMine,
  });
}

class BrincaNubesScreen extends ConsumerStatefulWidget {
  final PetModel pet;
  final CoupleModel? couple;

  const BrincaNubesScreen({super.key, required this.pet, this.couple});

  @override
  ConsumerState<BrincaNubesScreen> createState() => _BrincaNubesScreenState();
}

class _BrincaNubesScreenState extends ConsumerState<BrincaNubesScreen> {
  final Random _random = Random();
  late final Map<String, Uint8List> _fruits;

  static const int _maxLives = 3;

  Timer? _loop;
  bool _gameOver = false;
  int _score = 0;
  int _lives = _maxLives;
  int _invulnerableTicks = 0;
  int _platformsSinceHeart = 0;
  double _altitudeMeters = 0.0;
  int _ticks = 0;

  double _petX = 0.5;
  double _petY = 0.72;
  double _vy = -0.022;
  final List<_CloudPlatform> _platforms = [];
  final List<_SkyHazard> _hazards = [];
  late final GameMusicHandle _music;

  @override
  void initState() {
    super.initState();
    _fruits = decodePetFruits(widget.pet);
    _music = GameMusicHandle.start(ref, GameMusicMode.clouds);
    _reset();
  }

  @override
  void dispose() {
    _loop?.cancel();
    _music.dispose();
    super.dispose();
  }

  void _reset() {
    _loop?.cancel();
    _music.resetToInitial();
    _platforms.clear();
    _hazards.clear();
    _altitudeMeters = 0.0;
    _ticks = 0;
    _invulnerableTicks = 0;
    _platformsSinceHeart = 0;

    // Empieza literalmente en el pasto (altura 0m) con impulso inicial hacia las primeras nubes
    _platforms.add(_CloudPlatform(x: 0.5, y: 0.88));
    double cursorY = 0.74;
    while (cursorY > -0.05) {
      _platforms.add(_makePlatform(cursorY));
      cursorY -= 0.125;
    }

    setState(() {
      _gameOver = false;
      _score = 0;
      _lives = _maxLives;
      _petX = 0.5;
      _petY = 0.84;
      _vy = -0.0245;
    });

    _loop = Timer.periodic(const Duration(milliseconds: 16), (_) => _tick());
  }

  _CloudPlatform _makePlatform(double y) {
    final chaos = _music.chaosLevel;
    final difficulty = (_altitudeMeters / 9500.0).clamp(0.0, 1.0);
    final r = _random.nextDouble();

    _CloudKind kind = _CloudKind.normal;
    double vx = 0.0;

    final fragileChance = _altitudeMeters < 200
        ? 0.08
        : (0.16 + difficulty * 0.22 + chaos * 0.04).clamp(0.08, 0.48);
    final movingChance = _altitudeMeters < 120
        ? 0.08
        : (0.14 + difficulty * 0.24 + chaos * 0.04).clamp(0.08, 0.48);
    const boostChance = 0.12;

    if (r < boostChance) {
      kind = _CloudKind.boost;
    } else if (r < boostChance + fragileChance) {
      kind = _CloudKind.fragile;
    } else if (r < boostChance + fragileChance + movingChance) {
      kind = _CloudKind.moving;
      final dir = _random.nextBool() ? 1.0 : -1.0;
      vx = dir * (0.0035 + difficulty * 0.0034) * (1.0 + chaos * 0.22);
    }

    _platformsSinceHeart++;
    // Corazones poco frecuentes (mínimo 22 plataformas entre cada uno y solo a partir de 250m)
    final canSpawnHeart = kind != _CloudKind.fragile &&
        _altitudeMeters >= 250 &&
        _platformsSinceHeart >= 22 &&
        _random.nextDouble() < 0.08;
    if (canSpawnHeart) {
      _platformsSinceHeart = 0;
    }

    final hasFruit = !canSpawnHeart && kind != _CloudKind.fragile && _random.nextDouble() < 0.26;

    return _CloudPlatform(
      x: 0.16 + _random.nextDouble() * 0.68,
      y: y,
      kind: kind,
      vx: vx,
      fruitKey: hasFruit
          ? kRequiredFruitGameKeys[_random.nextInt(kRequiredFruitGameKeys.length)]
          : null,
      hasHeart: canSpawnHeart,
    );
  }

  void _maybeSpawnHazard(double y) {
    if (_altitudeMeters < 260) return;
    final chaos = _music.chaosLevel;
    final maxHazards = 2 + chaos;
    if (_hazards.length >= maxHazards) return;
    final chance = (0.14 + (_altitudeMeters / 12000.0) * 0.22 + chaos * 0.03).clamp(0.14, 0.44);
    if (_random.nextDouble() < chance) {
      final dir = _random.nextBool() ? 1.0 : -1.0;
      _hazards.add(
        _SkyHazard(
          x: 0.18 + _random.nextDouble() * 0.64,
          y: y - 0.04,
          vx: dir * (0.0022 + _random.nextDouble() * 0.0024) * (1.0 + chaos * 0.20),
          isSpaceMine: _altitudeMeters >= 2400,
        ),
      );
    }
  }

  void _tick() {
    if (!mounted || _gameOver) return;
    _ticks++;
    if (_invulnerableTicks > 0) _invulnerableTicks--;

    _vy += 0.00086;
    _petY += _vy;

    // Movimiento horizontal de plataformas móviles y caída de nubes quebradas
    for (final p in _platforms) {
      if (p.kind == _CloudKind.moving) {
        p.x += p.vx;
        if (p.x < 0.14 || p.x > 0.86) {
          p.vx = -p.vx;
          p.x = p.x.clamp(0.14, 0.86);
        }
      }
      if (p.broken) {
        p.breakFall += 0.015;
        p.y += p.breakFall;
      }
    }

    // Movimiento de bombas / peligros
    for (final h in _hazards) {
      h.x += h.vx;
      if (h.x < 0.12 || h.x > 0.88) {
        h.vx = -h.vx;
        h.x = h.x.clamp(0.12, 0.88);
      }
    }

    // Rebote en el pasto inicial cuando aún estamos en el suelo (altitude < 40m)
    if (_vy > 0 && _altitudeMeters < 40 && _petY >= 0.88) {
      _petY = 0.88;
      _vy = -0.0235;
      ref.read(audioServiceProvider).playJump();
    }

    // Rebote en plataformas al caer
    if (_vy > 0) {
      for (final p in _platforms) {
        if (p.broken) continue;
        final hitX = (p.x - _petX).abs() < 0.125;
        final hitY = (_petY + 0.045 - p.y).abs() < 0.028;
        if (hitX && hitY) {
          if (p.kind == _CloudKind.fragile) {
            p.broken = true;
            _vy = -0.021;
            ref.read(audioServiceProvider).playCrack();
          } else if (p.kind == _CloudKind.boost) {
            _vy = -0.036;
            ref.read(audioServiceProvider).playPowerUp();
          } else {
            _vy = -0.0225;
            ref.read(audioServiceProvider).playJump();
          }
          break;
        }
      }
    }

    // Recoger frutas y corazones
    for (final p in _platforms) {
      if (p.broken) continue;
      if (p.fruitKey != null && !p.fruitCollected) {
        if ((p.x - _petX).abs() < 0.10 && (p.y - 0.055 - _petY).abs() < 0.065) {
          p.fruitCollected = true;
          _score += 20;
          ref.read(audioServiceProvider).playCoin();
        }
      }
      if (p.hasHeart && !p.heartCollected) {
        if ((p.x - _petX).abs() < 0.10 && (p.y - 0.055 - _petY).abs() < 0.065) {
          p.heartCollected = true;
          if (_lives < _maxLives) {
            _lives++;
            ref.read(audioServiceProvider).playPowerUp();
          } else {
            _score += 40;
            ref.read(audioServiceProvider).playCoin();
          }
        }
      }
    }

    // Colisión con bombas (solo si no está invulnerable ni saliendo disparado con resorte)
    if (_invulnerableTicks == 0 && _vy > -0.030) {
      for (int i = _hazards.length - 1; i >= 0; i--) {
        final hz = _hazards[i];
        final dist = sqrt(pow(hz.x - _petX, 2) + pow(hz.y - _petY, 2));
        if (dist < 0.068) {
          _hazards.removeAt(i);
          _lives--;
          ref.read(audioServiceProvider).playBomb();
          if (_lives <= 0) {
            _endGame();
            return;
          }
          _invulnerableTicks = 85;
          if (_vy > -0.012) {
            _vy = -0.018;
          }
          break;
        }
      }
    }

    // Cámara sube cuando Garabu supera la mitad superior
    if (_petY < 0.44) {
      final shift = 0.44 - _petY;
      _petY = 0.44;
      _altitudeMeters += shift * 195.0;
      _score += (shift * 38).round();
      if (_altitudeMeters >= 12000) {
        _music.setChaosLevel(4, label: '12,000 m');
      } else if (_altitudeMeters >= 9000) {
        _music.setChaosLevel(3, label: '9,000 m');
      } else if (_altitudeMeters >= 6000) {
        _music.setChaosLevel(2, label: '6,000 m');
      } else if (_altitudeMeters >= 3000) {
        _music.setChaosLevel(1, label: '3,000 m');
      }
      for (final p in _platforms) {
        p.y += shift;
      }
      for (final hz in _hazards) {
        hz.y += shift;
      }
    }

    // Eliminar plataformas/bombas fuera de pantalla y generar nuevas cada vez más exigentes
    _platforms.removeWhere((p) => p.y > 1.08);
    _hazards.removeWhere((hz) => hz.y > 1.08);

    final spacing = (0.125 + (_altitudeMeters / 12000.0) * 0.048 + _music.chaosLevel * 0.005).clamp(0.125, 0.192);
    double highestY = _platforms.isEmpty ? 0.8 : _platforms.map((e) => e.y).reduce(min);
    while (highestY > -0.05) {
      highestY -= spacing;
      final nextP = _makePlatform(highestY);
      _platforms.add(nextP);
      _maybeSpawnHazard(highestY);
    }

    if (_petY > 1.06) {
      _lives--;
      ref.read(audioServiceProvider).playBomb();
      if (_lives <= 0) {
        _endGame();
        return;
      }
      // Impulso de rescate hacia arriba si todavía le quedan vidas
      _petY = 0.90;
      _vy = -0.031;
      _invulnerableTicks = 90;
      _platforms.add(_CloudPlatform(x: _petX.clamp(0.18, 0.82), y: 0.93));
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
      gameKey: 'brinca_nubes',
      score: _score,
      coins: max(8, (_score / 5).round()),
      exp: 35,
      onReplay: _reset,
    );
  }

  Color _skyTopColor() {
    final m = _altitudeMeters;
    if (m < 850) {
      return Color.lerp(const Color(0xFFE3F2FD), const Color(0xFF90CAF9), m / 850)!;
    }
    if (m < 2100) {
      return Color.lerp(const Color(0xFF90CAF9), const Color(0xFF3949AB), (m - 850) / 1250)!;
    }
    if (m < 3500) {
      return Color.lerp(const Color(0xFF3949AB), const Color(0xFF1A1B3A), (m - 2100) / 1400)!;
    }
    return const Color(0xFF12132B);
  }

  Color _skyBottomColor() {
    final m = _altitudeMeters;
    if (m < 850) {
      return Color.lerp(const Color(0xFFFFFDF8), const Color(0xFFE1F5FE), m / 850)!;
    }
    if (m < 2100) {
      return Color.lerp(const Color(0xFFE1F5FE), const Color(0xFF7986CB), (m - 850) / 1250)!;
    }
    if (m < 3500) {
      return Color.lerp(const Color(0xFF7986CB), const Color(0xFF282A52), (m - 2100) / 1400)!;
    }
    return const Color(0xFF1E2042);
  }

  @override
  Widget build(BuildContext context) {
    final isDarkSky = _altitudeMeters > 1800;

    return Scaffold(
      backgroundColor: _skyBottomColor(),
      body: Container(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [_skyTopColor(), _skyBottomColor()],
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
                centerPill: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.92),
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: GarabuTheme.warmSand),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: List.generate(_maxLives, (i) {
                      return Icon(
                        i < _lives ? Icons.favorite_rounded : Icons.favorite_border_rounded,
                        size: 16,
                        color: i < _lives ? const Color(0xFFE91E63) : GarabuTheme.warmSand,
                      );
                    }),
                  ),
                ),
                couple: widget.couple,
                gameKey: 'brinca_nubes',
                extraRight: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.92),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: GarabuTheme.warmSand),
                  ),
                  child: Text(
                    '${_altitudeMeters.round()}m',
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.bold,
                      color: GarabuTheme.primaryBrown,
                    ),
                  ),
                ),
              ),
              Expanded(
                child: LayoutBuilder(
                  builder: (context, c) {
                    final w = c.maxWidth;
                    final h = c.maxHeight;
                    return Listener(
                      behavior: HitTestBehavior.opaque,
                      onPointerDown: (e) {
                        setState(() => _petX = (e.localPosition.dx / w).clamp(0.08, 0.92));
                      },
                      onPointerMove: (e) {
                        setState(() => _petX = (e.localPosition.dx / w).clamp(0.08, 0.92));
                      },
                      child: Stack(
                        clipBehavior: Clip.hardEdge,
                        children: [
                          // Fondo progresivo garabato: nubes -> pájaros -> aviones -> cohetes -> planetas
                          Positioned.fill(
                            child: CustomPaint(
                              painter: _SkyWorldPainter(
                                altitude: _altitudeMeters,
                                ticks: _ticks,
                              ),
                            ),
                          ),

                          // Plataformas estilo nube de garabato
                          for (final p in _platforms) ...[
                            Positioned(
                              left: p.x * w - 42,
                              top: p.y * h - 12,
                              child: Opacity(
                                opacity: p.broken ? 0.55 : 1.0,
                                child: SizedBox(
                                  width: 84,
                                  height: 26,
                                  child: CustomPaint(
                                    painter: _SketchCloudPlatformPainter(
                                      kind: p.kind,
                                      broken: p.broken,
                                      isDarkSky: isDarkSky,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                            if (!p.broken && p.fruitKey != null && !p.fruitCollected)
                              Positioned(
                                left: p.x * w - 16,
                                top: p.y * h - 44,
                                child: GarabuFruitSprite(
                                  fruitKey: p.fruitKey!,
                                  decodedFruits: _fruits,
                                  pet: widget.pet,
                                  size: 32,
                                ),
                              ),
                            if (!p.broken && p.hasHeart && !p.heartCollected)
                              Positioned(
                                left: p.x * w - 15,
                                top: p.y * h - 44 + sin(_ticks * 0.12) * 3.0,
                                child: Container(
                                  width: 30,
                                  height: 30,
                                  decoration: BoxDecoration(
                                    color: Colors.white.withValues(alpha: 0.95),
                                    shape: BoxShape.circle,
                                    border: Border.all(
                                      color: const Color(0xFFE91E63),
                                      width: 2,
                                    ),
                                    boxShadow: [
                                      BoxShadow(
                                        color: const Color(0xFFE91E63).withValues(alpha: 0.35),
                                        blurRadius: 8,
                                      ),
                                    ],
                                  ),
                                  child: const Icon(
                                    Icons.favorite_rounded,
                                    size: 18,
                                    color: Color(0xFFE91E63),
                                  ),
                                ),
                              ),
                          ],

                          // Bombas / minas garabato para esquivar
                          for (final hz in _hazards)
                            Positioned(
                              left: hz.x * w - 20,
                              top: hz.y * h - 20,
                              child: SizedBox(
                                width: 40,
                                height: 40,
                                child: CustomPaint(
                                  painter: _SketchBombPainter(
                                    isSpaceMine: hz.isSpaceMine,
                                    ticks: _ticks,
                                  ),
                                ),
                              ),
                            ),

                          // Mascota Garabu saltando con ojos proporcionales
                          Positioned(
                            left: _petX * w - 32,
                            top: _petY * h - 32,
                            child: Opacity(
                              opacity: _invulnerableTicks > 0 && (_invulnerableTicks ~/ 5).isEven
                                  ? 0.45
                                  : 1.0,
                              child: GarabuPetAvatar(
                                pet: widget.pet,
                                size: 64,
                                emotion: (_gameOver || _invulnerableTicks > 0)
                                    ? PetEmotion.sad
                                    : PetEmotion.happy,
                                mouthOpen: _vy < -0.025,
                                eyesOpen: !_gameOver,
                              ),
                            ),
                          ),
                        ],
                      ),
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SketchCloudPlatformPainter extends CustomPainter {
  final _CloudKind kind;
  final bool broken;
  final bool isDarkSky;

  _SketchCloudPlatformPainter({
    required this.kind,
    required this.broken,
    required this.isDarkSky,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;

    Color fillColor;
    Color strokeColor;
    switch (kind) {
      case _CloudKind.normal:
        fillColor = isDarkSky ? const Color(0xFFE8EAF6) : Colors.white;
        strokeColor = isDarkSky ? const Color(0xFF9FA8DA) : GarabuTheme.primaryBrown;
        break;
      case _CloudKind.moving:
        fillColor = const Color(0xFFE0F7FA);
        strokeColor = const Color(0xFF00838F);
        break;
      case _CloudKind.fragile:
        fillColor = const Color(0xFFFFF3E0);
        strokeColor = const Color(0xFF8D6E63);
        break;
      case _CloudKind.boost:
        fillColor = const Color(0xFFFFF8E1);
        strokeColor = const Color(0xFFFF8F00);
        break;
    }

    final fill = Paint()..color = fillColor;
    final ink = Paint()
      ..color = strokeColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.0
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    // Forma esponjosa de nube de garabato
    final cloud = Path()
      ..moveTo(14, h - 4)
      ..quadraticBezierTo(2, h - 4, 4, h * 0.52)
      ..quadraticBezierTo(6, 4, 24, 7)
      ..quadraticBezierTo(w * 0.42, -2, w * 0.60, 6)
      ..quadraticBezierTo(w - 6, 4, w - 4, h * 0.54)
      ..quadraticBezierTo(w - 2, h - 4, w - 14, h - 4)
      ..close();

    canvas.drawPath(cloud, fill);
    canvas.drawPath(cloud, ink);

    if (kind == _CloudKind.fragile) {
      // Grieta en zigzag en el medio
      final crack = Path()
        ..moveTo(w * 0.46, 4)
        ..lineTo(w * 0.52, h * 0.45)
        ..lineTo(w * 0.44, h * 0.68)
        ..lineTo(w * 0.52, h - 4);
      canvas.drawPath(crack, ink..strokeWidth = broken ? 2.4 : 1.5);
    } else if (kind == _CloudKind.moving) {
      // Flechitas sutiles izquierda/derecha
      final arrow = Paint()
        ..color = const Color(0xFF00838F)
        ..strokeWidth = 1.6
        ..strokeCap = StrokeCap.round;
      canvas.drawLine(Offset(w * 0.34, h * 0.58), Offset(w * 0.66, h * 0.58), arrow);
      canvas.drawLine(Offset(w * 0.34, h * 0.58), Offset(w * 0.40, h * 0.45), arrow);
      canvas.drawLine(Offset(w * 0.66, h * 0.58), Offset(w * 0.60, h * 0.45), arrow);
    } else if (kind == _CloudKind.boost) {
      // Resorte dorado dibujado arriba de la nube
      final spring = Paint()
        ..color = const Color(0xFFFF8F00)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.2
        ..strokeCap = StrokeCap.round;
      final sp = Path()
        ..moveTo(w * 0.38, 6)
        ..lineTo(w * 0.62, 2)
        ..lineTo(w * 0.38, -2)
        ..lineTo(w * 0.62, -5);
      canvas.drawPath(sp, spring);
    }
  }

  @override
  bool shouldRepaint(covariant _SketchCloudPlatformPainter oldDelegate) =>
      oldDelegate.kind != kind || oldDelegate.broken != broken || oldDelegate.isDarkSky != isDarkSky;
}

class _SketchBombPainter extends CustomPainter {
  final bool isSpaceMine;
  final int ticks;

  _SketchBombPainter({required this.isSpaceMine, required this.ticks});

  @override
  void paint(Canvas canvas, Size size) {
    final c = Offset(size.width / 2, size.height / 2 + 2);
    final r = size.width * 0.33;
    final ink = Paint()
      ..color = const Color(0xFF263238)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.0
      ..strokeCap = StrokeCap.round;

    // Picos si es mina espacial o sombra suave si es bomba
    if (isSpaceMine) {
      for (int i = 0; i < 8; i++) {
        final a = i * pi / 4 + ticks * 0.03;
        canvas.drawLine(
          Offset(c.dx + cos(a) * r, c.dy + sin(a) * r),
          Offset(c.dx + cos(a) * (r + 6), c.dy + sin(a) * (r + 6)),
          ink..color = const Color(0xFFFF5252),
        );
      }
    }

    canvas.drawCircle(c, r, Paint()..color = const Color(0xFF37474F));
    canvas.drawCircle(c, r, ink..color = const Color(0xFF1C262B));
    // Brillo garabato
    canvas.drawArc(
      Rect.fromCircle(center: c, radius: r * 0.65),
      -2.5,
      1.0,
      false,
      Paint()
        ..color = Colors.white.withValues(alpha: 0.7)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.0
        ..strokeCap = StrokeCap.round,
    );

    if (!isSpaceMine) {
      // Mecha con chispa animada
      final fuse = Path()
        ..moveTo(c.dx, c.dy - r)
        ..quadraticBezierTo(c.dx + 4, c.dy - r - 8, c.dx + 9, c.dy - r - 6);
      canvas.drawPath(fuse, ink..color = const Color(0xFF8D6E63));
      final sparkR = 3.0 + sin(ticks * 0.4) * 1.4;
      canvas.drawCircle(
        Offset(c.dx + 9, c.dy - r - 6),
        sparkR,
        Paint()..color = const Color(0xFFFFAB00),
      );
      canvas.drawCircle(
        Offset(c.dx + 9, c.dy - r - 6),
        sparkR * 0.5,
        Paint()..color = const Color(0xFFFF3D00),
      );
    } else {
      // Centro brillante de mina
      canvas.drawCircle(c, 4.0, Paint()..color = const Color(0xFFFF5252));
    }
  }

  @override
  bool shouldRepaint(covariant _SketchBombPainter oldDelegate) => oldDelegate.ticks != ticks;
}

class _SkyWorldPainter extends CustomPainter {
  final double altitude;
  final int ticks;

  _SkyWorldPainter({required this.altitude, required this.ticks});

  Path _fluffyCloud(double cx, double cy, double scale) {
    final w = 74.0 * scale;
    final h = 30.0 * scale;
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

    // 0. Pradera y pasto real de despegue (se aleja hacia abajo conforme subes!)
    final groundTop = h - 46.0 + altitude * 1.25;
    if (groundTop < h + 80) {
      canvas.drawRect(
        Rect.fromLTWH(0, groundTop, w, h - groundTop + 80),
        Paint()..color = const Color(0xFFD7CCC8),
      );
      canvas.drawRect(
        Rect.fromLTWH(0, groundTop, w, 20),
        Paint()..color = const Color(0xFF9CCC65),
      );
      final ink = Paint()
        ..color = GarabuTheme.deepEspresso
        ..strokeWidth = 2.0
        ..strokeCap = StrokeCap.round;
      canvas.drawLine(Offset(0, groundTop), Offset(w, groundTop), ink);

      // Florecitas y pastito en la pradera inicial
      final grassInk = Paint()
        ..color = const Color(0xFF558B2F)
        ..strokeWidth = 1.6
        ..strokeCap = StrokeCap.round;
      for (double x = 18; x < w; x += 34) {
        canvas.drawLine(Offset(x, groundTop), Offset(x - 3, groundTop - 8), grassInk);
        canvas.drawLine(Offset(x + 4, groundTop), Offset(x + 7, groundTop - 6), grassInk);
      }
      for (int i = 0; i < 4; i++) {
        final fx = w * (0.14 + i * 0.24);
        final fy = groundTop - 4;
        canvas.drawCircle(Offset(fx, fy), 4.0, Paint()..color = i.isEven ? const Color(0xFFFFD54F) : const Color(0xFFF48FB1));
        canvas.drawCircle(Offset(fx, fy), 1.8, Paint()..color = const Color(0xFFFF8F00));
      }
    }

    // 1. Estrellas de garabato que aparecen al oscurecerse el cielo (> 1,400m)
    if (altitude > 1400) {
      final starAlpha = ((altitude - 1400) / 1000.0).clamp(0.0, 0.92);
      final starPaint = Paint()..color = Colors.white.withValues(alpha: starAlpha);
      for (int i = 0; i < 34; i++) {
        final sx = ((i * 73.7) % w);
        final sy = ((i * 97.3 + altitude * 0.48) % h);
        final twinkle = 1.1 + sin(ticks * 0.08 + i) * 0.7;
        canvas.drawCircle(Offset(sx, sy), twinkle, starPaint);
      }
    }

    // 2. Nubes reales de fondo con paralaje vertical real (0m - 2,200m)
    if (altitude < 2200) {
      final fade = (1.0 - max(0.0, altitude - 1200) / 1000.0).clamp(0.0, 0.72);
      final fill = Paint()..color = Colors.white.withValues(alpha: fade);
      final stroke = Paint()
        ..color = GarabuTheme.primaryBrown.withValues(alpha: fade * 0.35)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.4;
      for (int i = 0; i < 5; i++) {
        final cx = ((i * 119.0 + ticks * (0.22 + (i % 2) * 0.1)) % (w + 130)) - 65;
        final cy = ((i * 145.0 + altitude * 0.82) % (h + 120)) - 60;
        final cloud = _fluffyCloud(cx, cy, 0.8 + (i % 3) * 0.18);
        canvas.drawPath(cloud, fill);
        canvas.drawPath(cloud, stroke);
      }
    }

    // 3. Pájaros de distintas clases (gaviotas y pajaritos azules, 30m - 1,500m)
    if (altitude > 30 && altitude < 1500) {
      final fade = altitude < 130
          ? (altitude - 30) / 100.0
          : (altitude > 1200 ? (1500 - altitude) / 300.0 : 1.0);
      final birdInk = Paint()
        ..color = GarabuTheme.deepEspresso.withValues(alpha: 0.55 * fade)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.8
        ..strokeCap = StrokeCap.round;
      for (int i = 0; i < 4; i++) {
        final goRight = i.isEven;
        final rawX = ((ticks * (1.2 + i * 0.25) + i * 130) % (w + 90)) - 45;
        final bx = goRight ? rawX : (w - rawX);
        final by = ((i * 138.0 + altitude * 0.72) % (h + 80)) - 40;
        final flap = sin(ticks * 0.15 + i * 2) * 5;
        if (i == 1 || i == 3) {
          // Pajarito azul colorido con piquito
          canvas.drawOval(
            Rect.fromCenter(center: Offset(bx, by), width: 16, height: 10),
            Paint()..color = (i == 1 ? const Color(0xFF42A5F5) : const Color(0xFFEF5350)).withValues(alpha: 0.78 * fade),
          );
          canvas.drawOval(Rect.fromCenter(center: Offset(bx, by), width: 16, height: 10), birdInk);
          canvas.drawLine(Offset(bx - 3, by), Offset(bx - 8, by - flap), birdInk);
        } else {
          // Gaviota estilo boceto
          final bp = Path()
            ..moveTo(bx - 11, by - flap)
            ..quadraticBezierTo(bx - 4, by - 6, bx, by)
            ..quadraticBezierTo(bx + 4, by - 6, bx + 11, by - flap);
          canvas.drawPath(bp, birdInk);
        }
      }
    }

    // 4. Globos aerostáticos de colores y avionetas (500m - 2,800m)
    if (altitude > 500 && altitude < 2800) {
      final fade = altitude < 750
          ? (altitude - 500) / 250.0
          : (altitude > 2400 ? (2800 - altitude) / 400.0 : 1.0);
      final ink = Paint()
        ..color = GarabuTheme.deepEspresso.withValues(alpha: 0.62 * fade)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.7
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round;

      // Avioneta de boceto cruzando
      final px = ((ticks * 1.65) % (w + 150)) - 75;
      final py = ((altitude * 0.65 + 120) % (h + 80)) - 40;
      final plane = Path()
        ..moveTo(px - 20, py)
        ..lineTo(px + 22, py - 4)
        ..lineTo(px - 12, py + 9)
        ..lineTo(px - 8, py + 1)
        ..close();
      canvas.drawPath(plane, Paint()..color = Colors.white.withValues(alpha: 0.85 * fade));
      canvas.drawPath(plane, ink);
      for (int d = 1; d <= 4; d++) {
        canvas.drawCircle(
          Offset(px - 24 - d * 11, py + 2),
          2.0,
          Paint()..color = Colors.white.withValues(alpha: 0.7 * fade),
        );
      }

      // Dos globos aerostáticos coloridos con paralaje real
      const balloonSpecs = [
        (0.76, 180.0, Color(0xFFFF8A65)),
        (0.24, 420.0, Color(0xFF4DD0E1)),
      ];
      for (int i = 0; i < balloonSpecs.length; i++) {
        final b = balloonSpecs[i];
        final gx = w * b.$1 + sin(ticks * 0.02 + i * 2) * 14;
        final gy = ((altitude * 0.52 + b.$2) % (h + 140)) - 70;
        canvas.drawCircle(Offset(gx, gy), 19, Paint()..color = b.$3.withValues(alpha: 0.72 * fade));
        canvas.drawCircle(Offset(gx, gy), 19, ink);
        canvas.drawLine(Offset(gx - 6, gy + 18), Offset(gx - 4, gy + 28), ink);
        canvas.drawLine(Offset(gx + 6, gy + 18), Offset(gx + 4, gy + 28), ink);
        canvas.drawRect(Rect.fromCenter(center: Offset(gx, gy + 32), width: 11, height: 8), ink);
      }
    }

    // 5. Cohetes garabato subiendo (1,800m - 4,600m)
    if (altitude > 1800 && altitude < 4600) {
      final fade = altitude < 2150
          ? (altitude - 1800) / 350.0
          : (altitude > 4100 ? (4600 - altitude) / 500.0 : 1.0);
      final rx = w * 0.22 + sin(ticks * 0.03) * 10;
      final ry = h - (((ticks * 2.2) % (h + 160)) - 80);

      final rocketInk = Paint()
        ..color = Colors.white.withValues(alpha: 0.85 * fade)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.0
        ..strokeJoin = StrokeJoin.round;
      final body = Path()
        ..moveTo(rx, ry - 26)
        ..quadraticBezierTo(rx + 12, ry - 10, rx + 10, ry + 14)
        ..lineTo(rx - 10, ry + 14)
        ..quadraticBezierTo(rx - 12, ry - 10, rx, ry - 26)
        ..close();
      canvas.drawPath(body, Paint()..color = const Color(0xFFECEFF1).withValues(alpha: 0.85 * fade));
      canvas.drawPath(body, rocketInk);
      canvas.drawCircle(Offset(rx, ry - 5), 4.5, Paint()..color = const Color(0xFF4FC3F7).withValues(alpha: 0.9 * fade));
      final flameH = 12 + sin(ticks * 0.5) * 4;
      final flame = Path()
        ..moveTo(rx - 6, ry + 14)
        ..lineTo(rx, ry + 14 + flameH)
        ..lineTo(rx + 6, ry + 14)
        ..close();
      canvas.drawPath(flame, Paint()..color = const Color(0xFFFFAB00).withValues(alpha: 0.9 * fade));
    }

    // 6. Los 9 Planetas del Sistema Solar pasando por altura en el espacio profundo (3,200m - 12,400m)
    const planets = [
      (name: 'Mercurio', alt: 3200.0, xFrac: 0.24, r: 16.0, color: Color(0xFFB0BEC5), hasRing: false, hasBands: false),
      (name: 'Venus', alt: 4100.0, xFrac: 0.76, r: 21.0, color: Color(0xFFFFCC80), hasRing: false, hasBands: false),
      (name: 'Tierra', alt: 5100.0, xFrac: 0.28, r: 23.0, color: Color(0xFF42A5F5), hasRing: false, hasBands: false),
      (name: 'Marte', alt: 6200.0, xFrac: 0.74, r: 19.0, color: Color(0xFFEF5350), hasRing: false, hasBands: false),
      (name: 'Júpiter', alt: 7400.0, xFrac: 0.30, r: 30.0, color: Color(0xFFFFB74D), hasRing: false, hasBands: true),
      (name: 'Saturno', alt: 8700.0, xFrac: 0.72, r: 25.0, color: Color(0xFFFFD54F), hasRing: true, hasBands: false),
      (name: 'Urano', alt: 10000.0, xFrac: 0.26, r: 22.0, color: Color(0xFF80DEEA), hasRing: true, hasBands: false),
      (name: 'Neptuno', alt: 11200.0, xFrac: 0.74, r: 22.0, color: Color(0xFF3F51B5), hasRing: false, hasBands: true),
      (name: 'Plutón', alt: 12400.0, xFrac: 0.50, r: 14.0, color: Color(0xFFD7CCC8), hasRing: false, hasBands: false),
    ];

    for (final pl in planets) {
      // Mapea la altura del planeta a su posición Y en pantalla (pasa de arriba hacia abajo conforme subes!)
      final py = h * 0.45 + (altitude - pl.alt) * 0.85;
      if (py < -90 || py > h + 90) continue;
      final px = w * pl.xFrac;
      final ink = Paint()
        ..color = Colors.white.withValues(alpha: 0.82)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.8;

      canvas.drawCircle(Offset(px, py), pl.r, Paint()..color = pl.color.withValues(alpha: 0.85));
      if (pl.name == 'Tierra') {
        // Continentes verdes garabato
        canvas.drawOval(
          Rect.fromCenter(center: Offset(px - 5, py - 4), width: 14, height: 10),
          Paint()..color = const Color(0xFF66BB6A),
        );
        canvas.drawOval(
          Rect.fromCenter(center: Offset(px + 7, py + 6), width: 12, height: 8),
          Paint()..color = const Color(0xFF66BB6A),
        );
      } else if (pl.hasBands) {
        final band = Paint()
          ..color = Colors.white.withValues(alpha: 0.35)
          ..strokeWidth = 3.2;
        canvas.drawLine(Offset(px - pl.r * 0.8, py - 6), Offset(px + pl.r * 0.8, py - 6), band);
        canvas.drawLine(Offset(px - pl.r * 0.85, py + 5), Offset(px + pl.r * 0.85, py + 5), band);
      }
      canvas.drawCircle(Offset(px, py), pl.r, ink);

      if (pl.hasRing) {
        canvas.save();
        canvas.translate(px, py);
        canvas.rotate(pl.name == 'Urano' ? 1.15 : -0.35);
        canvas.drawOval(
          Rect.fromCenter(center: Offset.zero, width: pl.r * 3.1, height: pl.r * 0.72),
          ink..strokeWidth = 2.2,
        );
        canvas.restore();
      }
    }
  }

  @override
  bool shouldRepaint(covariant _SkyWorldPainter oldDelegate) =>
      oldDelegate.altitude != altitude || oldDelegate.ticks != ticks;
}
