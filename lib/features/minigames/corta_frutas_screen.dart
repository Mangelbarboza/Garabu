import 'dart:async';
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

class _FlyingFruit {
  double x; // 0..1
  double y; // 0..1.1
  double vx;
  double vy;
  double angle = 0;
  final double spin;
  final bool isBomb;
  final String? fruitKey;
  bool sliced = false;

  _FlyingFruit({
    required this.x,
    required this.y,
    required this.vx,
    required this.vy,
    required this.spin,
    this.isBomb = false,
    this.fruitKey,
  });
}

class CortaFrutasScreen extends ConsumerStatefulWidget {
  final PetModel pet;
  final CoupleModel? couple;

  const CortaFrutasScreen({super.key, required this.pet, this.couple});

  @override
  ConsumerState<CortaFrutasScreen> createState() => _CortaFrutasScreenState();
}

class _CortaFrutasScreenState extends ConsumerState<CortaFrutasScreen> {
  final Random _random = Random();
  late final Map<String, Uint8List> _fruits;

  Timer? _loop;
  bool _gameOver = false;
  int _score = 0;
  int _lives = 3;
  int _ticks = 0;

  final List<_FlyingFruit> _items = [];
  final List<Offset> _bladeTrail = [];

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
      _lives = 3;
      _ticks = 0;
      _items.clear();
      _bladeTrail.clear();
    });
    _loop = Timer.periodic(const Duration(milliseconds: 16), (_) => _tick());
  }

  void _spawnWave() {
    final count = 1 + _random.nextInt(3);
    for (int i = 0; i < count; i++) {
      final isBomb = _random.nextDouble() < 0.17;
      final startX = 0.16 + _random.nextDouble() * 0.68;
      final vx = (0.5 - startX) * (0.012 + _random.nextDouble() * 0.012);
      final vy = -(0.024 + _random.nextDouble() * 0.009);
      _items.add(
        _FlyingFruit(
          x: startX,
          y: 1.06,
          vx: vx,
          vy: vy,
          spin: (_random.nextDouble() - 0.5) * 0.14,
          isBomb: isBomb,
          fruitKey: isBomb
              ? null
              : kRequiredFruitGameKeys[_random.nextInt(kRequiredFruitGameKeys.length)],
        ),
      );
    }
  }

  void _tick() {
    if (!mounted || _gameOver) return;
    _ticks++;

    final waveInterval = max(42, 78 - (_ticks ~/ 180));
    if (_ticks % waveInterval == 0) {
      _spawnWave();
    }

    for (final it in _items) {
      it.x += it.vx;
      it.y += it.vy;
      it.vy += 0.00062;
      it.angle += it.spin;
    }

    // Frutas no cortadas que caen restan vida solo si nunca se cortaron? Mejor: solo bombas quitan vida para hacerlo súper disfrutable y relajante
    _items.removeWhere((it) => it.y > 1.18 || it.sliced);

    if (_bladeTrail.length > 10) {
      _bladeTrail.removeAt(0);
    } else if (_ticks % 3 == 0 && _bladeTrail.isNotEmpty) {
      _bladeTrail.removeAt(0);
    }

    setState(() {});
  }

  void _sliceAt(Offset localPos, double w, double h) {
    if (_gameOver) return;
    _bladeTrail.add(localPos);
    if (_bladeTrail.length > 14) _bladeTrail.removeAt(0);

    final nx = localPos.dx / w;
    final ny = localPos.dy / h;

    for (final it in _items) {
      if (it.sliced) continue;
      final dist = (Offset(it.x, it.y) - Offset(nx, ny)).distance;
      if (dist < 0.095) {
        it.sliced = true;
        if (it.isBomb) {
          _lives--;
          ref.read(audioServiceProvider).playBomb();
          if (_lives <= 0) {
            _endGame();
            return;
          }
        } else {
          _score += 15;
          ref.read(audioServiceProvider).playMerge();
        }
      }
    }
  }

  void _endGame() {
    if (_gameOver) return;
    _gameOver = true;
    _loop?.cancel();
    setState(() {});
    finishSoloMinigame(
      context: context,
      ref: ref,
      pet: widget.pet,
      couple: widget.couple,
      gameKey: 'corta_frutas',
      score: _score,
      coins: max(10, (_score / 6).round()),
      exp: 40,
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
                centerPill: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.92),
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: GarabuTheme.warmSand),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: List.generate(3, (i) {
                      return Icon(
                        i < _lives ? Icons.favorite_rounded : Icons.favorite_border_rounded,
                        size: 17,
                        color: i < _lives ? const Color(0xFFE91E63) : GarabuTheme.warmSand,
                      );
                    }),
                  ),
                ),
                couple: widget.couple,
                gameKey: 'corta_frutas',
              ),
              Expanded(
                child: LayoutBuilder(
                  builder: (context, c) {
                    final w = c.maxWidth;
                    final h = c.maxHeight;
                    return Listener(
                      behavior: HitTestBehavior.opaque,
                      onPointerDown: (e) => _sliceAt(e.localPosition, w, h),
                      onPointerMove: (e) => _sliceAt(e.localPosition, w, h),
                      onPointerUp: (_) => _bladeTrail.clear(),
                      child: Stack(
                        children: [
                          for (final it in _items)
                            Positioned(
                              left: it.x * w - 28,
                              top: it.y * h - 28,
                              child: Transform.rotate(
                                angle: it.angle,
                                child: it.isBomb
                                    ? Container(
                                        width: 50,
                                        height: 50,
                                        decoration: BoxDecoration(
                                          color: const Color(0xFF263238),
                                          shape: BoxShape.circle,
                                          border: Border.all(color: const Color(0xFFD32F2F), width: 2.5),
                                        ),
                                        child: const Icon(Icons.dangerous_rounded, color: Colors.white, size: 26),
                                      )
                                    : GarabuFruitSprite(
                                        fruitKey: it.fruitKey!,
                                        decodedFruits: _fruits,
                                        pet: widget.pet,
                                        size: 58,
                                      ),
                              ),
                            ),
                          Positioned.fill(
                            child: IgnorePointer(
                              child: CustomPaint(
                                painter: _BladeTrailPainter(_bladeTrail),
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

class _BladeTrailPainter extends CustomPainter {
  final List<Offset> points;
  _BladeTrailPainter(this.points);

  @override
  void paint(Canvas canvas, Size size) {
    if (points.length < 2) return;
    for (int i = 1; i < points.length; i++) {
      final t = i / points.length;
      final paint = Paint()
        ..color = GarabuTheme.primaryBrown.withValues(alpha: t * 0.75)
        ..strokeWidth = 2.0 + t * 6.0
        ..strokeCap = StrokeCap.round;
      canvas.drawLine(points[i - 1], points[i], paint);
    }
  }

  @override
  bool shouldRepaint(covariant _BladeTrailPainter oldDelegate) => true;
}
