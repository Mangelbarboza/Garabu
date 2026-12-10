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

  _CloudPlatform({
    required this.x,
    required this.y,
    this.kind = _CloudKind.normal,
    this.vx = 0.0,
    this.fruitKey,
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

  Timer? _loop;
  bool _gameOver = false;
  int _score = 0;
  double _altitudeMeters = 0.0;
  int _ticks = 0;

  double _petX = 0.5;
  double _petY = 0.72;
  double _vy = -0.022;
  final List<_CloudPlatform> _platforms = [];
  final List<_SkyHazard> _hazards = [];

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
    _platforms.clear();
    _hazards.clear();
    _altitudeMeters = 0.0;
    _ticks = 0;

    // Plataforma inicial segura bajo Garabu
    _platforms.add(_CloudPlatform(x: 0.5, y: 0.86));
    double cursorY = 0.74;
    while (cursorY > -0.05) {
      _platforms.add(_makePlatform(cursorY));
      cursorY -= 0.125;
    }

    setState(() {
      _gameOver = false;
      _score = 0;
      _petX = 0.5;
      _petY = 0.72;
      _vy = -0.022;
    });

    _loop = Timer.periodic(const Duration(milliseconds: 16), (_) => _tick());
  }

  _CloudPlatform _makePlatform(double y) {
    final difficulty = (_altitudeMeters / 900.0).clamp(0.0, 1.0);
    final r = _random.nextDouble();

    _CloudKind kind = _CloudKind.normal;
    double vx = 0.0;

    final fragileChance = _altitudeMeters < 60 ? 0.08 : (0.18 + difficulty * 0.22);
    final movingChance = _altitudeMeters < 35 ? 0.08 : (0.16 + difficulty * 0.24);
    const boostChance = 0.12;

    if (r < boostChance) {
      kind = _CloudKind.boost;
    } else if (r < boostChance + fragileChance) {
      kind = _CloudKind.fragile;
    } else if (r < boostChance + fragileChance + movingChance) {
      kind = _CloudKind.moving;
      final dir = _random.nextBool() ? 1.0 : -1.0;
      vx = dir * (0.0038 + difficulty * 0.0042);
    }

    final hasFruit = kind != _CloudKind.fragile && _random.nextDouble() < 0.26;

    return _CloudPlatform(
      x: 0.16 + _random.nextDouble() * 0.68,
      y: y,
      kind: kind,
      vx: vx,
      fruitKey: hasFruit
          ? kRequiredFruitGameKeys[_random.nextInt(kRequiredFruitGameKeys.length)]
          : null,
    );
  }

  void _maybeSpawnHazard(double y) {
    if (_altitudeMeters < 75) return;
    if (_hazards.length >= 2) return;
    final chance = (0.14 + (_altitudeMeters / 1600.0) * 0.22).clamp(0.14, 0.36);
    if (_random.nextDouble() < chance) {
      final dir = _random.nextBool() ? 1.0 : -1.0;
      _hazards.add(
        _SkyHazard(
          x: 0.18 + _random.nextDouble() * 0.64,
          y: y - 0.04,
          vx: dir * (0.0022 + _random.nextDouble() * 0.0025),
          isSpaceMine: _altitudeMeters >= 620,
        ),
      );
    }
  }

  void _tick() {
    if (!mounted || _gameOver) return;
    _ticks++;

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
            ref.read(audioServiceProvider).playTap();
          } else if (p.kind == _CloudKind.boost) {
            _vy = -0.036;
            ref.read(audioServiceProvider).playWin();
          } else {
            _vy = -0.0225;
            ref.read(audioServiceProvider).playTap();
          }
          break;
        }
      }
    }

    // Recoger frutas
    for (final p in _platforms) {
      if (!p.broken && p.fruitKey != null && !p.fruitCollected) {
        if ((p.x - _petX).abs() < 0.10 && (p.y - 0.055 - _petY).abs() < 0.065) {
          p.fruitCollected = true;
          _score += 20;
          ref.read(audioServiceProvider).playCoin();
        }
      }
    }

    // Colisión con bombas (solo si no está saliendo disparado con resorte)
    if (_vy > -0.030) {
      for (final hz in _hazards) {
        final dist = sqrt(pow(hz.x - _petX, 2) + pow(hz.y - _petY, 2));
        if (dist < 0.068) {
          _endGame();
          return;
        }
      }
    }

    // Cámara sube cuando Garabu supera la mitad superior
    if (_petY < 0.44) {
      final shift = 0.44 - _petY;
      _petY = 0.44;
      _altitudeMeters += shift * 62.0;
      _score += (shift * 38).round();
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

    final spacing = (0.125 + (_altitudeMeters / 1600.0) * 0.055).clamp(0.125, 0.185);
    double highestY = _platforms.isEmpty ? 0.8 : _platforms.map((e) => e.y).reduce(min);
    while (highestY > -0.05) {
      highestY -= spacing;
      final nextP = _makePlatform(highestY);
      _platforms.add(nextP);
      _maybeSpawnHazard(highestY);
    }

    if (_petY > 1.06) {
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
      gameKey: 'brinca_nubes',
      score: _score,
      coins: max(8, (_score / 5).round()),
      exp: 35,
      onReplay: _reset,
    );
  }

  Color _skyTopColor() {
    final m = _altitudeMeters;
    if (m < 260) {
      return Color.lerp(const Color(0xFFE3F2FD), const Color(0xFF90CAF9), m / 260)!;
    }
    if (m < 620) {
      return Color.lerp(const Color(0xFF90CAF9), const Color(0xFF3949AB), (m - 260) / 360)!;
    }
    if (m < 1050) {
      return Color.lerp(const Color(0xFF3949AB), const Color(0xFF1A1B3A), (m - 620) / 430)!;
    }
    return const Color(0xFF12132B);
  }

  Color _skyBottomColor() {
    final m = _altitudeMeters;
    if (m < 260) {
      return Color.lerp(const Color(0xFFFFFDF8), const Color(0xFFE1F5FE), m / 260)!;
    }
    if (m < 620) {
      return Color.lerp(const Color(0xFFE1F5FE), const Color(0xFF7986CB), (m - 260) / 360)!;
    }
    if (m < 1050) {
      return Color.lerp(const Color(0xFF7986CB), const Color(0xFF282A52), (m - 620) / 430)!;
    }
    return const Color(0xFF1E2042);
  }

  @override
  Widget build(BuildContext context) {
    final isDarkSky = _altitudeMeters > 520;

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
                            child: GarabuPetAvatar(
                              pet: widget.pet,
                              size: 64,
                              emotion: _gameOver ? PetEmotion.sad : PetEmotion.happy,
                              mouthOpen: _vy < -0.025,
                              eyesOpen: !_gameOver,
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

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;

    // 1. Estrellas de garabato que aparecen al subir a estratósfera / espacio (> 450m)
    if (altitude > 420) {
      final starAlpha = ((altitude - 420) / 300.0).clamp(0.0, 0.9);
      final starPaint = Paint()..color = Colors.white.withValues(alpha: starAlpha);
      for (int i = 0; i < 28; i++) {
        final sx = ((i * 73.7) % w);
        final sy = ((i * 97.3 + altitude * 0.55) % h);
        final twinkle = 1.2 + sin(ticks * 0.08 + i) * 0.7;
        canvas.drawCircle(Offset(sx, sy), twinkle, starPaint);
      }
    }

    // 2. Nubes decorativas de fondo (0m - 500m)
    if (altitude < 520) {
      final fade = (1.0 - max(0.0, altitude - 300) / 220.0).clamp(0.0, 0.55);
      final fill = Paint()..color = Colors.white.withValues(alpha: fade);
      for (int i = 0; i < 4; i++) {
        final cx = ((i * 117.0 + ticks * 0.25) % (w + 100)) - 50;
        final cy = ((i * 165.0 + altitude * 0.9) % (h + 80)) - 40;
        canvas.drawOval(Rect.fromCenter(center: Offset(cx, cy), width: 70, height: 24), fill);
        canvas.drawOval(Rect.fromCenter(center: Offset(cx - 10, cy - 8), width: 38, height: 22), fill);
      }
    }

    // 3. Pájaros garabato (20m - 340m)
    if (altitude < 360) {
      final birdPaint = Paint()
        ..color = GarabuTheme.deepEspresso.withValues(alpha: 0.45)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.8
        ..strokeCap = StrokeCap.round;
      for (int i = 0; i < 3; i++) {
        final bx = ((ticks * (1.1 + i * 0.3) + i * 140) % (w + 80)) - 40;
        final by = ((i * 150.0 + altitude * 1.4) % (h + 60)) - 30;
        final flap = sin(ticks * 0.14 + i * 2) * 5;
        final bp = Path()
          ..moveTo(bx - 10, by - flap)
          ..quadraticBezierTo(bx - 4, by - 6, bx, by)
          ..quadraticBezierTo(bx + 4, by - 6, bx + 10, by - flap);
        canvas.drawPath(bp, birdPaint);
      }
    }

    // 4. Aviones de papel / avionetas de boceto y globos (220m - 720m)
    if (altitude > 200 && altitude < 760) {
      final fade = altitude < 280
          ? (altitude - 200) / 80.0
          : (altitude > 660 ? (760 - altitude) / 100.0 : 1.0);
      final ink = Paint()
        ..color = GarabuTheme.deepEspresso.withValues(alpha: 0.55 * fade)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.8
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round;

      // Avioncito de boceto cruzando el cielo
      final px = ((ticks * 1.5) % (w + 140)) - 70;
      final py = ((altitude * 1.1 + 120) % (h * 0.8)) + 30;
      final plane = Path()
        ..moveTo(px - 18, py)
        ..lineTo(px + 20, py - 4)
        ..lineTo(px - 12, py + 8)
        ..lineTo(px - 8, py + 1)
        ..close();
      canvas.drawPath(plane, Paint()..color = Colors.white.withValues(alpha: 0.78 * fade));
      canvas.drawPath(plane, ink);
      // Estela punteada del avión
      for (int d = 1; d <= 4; d++) {
        canvas.drawCircle(
          Offset(px - 22 - d * 11, py + 2),
          2.0,
          Paint()..color = Colors.white.withValues(alpha: 0.65 * fade),
        );
      }

      // Globo aerostático de garabato
      final gx = w * 0.78 + sin(ticks * 0.02) * 14;
      final gy = ((altitude * 0.7 + 260) % (h + 120)) - 60;
      canvas.drawCircle(Offset(gx, gy), 18, Paint()..color = const Color(0xFFFF8A65).withValues(alpha: 0.65 * fade));
      canvas.drawCircle(Offset(gx, gy), 18, ink);
      canvas.drawLine(Offset(gx - 6, gy + 17), Offset(gx - 4, gy + 26), ink);
      canvas.drawLine(Offset(gx + 6, gy + 17), Offset(gx + 4, gy + 26), ink);
      canvas.drawRect(Rect.fromCenter(center: Offset(gx, gy + 30), width: 10, height: 8), ink);
    }

    // 5. Cohetes garabato subiendo (560m - 1250m)
    if (altitude > 540 && altitude < 1300) {
      final fade = altitude < 640
          ? (altitude - 540) / 100.0
          : (altitude > 1180 ? (1300 - altitude) / 120.0 : 1.0);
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
      // Ventanilla
      canvas.drawCircle(Offset(rx, ry - 5), 4.5, Paint()..color = const Color(0xFF4FC3F7).withValues(alpha: 0.9 * fade));
      // Llamita
      final flameH = 12 + sin(ticks * 0.5) * 4;
      final flame = Path()
        ..moveTo(rx - 6, ry + 14)
        ..lineTo(rx, ry + 14 + flameH)
        ..lineTo(rx + 6, ry + 14)
        ..close();
      canvas.drawPath(flame, Paint()..color = const Color(0xFFFFAB00).withValues(alpha: 0.9 * fade));
    }

    // 6. Planetas garabato en el espacio (> 880m)
    if (altitude > 860) {
      final fade = ((altitude - 860) / 200.0).clamp(0.0, 0.9);
      final ink = Paint()
        ..color = Colors.white.withValues(alpha: 0.72 * fade)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.8;

      // Saturno con anillo inclinado
      final sx = w * 0.76;
      final sy = ((altitude * 0.45 + 100) % (h + 180)) - 90;
      canvas.drawCircle(Offset(sx, sy), 24, Paint()..color = const Color(0xFFFFCA28).withValues(alpha: 0.6 * fade));
      canvas.drawCircle(Offset(sx, sy), 24, ink);
      canvas.save();
      canvas.translate(sx, sy);
      canvas.rotate(-0.35);
      canvas.drawOval(
        Rect.fromCenter(center: Offset.zero, width: 78, height: 18),
        ink..strokeWidth = 2.2,
      );
      canvas.restore();

      // Luna / planeta con cráteres
      final mx = w * 0.24;
      final my = ((altitude * 0.35 + 340) % (h + 180)) - 90;
      canvas.drawCircle(Offset(mx, my), 20, Paint()..color = const Color(0xFFCE93D8).withValues(alpha: 0.55 * fade));
      canvas.drawCircle(Offset(mx, my), 20, ink..strokeWidth = 1.6);
      canvas.drawCircle(Offset(mx - 6, my - 5), 4, ink);
      canvas.drawCircle(Offset(mx + 6, my + 5), 5.5, ink);
    }
  }

  @override
  bool shouldRepaint(covariant _SkyWorldPainter oldDelegate) =>
      oldDelegate.altitude != altitude || oldDelegate.ticks != ticks;
}
