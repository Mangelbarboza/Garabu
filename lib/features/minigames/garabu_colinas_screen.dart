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

/// Definición de los 10 escenarios (biomas) cada 1,000 metros con transición degradada suave.
class HillBiomeSpec {
  final int index;
  final String nameEs;
  final String nameEn;
  final Color skyTop;
  final Color skyBottom;
  final Color farHill;
  final Color midHill;
  final Color soil;
  final Color soilDetail;
  final Color surface;
  final Color accent;
  final bool isNight;
  final bool isRoad;
  final double gravityScale;

  const HillBiomeSpec({
    required this.index,
    required this.nameEs,
    required this.nameEn,
    required this.skyTop,
    required this.skyBottom,
    required this.farHill,
    required this.midHill,
    required this.soil,
    required this.soilDetail,
    required this.surface,
    required this.accent,
    this.isNight = false,
    this.isRoad = false,
    this.gravityScale = 1.0,
  });

  String name(bool isEn) => isEn ? nameEn : nameEs;
}

const List<HillBiomeSpec> kHillBiomes = [
  // 0: 0m - Pradera Verde
  HillBiomeSpec(
    index: 0,
    nameEs: 'Pradera',
    nameEn: 'Meadow',
    skyTop: Color(0xFF90CAF9),
    skyBottom: Color(0xFFFFFDF7),
    farHill: Color(0xFFC8E6C9),
    midHill: Color(0xFFA5D6A7),
    soil: Color(0xFFD7B996),
    soilDetail: Color(0xFFC4A27D),
    surface: Color(0xFF66BB6A),
    accent: Color(0xFFFFD54F),
  ),
  // 1: 1000m - Desierto Dorado
  HillBiomeSpec(
    index: 1,
    nameEs: 'Desierto',
    nameEn: 'Desert',
    skyTop: Color(0xFFFFB74D),
    skyBottom: Color(0xFFFFF3E0),
    farHill: Color(0xFFFFCC80),
    midHill: Color(0xFFFFB74D),
    soil: Color(0xFFD99B66),
    soilDetail: Color(0xFFC2824F),
    surface: Color(0xFFE6B85C),
    accent: Color(0xFF4CAF50),
  ),
  // 2: 2000m - Ciudad al Atardecer
  HillBiomeSpec(
    index: 2,
    nameEs: 'Ciudad',
    nameEn: 'Sunset City',
    skyTop: Color(0xFF7E57C2),
    skyBottom: Color(0xFFFFAB91),
    farHill: Color(0xFF6A5ACD),
    midHill: Color(0xFF544B7D),
    soil: Color(0xFF607D8B),
    soilDetail: Color(0xFF455A64),
    surface: Color(0xFF37474F),
    accent: Color(0xFFFFE082),
    isRoad: true,
  ),
  // 3: 3000m - Bosque Otoñal
  HillBiomeSpec(
    index: 3,
    nameEs: 'Otoño',
    nameEn: 'Autumn Woods',
    skyTop: Color(0xFFFFCC80),
    skyBottom: Color(0xFFFFF8E1),
    farHill: Color(0xFFFFAB91),
    midHill: Color(0xFFE67E22),
    soil: Color(0xFFA1887F),
    soilDetail: Color(0xFF8D6E63),
    surface: Color(0xFFD86C2F),
    accent: Color(0xFFE53935),
  ),
  // 4: 4000m - Montaña Nevada
  HillBiomeSpec(
    index: 4,
    nameEs: 'Nieve',
    nameEn: 'Snowy Peaks',
    skyTop: Color(0xFF81D4FA),
    skyBottom: Color(0xFFE1F5FE),
    farHill: Color(0xFFB3E5FC),
    midHill: Color(0xFF90CAF9),
    soil: Color(0xFF90A4AE),
    soilDetail: Color(0xFF78909C),
    surface: Color(0xFFF5FAFF),
    accent: Color(0xFF2E7D32),
  ),
  // 5: 5000m - Costa Tropical
  HillBiomeSpec(
    index: 5,
    nameEs: 'Playa',
    nameEn: 'Tropical Coast',
    skyTop: Color(0xFF4DD0E1),
    skyBottom: Color(0xFFE0F7FA),
    farHill: Color(0xFF26C6DA),
    midHill: Color(0xFF80DEEA),
    soil: Color(0xFFE8C99B),
    soilDetail: Color(0xFFD4B27F),
    surface: Color(0xFFF5DEB3),
    accent: Color(0xFF2E7D32),
  ),
  // 6: 6000m - Noche Estrellada
  HillBiomeSpec(
    index: 6,
    nameEs: 'Noche',
    nameEn: 'Starry Night',
    skyTop: Color(0xFF1A237E),
    skyBottom: Color(0xFF3949AB),
    farHill: Color(0xFF283593),
    midHill: Color(0xFF1E296B),
    soil: Color(0xFF3E3A54),
    soilDetail: Color(0xFF2D2A40),
    surface: Color(0xFF388E3C),
    accent: Color(0xFFFFF59D),
    isNight: true,
  ),
  // 7: 7000m - Cañón Volcánico
  HillBiomeSpec(
    index: 7,
    nameEs: 'Volcán',
    nameEn: 'Volcanic Canyon',
    skyTop: Color(0xFF4E1B1B),
    skyBottom: Color(0xFFFF7043),
    farHill: Color(0xFF6D2B2B),
    midHill: Color(0xFF5D211F),
    soil: Color(0xFF4E342E),
    soilDetail: Color(0xFF3E2723),
    surface: Color(0xFF8D3B2B),
    accent: Color(0xFFFFAB00),
    isNight: true,
  ),
  // 8: 8000m - Reino de Nubes
  HillBiomeSpec(
    index: 8,
    nameEs: 'Nubes',
    nameEn: 'Cloud Kingdom',
    skyTop: Color(0xFFCE93D8),
    skyBottom: Color(0xFFFFF8E1),
    farHill: Color(0xFFF3E5F5),
    midHill: Color(0xFFE1BEE7),
    soil: Color(0xFFE8EAF6),
    soilDetail: Color(0xFFC5CAE9),
    surface: Color(0xFFFFFFFF),
    accent: Color(0xFFFF80AB),
    gravityScale: 0.85,
  ),
  // 9: 9000m+ - Espacio Lunar
  HillBiomeSpec(
    index: 9,
    nameEs: 'Espacio',
    nameEn: 'Lunar Space',
    skyTop: Color(0xFF0B0E24),
    skyBottom: Color(0xFF1C234B),
    farHill: Color(0xFF252D5A),
    midHill: Color(0xFF30386B),
    soil: Color(0xFF61677A),
    soilDetail: Color(0xFF4B5061),
    surface: Color(0xFF9EA4B8),
    accent: Color(0xFF80D8FF),
    isNight: true,
    gravityScale: 0.68,
  ),
];

/// Resultado interpolado del bioma actual según los metros recorridos (transición cada 1,000m).
class HillBiomeBlend {
  final HillBiomeSpec current;
  final HillBiomeSpec next;
  final double t; // 0.0 = 100% current, 0..1 = transición suave en los últimos 180m antes del cambio
  final Color skyTop;
  final Color skyBottom;
  final Color farHill;
  final Color midHill;
  final Color soil;
  final Color soilDetail;
  final Color surface;
  final Color accent;
  final double nightAlpha;
  final double roadAlpha;
  final double gravityScale;

  const HillBiomeBlend({
    required this.current,
    required this.next,
    required this.t,
    required this.skyTop,
    required this.skyBottom,
    required this.farHill,
    required this.midHill,
    required this.soil,
    required this.soilDetail,
    required this.surface,
    required this.accent,
    required this.nightAlpha,
    required this.roadAlpha,
    required this.gravityScale,
  });

  /// Calcula el degradado del bioma cada 1000 metros (con zona difuminada de 180m).
  static HillBiomeBlend forMeters(int meters) {
    const double span = 1000.0;
    const double fadeWindow = 180.0;
    final clamped = meters < 0 ? 0 : meters;
    final idx = (clamped ~/ 1000).clamp(0, kHillBiomes.length - 1);
    final nextIdx = (idx + 1).clamp(0, kHillBiomes.length - 1);
    final within = clamped - (idx * 1000);
    final rawT = (idx == nextIdx)
        ? 0.0
        : ((within - (span - fadeWindow)) / fadeWindow).clamp(0.0, 1.0);
    // Curva smoothstep para transición ultra tranquila
    final t = rawT * rawT * (3.0 - 2.0 * rawT);

    final a = kHillBiomes[idx];
    final b = kHillBiomes[nextIdx];
    return HillBiomeBlend(
      current: a,
      next: b,
      t: t,
      skyTop: Color.lerp(a.skyTop, b.skyTop, t)!,
      skyBottom: Color.lerp(a.skyBottom, b.skyBottom, t)!,
      farHill: Color.lerp(a.farHill, b.farHill, t)!,
      midHill: Color.lerp(a.midHill, b.midHill, t)!,
      soil: Color.lerp(a.soil, b.soil, t)!,
      soilDetail: Color.lerp(a.soilDetail, b.soilDetail, t)!,
      surface: Color.lerp(a.surface, b.surface, t)!,
      accent: Color.lerp(a.accent, b.accent, t)!,
      nightAlpha: (a.isNight ? 1.0 : 0.0) * (1.0 - t) + (b.isNight ? 1.0 : 0.0) * t,
      roadAlpha: (a.isRoad ? 1.0 : 0.0) * (1.0 - t) + (b.isRoad ? 1.0 : 0.0) * t,
      gravityScale: a.gravityScale * (1.0 - t) + b.gravityScale * t,
    );
  }
}

class _HillPickup {
  final double worldX;
  final double yOffset;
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

class _ParticlePuff {
  double worldX;
  double worldY;
  double vx;
  double vy;
  double radius;
  final Color color;
  double life = 1.0;

  _ParticlePuff({
    required this.worldX,
    required this.worldY,
    required this.vx,
    required this.vy,
    required this.radius,
    required this.color,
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

/// Minijuego pulido inspirado en Hill Drive de Pou:
/// - Llantas pegadas exactamente a la superficie (cero clipping con el pasto)
/// - Suspensión elástica de 2 ruedas + cámara con anticipación de velocidad
/// - 10 escenarios dibujados que cambian con degradado suave cada 1,000m
/// - Acrobacias en el aire, bidones de gasolina y frutas dibujadas por ti
class GarabuColinasScreen extends ConsumerStatefulWidget {
  final PetModel pet;
  final CoupleModel? couple;

  const GarabuColinasScreen({
    super.key,
    required this.pet,
    this.couple,
  });

  @override
  ConsumerState<GarabuColinasScreen> createState() =>
      _GarabuColinasScreenState();
}

class _GarabuColinasScreenState extends ConsumerState<GarabuColinasScreen> {
  static const List<String> _fruitKeys = [
    'manzana',
    'naranja',
    'pera',
    'pina',
    'banano',
    'uva',
    'agua',
  ];

  // Geometría exacta 1:1 (px mundo == px pantalla) para que las llantas nunca traspasen el pasto
  static const double _wheelRadius = 15.5;
  static const double _wheelHalfSpan = 31.0;
  static const double _chassisRestHeight = 20.0; // altura del chasis sobre el eje de las ruedas
  static const double _pxPerMeter = 14.0;

  final Random _rng = Random();
  late Map<String, Uint8List> _decodedFruits;
  Timer? _loop;

  bool _gameOver = false;
  bool _gasDown = false;
  bool _brakeDown = false;

  // Estado físico del carrito
  double _carX = 120.0;
  double _carY = 40.0; // centro del chasis (+Y hacia arriba)
  double _vx = 0.0;
  double _vy = 0.0;
  double _angle = 0.0; // radianes (+ = nariz arriba)
  double _angVel = 0.0;
  double _wheelSpin = 0.0;
  double _rearWheelWorldY = 15.5;
  double _frontWheelWorldY = 15.5;
  bool _isAirborne = false;
  bool _wasAirborne = false;
  double _airFlipAccum = 0.0;
  double _cameraLookAhead = 0.0;
  double _smoothedCamY = 0.0;

  // Combustible, puntaje y biomas
  double _fuel = 1.0;
  double _emptyFuelStallSec = 0.0;
  int _maxMeters = 0;
  int _bonusPoints = 0;
  int _lastAnnouncedBiome = 0;
  String? _biomeBannerText;
  double _biomeBannerAlpha = 0.0;
  double _nextSpawnX = 340.0;
  double _nextFuelX = 680.0;
  int _frame = 0;

  final List<_HillPickup> _pickups = [];
  final List<_ParticlePuff> _puffs = [];
  final List<_FloatingText> _popups = [];

  int get _score => _maxMeters + _bonusPoints;

  @override
  void initState() {
    super.initState();
    _decodedFruits = decodePetFruits(widget.pet);
    _reset(notify: false);
  }

  /// Altura del terreno (+Y hacia arriba): colinas orgánicas que suben en reto
  /// sin paredes imposibles, manteniendo una conducción divertida y fluida.
  double _terrainY(double wx) {
    if (wx <= 180.0) return 0.0;
    final blend = ((wx - 180.0) / 360.0).clamp(0.0, 1.0);
    final smoothBlend = blend * blend * (3.0 - 2.0 * blend);
    final meters = max(0.0, (wx - 120.0) / _pxPerMeter);
    final difficulty = (1.0 + (meters / 1800.0)).clamp(1.0, 2.35);
    final amp = 32.0 * difficulty;
    final h = sin(wx * 0.0044) * amp +
        sin(wx * 0.0089 + 1.1) * (amp * 0.36) +
        cos(wx * 0.0021 - 0.5) * (amp * 0.45);
    return h * smoothBlend;
  }

  void _reset({bool notify = true}) {
    _loop?.cancel();
    _gameOver = false;
    _gasDown = false;
    _brakeDown = false;
    _carX = 120.0;
    final startGround = _terrainY(_carX);
    _rearWheelWorldY = startGround + _wheelRadius;
    _frontWheelWorldY = startGround + _wheelRadius;
    _carY = startGround + _wheelRadius + _chassisRestHeight;
    _smoothedCamY = _carY - 12.0;
    _cameraLookAhead = 0.0;
    _vx = 0.0;
    _vy = 0.0;
    _angle = 0.0;
    _angVel = 0.0;
    _wheelSpin = 0.0;
    _isAirborne = false;
    _wasAirborne = false;
    _airFlipAccum = 0.0;
    _fuel = 1.0;
    _emptyFuelStallSec = 0.0;
    _maxMeters = 0;
    _bonusPoints = 0;
    _lastAnnouncedBiome = 0;
    _biomeBannerText = null;
    _biomeBannerAlpha = 0.0;
    _nextSpawnX = 340.0;
    _nextFuelX = 680.0;
    _frame = 0;
    _pickups.clear();
    _puffs.clear();
    _popups.clear();
    _ensureWorldSpawned();
    if (notify && mounted) {
      setState(() {});
    }
    _loop = Timer.periodic(const Duration(milliseconds: 16), (_) => _step(0.016));
  }

  void _ensureWorldSpawned() {
    final targetX = _carX + 1650.0;
    while (_nextSpawnX < targetX) {
      if (_nextSpawnX >= _nextFuelX) {
        _pickups.add(_HillPickup(
          worldX: _nextSpawnX,
          yOffset: 28.0,
          isFuel: true,
        ));
        // Bidón con buen margen para no quedar sin gasolina si manejas bien
        _nextFuelX = _nextSpawnX + 580.0 + _rng.nextDouble() * 160.0;
        // Separación clara entre bidón y frutas para que no se solapen ni sus sonidos
        _nextSpawnX += 155.0;
      } else {
        final fruitKey = _fruitKeys[_rng.nextInt(_fruitKeys.length)];
        final count = 3 + _rng.nextInt(2);
        for (int i = 0; i < count; i++) {
          _pickups.add(_HillPickup(
            worldX: _nextSpawnX + i * 56.0,
            yOffset: 28.0 + (i == 1 ? 14.0 : 0.0),
            isFuel: false,
            fruitKey: fruitKey,
          ));
        }
        _nextSpawnX += count * 56.0 + 145.0 + _rng.nextDouble() * 95.0;
      }
    }
    _pickups.removeWhere((p) => p.collected || p.worldX < _carX - 520.0);
  }

  void _step(double dt) {
    if (!mounted || _gameOver) return;
    _frame++;

    final biomeBlend = HillBiomeBlend.forMeters(_maxMeters);

    // 1. Consumo de combustible balanceado
    final drainRate = (_gasDown || _brakeDown) ? 0.048 : 0.018;
    _fuel = (_fuel - drainRate * dt).clamp(0.0, 1.0);
    final hasFuel = _fuel > 0.0;

    // 2. Posición exacta de las 2 ruedas respecto al chasis (1:1 con el terreno)
    final cosA = cos(_angle);
    final sinA = sin(_angle);
    final rearX = _carX - cosA * _wheelHalfSpan;
    final frontX = _carX + cosA * _wheelHalfSpan;

    final rearNominalY = _carY - sinA * _wheelHalfSpan - cosA * _chassisRestHeight;
    final frontNominalY = _carY + sinA * _wheelHalfSpan - cosA * _chassisRestHeight;

    final groundRearCenter = _terrainY(rearX) + _wheelRadius;
    final groundFrontCenter = _terrainY(frontX) + _wheelRadius;

    final rearPen = groundRearCenter - rearNominalY;
    final frontPen = groundFrontCenter - frontNominalY;
    final rearTouch = rearPen >= -2.5;
    final frontTouch = frontPen >= -2.5;
    final anyGround = rearTouch || frontTouch;

    // 3. Gravedad adaptada al bioma (más ligera en Nubes y Espacio Lunar!)
    final gravity = 690.0 * biomeBlend.gravityScale;
    _vy -= gravity * dt;

    if (anyGround) {
      // Polvito al aterrizar fuerte
      if (_wasAirborne && _vy < -160) {
        final dustCol = Color.lerp(biomeBlend.surface, Colors.white, 0.35)!;
        for (int i = 0; i < 4; i++) {
          _puffs.add(_ParticlePuff(
            worldX: _carX + (_rng.nextDouble() - 0.5) * 56,
            worldY: _terrainY(_carX) + 4,
            vx: (_rng.nextDouble() - 0.5) * 90,
            vy: 25 + _rng.nextDouble() * 45,
            radius: 4.5 + _rng.nextDouble() * 3.5,
            color: dustCol,
          ));
        }
      }

      // Bonus por vuelta completa (flip) en el aire
      if (_isAirborne && _airFlipAccum.abs() >= pi * 1.65) {
        final flips = (_airFlipAccum.abs() / (pi * 1.75)).floor().clamp(1, 3);
        final bonus = flips * 100;
        _bonusPoints += bonus;
        ref.read(audioServiceProvider).playWin();
        final s = ref.read(appStringsProvider);
        _popups.add(_FloatingText(
          screenX: 0.44,
          screenY: 0.32,
          text: s.tr('¡Vuelta +$bonus!', 'Flip +$bonus!'),
          color: const Color(0xFFFF8F00),
        ));
      }
      _wasAirborne = false;
      _isAirborne = false;
      _airFlipAccum = 0.0;

      final slopeAngle = atan2(groundFrontCenter - groundRearCenter, frontX - rearX);

      // Suspensión resorte-amortiguador suave (nunca deja caer el chasis bajo la superficie)
      final minChassisY =
          max(groundRearCenter, groundFrontCenter) * 0.35 +
          ((groundRearCenter + groundFrontCenter) * 0.5) * 0.65 +
          _chassisRestHeight * max(0.3, cosA.abs());
      final targetChassisY = ((groundRearCenter + groundFrontCenter) * 0.5) +
          _chassisRestHeight * max(0.35, cosA.abs());

      if (_carY < targetChassisY) {
        final depth = targetChassisY - _carY;
        _vy += depth * 22.0 * dt;
        _carY += depth * 0.58;
        if (_vy < 0) {
          _vy *= 0.22;
        }
      }
      if (_carY < minChassisY - 6.0) {
        _carY = minChassisY - 6.0;
        if (_vy < 0) _vy = 0;
      }

      // Alinear inclinación a la pendiente con amortiguación realista
      double angleDiff = slopeAngle - _angle;
      while (angleDiff > pi) {
        angleDiff -= 2 * pi;
      }
      while (angleDiff < -pi) {
        angleDiff += 2 * pi;
      }
      _angVel += angleDiff * 26.0 * dt;
      _angVel *= 0.78;

      // Gravedad a lo largo de la cuesta
      _vx -= sin(slopeAngle) * 355.0 * biomeBlend.gravityScale * dt;

      // Acelerador y freno con tracción y sensación de torque real
      if (_gasDown && hasFuel) {
        final accel = rearTouch ? 560.0 : 280.0;
        _vx += cos(slopeAngle) * accel * dt;
        // Torque suave (hace caballito ligero en subidas empinadas)
        _angVel += 0.95 * dt;
        if (_frame % 4 == 0) {
          _puffs.add(_ParticlePuff(
            worldX: rearX - cosA * 18,
            worldY: _carY - sinA * 10 - 2,
            vx: -48 - _rng.nextDouble() * 32,
            vy: 16 + _rng.nextDouble() * 22,
            radius: 4.5 + _rng.nextDouble() * 3.5,
            color: Colors.white.withValues(alpha: 0.78),
          ));
        }
      } else if (_brakeDown && hasFuel) {
        if (_vx > 20) {
          _vx -= 690.0 * dt;
        } else {
          _vx -= cos(slopeAngle) * 370.0 * dt;
        }
        _angVel -= 0.85 * dt;
      } else {
        _vx *= 0.991;
      }

      // Despegue natural al coronar una cresta rápido
      if (_vx > 135 && sin(slopeAngle) > 0.14 && rearTouch && frontTouch) {
        final launchVy = _vx * sin(slopeAngle) * 0.80;
        if (launchVy > _vy) {
          _vy = launchVy;
        }
      }
    } else {
      // En el aire: control fino del cabeceo para aterrizar nivelado o hacer flips
      _wasAirborne = true;
      _isAirborne = true;
      if (_gasDown) {
        _angVel += 4.6 * dt;
      }
      if (_brakeDown) {
        _angVel -= 4.6 * dt;
      }
      _angVel *= 0.968;
      _airFlipAccum += _angVel * dt;
    }

    _vx = _vx.clamp(-240.0, 560.0);
    _angVel = _angVel.clamp(-6.8, 6.8);

    _carX += _vx * dt;
    _carY += _vy * dt;
    _angle += _angVel * dt;
    _wheelSpin += (_vx * dt) / _wheelRadius;

    if (_carX < 75.0) {
      _carX = 75.0;
      if (_vx < 0) _vx = 0;
    }

    // Recalcular altura exacta de cada llanta: NUNCA penetra por debajo de terrainY + wheelRadius!
    final nCosA = cos(_angle);
    final nSinA = sin(_angle);
    final nextRearX = _carX - nCosA * _wheelHalfSpan;
    final nextFrontX = _carX + nCosA * _wheelHalfSpan;
    final nomRearY = _carY - nSinA * _wheelHalfSpan - nCosA * _chassisRestHeight;
    final nomFrontY = _carY + nSinA * _wheelHalfSpan - nCosA * _chassisRestHeight;
    final minRearY = _terrainY(nextRearX) + _wheelRadius;
    final minFrontY = _terrainY(nextFrontX) + _wheelRadius;
    _rearWheelWorldY = max(nomRearY, minRearY);
    _frontWheelWorldY = max(nomFrontY, minFrontY);

    // Suavizado de cámara (look-ahead según velocidad para ver colinas que vienen)
    final targetLookAhead = (_vx * 0.20).clamp(-20.0, 95.0);
    _cameraLookAhead += (targetLookAhead - _cameraLookAhead) * 0.08;
    _smoothedCamY += ((_carY - 12.0) - _smoothedCamY) * 0.14;

    // 4. Volcarse boca abajo (golpe de cabeza)
    final headX = _carX - sin(_angle) * 38.0;
    final headY = _carY + cos(_angle) * 38.0;
    final headGround = _terrainY(headX);
    if (cos(_angle) < -0.35 && headY <= headGround + 10.0) {
      _endGame();
      return;
    }

    // 5. Sin gasolina y carro detenido
    if (_fuel <= 0.0) {
      if (_vx.abs() < 26.0) {
        _emptyFuelStallSec += dt;
        if (_emptyFuelStallSec >= 1.1) {
          _endGame();
          return;
        }
      } else {
        _emptyFuelStallSec = 0.0;
      }
    }

    // 6. Distancia en metros y anuncio discreto de nuevo escenario cada 1000m
    final meters = max(0, ((_carX - 120.0) / _pxPerMeter).floor());
    if (meters > _maxMeters) {
      _maxMeters = meters;
      final curBiomeIdx = (_maxMeters ~/ 1000).clamp(0, kHillBiomes.length - 1);
      if (curBiomeIdx > _lastAnnouncedBiome) {
        _lastAnnouncedBiome = curBiomeIdx;
        final isEn = ref.read(appStringsProvider).locale.languageCode == 'en';
        _biomeBannerText =
            '${kHillBiomes[curBiomeIdx].name(isEn)} · ${curBiomeIdx * 1000}m';
        _biomeBannerAlpha = 1.0;
      }
    }
    if (_biomeBannerAlpha > 0) {
      _biomeBannerAlpha = (_biomeBannerAlpha - dt * 0.32).clamp(0.0, 1.0);
      if (_biomeBannerAlpha <= 0) _biomeBannerText = null;
    }

    // 7. Recolección de bidones y frutas (con audio que ya no se corta entre sí!)
    bool pickedFuelThisFrame = false;
    bool pickedFruitThisFrame = false;
    for (final p in _pickups) {
      if (p.collected) continue;
      final py = _terrainY(p.worldX) + p.yOffset;
      final dist = sqrt(pow(p.worldX - _carX, 2) + pow(py - _carY, 2));
      if (dist < 50.0) {
        p.collected = true;
        if (p.isFuel) {
          _fuel = 1.0;
          _emptyFuelStallSec = 0.0;
          _bonusPoints += 25;
          pickedFuelThisFrame = true;
          final s = ref.read(appStringsProvider);
          _popups.add(_FloatingText(
            screenX: 0.42,
            screenY: 0.38,
            text: s.tr('¡Gasolina!', 'Fuel +100%!'),
            color: const Color(0xFFD32F2F),
          ));
        } else {
          _bonusPoints += 15;
          pickedFruitThisFrame = true;
          _popups.add(_FloatingText(
            screenX: 0.44,
            screenY: 0.42,
            text: '+15',
            color: const Color(0xFFFF8F00),
          ));
        }
      }
    }
    if (pickedFuelThisFrame) {
      ref.read(audioServiceProvider).playWin();
    }
    if (pickedFruitThisFrame) {
      ref.read(audioServiceProvider).playCoin();
    }

    // 8. Partículas y textos flotantes
    for (final pf in _puffs) {
      pf.worldX += pf.vx * dt;
      pf.worldY += pf.vy * dt;
      pf.radius += 7.5 * dt;
      pf.life -= 1.85 * dt;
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
    final isEn = s.locale.languageCode == 'en';
    final lowFuel = _fuel < 0.25;
    final biomeBlend = HillBiomeBlend.forMeters(_maxMeters);
    final kmh = (_vx.abs() * 0.16).round();

    return Scaffold(
      backgroundColor: biomeBlend.skyTop,
      body: SafeArea(
        child: Column(
          children: [
            // HUD superior minimalista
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
                      width: 66,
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

            // Escena de las colinas + 10 biomas + carrito + pedales
            Expanded(
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final w = constraints.maxWidth;
                  final h = constraints.maxHeight;
                  final cameraX = _carX - w * 0.28 + _cameraLookAhead;
                  final baseGroundScreenY = h * 0.65;
                  final cameraY = _smoothedCamY;

                  // Escala exacta 1:1 mundo <-> pantalla (llantas nunca se hunden en el pasto)
                  double worldToScreenX(double wx) => wx - cameraX;
                  double worldToScreenY(double wy) => baseGroundScreenY - (wy - cameraY);

                  final carScreenX = worldToScreenX(_carX);
                  final carScreenY = worldToScreenY(_carY);

                  return Stack(
                    clipBehavior: Clip.hardEdge,
                    children: [
                      // Mundo + 10 escenarios con degradado suave + terreno + bidones + carrito
                      Positioned.fill(
                        child: CustomPaint(
                          painter: _HillDriveWorldPainter(
                            cameraX: cameraX,
                            cameraY: cameraY,
                            baseGroundScreenY: baseGroundScreenY,
                            terrainY: _terrainY,
                            biome: biomeBlend,
                            carX: _carX,
                            carY: _carY,
                            carAngle: _angle,
                            wheelSpin: _wheelSpin,
                            wheelRadius: _wheelRadius,
                            wheelHalfSpan: _wheelHalfSpan,
                            rearWheelWorldY: _rearWheelWorldY,
                            frontWheelWorldY: _frontWheelWorldY,
                            puffs: _puffs,
                            pickups: _pickups,
                            clockFrame: _frame,
                          ),
                        ),
                      ),

                      // Frutas dibujadas por el usuario (Positioned directo dentro del Stack)
                      for (final p in _pickups)
                        if (!p.collected &&
                            !p.isFuel &&
                            worldToScreenX(p.worldX) >= -40 &&
                            worldToScreenX(p.worldX) <= w + 40)
                          Positioned(
                            left: worldToScreenX(p.worldX) - 18,
                            top: worldToScreenY(_terrainY(p.worldX) + p.yOffset) - 18,
                            child: IgnorePointer(
                              child: GarabuFruitSprite(
                                pet: widget.pet,
                                fruitKey: p.fruitKey ?? 'manzana',
                                decodedFruits: _decodedFruits,
                                size: 36,
                              ),
                            ),
                          ),

                      // Tu Garabu sentado conduciendo el carrito (rotando exactamente con el chasis)
                      Positioned(
                        left: carScreenX - 27,
                        top: carScreenY - 52,
                        child: IgnorePointer(
                          child: Transform(
                            alignment: const Alignment(0, 1.0),
                            transform: Matrix4.identity()..rotateZ(-_angle),
                            child: GarabuPetAvatar(
                              pet: widget.pet,
                              size: 52,
                              emotion: _gameOver ? PetEmotion.sad : PetEmotion.happy,
                              eyesOpen: !_gameOver,
                            ),
                          ),
                        ),
                      ),

                      // Etiqueta discreta del bioma actual + velocímetro chiquito arriba a la izquierda
                      Positioned(
                        left: 12,
                        top: 8,
                        child: IgnorePointer(
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                            decoration: BoxDecoration(
                              color: Colors.white.withValues(alpha: 0.82),
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(
                                color: GarabuTheme.warmSand.withValues(alpha: 0.8),
                              ),
                            ),
                            child: Text(
                              '${biomeBlend.current.name(isEn)} · $kmh km/h',
                              style: const TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w800,
                                color: GarabuTheme.deepEspresso,
                              ),
                            ),
                          ),
                        ),
                      ),

                      // Banner suave al entrar a un nuevo escenario cada 1,000m
                      if (_biomeBannerText != null && _biomeBannerAlpha > 0.02)
                        Positioned(
                          top: 46,
                          left: 0,
                          right: 0,
                          child: IgnorePointer(
                            child: Center(
                              child: Opacity(
                                opacity: _biomeBannerAlpha.clamp(0.0, 1.0),
                                child: Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 14,
                                    vertical: 6,
                                  ),
                                  decoration: BoxDecoration(
                                    color: GarabuTheme.deepEspresso.withValues(alpha: 0.82),
                                    borderRadius: BorderRadius.circular(18),
                                  ),
                                  child: Text(
                                    _biomeBannerText!,
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontSize: 13,
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                ),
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
  final HillBiomeBlend biome;
  final double carX;
  final double carY;
  final double carAngle;
  final double wheelSpin;
  final double wheelRadius;
  final double wheelHalfSpan;
  final double rearWheelWorldY;
  final double frontWheelWorldY;
  final List<_ParticlePuff> puffs;
  final List<_HillPickup> pickups;
  final int clockFrame;

  const _HillDriveWorldPainter({
    required this.cameraX,
    required this.cameraY,
    required this.baseGroundScreenY,
    required this.terrainY,
    required this.biome,
    required this.carX,
    required this.carY,
    required this.carAngle,
    required this.wheelSpin,
    required this.wheelRadius,
    required this.wheelHalfSpan,
    required this.rearWheelWorldY,
    required this.frontWheelWorldY,
    required this.puffs,
    required this.pickups,
    required this.clockFrame,
  });

  double _sx(double wx) => wx - cameraX;
  double _sy(double wy) => baseGroundScreenY - (wy - cameraY);

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;

    // 1. Cielo degradado suave entre biomas
    final skyPaint = Paint()
      ..shader = LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [biome.skyTop, biome.skyBottom],
      ).createShader(Rect.fromLTWH(0, 0, w, h));
    canvas.drawRect(Rect.fromLTWH(0, 0, w, h), skyPaint);

    // 2. Cielo nocturno / espacial (estrellas, luna o planeta con anillos) + sol diurno
    _drawSkyBodies(canvas, w, h);

    // 3. Nubes suaves (más visibles en biomas diurnos y Reino de Nubes)
    final cloudAlpha = (1.0 - biome.nightAlpha * 0.72).clamp(0.15, 0.92);
    final cloudFill = Paint()..color = Colors.white.withValues(alpha: cloudAlpha);
    final cloudStroke = Paint()
      ..color = GarabuTheme.deepEspresso.withValues(alpha: 0.14 * cloudAlpha)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.3;
    for (int i = -1; i < 6; i++) {
      final cx = ((i * 205.0) - (cameraX * 0.15) % 205.0);
      final cy = 58.0 + (i.abs() % 3) * 30.0;
      _drawFluffyCloud(canvas, Offset(cx, cy), 30.0 + (i.abs() % 2) * 10.0, cloudFill, cloudStroke);
    }

    // 4. Fondo con paralaje (colinas lejanas + siluetas de ciudad/montañas/dunas)
    _drawParallaxLayers(canvas, w, h);

    // 5. Terreno jugable: la superficie superior se dibuja HACIA ABAJO de terrainY
    // para que las llantas apoyen justo encima de la línea superior sin traspasar jamás!
    final groundPath = Path();
    final surfaceBandPath = Path();
    final topEdgePath = Path();
    final surfacePoints = <Offset>[];

    for (double sx = -12; sx <= w + 24; sx += 10) {
      final wx = sx + cameraX;
      final sy = _sy(terrainY(wx));
      surfacePoints.add(Offset(sx, sy));
    }

    if (surfacePoints.isNotEmpty) {
      groundPath.moveTo(surfacePoints.first.dx, h + 90);
      topEdgePath.moveTo(surfacePoints.first.dx, surfacePoints.first.dy);
      surfaceBandPath.moveTo(surfacePoints.first.dx, surfacePoints.first.dy);
      for (final pt in surfacePoints) {
        groundPath.lineTo(pt.dx, pt.dy);
        topEdgePath.lineTo(pt.dx, pt.dy);
        surfaceBandPath.lineTo(pt.dx, pt.dy);
      }
      groundPath.lineTo(surfacePoints.last.dx, h + 90);
      groundPath.close();

      // Banda de pasto / arena / asfalto / nieve de 13px HACIA ABAJO del borde superior
      for (int i = surfacePoints.length - 1; i >= 0; i--) {
        surfaceBandPath.lineTo(surfacePoints[i].dx, surfacePoints[i].dy + 13.0);
      }
      surfaceBandPath.close();

      // Tierra principal
      canvas.drawPath(groundPath, Paint()..color = biome.soil);

      // Piedritas / detalles sutiles bajo tierra estilo garabato
      final detailPaint = Paint()..color = biome.soilDetail;
      final firstCol = ((cameraX - 40) / 85).floor();
      final lastCol = ((cameraX + w + 60) / 85).ceil();
      for (int c = firstCol; c <= lastCol; c++) {
        final wx = c * 85.0 + (c.abs() % 3) * 14.0;
        final sx = _sx(wx);
        final topY = _sy(terrainY(wx));
        final dy = 34.0 + ((c * 37).abs() % 64);
        final r = 4.0 + ((c * 13).abs() % 5);
        canvas.drawOval(
          Rect.fromCenter(center: Offset(sx, topY + dy), width: r * 2.2, height: r * 1.3),
          detailPaint,
        );
      }

      // Franja superior de superficie (pasto, arena, asfalto, nieve...)
      canvas.drawPath(surfaceBandPath, Paint()..color = biome.surface);

      // Líneas punteadas blancas si estamos en Ciudad (asfalto)
      if (biome.roadAlpha > 0.05) {
        final dashPaint = Paint()
          ..color = Colors.white.withValues(alpha: 0.75 * biome.roadAlpha)
          ..strokeWidth = 2.4
          ..strokeCap = StrokeCap.round;
        for (int i = 0; i < surfacePoints.length - 2; i += 4) {
          canvas.drawLine(
            Offset(surfacePoints[i].dx, surfacePoints[i].dy + 6.5),
            Offset(surfacePoints[i + 2].dx, surfacePoints[i + 2].dy + 6.5),
            dashPaint,
          );
        }
      }

      // Contorno de lápiz exacto en la superficie de contacto
      canvas.drawPath(
        topEdgePath,
        Paint()
          ..color = GarabuTheme.deepEspresso.withValues(alpha: 0.85)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.2
          ..strokeJoin = StrokeJoin.round,
      );
    }

    // 6. Decoración del escenario sobre el terreno (árboles, cactus, farolas, pinos, palmeras...)
    _drawBiomeProps(canvas, w);

    // 7. Bidones de gasolina rojos
    for (final p in pickups) {
      if (p.collected || !p.isFuel) continue;
      final sx = _sx(p.worldX);
      if (sx < -40 || sx > w + 40) continue;
      final sy = _sy(terrainY(p.worldX) + p.yOffset);
      _drawFuelCan(canvas, Offset(sx, sy));
    }

    // 8. Partículas de escape y polvo al aterrizar
    for (final pf in puffs) {
      final px = _sx(pf.worldX);
      final py = _sy(pf.worldY);
      canvas.drawCircle(
        Offset(px, py),
        pf.radius,
        Paint()..color = pf.color.withValues(alpha: (pf.life * 0.72).clamp(0.0, 1.0)),
      );
    }

    // 9. Carrito doodle con amortiguadores y llantas apoyadas exactamente sobre la superficie
    _drawDoodleCar(canvas);
  }

  void _drawSkyBodies(Canvas canvas, double w, double h) {
    // Sol diurno (se desvanece en noche/espacio)
    final dayAlpha = (1.0 - biome.nightAlpha).clamp(0.0, 1.0);
    if (dayAlpha > 0.05) {
      final sunCenter = Offset(w * 0.82, 66);
      canvas.drawCircle(
        sunCenter,
        34,
        Paint()..color = const Color(0xFFFFF59D).withValues(alpha: 0.35 * dayAlpha),
      );
      canvas.drawCircle(
        sunCenter,
        22,
        Paint()..color = const Color(0xFFFFD54F).withValues(alpha: 0.92 * dayAlpha),
      );
    }

    // Estrellas y luna / planeta en biomas nocturnos y espaciales
    if (biome.nightAlpha > 0.05) {
      final starPaint = Paint()
        ..color = Colors.white.withValues(alpha: 0.85 * biome.nightAlpha);
      for (int i = 0; i < 28; i++) {
        final sx = ((i * 73.0 + 19.0) - cameraX * 0.03) % (w + 20);
        final sy = 16.0 + ((i * 41) % (h * 0.42).round());
        final twinkle = 1.2 + 0.9 * sin(clockFrame * 0.08 + i).abs();
        canvas.drawCircle(Offset(sx < 0 ? sx + w : sx, sy), twinkle, starPaint);
      }

      // Planeta anillado en Espacio Lunar (bioma 9) o Luna en Noche (bioma 6)
      final isSpace = biome.current.index == 9 || biome.next.index == 9;
      final celestial = Offset(w * 0.80, 72);
      if (isSpace) {
        canvas.drawCircle(
          celestial,
          24,
          Paint()..color = const Color(0xFF80D8FF).withValues(alpha: 0.85 * biome.nightAlpha),
        );
        canvas.save();
        canvas.translate(celestial.dx, celestial.dy);
        canvas.rotate(-0.35);
        canvas.drawOval(
          Rect.fromCenter(center: Offset.zero, width: 76, height: 18),
          Paint()
            ..color = const Color(0xFFFFE082).withValues(alpha: 0.75 * biome.nightAlpha)
            ..style = PaintingStyle.stroke
            ..strokeWidth = 3.2,
        );
        canvas.restore();
      } else {
        canvas.drawCircle(
          celestial,
          20,
          Paint()..color = const Color(0xFFFFF9C4).withValues(alpha: 0.90 * biome.nightAlpha),
        );
        canvas.drawCircle(
          Offset(celestial.dx + 8, celestial.dy - 4),
          17,
          Paint()..color = biome.skyTop.withValues(alpha: 0.95 * biome.nightAlpha),
        );
      }
    }

    // Arcoíris sutil en Reino de Nubes (bioma 8)
    final cloudRealmAlpha = (biome.current.index == 8 ? (1.0 - biome.t) : 0.0) +
        (biome.next.index == 8 ? biome.t : 0.0);
    if (cloudRealmAlpha > 0.05) {
      const rainbowColors = [
        Color(0xFFFF8A80),
        Color(0xFFFFD180),
        Color(0xFFFFFF8D),
        Color(0xFFB9F6CA),
        Color(0xFF80D8FF),
      ];
      for (int i = 0; i < rainbowColors.length; i++) {
        final r = 130.0 - i * 8.0;
        canvas.drawArc(
          Rect.fromCircle(center: Offset(w * 0.5, h * 0.48), radius: r),
          pi,
          pi,
          false,
          Paint()
            ..color = rainbowColors[i].withValues(alpha: 0.35 * cloudRealmAlpha)
            ..style = PaintingStyle.stroke
            ..strokeWidth = 6.5,
        );
      }
    }
  }

  void _drawParallaxLayers(Canvas canvas, double w, double h) {
    // Capa lejana
    final farPath = Path()..moveTo(0, h);
    for (double sx = 0; sx <= w + 18; sx += 18) {
      final wx = sx + cameraX * 0.25;
      final fy = h * 0.55 - sin(wx * 0.0026) * 36 - cos(wx * 0.0052) * 18;
      farPath.lineTo(sx, fy);
    }
    farPath.lineTo(w, h);
    farPath.close();
    canvas.drawPath(farPath, Paint()..color = biome.farHill.withValues(alpha: 0.78));

    // Silueta de edificios si estamos en Ciudad (bioma 2)
    final cityAlpha = (biome.current.index == 2 ? (1.0 - biome.t) : 0.0) +
        (biome.next.index == 2 ? biome.t : 0.0);
    if (cityAlpha > 0.05) {
      final bldPaint = Paint()
        ..color = const Color(0xFF39325A).withValues(alpha: 0.65 * cityAlpha);
      final winPaint = Paint()
        ..color = const Color(0xFFFFE082).withValues(alpha: 0.70 * cityAlpha);
      final firstB = ((cameraX * 0.35 - 80) / 72).floor();
      final lastB = ((cameraX * 0.35 + w + 80) / 72).ceil();
      for (int i = firstB; i <= lastB; i++) {
        final bx = i * 72.0 - cameraX * 0.35;
        final bh = 55.0 + ((i * 43).abs() % 85);
        final bw = 44.0 + ((i * 19).abs() % 20);
        final top = h * 0.62 - bh;
        canvas.drawRect(Rect.fromLTWH(bx, top, bw, bh + 120), bldPaint);
        for (double wy = top + 10; wy < h * 0.58; wy += 16) {
          canvas.drawRect(Rect.fromLTWH(bx + 8, wy, 7, 7), winPaint);
          if (bw > 48) {
            canvas.drawRect(Rect.fromLTWH(bx + 24, wy, 7, 7), winPaint);
          }
        }
      }
    }

    // Capa intermedia
    final midPath = Path()..moveTo(0, h);
    for (double sx = 0; sx <= w + 16; sx += 16) {
      final wx = sx + cameraX * 0.45;
      final my = h * 0.64 - sin(wx * 0.0038 + 1.4) * 28 - cos(wx * 0.0071) * 12;
      midPath.lineTo(sx, my);
    }
    midPath.lineTo(w, h);
    midPath.close();
    canvas.drawPath(midPath, Paint()..color = biome.midHill.withValues(alpha: 0.62));
  }

  void _drawBiomeProps(Canvas canvas, double w) {
    final firstProp = ((cameraX - 60) / 210).floor();
    final lastProp = ((cameraX + w + 80) / 210).ceil();

    void paintSet(int biomeIdx, double alpha) {
      if (alpha <= 0.04) return;
      final ink = Paint()
        ..color = GarabuTheme.deepEspresso.withValues(alpha: 0.72 * alpha)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.8
        ..strokeCap = StrokeCap.round;

      for (int i = firstProp; i <= lastProp; i++) {
        final wx = i * 210.0 + ((i * 53).abs() % 65);
        final sx = _sx(wx);
        final sy = _sy(terrainY(wx));

        switch (biomeIdx) {
          case 0: // Pradera: arbolito garabato + florecita
            canvas.drawLine(Offset(sx, sy), Offset(sx, sy - 26), ink..strokeWidth = 3.2);
            canvas.drawCircle(
              Offset(sx, sy - 34),
              15,
              Paint()..color = const Color(0xFF81C784).withValues(alpha: 0.85 * alpha),
            );
            canvas.drawCircle(Offset(sx, sy - 34), 15, ink..strokeWidth = 1.8);
            break;
          case 1: // Desierto: cactus saguaro
            final cPaint = Paint()
              ..color = const Color(0xFF4CAF50).withValues(alpha: 0.88 * alpha)
              ..style = PaintingStyle.stroke
              ..strokeWidth = 6.5
              ..strokeCap = StrokeCap.round;
            canvas.drawLine(Offset(sx, sy), Offset(sx, sy - 34), cPaint);
            canvas.drawLine(Offset(sx, sy - 16), Offset(sx - 10, sy - 20), cPaint);
            canvas.drawLine(Offset(sx - 10, sy - 20), Offset(sx - 10, sy - 28), cPaint);
            canvas.drawLine(Offset(sx, sy - 22), Offset(sx + 10, sy - 26), cPaint);
            canvas.drawLine(Offset(sx + 10, sy - 26), Offset(sx + 10, sy - 32), cPaint);
            break;
          case 2: // Ciudad: farola cálida
            canvas.drawLine(Offset(sx, sy), Offset(sx, sy - 42), ink..strokeWidth = 2.6);
            canvas.drawLine(Offset(sx, sy - 42), Offset(sx + 10, sy - 42), ink..strokeWidth = 2.4);
            canvas.drawCircle(
              Offset(sx + 10, sy - 40),
              5,
              Paint()..color = const Color(0xFFFFE082).withValues(alpha: 0.9 * alpha),
            );
            break;
          case 3: // Otoño: árbol dorado/naranja
            canvas.drawLine(Offset(sx, sy), Offset(sx, sy - 24), ink..strokeWidth = 3.0);
            canvas.drawCircle(
              Offset(sx, sy - 33),
              15,
              Paint()
                ..color = (i.isEven ? const Color(0xFFFF7043) : const Color(0xFFFFB300))
                    .withValues(alpha: 0.88 * alpha),
            );
            canvas.drawCircle(Offset(sx, sy - 33), 15, ink..strokeWidth = 1.8);
            break;
          case 4: // Nieve: pino nevado
            final pine = Path()
              ..moveTo(sx, sy - 42)
              ..lineTo(sx - 15, sy - 6)
              ..lineTo(sx + 15, sy - 6)
              ..close();
            canvas.drawPath(
              pine,
              Paint()..color = const Color(0xFF2E7D32).withValues(alpha: 0.82 * alpha),
            );
            final cap = Path()
              ..moveTo(sx, sy - 42)
              ..lineTo(sx - 7, sy - 26)
              ..lineTo(sx + 7, sy - 26)
              ..close();
            canvas.drawPath(
              cap,
              Paint()..color = Colors.white.withValues(alpha: 0.92 * alpha),
            );
            canvas.drawPath(pine, ink..strokeWidth = 1.6);
            break;
          case 5: // Playa: palmera inclinada
            final trunk = Path()
              ..moveTo(sx, sy)
              ..quadraticBezierTo(sx + 6, sy - 22, sx + 12, sy - 40);
            canvas.drawPath(
              trunk,
              Paint()
                ..color = const Color(0xFF8D6E63).withValues(alpha: 0.9 * alpha)
                ..style = PaintingStyle.stroke
                ..strokeWidth = 4.2
                ..strokeCap = StrokeCap.round,
            );
            final leafPaint = Paint()
              ..color = const Color(0xFF43A047).withValues(alpha: 0.9 * alpha)
              ..style = PaintingStyle.stroke
              ..strokeWidth = 3.2
              ..strokeCap = StrokeCap.round;
            for (final a in [-2.6, -1.9, -0.9, -0.3]) {
              canvas.drawLine(
                Offset(sx + 12, sy - 40),
                Offset(sx + 12 + cos(a) * 18, sy - 40 + sin(a) * 13),
                leafPaint,
              );
            }
            break;
          case 6: // Noche: luciérnagas flotando
            final fy = sy - 26 - sin(clockFrame * 0.08 + i) * 10;
            canvas.drawCircle(
              Offset(sx, fy),
              6,
              Paint()..color = const Color(0xFFFFF59D).withValues(alpha: 0.35 * alpha),
            );
            canvas.drawCircle(
              Offset(sx, fy),
              2.6,
              Paint()..color = const Color(0xFFFFF59D).withValues(alpha: 0.95 * alpha),
            );
            break;
          case 7: // Volcán: roca volcánica con brillo cálido
            final rock = Path()
              ..moveTo(sx - 14, sy)
              ..lineTo(sx - 5, sy - 24)
              ..lineTo(sx + 8, sy - 18)
              ..lineTo(sx + 16, sy)
              ..close();
            canvas.drawPath(
              rock,
              Paint()..color = const Color(0xFF4E342E).withValues(alpha: 0.9 * alpha),
            );
            canvas.drawPath(rock, ink..strokeWidth = 1.6);
            break;
          case 8: // Nubes: destello estrellita pastel
            final fy = sy - 28;
            canvas.drawCircle(
              Offset(sx, fy),
              4.2,
              Paint()..color = const Color(0xFFFF80AB).withValues(alpha: 0.72 * alpha),
            );
            break;
          case 9: // Espacio Lunar: bandera o roca lunar
            canvas.drawLine(Offset(sx, sy), Offset(sx, sy - 28), ink..strokeWidth = 2.0);
            canvas.drawRect(
              Rect.fromLTWH(sx, sy - 28, 14, 9),
              Paint()..color = const Color(0xFF80D8FF).withValues(alpha: 0.85 * alpha),
            );
            break;
        }
      }
    }

    paintSet(biome.current.index, 1.0 - biome.t);
    if (biome.t > 0.02 && biome.next.index != biome.current.index) {
      paintSet(biome.next.index, biome.t);
    }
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

    // Coordenadas exactas de las 2 ruedas en pantalla (apoyadas sobre la superficie, 0 clipping!)
    final cosA = cos(carAngle);
    final rearWheelScreen = Offset(_sx(carX - cosA * wheelHalfSpan), _sy(rearWheelWorldY));
    final frontWheelScreen = Offset(_sx(carX + cosA * wheelHalfSpan), _sy(frontWheelWorldY));

    // Puntos de anclaje de suspensión en el chasis rotado
    Offset chassisPoint(double lx, double ly) {
      final rot = -carAngle;
      return Offset(
        cx + lx * cos(rot) - ly * sin(rot),
        cy + lx * sin(rot) + ly * cos(rot),
      );
    }

    // 1. Amortiguadores conectando el chasis a las ruedas reales
    final strutPaint = Paint()
      ..color = const Color(0xFF5D4037)
      ..strokeWidth = 3.2
      ..strokeCap = StrokeCap.round;
    canvas.drawLine(chassisPoint(-28, 4), rearWheelScreen, strutPaint);
    canvas.drawLine(chassisPoint(28, 4), frontWheelScreen, strutPaint);

    // 2. Haz de luz del faro delantero durante la noche o el espacio!
    if (biome.nightAlpha > 0.1) {
      canvas.save();
      canvas.translate(cx, cy);
      canvas.rotate(-carAngle);
      final beam = Path()
        ..moveTo(44, -4)
        ..lineTo(155, -34)
        ..lineTo(155, 28)
        ..close();
      canvas.drawPath(
        beam,
        Paint()..color = const Color(0xFFFFF59D).withValues(alpha: 0.22 * biome.nightAlpha),
      );
      canvas.restore();
    }

    // 3. Carrocería jeep/buggy estilo garabato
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

    // Barra antivuelco sutil atrás de Garabu
    canvas.drawLine(const Offset(-22, -16), const Offset(-28, -32), ink..strokeWidth = 2.8);
    canvas.drawLine(const Offset(-28, -32), const Offset(-14, -32), ink..strokeWidth = 2.8);

    // Chasis
    final bodyPath = Path()
      ..moveTo(-44, 7)
      ..lineTo(-42, -16)
      ..lineTo(-14, -18)
      ..lineTo(-6, -12)
      ..lineTo(18, -12)
      ..lineTo(28, -22)
      ..lineTo(44, -8)
      ..lineTo(46, 7)
      ..close();
    canvas.drawPath(bodyPath, Paint()..color = const Color(0xFFE57373));
    canvas.drawPath(bodyPath, ink..strokeWidth = 2.6);

    // Franja crema
    canvas.drawLine(
      const Offset(-38, -3),
      const Offset(42, -3),
      Paint()
        ..color = const Color(0xFFFFF8E1)
        ..strokeWidth = 4.0
        ..strokeCap = StrokeCap.round,
    );

    // Faro delantero
    canvas.drawCircle(const Offset(43, -4), 4.4, Paint()..color = const Color(0xFFFFD54F));
    canvas.drawCircle(const Offset(43, -4), 4.4, ink..strokeWidth = 1.6);

    canvas.restore();

    // 4. Dos ruedas grandes exactamente sobre el terreno (cero clipping!)
    _drawWheel(canvas, rearWheelScreen, wheelRadius);
    _drawWheel(canvas, frontWheelScreen, wheelRadius);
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
