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

class _PipeObstacle {
  double x; // 0..1.3
  final double gapCenterY; // 0.25..0.72
  final double gapHeight;
  bool passed = false;
  bool fruitCollected = false;
  final String fruitKey;

  _PipeObstacle({
    required this.x,
    required this.gapCenterY,
    required this.gapHeight,
    required this.fruitKey,
  });
}

class _PuffParticle {
  double x;
  double y;
  double r;
  double life = 1.0;

  _PuffParticle({required this.x, required this.y, required this.r});
}

class SaltoGarabuScreen extends ConsumerStatefulWidget {
  final PetModel pet;
  final CoupleModel? couple;

  const SaltoGarabuScreen({super.key, required this.pet, this.couple});

  @override
  ConsumerState<SaltoGarabuScreen> createState() => _SaltoGarabuScreenState();
}

class _SaltoGarabuScreenState extends ConsumerState<SaltoGarabuScreen> {
  final Random _random = Random();
  late final Map<String, Uint8List> _fruits;

  Timer? _loop;
  bool _started = false;
  bool _gameOver = false;
  int _score = 0;

  double _petY = 0.46;
  double _vy = 0.0;
  double _scroll = 0.0;
  DateTime? _lastScoreSfxAt;

  final List<_PipeObstacle> _pipes = [];
  final List<_PuffParticle> _puffs = [];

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
      _started = false;
      _gameOver = false;
      _score = 0;
      _petY = 0.46;
      _vy = 0.0;
      _scroll = 0.0;
      _lastScoreSfxAt = null;
      _pipes.clear();
      _puffs.clear();
    });
  }

  void _playSingleScoreSound({required bool isFruit}) {
    final now = DateTime.now();
    if (_lastScoreSfxAt != null && now.difference(_lastScoreSfxAt!).inMilliseconds < 260) {
      return;
    }
    _lastScoreSfxAt = now;
    if (isFruit) {
      ref.read(audioServiceProvider).playCoin();
    } else {
      ref.read(audioServiceProvider).playMerge();
    }
  }

  void _flap() {
    if (_gameOver) return;
    ref.read(audioServiceProvider).playTap();
    if (!_started) {
      _started = true;
      _spawnPipe(1.12);
      _spawnPipe(1.74);
      _loop = Timer.periodic(const Duration(milliseconds: 16), (_) => _tick());
    }
    _puffs.add(_PuffParticle(x: 0.22, y: _petY + 0.02, r: 7));
    _puffs.add(_PuffParticle(x: 0.20, y: _petY + 0.035, r: 5));
    setState(() {
      _vy = -0.0152;
    });
  }

  void _spawnPipe(double startX) {
    final gapH = (0.31 - (_score * 0.0014)).clamp(0.22, 0.31);
    _pipes.add(
      _PipeObstacle(
        x: startX,
        gapCenterY: 0.27 + _random.nextDouble() * 0.40,
        gapHeight: gapH,
        fruitKey: kRequiredFruitGameKeys[_random.nextInt(kRequiredFruitGameKeys.length)],
      ),
    );
  }

  void _tick() {
    if (!mounted || _gameOver) return;

    _vy += 0.00080;
    _petY += _vy;

    final speed = (0.0066 + (_score * 0.00009)).clamp(0.0066, 0.012);
    _scroll += speed * 420;

    const petX = 0.26;
    const petHalfW = 0.048;
    const petHalfH = 0.040;

    bool hit = _petY < 0.03 || _petY > 0.88;

    for (final p in _pipes) {
      p.x -= speed;

      // Recoger fruta en el centro del hueco (suena 1 sola vez)
      if (!p.fruitCollected &&
          (p.x - petX).abs() < 0.082 &&
          (p.gapCenterY - _petY).abs() < 0.082) {
        p.fruitCollected = true;
        _score += 10;
        _playSingleScoreSound(isFruit: true);
      }

      // Puntaje al cruzar: si ya sonó la fruta de esta columna, suma puntos sin duplicar sonido
      if (!p.passed && p.x < petX - 0.06) {
        p.passed = true;
        _score += 5;
        if (!p.fruitCollected) {
          _playSingleScoreSound(isFruit: false);
        }
      }

      // Colisión con columnas
      if ((p.x - petX).abs() < (0.062 + petHalfW)) {
        final topLimit = p.gapCenterY - p.gapHeight / 2;
        final bottomLimit = p.gapCenterY + p.gapHeight / 2;
        if (_petY - petHalfH < topLimit || _petY + petHalfH > bottomLimit) {
          hit = true;
        }
      }
    }

    for (final pf in _puffs) {
      pf.x -= speed * 0.85;
      pf.y += 0.0008;
      pf.r += 0.18;
      pf.life -= 0.055;
    }
    _puffs.removeWhere((pf) => pf.life <= 0);

    _pipes.removeWhere((p) => p.x < -0.16);
    if (_pipes.isNotEmpty && _pipes.last.x < 0.56) {
      _spawnPipe(1.18);
    }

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
      gameKey: 'salto_garabu',
      score: _score,
      coins: max(8, (_score / 3).round()),
      exp: 35,
      onReplay: _reset,
    );
  }

  @override
  Widget build(BuildContext context) {
    final dayCycle = ((_score / 120.0) % 2.0);
    final sunsetT = dayCycle <= 1.0 ? dayCycle : 2.0 - dayCycle;
    final skyTop = Color.lerp(const Color(0xFFE3F2FD), const Color(0xFFFFE0B2), sunsetT)!;
    final skyBottom = Color.lerp(const Color(0xFFFFFDF8), const Color(0xFFFFF3E0), sunsetT)!;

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
                gameKey: 'salto_garabu',
              ),
              Expanded(
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTapDown: (_) => _flap(),
                  child: LayoutBuilder(
                    builder: (context, c) {
                      final w = c.maxWidth;
                      final h = c.maxHeight;
                      final groundH = h * 0.10;

                      return Stack(
                        clipBehavior: Clip.hardEdge,
                        children: [
                          // Fondo garabato parallax (sol, nubes, pájaros, colinas y pasto)
                          Positioned.fill(
                            child: CustomPaint(
                              painter: _SaltoSceneryPainter(
                                scroll: _scroll,
                                groundH: groundH,
                                sunsetT: sunsetT,
                              ),
                            ),
                          ),

                          // Estela de nubecitas al aletear
                          for (final pf in _puffs)
                            Positioned(
                              left: pf.x * w - pf.r,
                              top: pf.y * h - pf.r,
                              child: Opacity(
                                opacity: (pf.life * 0.65).clamp(0.0, 1.0),
                                child: Container(
                                  width: pf.r * 2,
                                  height: pf.r * 2,
                                  decoration: BoxDecoration(
                                    color: Colors.white,
                                    shape: BoxShape.circle,
                                    border: Border.all(
                                      color: GarabuTheme.warmSand.withValues(alpha: 0.7),
                                      width: 1.2,
                                    ),
                                  ),
                                ),
                              ),
                            ),

                          // Columnas estilo lápices de boceto con sombreado a mano alzada
                          for (final p in _pipes) ...[
                            Positioned(
                              left: p.x * w - 27,
                              top: 0,
                              child: _SketchColumn(
                                width: 54,
                                height: max(0, (p.gapCenterY - p.gapHeight / 2) * h),
                                isTop: true,
                              ),
                            ),
                            Positioned(
                              left: p.x * w - 27,
                              top: (p.gapCenterY + p.gapHeight / 2) * h,
                              bottom: groundH - 4,
                              child: _SketchColumn(
                                width: 54,
                                height: max(0, h - groundH - (p.gapCenterY + p.gapHeight / 2) * h),
                                isTop: false,
                              ),
                            ),
                            if (!p.fruitCollected)
                              Positioned(
                                left: p.x * w - 19,
                                top: p.gapCenterY * h - 19,
                                child: GarabuFruitSprite(
                                  fruitKey: p.fruitKey,
                                  decodedFruits: _fruits,
                                  pet: widget.pet,
                                  size: 38,
                                ),
                              ),
                          ],

                          // Mascota Garabu volando con ojos proporcionales
                          Positioned(
                            left: 0.26 * w - 34,
                            top: _petY * h - 34,
                            child: Transform.rotate(
                              angle: (_vy * 26).clamp(-0.42, 0.60),
                              child: GarabuPetAvatar(
                                pet: widget.pet,
                                size: 68,
                                emotion: _gameOver ? PetEmotion.sad : PetEmotion.happy,
                                mouthOpen: _vy < -0.005,
                                eyesOpen: !_gameOver,
                              ),
                            ),
                          ),

                          if (!_started)
                            Center(
                              child: Container(
                                padding: const EdgeInsets.all(18),
                                decoration: BoxDecoration(
                                  color: Colors.white.withValues(alpha: 0.92),
                                  shape: BoxShape.circle,
                                  border: Border.all(color: GarabuTheme.primaryBrown, width: 2),
                                  boxShadow: [
                                    BoxShadow(
                                      color: Colors.black.withValues(alpha: 0.08),
                                      blurRadius: 10,
                                    ),
                                  ],
                                ),
                                child: const Icon(
                                  Icons.touch_app_rounded,
                                  size: 34,
                                  color: GarabuTheme.primaryBrown,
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

class _SketchColumn extends StatelessWidget {
  final double width;
  final double height;
  final bool isTop;

  const _SketchColumn({
    required this.width,
    required this.height,
    required this.isTop,
  });

  @override
  Widget build(BuildContext context) {
    if (height <= 2) return const SizedBox.shrink();
    return SizedBox(
      width: width,
      height: height,
      child: CustomPaint(
        painter: _SketchColumnPainter(isTop: isTop),
      ),
    );
  }
}

class _SketchColumnPainter extends CustomPainter {
  final bool isTop;

  _SketchColumnPainter({required this.isTop});

  @override
  void paint(Canvas canvas, Size size) {
    const capH = 20.0;
    final w = size.width;
    final h = size.height;

    final bodyRect = Rect.fromLTWH(4, 0, w - 8, h);
    final fill = Paint()..color = const Color(0xFF9CCC65);
    final shadow = Paint()..color = const Color(0xFF7CB342).withValues(alpha: 0.45);
    final ink = Paint()
      ..color = GarabuTheme.deepEspresso
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.0
      ..strokeCap = StrokeCap.round;

    canvas.drawRect(bodyRect, fill);
    canvas.drawRect(Rect.fromLTWH(w - 16, 0, 12, h), shadow);
    canvas.drawRect(bodyRect, ink);

    // Rayitas de boceto a mano alzada en la columna
    final hatch = Paint()
      ..color = GarabuTheme.deepEspresso.withValues(alpha: 0.22)
      ..strokeWidth = 1.2;
    for (double y = 14; y < h - 14; y += 18) {
      canvas.drawLine(Offset(10, y), Offset(18, y + 4), hatch);
    }

    // Borde superior/inferior tipo tubo de bosquejo
    final capTop = isTop ? max(0.0, h - capH) : 0.0;
    final capRect = RRect.fromRectAndRadius(
      Rect.fromLTWH(0, capTop, w, min(capH, h)),
      const Radius.circular(8),
    );
    canvas.drawRRect(capRect, Paint()..color = const Color(0xFF8BC34A));
    canvas.drawRRect(capRect, ink);
  }

  @override
  bool shouldRepaint(covariant _SketchColumnPainter oldDelegate) => oldDelegate.isTop != isTop;
}

class _SaltoSceneryPainter extends CustomPainter {
  final double scroll;
  final double groundH;
  final double sunsetT;

  _SaltoSceneryPainter({
    required this.scroll,
    required this.groundH,
    required this.sunsetT,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final groundY = h - groundH;

    // Líneas tenues de libreta
    final gridPaint = Paint()
      ..color = GarabuTheme.warmSand.withValues(alpha: 0.16)
      ..strokeWidth = 1;
    for (double y = 26; y < groundY; y += 28) {
      canvas.drawLine(Offset(0, y), Offset(w, y), gridPaint);
    }

    // Sol de boceto en la esquina superior derecha
    final sunCenter = Offset(w * 0.84, 54 + sunsetT * 28);
    canvas.drawCircle(sunCenter, 22, Paint()..color = const Color(0xFFFFD54F).withValues(alpha: 0.8));
    final sunInk = Paint()
      ..color = const Color(0xFFEF6C00).withValues(alpha: 0.7)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.8
      ..strokeCap = StrokeCap.round;
    canvas.drawCircle(sunCenter, 22, sunInk);
    for (int i = 0; i < 8; i++) {
      final a = i * pi / 4 + scroll * 0.001;
      canvas.drawLine(
        Offset(sunCenter.dx + cos(a) * 26, sunCenter.dy + sin(a) * 26),
        Offset(sunCenter.dx + cos(a) * 33, sunCenter.dy + sin(a) * 33),
        sunInk,
      );
    }

    // Nubes parallax
    final cloudPaint = Paint()..color = Colors.white.withValues(alpha: 0.88);
    final cloudStroke = Paint()
      ..color = GarabuTheme.primaryBrown.withValues(alpha: 0.35)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5;

    for (int i = 0; i < 4; i++) {
      final cx = w - ((scroll * 0.22 + i * (w * 0.36)) % (w + 140)) + 70;
      final cy = 56.0 + (i % 3) * 52.0;
      final r = 16.0 + (i % 2) * 5.0;
      final path = Path()
        ..addOval(Rect.fromCircle(center: Offset(cx - r, cy), radius: r * 0.75))
        ..addOval(Rect.fromCircle(center: Offset(cx, cy - r * 0.35), radius: r))
        ..addOval(Rect.fromCircle(center: Offset(cx + r, cy), radius: r * 0.8));
      canvas.drawPath(path, cloudPaint);
      canvas.drawPath(path, cloudStroke);
    }

    // Pajaritos lejanos estilo garabato ("v")
    final birdPaint = Paint()
      ..color = GarabuTheme.deepEspresso.withValues(alpha: 0.45)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.6
      ..strokeCap = StrokeCap.round;
    for (int i = 0; i < 3; i++) {
      final bx = w - ((scroll * 0.38 + i * 165) % (w + 100)) + 40;
      final by = 92.0 + i * 44.0 + sin(scroll * 0.03 + i) * 5;
      final flap = sin(scroll * 0.08 + i * 2) * 4;
      final bp = Path()
        ..moveTo(bx - 8, by - flap)
        ..quadraticBezierTo(bx - 3, by - 5, bx, by)
        ..quadraticBezierTo(bx + 3, by - 5, bx + 8, by - flap);
      canvas.drawPath(bp, birdPaint);
    }

    // Colinas lejanas parallax
    final hillFar = Paint()..color = const Color(0xFFC5E1A5).withValues(alpha: 0.55);
    final hillPath = Path()..moveTo(0, groundY);
    for (double x = 0; x <= w + 20; x += 20) {
      final wx = x + scroll * 0.32;
      final hy = groundY - 34 - sin(wx * 0.012) * 20 - cos(wx * 0.007) * 12;
      hillPath.lineTo(x, hy);
    }
    hillPath
      ..lineTo(w, groundY)
      ..close();
    canvas.drawPath(hillPath, hillFar);

    // Suelo de pasto y tierra estilo boceto
    canvas.drawRect(Rect.fromLTWH(0, groundY, w, groundH), Paint()..color = const Color(0xFFD7CCC8));
    canvas.drawRect(Rect.fromLTWH(0, groundY, w, 14), Paint()..color = const Color(0xFF9CCC65));
    final ink = Paint()
      ..color = GarabuTheme.deepEspresso
      ..strokeWidth = 2.0
      ..strokeCap = StrokeCap.round;
    canvas.drawLine(Offset(0, groundY), Offset(w, groundY), ink);

    // Briznas de pasto y piedritas moviéndose
    final grassInk = Paint()
      ..color = const Color(0xFF558B2F)
      ..strokeWidth = 1.6
      ..strokeCap = StrokeCap.round;
    const step = 32.0;
    final offset = scroll % step;
    for (double x = -offset; x < w + step; x += step) {
      canvas.drawLine(Offset(x, groundY), Offset(x - 3, groundY - 7), grassInk);
      canvas.drawLine(Offset(x + 4, groundY), Offset(x + 7, groundY - 5), grassInk);
    }
  }

  @override
  bool shouldRepaint(covariant _SaltoSceneryPainter oldDelegate) =>
      oldDelegate.scroll != scroll || oldDelegate.sunsetT != sunsetT;
}
