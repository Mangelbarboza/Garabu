import 'dart:async';
import 'dart:math';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/l10n/app_strings.dart';
import '../../core/services/audio_service.dart';
import '../../core/theme/garabu_theme.dart';
import '../canvas/presentation/widgets/eye_widget.dart';
import '../lobby/domain/couple_model.dart';
import '../pet/domain/pet_model.dart';
import 'widgets/garabu_minigame_widgets.dart';

class _HillPickup {
  final double worldX;
  final double yOffset; // altura sobre el terreno
  final bool isFuel;
  final String? fruitKey;
  bool collected = false;

  _HillPickup({
    required this.worldX,
    required this.yOffset,
    required this.isFuel,
    this.fruitKey,
  });
}

class _ExhaustPuff {
  double worldX;
  double worldY;
  double vx;
  double vy;
  double radius;
  double life = 1.0;

  _ExhaustPuff({
    required this.worldX,
    required this.worldY,
    required this.vx,
    required this.vy,
    required this.radius,
  });
}

class _FloatingText {
  double screenX;
  double screenY;
  final String text;
  final Color color;
  double life = 1.0;

  _FloatingText({
    required this.screenX,
    required this.screenY,
    required this.text,
    required this.color,
  });
}

/// Minijuego inspirado en Hill Drive de Pou:
/// carrito doodle con física de 2 ruedas, suspensión en colinas, combustible,
/// acrobacias en el aire (flips) y tu Garabu conduciendo!
class GarabuColinasScreen extends ConsumerStatefulWidget {
  final PetModel pet;
  final CoupleModel? couple;

  const GarabuColinasScreen({
    super.key,
    required this.pet,
    this.couple,
  });

  @override
  ConsumerState<GarabuColinasScreen> createState() => _GarabuColinasScreenState();
}

class _GarabuColinasScreenState extends ConsumerState<GarabuColinasScreen> {
  static const List<String> _fruitKeys = ['manzana', 'naranja', 'pera', 'pina', 'banano', 'uva'];
  static const double _wheelHalfSpan = 34.0;
  static const double _wheelRadius = 15.0;
  static const double _chassisRestOffset = 22.0;

  final Random _rng = Random();
  late Map<String, Uint8List> _decodedFruits;

  Timer? _loop;
  bool _gameOver = false;
  bool _gasDown = false;
  bool _brakeDown = false;

  // Estado físico del carrito en coordenadas de mundo (+X derecha, +Y arriba)
  double _carX = 120.0;
  double _carY = 60.0;
  double _vx = 0.0;
  double _vy = 0.0;
  double _angle = 0.0; // radianes (+ = nariz hacia arriba)
  double _angVel = 0.0;
  double _wheelSpin = 0.0;
  double _rearCompression = 0.0;
  double _frontCompression = 0.0;

  bool _isAirborne = false;
  double _airFlipAccum = 0.0;

  double _fuel = 1.0;
  double _emptyFuelStallSec = 0.0;
  int _maxMeters = 0;
  int _bonusPoints = 0;
  double _nextSpawnX = 360.0;
  double _nextFuelX = 640.0;
  int _frame = 0;

  final List<_HillPickup> _pickups = [];
  final List<_ExhaustPuff> _puffs = [];
  final List<_FloatingText> _popups = [];

  int get _score => _maxMeters + _bonusPoints;

  @override
  void initState() {
    super.initState();
    _decodedFruits = decodePetFruits(widget.pet);
    _reset();
  }

  /// Altura del terreno en coordenadas del mundo (+Y hacia arriba).
  /// Empieza plano y va ganando colinas cada vez más retadoras.
  double _terrainY(double wx) {
    if (wx <= 180.0) return 0.0;
    final blend = ((wx - 180.0) / 340.0).clamp(0.0, 1.0);
    final amp = (34.0 + (wx / 72.0)).clamp(34.0, 142.0);
    final h = sin(wx * 0.0052) * amp +
        sin(wx * 0.0108 + 1.15) * (amp * 0.34) +
        cos(wx * 0.0023 - 0.6) * (amp * 0.42);
    return h * blend;
  }

  void _reset() {
    _loop?.cancel();
    _gameOver = false;
    _gasDown = false;
    _brakeDown = false;
    _carX = 120.0;
    _carY = _terrainY(_carX) + _wheelRadius + _chassisRestOffset;
    _vx = 0.0;
    _vy = 0.0;
    _angle = 0.0;
    _angVel = 0.0;
    _wheelSpin = 0.0;
    _rearCompression = 0.0;
    _frontCompression = 0.0;
    _isAirborne = false;
    _airFlipAccum = 0.0;
    _fuel = 1.0;
    _emptyFuelStallSec = 0.0;
    _maxMeters = 0;
    _bonusPoints = 0;
    _nextSpawnX = 340.0;
    _nextFuelX = 660.0;
    _frame = 0;
    _pickups.clear();
    _puffs.clear();
    _popups.clear();
    _ensureWorldSpawned();
    setState(() {});
    _loop = Timer.periodic(const Duration(milliseconds: 16), (_) => _step(0.016));
  }

  void _ensureWorldSpawned() {
    final targetX = _carX + 1600.0;
    while (_nextSpawnX < targetX) {
      if (_nextSpawnX >= _nextFuelX) {
        _pickups.add(_HillPickup(
          worldX: _nextSpawnX,
          yOffset: 34.0,
          isFuel: true,
        ));
        _nextFuelX = _nextSpawnX + 560.0 + _rng.nextDouble() * 170.0;
        _nextSpawnX += 110.0;
      } else {
        // Fila de 3 frutas/monedas siguiendo la curva de la colina
        final fruitKey = _fruitKeys[_rng.nextInt(_fruitKeys.length)];
        final count = 3 + _rng.nextInt(2);
        for (int i = 0; i < count; i++) {
          _pickups.add(_HillPickup(
            worldX: _nextSpawnX + i * 54.0,
            yOffset: 32.0 + (i == 1 ? 12.0 : 0.0),
            isFuel: false,
            fruitKey: fruitKey,
          ));
        }
        _nextSpawnX += count * 54.0 + 130.0 + _rng.nextDouble() * 90.0;
      }
    }
    _pickups.removeWhere((p) => p.collected || p.worldX < _carX - 500.0);
  }

  void _step(double dt) {
    if (!mounted || _gameOver) return;
    _frame++;

    // 1. Consumo de combustible
    final drainRate = (_gasDown || _brakeDown) ? 0.056 : 0.022;
    _fuel = (_fuel - drainRate * dt).clamp(0.0, 1.0);
    final hasFuel = _fuel > 0.0;

    // 2. Posición de las 2 ruedas respecto al chasis
    final cosA = cos(_angle);
    final sinA = sin(_angle);
    final rearX = _carX - cosA * _wheelHalfSpan;
    final rearBaseY = _carY - sinA * _wheelHalfSpan - _chassisRestOffset * cosA;
    final frontX = _carX + cosA * _wheelHalfSpan;
    final frontBaseY = _carY + sinA * _wheelHalfSpan - _chassisRestOffset * cosA;

    final groundRear = _terrainY(rearX) + _wheelRadius;
    final groundFront = _terrainY(frontX) + _wheelRadius;

    final rearPen = groundRear - rearBaseY;
    final frontPen = groundFront - frontBaseY;
    final rearTouch = rearPen >= -2.0;
    final frontTouch = frontPen >= -2.0;
    final anyGround = rearTouch || frontTouch;

    _rearCompression = rearPen.clamp(-6.0, 14.0);
    _frontCompression = frontPen.clamp(-6.0, 14.0);

    // 3. Fuerzas y física
    const gravity = 640.0;
    _vy -= gravity * dt;

    if (anyGround) {
      // Si acaba de aterrizar tras una vuelta completa en el aire -> ¡Bonus Flip!
      if (_isAirborne && _airFlipAccum.abs() >= pi * 1.68) {
        final flips = (_airFlipAccum.abs() / (pi * 1.75)).floor().clamp(1, 3);
        final bonus = flips * 100;
        _bonusPoints += bonus;
        ref.read(audioServiceProvider).playWin();
        final s = ref.read(appStringsProvider);
        _popups.add(_FloatingText(
          screenX: 0.44,
          screenY: 0.34,
          text: s.tr('¡Vuelta +$bonus!', 'Flip +$bonus!'),
          color: const Color(0xFFFF8F00),
        ));
      }
      _isAirborne = false;
      _airFlipAccum = 0.0;

      final slopeAngle = atan2(groundFront - groundRear, frontX - rearX);

      // Corrección vertical elástica + amortiguación de suspensión
      final avgTargetY = ((groundRear + groundFront) / 2.0) + _chassisRestOffset;
      if (_carY < avgTargetY) {
        final depth = avgTargetY - _carY;
        _carY += depth * 0.62;
        if (_vy < 0) {
          _vy = -_vy * 0.14;
          if (_vy.abs() < 18) _vy = 0;
        }
      }

      // Alinear chasis suavemente a la pendiente de la colina
      double angleDiff = slopeAngle - _angle;
      while (angleDiff > pi) {
        angleDiff -= 2 * pi;
      }
      while (angleDiff < -pi) {
        angleDiff += 2 * pi;
      }
      _angVel += angleDiff * 24.0 * dt;
      _angVel *= 0.80;

      // Gravedad a lo largo de la pendiente
      _vx -= sin(slopeAngle) * 370.0 * dt;

      // Pedales en suelo
      if (_gasDown && hasFuel) {
        _vx += cos(slopeAngle) * 520.0 * dt;
        // Torque de rueda trasera (puede levantar un poquito la nariz en crestas)
        _angVel += 0.85 * dt;
        if (_frame % 5 == 0) {
          _puffs.add(_ExhaustPuff(
            worldX: rearX - cosA * 18,
            worldY: _carY - sinA * 10 - 6,
            vx: -40 - _rng.nextDouble() * 35,
            vy: 18 + _rng.nextDouble() * 24,
            radius: 5 + _rng.nextDouble() * 4,
          ));
        }
      } else if (_brakeDown && hasFuel) {
        if (_vx > 25) {
          _vx -= 640.0 * dt;
        } else {
          _vx -= cos(slopeAngle) * 350.0 * dt;
        }
        _angVel -= 0.75 * dt;
      } else {
        // Resistencia suave de rodamiento
        _vx *= 0.992;
      }

      // Velocidad vertical proyectada por rampa al subir rápido
      if (_vx > 110 && sin(slopeAngle) > 0.16 && rearTouch && frontTouch) {
        final launchVy = _vx * sin(slopeAngle) * 0.78;
        if (launchVy > _vy) {
          _vy = launchVy;
        }
      }
    } else {
      // En el aire: control estilo Hill Climb / Pou Hill Drive!
      _isAirborne = true;
      if (_gasDown) {
        _angVel += 4.3 * dt;
      }
      if (_brakeDown) {
        _angVel -= 4.3 * dt;
      }
      _angVel *= 0.965;
      _airFlipAccum += _angVel * dt;
    }

    _vx = _vx.clamp(-240.0, 520.0);
    _angVel = _angVel.clamp(-6.5, 6.5);

    _carX += _vx * dt;
    _carY += _vy * dt;
    _angle += _angVel * dt;
    _wheelSpin += (_vx * dt) / _wheelRadius;

    // Límite izquierdo para no salirse atrás del inicio
    if (_carX < 70.0) {
      _carX = 70.0;
      if (_vx < 0) _vx = 0;
    }

    // 4. Detección de golpe de cabeza (volcarse boca abajo)
    final headX = _carX - sin(_angle) * 38.0;
    final headY = _carY + cos(_angle) * 38.0;
    final headGround = _terrainY(headX);
    if (cos(_angle) < -0.35 && headY <= headGround + 10.0) {
      _endGame();
      return;
    }

    // 5. Verificar combustible agotado y carro detenido
    if (_fuel <= 0.0) {
      if (_vx.abs() < 28.0) {
        _emptyFuelStallSec += dt;
        if (_emptyFuelStallSec >= 1.1) {
          _endGame();
          return;
        }
      } else {
        _emptyFuelStallSec = 0.0;
      }
    }

    // 6. Progreso en metros y recolección de bidones / frutas
    final meters = max(0, ((_carX - 120.0) / 14.0).floor());
    if (meters > _maxMeters) {
      _maxMeters = meters;
    }

    for (final p in _pickups) {
      if (p.collected) continue;
      final py = _terrainY(p.worldX) + p.yOffset;
      final dist = sqrt(pow(p.worldX - _carX, 2) + pow(py - _carY, 2));
      if (dist < 48.0) {
        p.collected = true;
        if (p.isFuel) {
          _fuel = 1.0;
          _emptyFuelStallSec = 0.0;
          _bonusPoints += 25;
          ref.read(audioServiceProvider).playWin();
          final s = ref.read(appStringsProvider);
          _popups.add(_FloatingText(
            screenX: 0.42,
            screenY: 0.40,
            text: s.tr('¡Gasolina +100%!', 'Fuel +100%!'),
            color: const Color(0xFFD32F2F),
          ));
        } else {
          _bonusPoints += 15;
          ref.read(audioServiceProvider).playCoin();
          _popups.add(_FloatingText(
            screenX: 0.42,
            screenY: 0.42,
            text: '+15',
            color: const Color(0xFFFF8F00),
          ));
        }
      }
    }

    // 7. Partículas de escape y textos flotantes
    for (final pf in _puffs) {
      pf.worldX += pf.vx * dt;
      pf.worldY += pf.vy * dt;
      pf.radius += 8.0 * dt;
      pf.life -= 1.8 * dt;
    }
    _puffs.removeWhere((p) => p.life <= 0);

    for (final pop in _popups) {
      pop.screenY -= 0.14 * dt;
      pop.life -= 1.2 * dt;
    }
    _popups.removeWhere((p) => p.life <= 0);

    _ensureWorldSpawned();
    setState(() {});
  }

  void _endGame() {
    if (_gameOver) return;
    _gameOver = true;
    _loop?.cancel();
    _gasDown = false;
    _brakeDown = false;
    ref.read(audioServiceProvider).playBomb();
    setState(() {});
    finishSoloMinigame(
      context: context,
      ref: ref,
      pet: widget.pet,
      couple: widget.couple,
      gameKey: 'garabu_colinas',
      score: _score,
      coins: max(8, (_score / 22).round()),
      exp: 40,
      onReplay: _reset,
    );
  }

  @override
  void dispose() {
    _loop?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = ref.watch(appStringsProvider);
    final lowFuel = _fuel < 0.25;

    return Scaffold(
      backgroundColor: const Color(0xFFD8F0FF),
      body: SafeArea(
        child: Column(
          children: [
            // HUD superior
            MinigameHudBar(
              onClose: () {
                _loop?.cancel();
                Navigator.of(context).pop();
              },
              score: _score,
              couple: widget.couple,
              gameKey: 'garabu_colinas',
              centerPill: Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.94),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: lowFuel ? const Color(0xFFE53935) : GarabuTheme.warmSand,
                    width: lowFuel ? 1.8 : 1.2,
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.local_gas_station_rounded,
                      size: 16,
                      color: lowFuel ? const Color(0xFFE53935) : const Color(0xFFD84315),
                    ),
                    const SizedBox(width: 6),
                    SizedBox(
                      width: 68,
                      height: 9,
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(5),
                        child: LinearProgressIndicator(
                          value: _fuel,
                          backgroundColor: GarabuTheme.warmSand.withValues(alpha: 0.45),
                          valueColor: AlwaysStoppedAnimation<Color>(
                            lowFuel
                                ? const Color(0xFFE53935)
                                : (_fuel < 0.5
                                    ? const Color(0xFFFFA000)
                                    : const Color(0xFF43A047)),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              extraRight: Container(
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.92),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: GarabuTheme.warmSand),
                ),
                child: Text(
                  '${_maxMeters}m',
                  style: const TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w900,
                    color: GarabuTheme.deepEspresso,
                  ),
                ),
              ),
            ),

            // Escena de las colinas + carrito + pedales
            Expanded(
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final w = constraints.maxWidth;
                  final h = constraints.maxHeight;
                  final cameraX = _carX - w * 0.30;
                  final baseGroundScreenY = h * 0.66;
                  final cameraY = _carY - 30.0;

                  double worldToScreenX(double wx) => wx - cameraX;
                  double worldToScreenY(double wy) => baseGroundScreenY - (wy - cameraY) * 0.86;

                  final carScreenX = worldToScreenX(_carX);
                  final carScreenY = worldToScreenY(_carY);

                  return Stack(
                    clipBehavior: Clip.hardEdge,
                    children: [
                      // Cielo + nubes + colinas lejanas + terreno + humo + carrito (sin Garabu)
                      Positioned.fill(
                        child: CustomPaint(
                          painter: _HillDriveWorldPainter(
                            cameraX: cameraX,
                            cameraY: cameraY,
                            baseGroundScreenY: baseGroundScreenY,
                            terrainY: _terrainY,
                            carX: _carX,
                            carY: _carY,
                            carAngle: _angle,
                            wheelSpin: _wheelSpin,
                            rearComp: _rearCompression,
                            frontComp: _frontCompression,
                            puffs: _puffs,
                            pickups: _pickups,
                          ),
                        ),
                      ),

                      // Frutas dibujadas por el usuario sobre las colinas
                      for (final p in _pickups)
                        if (!p.collected && !p.isFuel) ...[
                          Builder(
                            builder: (_) {
                              final sx = worldToScreenX(p.worldX);
                              if (sx < -40 || sx > w + 40) return const SizedBox.shrink();
                              final sy = worldToScreenY(_terrainY(p.worldX) + p.yOffset);
                              return Positioned(
                                left: sx - 18,
                                top: sy - 18,
                                child: IgnorePointer(
                                  child: GarabuFruitSprite(
                                    pet: widget.pet,
                                    fruitKey: p.fruitKey ?? 'manzana',
                                    decodedFruits: _decodedFruits,
                                    size: 36,
                                  ),
                                ),
                              );
                            },
                          ),
                        ],

                      // Tu Garabu sentado conduciendo el carrito (rotando con el chasis!)
                      Positioned(
                        left: carScreenX - 28,
                        top: carScreenY - 56,
                        child: IgnorePointer(
                          child: Transform(
                            alignment: const Alignment(0, 1.0),
                            transform: Matrix4.identity()..rotateZ(-_angle),
                            child: GarabuPetAvatar(
                              pet: widget.pet,
                              size: 54,
                              emotion: _gameOver
                                  ? PetEmotion.sad
                                  : PetEmotion.happy,
                              eyesOpen: !_gameOver,
                            ),
                          ),
                        ),
                      ),

                      // Textos flotantes (+15, ¡Vuelta +100!, ¡Gasolina!)
                      for (final pop in _popups)
                        Positioned(
                          left: pop.screenX * w - 45,
                          top: pop.screenY * h,
                          child: IgnorePointer(
                            child: Opacity(
                              opacity: pop.life.clamp(0.0, 1.0),
                              child: Text(
                                pop.text,
                                style: TextStyle(
                                  fontSize: 18,
                                  fontWeight: FontWeight.w900,
                                  color: pop.color,
                                  shadows: const [
                                    Shadow(color: Colors.white, blurRadius: 5),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ),

                      // Pedal izquierdo: FRENO / REVERSA
                      Positioned(
                        left: 16,
                        bottom: 18,
                        child: _buildPedalButton(
                          label: s.tr('FRENO', 'BRAKE'),
                          icon: Icons.fast_rewind_rounded,
                          pressed: _brakeDown,
                          color: const Color(0xFFD32F2F),
                          onChanged: (down) => setState(() => _brakeDown = down),
                        ),
                      ),

                      // Pedal derecho: ACELERADOR / GAS
                      Positioned(
                        right: 16,
                        bottom: 18,
                        child: _buildPedalButton(
                          label: s.tr('GAS', 'GAS'),
                          icon: Icons.fast_forward_rounded,
                          pressed: _gasDown,
                          color: const Color(0xFF2E7D32),
                          onChanged: (down) => setState(() => _gasDown = down),
                        ),
                      ),
                    ],
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildPedalButton({
    required String label,
    required IconData icon,
    required bool pressed,
    required Color color,
    required ValueChanged<bool> onChanged,
  }) {
    return Listener(
      behavior: HitTestBehavior.opaque,
      onPointerDown: (_) {
        ref.read(audioServiceProvider).hapticSelection();
        onChanged(true);
      },
      onPointerUp: (_) => onChanged(false),
      onPointerCancel: (_) => onChanged(false),
      child: AnimatedScale(
        scale: pressed ? 0.92 : 1.0,
        duration: const Duration(milliseconds: 70),
        child: Container(
          width: 96,
          height: 68,
          decoration: BoxDecoration(
            color: pressed ? color : color.withValues(alpha: 0.88),
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: Colors.white, width: 2.5),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: pressed ? 0.12 : 0.22),
                blurRadius: pressed ? 4 : 10,
                offset: Offset(0, pressed ? 2 : 5),
              ),
            ],
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, color: Colors.white, size: 24),
              const SizedBox(height: 2),
              Text(
                label,
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w900,
                  color: Colors.white,
                  letterSpacing: 0.6,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _HillDriveWorldPainter extends CustomPainter {
  final double cameraX;
  final double cameraY;
  final double baseGroundScreenY;
  final double Function(double wx) terrainY;
  final double carX;
  final double carY;
  final double carAngle;
  final double wheelSpin;
  final double rearComp;
  final double frontComp;
  final List<_ExhaustPuff> puffs;
  final List<_HillPickup> pickups;

  const _HillDriveWorldPainter({
    required this.cameraX,
    required this.cameraY,
    required this.baseGroundScreenY,
    required this.terrainY,
    required this.carX,
    required this.carY,
    required this.carAngle,
    required this.wheelSpin,
    required this.rearComp,
    required this.frontComp,
    required this.puffs,
    required this.pickups,
  });

  double _sx(double wx) => wx - cameraX;
  double _sy(double wy) => baseGroundScreenY - (wy - cameraY) * 0.86;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;

    // 1. Cielo degradado limpio
    final skyPaint = Paint()
      ..shader = const LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [Color(0xFFB3E5FC), Color(0xFFFFFDF8)],
      ).createShader(Rect.fromLTWH(0, 0, w, h));
    canvas.drawRect(Rect.fromLTWH(0, 0, w, h), skyPaint);

    // 2. Nubes esponjosas con paralaje lento
    final cloudFill = Paint()..color = Colors.white.withValues(alpha: 0.88);
    final cloudStroke = Paint()
      ..color = const Color(0xFFB0BEC5)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.4;
    for (int i = -1; i < 6; i++) {
      final cx = ((i * 210.0) - (cameraX * 0.16) % 210.0);
      final cy = 54.0 + (i.abs() % 3) * 32.0;
      _drawFluffyCloud(canvas, Offset(cx, cy), 34.0 + (i.abs() % 2) * 10.0, cloudFill, cloudStroke);
    }

    // 3. Colinas lejanas (paralaje suave)
    final farPath = Path()..moveTo(0, h);
    for (double sx = 0; sx <= w + 16; sx += 16) {
      final wx = sx + cameraX * 0.35;
      final fy = h * 0.56 - sin(wx * 0.0028) * 34 - cos(wx * 0.0055) * 16;
      farPath.lineTo(sx, fy);
    }
    farPath.lineTo(w, h);
    farPath.close();
    canvas.drawPath(farPath, Paint()..color = const Color(0xFFC8E6C9).withValues(alpha: 0.72));

    // 4. Terreno jugable (tierra café + franja de pasto verde + trazo de lápiz)
    final groundPath = Path();
    final grassLine = Path();
    bool first = true;
    for (double sx = -10; sx <= w + 20; sx += 10) {
      final wx = sx + cameraX;
      final sy = _sy(terrainY(wx));
      if (first) {
        groundPath.moveTo(sx, h + 60);
        groundPath.lineTo(sx, sy);
        grassLine.moveTo(sx, sy);
        first = false;
      } else {
        groundPath.lineTo(sx, sy);
        grassLine.lineTo(sx, sy);
      }
    }
    groundPath.lineTo(w + 20, h + 60);
    groundPath.close();

    // Tierra cálida de cuaderno
    canvas.drawPath(groundPath, Paint()..color = const Color(0xFFD7B996));
    // Franja verde de pasto gruesa sobre la superficie
    canvas.drawPath(
      grassLine,
      Paint()
        ..color = const Color(0xFF66BB6A)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 14
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );
    // Trazo oscuro estilo boceto sobre el borde del pasto
    canvas.drawPath(
      grassLine,
      Paint()
        ..color = GarabuTheme.deepEspresso
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.4
        ..strokeJoin = StrokeJoin.round,
    );

    // 5. Bidones de gasolina rojos sobre las colinas
    for (final p in pickups) {
      if (p.collected || !p.isFuel) continue;
      final sx = _sx(p.worldX);
      if (sx < -40 || sx > w + 40) continue;
      final sy = _sy(terrainY(p.worldX) + p.yOffset);
      _drawFuelCan(canvas, Offset(sx, sy));
    }

    // 6. Humito del escape
    for (final pf in puffs) {
      final px = _sx(pf.worldX);
      final py = _sy(pf.worldY);
      canvas.drawCircle(
        Offset(px, py),
        pf.radius,
        Paint()..color = Colors.white.withValues(alpha: (pf.life * 0.65).clamp(0.0, 1.0)),
      );
    }

    // 7. Carrito doodle con suspensión y ruedas girando
    _drawDoodleCar(canvas);
  }

  void _drawFluffyCloud(Canvas canvas, Offset c, double r, Paint fill, Paint stroke) {
    final p = Path()
      ..moveTo(c.dx - r * 1.1, c.dy + r * 0.35)
      ..cubicTo(c.dx - r * 1.4, c.dy + r * 0.35, c.dx - r * 1.3, c.dy - r * 0.25, c.dx - r * 0.72, c.dy - r * 0.25)
      ..cubicTo(c.dx - r * 0.55, c.dy - r * 0.85, c.dx + r * 0.25, c.dy - r * 0.90, c.dx + r * 0.48, c.dy - r * 0.32)
      ..cubicTo(c.dx + r * 1.15, c.dy - r * 0.42, c.dx + r * 1.42, c.dy + r * 0.35, c.dx + r * 0.92, c.dy + r * 0.35)
      ..close();
    canvas.drawPath(p, fill);
    canvas.drawPath(p, stroke);
  }

  void _drawFuelCan(Canvas canvas, Offset c) {
    final ink = Paint()
      ..color = GarabuTheme.deepEspresso
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.0
      ..strokeJoin = StrokeJoin.round;

    final body = RRect.fromRectAndRadius(
      Rect.fromCenter(center: c, width: 26, height: 30),
      const Radius.circular(5),
    );
    canvas.drawRRect(body, Paint()..color = const Color(0xFFE53935));
    canvas.drawRRect(body, ink);
    // Manija superior + boquilla amarilla
    canvas.drawRect(
      Rect.fromLTWH(c.dx - 7, c.dy - 20, 10, 5),
      Paint()..color = const Color(0xFFE53935),
    );
    canvas.drawRect(Rect.fromLTWH(c.dx - 7, c.dy - 20, 10, 5), ink);
    canvas.drawLine(
      Offset(c.dx + 6, c.dy - 15),
      Offset(c.dx + 12, c.dy - 22),
      Paint()
        ..color = const Color(0xFFFFD54F)
        ..strokeWidth = 3.5
        ..strokeCap = StrokeCap.round,
    );
    // Etiqueta blanca con gota/X
    canvas.drawRect(
      Rect.fromCenter(center: Offset(c.dx, c.dy + 2), width: 14, height: 12),
      Paint()..color = const Color(0xFFFFF8E1),
    );
    canvas.drawLine(Offset(c.dx - 4, c.dy - 2), Offset(c.dx + 4, c.dy + 6), ink);
    canvas.drawLine(Offset(c.dx + 4, c.dy - 2), Offset(c.dx - 4, c.dy + 6), ink);
  }

  void _drawDoodleCar(Canvas canvas) {
    final cx = _sx(carX);
    final cy = _sy(carY);

    canvas.save();
    canvas.translate(cx, cy);
    canvas.rotate(-carAngle);

    final ink = Paint()
      ..color = GarabuTheme.deepEspresso
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.6
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    // Tubo de escape trasero
    canvas.drawRRect(
      RRect.fromRectAndRadius(const Rect.fromLTWH(-52, -4, 14, 7), const Radius.circular(3)),
      Paint()..color = const Color(0xFF90A4AE),
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(const Rect.fromLTWH(-52, -4, 14, 7), const Radius.circular(3)),
      ink,
    );

    // Carrocería jeep/buggy estilo garabato (color cálido rojo/terracota)
    final bodyPath = Path()
      ..moveTo(-44, 6)
      ..lineTo(-42, -16)
      ..lineTo(-14, -18)
      ..lineTo(-6, -12)
      ..lineTo(18, -12)
      ..lineTo(28, -22) // parabrisas delantero
      ..lineTo(44, -8)
      ..lineTo(46, 6)
      ..close();
    canvas.drawPath(bodyPath, Paint()..color = const Color(0xFFE57373));
    canvas.drawPath(bodyPath, ink);

    // Franja decorativa crema
    canvas.drawLine(
      const Offset(-38, -4),
      const Offset(42, -4),
      Paint()
        ..color = const Color(0xFFFFF8E1)
        ..strokeWidth = 4.0
        ..strokeCap = StrokeCap.round,
    );

    // Faro delantero amarillo
    canvas.drawCircle(const Offset(43, -4), 4.2, Paint()..color = const Color(0xFFFFD54F));
    canvas.drawCircle(const Offset(43, -4), 4.2, ink..strokeWidth = 1.6);

    // Amortiguadores visibles
    final rearWheelY = 18.0 - (rearComp * 0.35).clamp(-4.0, 8.0);
    final frontWheelY = 18.0 - (frontComp * 0.35).clamp(-4.0, 8.0);
    final strutPaint = Paint()
      ..color = const Color(0xFF5D4037)
      ..strokeWidth = 3.0;
    canvas.drawLine(const Offset(-30, 4), Offset(-32, rearWheelY), strutPaint);
    canvas.drawLine(const Offset(30, 4), Offset(32, frontWheelY), strutPaint);

    // Dos ruedas grandes girando
    _drawWheel(canvas, Offset(-32, rearWheelY), 15.0);
    _drawWheel(canvas, Offset(32, frontWheelY), 15.0);

    canvas.restore();
  }

  void _drawWheel(Canvas canvas, Offset center, double radius) {
    final ink = Paint()
      ..color = GarabuTheme.deepEspresso
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.4;

    canvas.drawCircle(center, radius, Paint()..color = const Color(0xFF37474F));
    canvas.drawCircle(center, radius, ink);
    canvas.drawCircle(center, radius * 0.52, Paint()..color = const Color(0xFFECEFF1));
    canvas.drawCircle(center, radius * 0.52, ink..strokeWidth = 1.6);

    // Rayos girando según wheelSpin
    for (int i = 0; i < 4; i++) {
      final a = wheelSpin + i * (pi / 2);
      canvas.drawLine(
        center,
        Offset(center.dx + cos(a) * radius * 0.52, center.dy + sin(a) * radius * 0.52),
        ink,
      );
    }
    canvas.drawCircle(center, 3.0, Paint()..color = GarabuTheme.primaryBrown);
  }

  @override
  bool shouldRepaint(covariant _HillDriveWorldPainter oldDelegate) => true;
}
