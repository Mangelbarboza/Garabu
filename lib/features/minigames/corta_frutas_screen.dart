import 'dart:async';
import 'dart:math';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/l10n/app_strings.dart';
import '../../core/services/audio_service.dart';
import '../../core/services/offline_sync_service.dart';
import '../../core/theme/garabu_theme.dart';
import '../lobby/domain/couple_model.dart';
import '../pet/domain/pet_model.dart';
import 'widgets/garabu_minigame_widgets.dart';

class _FlyingFruit {
  final int id;
  double x; // 0..1
  double y; // 0..1.15
  double vx;
  double vy;
  double angle = 0;
  final double spin;
  final bool isBomb;
  final String? fruitKey;
  final double size;
  bool sliced = false;

  _FlyingFruit({
    required this.id,
    required this.x,
    required this.y,
    required this.vx,
    required this.vy,
    required this.spin,
    this.isBomb = false,
    this.fruitKey,
    this.size = 74.0,
  });
}

/// Mitad física real del PNG dibujado por el usuario, recortada por el ángulo exacto del corte.
class _SlicedFruitHalf {
  final String fruitKey;
  final double size;
  final double localCutAngle;
  final double cutOffset; // -0.25..0.25 desplazamiento del corte respecto al centro
  final bool isTopHalf;
  double x;
  double y;
  double vx;
  double vy;
  double angle;
  final double spin;
  double life = 1.0;

  _SlicedFruitHalf({
    required this.fruitKey,
    required this.size,
    required this.localCutAngle,
    required this.cutOffset,
    required this.isTopHalf,
    required this.x,
    required this.y,
    required this.vx,
    required this.vy,
    required this.angle,
    required this.spin,
  });
}

class _JuiceDroplet {
  double x;
  double y;
  double vx;
  double vy;
  final double radius;
  final Color color;
  double life = 1.0;

  _JuiceDroplet({
    required this.x,
    required this.y,
    required this.vx,
    required this.vy,
    required this.radius,
    required this.color,
  });
}

class _JuiceSplat {
  final double x;
  final double y;
  final double radius;
  final Color color;
  final int seed;
  double life = 1.0;

  _JuiceSplat({
    required this.x,
    required this.y,
    required this.radius,
    required this.color,
    required this.seed,
  });
}

class _SliceFlash {
  final Offset center;
  final double angle;
  final Color color;
  double life = 1.0;

  _SliceFlash({
    required this.center,
    required this.angle,
    required this.color,
  });
}

class _ComboPopup {
  final Offset pos;
  final String text;
  final Color color;
  double life = 1.0;

  _ComboPopup({
    required this.pos,
    required this.text,
    required this.color,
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
  int _nextId = 1;
  int _nextWaveTick = 22;
  double _bombFlash = 0.0;

  // Control de combo en un solo corte
  int _comboCount = 0;
  DateTime? _lastSliceAt;
  Offset _lastComboPos = Offset.zero;
  Offset? _lastBladePos;

  final List<_FlyingFruit> _items = [];
  final List<_SlicedFruitHalf> _halves = [];
  final List<_JuiceDroplet> _droplets = [];
  final List<_JuiceSplat> _splats = [];
  final List<_SliceFlash> _flashes = [];
  final List<_ComboPopup> _popups = [];
  final List<Offset> _bladeTrail = [];
  late final GameMusicHandle _music;

  @override
  void initState() {
    super.initState();
    _fruits = decodePetFruits(widget.pet);
    _music = GameMusicHandle.start(ref, GameMusicMode.chaos);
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
    setState(() {
      _gameOver = false;
      _score = 0;
      _lives = 3;
      _ticks = 0;
      _nextWaveTick = 18;
      _bombFlash = 0.0;
      _comboCount = 0;
      _lastSliceAt = null;
      _lastBladePos = null;
      _items.clear();
      _halves.clear();
      _droplets.clear();
      _splats.clear();
      _flashes.clear();
      _popups.clear();
      _bladeTrail.clear();
    });
    _loop = Timer.periodic(const Duration(milliseconds: 16), (_) => _tick());
  }

  void _spawnWave() {
    final chaos = _music.chaosLevel;
    final difficulty = (_score / 650.0).clamp(0.0, 1.0);
    final extraCount = chaos >= 3 ? 1 : 0;
    final count = (_random.nextDouble() < (0.35 + difficulty * 0.35)
            ? 3 + _random.nextInt(2)
            : 1 + _random.nextInt(2)) +
        extraCount;

    final maxBombs = chaos >= 3 ? 2 : 1;
    int spawnedBombsInWave = 0;
    final arcSpeedScale = 1.0 + max(0, chaos - 1) * 0.045;
    for (int i = 0; i < count; i++) {
      final canBomb = spawnedBombsInWave < maxBombs && _ticks > 90;
      final bombChance = (0.13 + difficulty * 0.10 + max(0, chaos - 1) * 0.035).clamp(0.13, 0.34);
      final isBomb = canBomb && _random.nextDouble() < bombChance;
      if (isBomb) spawnedBombsInWave++;

      final startX = 0.16 + _random.nextDouble() * 0.68;
      // Apunta hacia el centro para formar arcos limpios estilo Fruit Ninja
      final targetBias = (0.5 - startX) * (0.012 + _random.nextDouble() * 0.008);
      final vx = (targetBias + (_random.nextDouble() - 0.5) * 0.005) * arcSpeedScale;
      final vy = -(0.0255 + _random.nextDouble() * 0.0075) * arcSpeedScale;

      _items.add(
        _FlyingFruit(
          id: _nextId++,
          x: startX,
          y: 1.07 + i * 0.04,
          vx: vx,
          vy: vy,
          spin: (_random.nextDouble() - 0.5) * 0.11,
          isBomb: isBomb,
          fruitKey: isBomb
              ? null
              : kRequiredFruitGameKeys[_random.nextInt(kRequiredFruitGameKeys.length)],
          size: isBomb ? 64.0 : (68.0 + _random.nextDouble() * 14.0),
        ),
      );
    }
  }

  void _tick() {
    if (!mounted || _gameOver) return;
    _ticks++;

    final s = ref.read(appStringsProvider);
    if (_score >= 950) {
      _music.setChaosLevel(4, label: s.tr('950 pts · Frenesí', '950 pts · Frenzy'));
    } else if (_score >= 560) {
      _music.setChaosLevel(3, label: s.tr('560 pts · Tormenta', '560 pts · Storm'));
    } else if (_score >= 260) {
      _music.setChaosLevel(2, label: s.tr('260 pts · Veloz', '260 pts · Fast'));
    }

    if (_ticks >= _nextWaveTick) {
      _spawnWave();
      final chaosBoost = max(0, _music.chaosLevel - 1) * 7;
      final gap = max(32, 86 - (_score ~/ 32) - chaosBoost);
      _nextWaveTick = _ticks + gap + _random.nextInt(22);
    }

    if (_bombFlash > 0) {
      _bombFlash = max(0.0, _bombFlash - 0.06);
    }

    // Cerrar ventana de combo (220 ms)
    if (_comboCount >= 3 &&
        _lastSliceAt != null &&
        DateTime.now().difference(_lastSliceAt!).inMilliseconds > 220) {
      final bonus = _comboCount * 10;
      _score += bonus;
      _popups.add(
        _ComboPopup(
          pos: _lastComboPos,
          text: 'x$_comboCount  +$bonus',
          color: const Color(0xFFFF8F00),
        ),
      );
      ref.read(audioServiceProvider).playCombo();
      _comboCount = 0;
    } else if (_comboCount > 0 &&
        _lastSliceAt != null &&
        DateTime.now().difference(_lastSliceAt!).inMilliseconds > 220) {
      _comboCount = 0;
    }

    // Física de frutas enteras
    bool lostLifeFromDrop = false;
    for (final it in _items) {
      it.x += it.vx;
      it.y += it.vy;
      it.vy += 0.00058 * (1.0 + max(0, _music.chaosLevel - 1) * 0.08);
      it.angle += it.spin;
      // Rebote suave si se pega demasiado al borde lateral
      if (it.x < 0.08 && it.vx < 0) it.vx = -it.vx * 0.7;
      if (it.x > 0.92 && it.vx > 0) it.vx = -it.vx * 0.7;

      // Si cae una fruta sin cortar -> pierde 1 vida (estilo Fruit Ninja)
      if (!it.sliced && !it.isBomb && it.vy > 0 && it.y > 1.13) {
        it.sliced = true;
        lostLifeFromDrop = true;
        _lives = max(0, _lives - 1);
        _popups.add(
          _ComboPopup(
            pos: Offset(it.x.clamp(0.15, 0.85), 0.92),
            text: '✕',
            color: const Color(0xFFE53935),
          ),
        );
      }
    }
    _items.removeWhere((it) => it.y > 1.18 || it.sliced);

    // Física de mitades cortadas reales
    for (final hf in _halves) {
      hf.x += hf.vx;
      hf.y += hf.vy;
      hf.vy += 0.00072;
      hf.angle += hf.spin;
      hf.life -= 0.015;
    }
    _halves.removeWhere((hf) => hf.y > 1.2 || hf.life <= 0);

    // Gotitas de jugo
    for (final d in _droplets) {
      d.x += d.vx;
      d.y += d.vy;
      d.vy += 0.00065;
      d.life -= 0.028;
    }
    _droplets.removeWhere((d) => d.life <= 0);

    // Manchas de jugo en la tabla
    for (final s in _splats) {
      s.life -= 0.006;
    }
    _splats.removeWhere((s) => s.life <= 0);

    // Destellos de corte
    for (final f in _flashes) {
      f.life -= 0.11;
    }
    _flashes.removeWhere((f) => f.life <= 0);

    // Popups
    for (final p in _popups) {
      p.life -= 0.024;
    }
    _popups.removeWhere((p) => p.life <= 0);

    if (_bladeTrail.isNotEmpty) {
      _bladeTrail.removeAt(0);
    }

    if (lostLifeFromDrop) {
      ref.read(audioServiceProvider).playBomb();
      if (_lives <= 0) {
        _endGame();
        return;
      }
    }

    setState(() {});
  }

  /// Distancia mínima desde un punto [p] al segmento [a]-[b].
  double _distPointToSegment(Offset p, Offset a, Offset b) {
    final ab = b - a;
    final lenSq = ab.dx * ab.dx + ab.dy * ab.dy;
    if (lenSq < 0.0001) return (p - a).distance;
    final t = (((p.dx - a.dx) * ab.dx + (p.dy - a.dy) * ab.dy) / lenSq).clamp(0.0, 1.0);
    final proj = Offset(a.dx + t * ab.dx, a.dy + t * ab.dy);
    return (p - proj).distance;
  }

  void _sliceAt(Offset pos, double w, double h) {
    if (_gameOver) return;
    final prev = _lastBladePos ?? pos;
    _lastBladePos = pos;

    _bladeTrail.add(pos);
    if (_bladeTrail.length > 14) {
      _bladeTrail.removeAt(0);
    }

    final swipeVec = pos - prev;
    final swipeDist = swipeVec.distance;
    if (swipeDist < 3.5) return; // Requiere movimiento real de corte

    final cutAngle = atan2(swipeVec.dy, swipeVec.dx);
    final nx = -sin(cutAngle);
    final ny = cos(cutAngle);

    for (final it in _items) {
      if (it.sliced) continue;
      final itemCenter = Offset(it.x * w, it.y * h);
      final hitRadius = it.size * 0.48;

      if (_distPointToSegment(itemCenter, prev, pos) <= hitRadius) {
        it.sliced = true;

        if (it.isBomb) {
          ref.read(audioServiceProvider).playBomb();
          _lives = max(0, _lives - 1);
          _bombFlash = 0.85;
          _comboCount = 0;
          _flashes.add(_SliceFlash(center: Offset(it.x, it.y), angle: cutAngle, color: const Color(0xFFFF5252)));
          for (int k = 0; k < 12; k++) {
            final a = k * pi / 6 + _random.nextDouble() * 0.3;
            final sp = 0.006 + _random.nextDouble() * 0.012;
            _droplets.add(
              _JuiceDroplet(
                x: it.x,
                y: it.y,
                vx: cos(a) * sp,
                vy: sin(a) * sp,
                radius: 4 + _random.nextDouble() * 4,
                color: k.isEven ? const Color(0xFFFFAB00) : const Color(0xFF37474F),
              ),
            );
          }
          if (_lives <= 0) {
            _endGame();
            return;
          }
        } else {
          final fruitKey = it.fruitKey ?? 'manzana';
          final juiceColor = GarabuFruitSprite.colorForKey(fruitKey);

          _score += 10;
          _comboCount++;
          _lastSliceAt = DateTime.now();
          _lastComboPos = Offset(it.x.clamp(0.15, 0.85), it.y.clamp(0.15, 0.80));
          ref.read(audioServiceProvider).playSlice();

          // Calcular desplazamiento perpendicular exacto del corte sobre el PNG
          final rel = pos - itemCenter;
          final perpDist = (rel.dx * nx + rel.dy * ny);
          final cutOffset = (perpDist / it.size).clamp(-0.22, 0.22);
          final localCutAngle = cutAngle - it.angle;

          // Separación física de las 2 mitades del PNG real
          const splitKickX = 0.0055;
          const splitKickY = 0.0045;
          _halves.add(
            _SlicedFruitHalf(
              fruitKey: fruitKey,
              size: it.size,
              localCutAngle: localCutAngle,
              cutOffset: cutOffset,
              isTopHalf: true,
              x: it.x - nx * 0.012,
              y: it.y - ny * 0.012,
              vx: it.vx - nx * splitKickX,
              vy: min(it.vy, -0.004) - ny * splitKickY - 0.003,
              angle: it.angle,
              spin: it.spin - 0.095,
            ),
          );
          _halves.add(
            _SlicedFruitHalf(
              fruitKey: fruitKey,
              size: it.size,
              localCutAngle: localCutAngle,
              cutOffset: cutOffset,
              isTopHalf: false,
              x: it.x + nx * 0.012,
              y: it.y + ny * 0.012,
              vx: it.vx + nx * splitKickX,
              vy: min(it.vy, -0.004) + ny * splitKickY - 0.001,
              angle: it.angle,
              spin: it.spin + 0.095,
            ),
          );

          // Destello del tajo exacto + mancha en la tabla + gotitas de jugo
          _flashes.add(_SliceFlash(center: Offset(it.x, it.y), angle: cutAngle, color: Colors.white));
          _splats.add(
            _JuiceSplat(
              x: it.x,
              y: it.y,
              radius: 22 + _random.nextDouble() * 14,
              color: juiceColor,
              seed: _nextId++,
            ),
          );
          if (_splats.length > 10) _splats.removeAt(0);

          for (int k = 0; k < 10; k++) {
            final spread = cutAngle + (_random.nextDouble() - 0.5) * 1.4;
            final sp = 0.005 + _random.nextDouble() * 0.013;
            _droplets.add(
              _JuiceDroplet(
                x: it.x,
                y: it.y,
                vx: cos(spread) * sp,
                vy: sin(spread) * sp - 0.004,
                radius: 3.0 + _random.nextDouble() * 4.2,
                color: juiceColor,
              ),
            );
          }
        }
      }
    }
    setState(() {});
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
      coins: max(8, (_score / 4).round()),
      exp: 40,
      onReplay: _reset,
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF3E6D3),
      body: Stack(
        children: [
          // Fondo de tabla de madera estilo boceto dojo
          Positioned.fill(child: CustomPaint(painter: _DojoWoodPainter())),
          SafeArea(
            child: Column(
              children: [
                MinigameHudBar(
                  onClose: () {
                    _loop?.cancel();
                    Navigator.of(context).pop();
                  },
                  score: _score,
                  couple: widget.couple,
                  gameKey: 'corta_frutas',
                  extraRight: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.92),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: GarabuTheme.warmSand),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: List.generate(
                        3,
                        (i) => Icon(
                          i < _lives ? Icons.favorite_rounded : Icons.favorite_border_rounded,
                          size: 16,
                          color: i < _lives ? const Color(0xFFE91E63) : GarabuTheme.warmSand,
                        ),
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
                          _lastBladePos = e.localPosition;
                          _bladeTrail
                            ..clear()
                            ..add(e.localPosition);
                        },
                        onPointerMove: (e) => _sliceAt(e.localPosition, w, h),
                        onPointerUp: (_) {
                          _lastBladePos = null;
                          _bladeTrail.clear();
                        },
                        onPointerCancel: (_) {
                          _lastBladePos = null;
                          _bladeTrail.clear();
                        },
                        child: Stack(
                          clipBehavior: Clip.hardEdge,
                          children: [
                            // 1. Manchas de jugo de frutas sobre la madera
                            Positioned.fill(
                              child: CustomPaint(
                                painter: _JuiceEffectsPainter(
                                  splats: _splats,
                                  droplets: _droplets,
                                  flashes: _flashes,
                                ),
                              ),
                            ),

                            // 2. Mitades reales del PNG dibujado volando por el corte exacto
                            for (final hf in _halves)
                              Positioned(
                                left: hf.x * w - hf.size / 2,
                                top: hf.y * h - hf.size / 2,
                                child: Opacity(
                                  opacity: hf.life.clamp(0.0, 1.0),
                                  child: Transform.rotate(
                                    angle: hf.angle,
                                    child: ClipPath(
                                      clipper: _AngledHalfClipper(
                                        cutAngle: hf.localCutAngle,
                                        cutOffset: hf.cutOffset,
                                        isTopHalf: hf.isTopHalf,
                                      ),
                                      child: GarabuFruitSprite(
                                        fruitKey: hf.fruitKey,
                                        decodedFruits: _fruits,
                                        pet: widget.pet,
                                        size: hf.size,
                                      ),
                                    ),
                                  ),
                                ),
                              ),

                            // 3. Frutas enteras y bombas volando
                            for (final it in _items)
                              Positioned(
                                left: it.x * w - it.size / 2,
                                top: it.y * h - it.size / 2,
                                child: Transform.rotate(
                                  angle: it.angle,
                                  child: it.isBomb
                                      ? SizedBox(
                                          width: it.size,
                                          height: it.size,
                                          child: CustomPaint(
                                            painter: _DojoBombPainter(ticks: _ticks),
                                          ),
                                        )
                                      : GarabuFruitSprite(
                                          fruitKey: it.fruitKey ?? 'manzana',
                                          decodedFruits: _fruits,
                                          pet: widget.pet,
                                          size: it.size,
                                        ),
                                ),
                              ),

                            // 4. Estela luminosa de katana
                            Positioned.fill(
                              child: IgnorePointer(
                                child: CustomPaint(
                                  painter: _BladeTrailPainter(points: List.of(_bladeTrail)),
                                ),
                              ),
                            ),

                            // 5. Popups de combo / fallos
                            for (final p in _popups)
                              Positioned(
                                left: (p.pos.dx * w - 42).clamp(8.0, w - 100),
                                top: (p.pos.dy * h - (1 - p.life) * 34).clamp(12.0, h - 42),
                                child: Opacity(
                                  opacity: p.life.clamp(0.0, 1.0),
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                                    decoration: BoxDecoration(
                                      color: Colors.white.withValues(alpha: 0.92),
                                      borderRadius: BorderRadius.circular(14),
                                      border: Border.all(color: p.color, width: 2),
                                    ),
                                    child: Text(
                                      p.text,
                                      style: TextStyle(
                                        fontSize: 15,
                                        fontWeight: FontWeight.w900,
                                        color: p.color,
                                      ),
                                    ),
                                  ),
                                ),
                              ),

                            // 6. Destello rojo breve al cortar una bomba
                            if (_bombFlash > 0.01)
                              Positioned.fill(
                                child: IgnorePointer(
                                  child: Container(
                                    color: const Color(0xFFE53935).withValues(alpha: _bombFlash * 0.42),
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
        ],
      ),
    );
  }
}

/// Recorta exactamente el PNG en una mitad a lo largo de la recta definida por [cutAngle] y [cutOffset].
class _AngledHalfClipper extends CustomClipper<Path> {
  final double cutAngle;
  final double cutOffset;
  final bool isTopHalf;

  _AngledHalfClipper({
    required this.cutAngle,
    required this.cutOffset,
    required this.isTopHalf,
  });

  @override
  Path getClip(Size size) {
    final cx = size.width / 2;
    final cy = size.height / 2;
    final r = size.longestSide * 1.6;
    final dx = cos(cutAngle);
    final dy = sin(cutAngle);
    final nx = -dy;
    final ny = dx;

    // Punto por donde pasa la línea de corte dentro del PNG
    final ox = cx + nx * (cutOffset * size.width);
    final oy = cy + ny * (cutOffset * size.height);

    final p1 = Offset(ox - dx * r, oy - dy * r);
    final p2 = Offset(ox + dx * r, oy + dy * r);
    final sideSign = isTopHalf ? -1.0 : 1.0;
    final p3 = Offset(p2.dx + nx * r * sideSign, p2.dy + ny * r * sideSign);
    final p4 = Offset(p1.dx + nx * r * sideSign, p1.dy + ny * r * sideSign);

    return Path()
      ..moveTo(p1.dx, p1.dy)
      ..lineTo(p2.dx, p2.dy)
      ..lineTo(p3.dx, p3.dy)
      ..lineTo(p4.dx, p4.dy)
      ..close();
  }

  @override
  bool shouldReclip(covariant _AngledHalfClipper oldClipper) =>
      oldClipper.cutAngle != cutAngle ||
      oldClipper.cutOffset != cutOffset ||
      oldClipper.isTopHalf != isTopHalf;
}

class _DojoWoodPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    // Tablas horizontales cálidas estilo boceto
    const plankH = 74.0;
    int idx = 0;
    for (double y = 0; y < h; y += plankH) {
      final tint = idx.isEven ? const Color(0xFFF6ECDC) : const Color(0xFFEFE1CC);
      canvas.drawRect(Rect.fromLTWH(0, y, w, plankH), Paint()..color = tint);
      canvas.drawLine(
        Offset(0, y),
        Offset(w, y),
        Paint()
          ..color = GarabuTheme.primaryBrown.withValues(alpha: 0.16)
          ..strokeWidth = 1.4,
      );
      // Vetas de madera dibujadas a mano
      final grain = Paint()
        ..color = GarabuTheme.primaryBrown.withValues(alpha: 0.08)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.2;
      final path = Path()
        ..moveTo(0, y + plankH * 0.45)
        ..quadraticBezierTo(w * 0.35, y + plankH * (idx.isEven ? 0.32 : 0.62), w, y + plankH * 0.48);
      canvas.drawPath(path, grain);
      idx++;
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class _DojoBombPainter extends CustomPainter {
  final int ticks;

  _DojoBombPainter({required this.ticks});

  @override
  void paint(Canvas canvas, Size size) {
    final c = Offset(size.width / 2, size.height / 2 + 4);
    final r = size.width * 0.35;
    final ink = Paint()
      ..color = const Color(0xFF1A1A1A)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.4
      ..strokeCap = StrokeCap.round;

    canvas.drawCircle(c, r, Paint()..color = const Color(0xFF263238));
    canvas.drawCircle(c, r, ink);

    // Cruz roja de peligro estilo garabato en la bomba
    final xPaint = Paint()
      ..color = const Color(0xFFFF5252)
      ..strokeWidth = 2.8
      ..strokeCap = StrokeCap.round;
    canvas.drawLine(Offset(c.dx - 7, c.dy - 7), Offset(c.dx + 7, c.dy + 7), xPaint);
    canvas.drawLine(Offset(c.dx + 7, c.dy - 7), Offset(c.dx - 7, c.dy + 7), xPaint);

    // Mecha y chispa chisporroteando
    final fuse = Path()
      ..moveTo(c.dx, c.dy - r)
      ..quadraticBezierTo(c.dx + 5, c.dy - r - 10, c.dx + 12, c.dy - r - 8);
    canvas.drawPath(fuse, ink..color = const Color(0xFF8D6E63));
    final sparkR = 4.2 + sin(ticks * 0.55) * 1.8;
    canvas.drawCircle(Offset(c.dx + 12, c.dy - r - 8), sparkR, Paint()..color = const Color(0xFFFFAB00));
    canvas.drawCircle(Offset(c.dx + 12, c.dy - r - 8), sparkR * 0.45, Paint()..color = const Color(0xFFFF3D00));
  }

  @override
  bool shouldRepaint(covariant _DojoBombPainter oldDelegate) => oldDelegate.ticks != ticks;
}

class _JuiceEffectsPainter extends CustomPainter {
  final List<_JuiceSplat> splats;
  final List<_JuiceDroplet> droplets;
  final List<_SliceFlash> flashes;

  _JuiceEffectsPainter({
    required this.splats,
    required this.droplets,
    required this.flashes,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;

    // Manchas de jugo traslúcidas en la tabla
    for (final s in splats) {
      final p = Paint()..color = s.color.withValues(alpha: (s.life * 0.24).clamp(0.0, 0.24));
      final cx = s.x * w;
      final cy = s.y * h;
      canvas.drawCircle(Offset(cx, cy), s.radius, p);
      for (int i = 0; i < 5; i++) {
        final a = (s.seed * 0.7 + i * 1.25);
        final dist = s.radius * (0.95 + (i % 2) * 0.35);
        canvas.drawCircle(
          Offset(cx + cos(a) * dist, cy + sin(a) * dist),
          s.radius * 0.28,
          p,
        );
      }
    }

    // Gotitas volando
    for (final d in droplets) {
      canvas.drawCircle(
        Offset(d.x * w, d.y * h),
        d.radius * d.life.clamp(0.3, 1.0),
        Paint()..color = d.color.withValues(alpha: d.life.clamp(0.0, 1.0)),
      );
    }

    // Líneas flash del tajo
    for (final f in flashes) {
      final cx = f.center.dx * w;
      final cy = f.center.dy * h;
      final len = 62.0 * (1.2 - f.life * 0.3);
      final dx = cos(f.angle) * len;
      final dy = sin(f.angle) * len;
      canvas.drawLine(
        Offset(cx - dx, cy - dy),
        Offset(cx + dx, cy + dy),
        Paint()
          ..color = f.color.withValues(alpha: f.life.clamp(0.0, 1.0))
          ..strokeWidth = 4.2 * f.life
          ..strokeCap = StrokeCap.round,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _JuiceEffectsPainter oldDelegate) => true;
}

class _BladeTrailPainter extends CustomPainter {
  final List<Offset> points;

  _BladeTrailPainter({required this.points});

  @override
  void paint(Canvas canvas, Size size) {
    if (points.length < 2) return;
    for (int i = 1; i < points.length; i++) {
      final t = i / points.length;
      // Halo exterior luminoso
      final glow = Paint()
        ..color = const Color(0xFF4FC3F7).withValues(alpha: t * 0.55)
        ..strokeWidth = 4.0 + t * 9.0
        ..strokeCap = StrokeCap.round;
      canvas.drawLine(points[i - 1], points[i], glow);
      // Núcleo blanco afilado
      final core = Paint()
        ..color = Colors.white.withValues(alpha: t * 0.95)
        ..strokeWidth = 1.5 + t * 3.8
        ..strokeCap = StrokeCap.round;
      canvas.drawLine(points[i - 1], points[i], core);
    }
  }

  @override
  bool shouldRepaint(covariant _BladeTrailPainter oldDelegate) => true;
}
