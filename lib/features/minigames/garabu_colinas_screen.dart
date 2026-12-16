import 'dart:math';
import 'dart:typed_data';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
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
  final double t;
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

  static HillBiomeBlend forMeters(
    int meters, {
    List<HillBiomeSpec>? order,
    int spanMeters = 1000,
  }) {
    final list = (order != null && order.isNotEmpty) ? order : kHillBiomes;
    final double span = spanMeters.toDouble();
    final double fadeWindow = min(180.0, span * 0.24);
    final clamped = meters < 0 ? 0 : meters;
    final rawStage = clamped ~/ spanMeters;
    final bool hasCustomOrder = order != null && order.isNotEmpty;
    final idx = hasCustomOrder
        ? (rawStage % list.length)
        : rawStage.clamp(0, list.length - 1);
    final nextIdx = hasCustomOrder
        ? ((rawStage + 1) % list.length)
        : (idx + 1).clamp(0, list.length - 1);
    final within = clamped - (rawStage * spanMeters);
    final rawT = (idx == nextIdx)
        ? 0.0
        : ((within - (span - fadeWindow)) / fadeWindow).clamp(0.0, 1.0);
    final t = rawT * rawT * (3.0 - 2.0 * rawT);

    final a = list[idx];
    final b = list[nextIdx];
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

/// Obstáculos y peligros únicos según el escenario.
enum HillHazardType {
  rock,      // Pradera: roca que levanta la nariz del carro si vas muy rápido
  quicksand, // Desierto / Playa: arenas movedizas que frenan y hunden
  pothole,   // Ciudad / Noche: bache profundo que sacude y voltea si no frenas
  log,       // Otoño / Noche: tronco caído que exige salto o equilibrio
  ice,       // Nieve: placa de hielo resbalosa (pierdes tracción)
  lava,      // Volcán: grieta de lava que lanza hacia arriba y quema gasolina
  updraft,   // Reino de Nubes: ráfaga ascendente que te eleva (cuidado al caer!)
  crater,    // Espacio: cráter lunar profundo con baja gravedad
}

class _HillHazard {
  final double worldX;
  final double width;
  final HillHazardType type;
  int lastHitFrame = -999;

  _HillHazard({
    required this.worldX,
    required this.width,
    required this.type,
  });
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

/// Minijuego pulido y fluido a 60 FPS inspirado en Hill Drive de Pou:
/// - Aislamiento de repintado (`ValueNotifier` + `RepaintBoundary`) -> 60 FPS constantes en Ciudad y todos los biomas
/// - Nubes en espacio de mundo (jamás se reinician ni parpadean)
/// - Pedales multitáctiles sin vibración molesta con cambio claro de tono al presionar
/// - 10 escenarios con degradado cada 1,000m + obstáculos únicos por bioma (arenas movedizas, baches, troncos, hielo, lava, ráfagas, cráteres)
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

class _GarabuColinasScreenState extends ConsumerState<GarabuColinasScreen>
    with SingleTickerProviderStateMixin {
  static const List<String> _fruitKeys = [
    'manzana',
    'naranja',
    'pera',
    'pina',
    'banano',
    'uva',
    'agua',
  ];

  static const double _wheelRadius = 15.5;
  static const double _wheelHalfSpan = 31.0;
  static const double _chassisRestHeight = 20.0;
  static const double _pxPerMeter = 14.0;
  static const int _biomeSpanMeters = 750;

  final Random _rng = Random();
  // Semillas procedurales aleatorias por partida (cada mapa y orden de escenarios es único!)
  List<HillBiomeSpec> _biomeOrder = List<HillBiomeSpec>.from(kHillBiomes);
  double _phase1 = 0.0;
  double _phase2 = 1.1;
  double _phase3 = -0.5;
  double _phase4 = 0.4;
  double _freqJitter = 1.0;
  late Map<String, Uint8List> _decodedFruits;
  final Map<String, ui.Image> _fruitUiImages = {};
  late final AudioService _audio;
  late final GameMusicHandle _music;
  Ticker? _ticker;
  Duration _lastElapsed = Duration.zero;

  // Notificadores ligeros para no reconstruir el Scaffold/Avatar 60 veces por segundo
  final ValueNotifier<int> _frameTick = ValueNotifier<int>(0);
  final ValueNotifier<int> _hudTick = ValueNotifier<int>(0);

  // Control multitáctil exacto por pointer ID (cero fallos y cero vibración molesta)
  final Set<int> _gasPointers = {};
  final Set<int> _brakePointers = {};
  bool get _gasDown => _gasPointers.isNotEmpty;
  bool get _brakeDown => _brakePointers.isNotEmpty;

  bool _gameOver = false;

  // Estado físico del carrito
  double _carX = 120.0;
  double _carY = 40.0;
  double _vx = 0.0;
  double _vy = 0.0;
  double _angle = 0.0;
  double _angVel = 0.0;
  double _wheelSpin = 0.0;
  double _rearWheelWorldY = 15.5;
  double _frontWheelWorldY = 15.5;
  bool _isAirborne = false;
  bool _wasAirborne = false;
  double _airFlipAccum = 0.0;
  double _cameraLookAhead = 0.0;
  double _smoothedCamY = 0.0;

  // Combustible, puntaje, peligros y biomas
  double _fuel = 1.0;
  double _emptyFuelStallSec = 0.0;
  int _maxMeters = 0;
  int _bonusPoints = 0;
  int _lastAnnouncedBiome = 0;
  String? _biomeBannerText;
  double _biomeBannerAlpha = 0.0;
  double _nextSpawnX = 340.0;
  double _nextFuelX = 690.0;
  double _nextHazardX = 3900.0; // arranca cerca de ~270m
  int _frame = 0;

  // Avatar cacheado en RepaintBoundary para máximo rendimiento
  late Widget _cachedPetDriver;

  final List<_HillPickup> _pickups = [];
  final List<_HillHazard> _hazards = [];
  final List<_ParticlePuff> _puffs = [];
  final List<_FloatingText> _popups = [];

  int get _score => _maxMeters + _bonusPoints;

  @override
  void initState() {
    super.initState();
    _audio = ref.read(audioServiceProvider);
    _music = GameMusicHandle.start(ref, GameMusicMode.chill);
    _decodedFruits = decodePetFruits(widget.pet);
    _decodeFruitUiImages();
    _cachedPetDriver = RepaintBoundary(
      child: GarabuPetAvatar(
        pet: widget.pet,
        size: 52,
        emotion: PetEmotion.happy,
        eyesOpen: true,
      ),
    );
    _ticker = createTicker(_onTicker);
    _reset(notify: false);
  }

  Future<void> _decodeFruitUiImages() async {
    for (final entry in _decodedFruits.entries) {
      try {
        final codec = await ui.instantiateImageCodec(
          entry.value,
          targetWidth: 72,
          targetHeight: 72,
        );
        final frame = await codec.getNextFrame();
        if (!mounted) {
          frame.image.dispose();
          return;
        }
        _fruitUiImages[entry.key] = frame.image;
      } catch (_) {}
    }
    if (mounted) _frameTick.value++;
  }

  void _onTicker(Duration elapsed) {
    if (!mounted || _gameOver) return;
    final dtSec = _lastElapsed == Duration.zero
        ? 0.016
        : ((elapsed - _lastElapsed).inMicroseconds / 1000000.0).clamp(0.004, 0.033);
    _lastElapsed = elapsed;
    _step(dtSec);
  }

  /// Altura procedural aleatoria del terreno (+Y hacia arriba): cada partida genera
  /// colinas diferentes con dificultad progresiva justa (jamás paredes imposibles).
  double _terrainY(double wx) {
    if (wx <= 180.0) return 0.0;
    final blend = ((wx - 180.0) / 360.0).clamp(0.0, 1.0);
    final smoothBlend = blend * blend * (3.0 - 2.0 * blend);
    final meters = max(0.0, (wx - 120.0) / _pxPerMeter);
    final difficulty = (1.0 + (meters / 1350.0)).clamp(1.0, 2.30);
    final amp = 32.0 * difficulty;
    final f = _freqJitter;
    final h = sin(wx * 0.0044 * f + _phase1) * amp +
        sin(wx * 0.0091 * f + _phase2) * (amp * 0.36) +
        cos(wx * 0.0022 * f + _phase3) * (amp * 0.44) +
        sin(wx * 0.0145 * f + _phase4) *
            (amp * 0.11 * ((meters - 320) / 700).clamp(0.0, 1.0));
    return h * smoothBlend;
  }

  HillHazardType _hazardTypeForBiome(int biomeIdx) {
    switch (biomeIdx) {
      case 0:
        return HillHazardType.rock;
      case 1:
        return HillHazardType.quicksand;
      case 2:
        return HillHazardType.pothole;
      case 3:
        return HillHazardType.log;
      case 4:
        return HillHazardType.ice;
      case 5:
        return HillHazardType.quicksand;
      case 6:
        return _rng.nextBool() ? HillHazardType.pothole : HillHazardType.log;
      case 7:
        return HillHazardType.lava;
      case 8:
        return HillHazardType.updraft;
      default:
        return HillHazardType.crater;
    }
  }

  void _reset({bool notify = true}) {
    _ticker?.stop();
    _music.resetToInitial();
    _lastElapsed = Duration.zero;
    _gameOver = false;
    _gasPointers.clear();
    _brakePointers.clear();

    // Nueva semilla procedural de colinas + orden aleatorio de los 10 escenarios en cada partida
    _biomeOrder = List<HillBiomeSpec>.from(kHillBiomes)..shuffle(_rng);
    _phase1 = _rng.nextDouble() * pi * 2;
    _phase2 = _rng.nextDouble() * pi * 2;
    _phase3 = _rng.nextDouble() * pi * 2;
    _phase4 = _rng.nextDouble() * pi * 2;
    _freqJitter = 0.90 + _rng.nextDouble() * 0.20;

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
    final isEn = ref.read(appStringsProvider).locale.languageCode == 'en';
    _biomeBannerText = _biomeOrder.first.name(isEn);
    _biomeBannerAlpha = 1.0;
    _nextSpawnX = 340.0;
    _nextFuelX = 690.0;
    _nextHazardX = 120.0 + 240.0 * _pxPerMeter; // primer obstáculo a los ~240m
    _frame = 0;
    _pickups.clear();
    _hazards.clear();
    _puffs.clear();
    _popups.clear();
    _ensureWorldSpawned();
    if (notify && mounted) {
      _hudTick.value++;
      _frameTick.value++;
      setState(() {});
    }
    _audio.startEngineLoop();
    _ticker?.start();
  }

  void _ensureWorldSpawned() {
    final targetX = _carX + 1650.0;

    // 1. Frutas y bidones de gasolina
    while (_nextSpawnX < targetX) {
      if (_nextSpawnX >= _nextFuelX) {
        _pickups.add(_HillPickup(
          worldX: _nextSpawnX,
          yOffset: 28.0,
          isFuel: true,
        ));
        // Bidones ligeramente más espaciados conforme avanzas para exigir buena conducción
        final meters = max(0.0, (_nextSpawnX - 120.0) / _pxPerMeter);
        final extraGap = (meters * 0.045).clamp(0.0, 170.0);
        _nextFuelX = _nextSpawnX + 610.0 + extraGap + _rng.nextDouble() * 140.0;
        _nextSpawnX += 160.0;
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
        _nextSpawnX += count * 56.0 + 150.0 + _rng.nextDouble() * 95.0;
      }
    }
    _pickups.removeWhere((p) => p.collected || p.worldX < _carX - 520.0);

    // 2. Obstáculos creativos únicos por bioma (respetando el orden aleatorio de esta partida
    // y evitando arenas movedizas en subidas empinadas para que jamás sean imposibles)
    while (_nextHazardX < targetX) {
      final meters = max(0, ((_nextHazardX - 120.0) / _pxPerMeter).floor());
      final stageIdx = (meters ~/ _biomeSpanMeters) % _biomeOrder.length;
      final biomeSpec = _biomeOrder[stageIdx];
      var hType = _hazardTypeForBiome(biomeSpec.index);

      // Si es arena movediza en una subida empinada, cambiarla por una piedra o terreno plano
      if (hType == HillHazardType.quicksand) {
        final slope = (_terrainY(_nextHazardX + 52) - _terrainY(_nextHazardX - 52)) / 104.0;
        if (slope > 0.14 || slope < -0.35) {
          hType = HillHazardType.rock;
        }
      }

      final hWidth = hType == HillHazardType.quicksand
          ? 86.0
          : (hType == HillHazardType.ice || hType == HillHazardType.updraft)
              ? 112.0
              : (hType == HillHazardType.pothole ||
                      hType == HillHazardType.crater ||
                      hType == HillHazardType.lava)
                  ? 62.0
                  : 34.0;
      _hazards.add(_HillHazard(worldX: _nextHazardX, width: hWidth, type: hType));
      final baseSpacing = (560.0 - (meters * 0.04) - _music.chaosLevel * 38.0).clamp(240.0, 560.0);
      final extraSandGap = hType == HillHazardType.quicksand ? 250.0 : 0.0;
      _nextHazardX += baseSpacing + extraSandGap + _rng.nextDouble() * 190.0;
    }
    _hazards.removeWhere((hz) => hz.worldX < _carX - 560.0);
  }

  void _step(double dt) {
    if (!mounted || _gameOver) return;
    _frame++;

    final biomeBlend = HillBiomeBlend.forMeters(
      _maxMeters,
      order: _biomeOrder,
      spanMeters: _biomeSpanMeters,
    );

    final chaos = _music.chaosLevel;
    final chaosSpeedBoost = 1.0 + chaos * 0.11;
    final chaosMaxSpeed = 560.0 + chaos * 75.0;
    final chaosJoltBoost = 1.0 + chaos * 0.08;

    // 1. Consumo de combustible exigente (escala con el nivel de Caos)
    final drainRate = (_gasDown
        ? 0.062
        : (_brakeDown ? 0.045 : 0.020)) * (1.0 + chaos * 0.07);
    _fuel = (_fuel - drainRate * dt).clamp(0.0, 1.0);
    final hasFuel = _fuel > 0.0;

    // 2. Verificar si estamos sobre algún obstáculo del bioma actual
    bool onQuicksand = false;
    bool onIce = false;
    for (final hz in _hazards) {
      final dx = (_carX - hz.worldX).abs();
      if (dx > hz.width * 0.56) continue;
      final groundAtHz = _terrainY(hz.worldX);
      final nearGround = (_carY - _chassisRestHeight - _wheelRadius) <= groundAtHz + 24.0;

      switch (hz.type) {
        case HillHazardType.quicksand:
          if (nearGround) {
            onQuicksand = true;
            // Freno arenoso justo (dependiente de dt, jamás atrapa de forma imposible)
            if (_vx > 110.0) {
              _vx *= (1.0 - 1.45 * dt).clamp(0.85, 0.99);
            }
            if (_frame % 7 == 0) {
              _puffs.add(_ParticlePuff(
                worldX: _carX + (_rng.nextDouble() - 0.5) * 32,
                worldY: groundAtHz + 4,
                vx: -_vx * 0.15,
                vy: 28,
                radius: 4.5,
                color: const Color(0xFFD99B4E),
              ));
            }
          }
          break;
        case HillHazardType.ice:
          if (nearGround) {
            onIce = true;
          }
          break;
        case HillHazardType.rock:
        case HillHazardType.log:
          if (nearGround && _frame - hz.lastHitFrame > 26 && _vx.abs() > 85) {
            hz.lastHitFrame = _frame;
            // Golpear piedra/tronco muy rápido levanta fuerte la nariz -> obliga a controlar el ángulo!
            final kick = (_vx.abs() / 360.0).clamp(0.4, 1.45) * chaosJoltBoost;
            _vy = max(_vy, 145.0 * kick);
            _angVel += (hz.type == HillHazardType.log ? 2.6 : 2.0) * kick;
            _vx *= 0.80;
            ref.read(audioServiceProvider).playCrack();
          }
          break;
        case HillHazardType.pothole:
        case HillHazardType.crater:
          if (nearGround && _frame - hz.lastHitFrame > 28 && _vx.abs() > 110) {
            hz.lastHitFrame = _frame;
            // Bache/cráter hunde la trompa hacia adelante si entras sin frenar
            final jolt = (_vx.abs() / 340.0).clamp(0.45, 1.5) * chaosJoltBoost;
            _vx *= 0.72;
            _vy = max(_vy, 110.0 * jolt);
            _angVel -= 2.5 * jolt;
            ref.read(audioServiceProvider).playCrack();
            final s = ref.read(appStringsProvider);
            _popups.add(_FloatingText(
              screenX: 0.42,
              screenY: 0.44,
              text: hz.type == HillHazardType.pothole
                  ? s.tr('¡Bache!', 'Pothole!')
                  : s.tr('¡Cráter!', 'Crater!'),
              color: const Color(0xFFD84315),
            ));
          }
          break;
        case HillHazardType.lava:
          if (nearGround && _frame - hz.lastHitFrame > 32) {
            hz.lastHitFrame = _frame;
            _vy = max(_vy, 210.0);
            _angVel += 2.2;
            _fuel = (_fuel - 0.11).clamp(0.0, 1.0);
            ref.read(audioServiceProvider).playBomb();
            final s = ref.read(appStringsProvider);
            _popups.add(_FloatingText(
              screenX: 0.40,
              screenY: 0.40,
              text: s.tr('¡Lava -Fuel!', 'Lava -Fuel!'),
              color: const Color(0xFFE53935),
            ));
          }
          break;
        case HillHazardType.updraft:
          // Ráfaga ascendente en Reino de Nubes: eleva el carro con viento!
          if ((_carY - groundAtHz) < 210.0) {
            _vy += 980.0 * dt;
            if (_frame % 5 == 0) {
              _puffs.add(_ParticlePuff(
                worldX: hz.worldX + (_rng.nextDouble() - 0.5) * hz.width * 0.7,
                worldY: groundAtHz + 10,
                vx: 0,
                vy: 150,
                radius: 5.5,
                color: Colors.white.withValues(alpha: 0.75),
              ));
            }
          }
          break;
      }
    }

    // 3. Posición exacta de las 2 ruedas respecto al chasis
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

    // 4. Gravedad adaptada al bioma
    final gravity = 710.0 * biomeBlend.gravityScale;
    _vy -= gravity * dt;

    if (anyGround) {
      if (_wasAirborne && _vy < -175) {
        final dustCol = Color.lerp(biomeBlend.surface, Colors.white, 0.35)!;
        for (int i = 0; i < 4; i++) {
          _puffs.add(_ParticlePuff(
            worldX: _carX + (_rng.nextDouble() - 0.5) * 52,
            worldY: _terrainY(_carX) + 4,
            vx: (_rng.nextDouble() - 0.5) * 85,
            vy: 24 + _rng.nextDouble() * 42,
            radius: 4.5 + _rng.nextDouble() * 3.0,
            color: dustCol,
          ));
        }
      }

      if (_isAirborne && _airFlipAccum.abs() >= pi * 1.65) {
        final flips = (_airFlipAccum.abs() / (pi * 1.75)).floor().clamp(1, 3);
        final bonus = flips * 100;
        _bonusPoints += bonus;
        ref.read(audioServiceProvider).playCombo();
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

      final sinkOffset = onQuicksand ? 5.5 : 0.0;
      final targetChassisY = ((groundRearCenter + groundFrontCenter) * 0.5) +
          _chassisRestHeight * max(0.35, cosA.abs()) -
          sinkOffset;

      if (_carY < targetChassisY) {
        final depth = targetChassisY - _carY;
        _vy += depth * 22.0 * dt;
        _carY += depth * 0.58;
        if (_vy < 0) _vy *= 0.22;
      }

      // Alinear chasis a la pendiente (en hielo gira más suelto y cuesta mantener control)
      double angleDiff = slopeAngle - _angle;
      while (angleDiff > pi) {
        angleDiff -= 2 * pi;
      }
      while (angleDiff < -pi) {
        angleDiff += 2 * pi;
      }
      _angVel += angleDiff * (onIce ? 18.0 : 25.0) * dt;
      _angVel *= onIce ? 0.88 : 0.78;

      _vx -= sin(slopeAngle) * 370.0 * biomeBlend.gravityScale * dt;

      final grip = onIce ? 0.48 : (onQuicksand ? 0.78 : 1.0);
      if (_gasDown && hasFuel) {
        final accel = (rearTouch ? 580.0 : 285.0) * grip * chaosSpeedBoost;
        _vx += cos(slopeAngle) * accel * dt;
        // En arenas movedizas siempre conserva tracción mínima para poder salir acelerando
        if (onQuicksand && _vx < 95.0) {
          _vx += 180.0 * dt;
        }
        // Torque más marcado en subidas: acelerar a lo loco en una cuesta empinada puede hacer caballito y voltearte!
        final wheelieTorque = 1.45 + max(0.0, sin(slopeAngle)) * 2.2;
        _angVel += wheelieTorque * dt;
        if (_frame % 5 == 0) {
          _puffs.add(_ParticlePuff(
            worldX: rearX - cosA * 18,
            worldY: _carY - sinA * 10 - 2,
            vx: -46 - _rng.nextDouble() * 28,
            vy: 16 + _rng.nextDouble() * 20,
            radius: 4.5 + _rng.nextDouble() * 3.0,
            color: Colors.white.withValues(alpha: 0.75),
          ));
        }
      } else if (_brakeDown && hasFuel) {
        if (_vx > 20) {
          _vx -= 690.0 * grip * dt;
        } else {
          _vx -= cos(slopeAngle) * 370.0 * grip * dt;
        }
        _angVel -= 1.25 * dt;
      } else {
        _vx *= onIce ? 0.998 : 0.990;
      }

      // Despegue real al coronar crestas con velocidad
      if (_vx > 140 && sin(slopeAngle) > 0.14 && rearTouch && frontTouch) {
        final launchVy = _vx * sin(slopeAngle) * 0.88;
        if (launchVy > _vy) {
          _vy = launchVy;
        }
      }
    } else {
      // En el aire: el torque de GAS/FRENO rota con fuerza (fácil voltearse si no sueltas GAS en saltos!)
      _wasAirborne = true;
      _isAirborne = true;
      if (_gasDown) {
        _angVel += 5.4 * dt;
      }
      if (_brakeDown) {
        _angVel -= 5.4 * dt;
      }
      _angVel *= 0.974;
      _airFlipAccum += _angVel * dt;
    }

    _vx = _vx.clamp(-240.0, chaosMaxSpeed);
    _angVel = _angVel.clamp(-7.4, 7.4);

    _carX += _vx * dt;
    _carY += _vy * dt;
    _angle += _angVel * dt;
    _wheelSpin += (_vx * dt) / _wheelRadius;

    if (_carX < 75.0) {
      _carX = 75.0;
      if (_vx < 0) _vx = 0;
    }

    // Altura exacta de las llantas (nunca traspasan el pasto, salvo hundirse ligeramente en arenas movedizas)
    final nCosA = cos(_angle);
    final nSinA = sin(_angle);
    final nextRearX = _carX - nCosA * _wheelHalfSpan;
    final nextFrontX = _carX + nCosA * _wheelHalfSpan;
    final nomRearY = _carY - nSinA * _wheelHalfSpan - nCosA * _chassisRestHeight;
    final nomFrontY = _carY + nSinA * _wheelHalfSpan - nCosA * _chassisRestHeight;
    final sinkPx = onQuicksand ? 5.0 : 0.0;
    _rearWheelWorldY = max(nomRearY, _terrainY(nextRearX) + _wheelRadius - sinkPx);
    _frontWheelWorldY = max(nomFrontY, _terrainY(nextFrontX) + _wheelRadius - sinkPx);

    final targetLookAhead = (_vx * 0.075).clamp(-10.0, 38.0);
    _cameraLookAhead += (targetLookAhead - _cameraLookAhead) * 0.08;
    _smoothedCamY += ((_carY - 12.0) - _smoothedCamY) * 0.14;

    // Motor continuo sutil y fluido que sube de fuerza al acelerar
    _audio.updateEngineLoop(
      speed01: (_vx.abs() / 560.0).clamp(0.0, 1.0),
      accelerating: _gasDown && hasFuel,
      braking: _brakeDown && hasFuel,
    );

    // 5. Detección de volcadura (golpe de cabeza real — más fiel y exigente!)
    final headX = _carX - sin(_angle) * 38.0;
    final headY = _carY + cos(_angle) * 38.0;
    final headGround = _terrainY(headX);
    if (cos(_angle) < -0.18 && headY <= headGround + 16.0) {
      _endGame();
      return;
    }

    // 6. Sin gasolina y detenido
    if (_fuel <= 0.0) {
      if (_vx.abs() < 28.0) {
        _emptyFuelStallSec += dt;
        if (_emptyFuelStallSec >= 1.0) {
          _endGame();
          return;
        }
      } else {
        _emptyFuelStallSec = 0.0;
      }
    }

    // 7. Metros y transición de bioma aleatorio cada 750m
    final meters = max(0, ((_carX - 120.0) / _pxPerMeter).floor());
    bool hudDirty = false;
    if (meters > _maxMeters) {
      _maxMeters = meters;
      final s = ref.read(appStringsProvider);
      if (_maxMeters >= 7500) {
        _music.setChaosLevel(4, label: s.tr('7,500 m · Sin Frenos', '7,500 m · No Brakes'));
      } else if (_maxMeters >= 5000) {
        _music.setChaosLevel(3, label: s.tr('5,000 m · Extremo', '5,000 m · Extreme'));
      } else if (_maxMeters >= 3000) {
        _music.setChaosLevel(2, label: s.tr('3,000 m · Peligro', '3,000 m · Danger'));
      } else if (_maxMeters >= 1500) {
        _music.setChaosLevel(1, label: s.tr('1,500 m · Turbo', '1,500 m · Turbo'));
      }
      hudDirty = true;
      final curStage = _maxMeters ~/ _biomeSpanMeters;
      if (curStage > _lastAnnouncedBiome) {
        _lastAnnouncedBiome = curStage;
        final isEn = ref.read(appStringsProvider).locale.languageCode == 'en';
        final nextSpec = _biomeOrder[curStage % _biomeOrder.length];
        _biomeBannerText =
            '${nextSpec.name(isEn)} · ${curStage * _biomeSpanMeters}m';
        _biomeBannerAlpha = 1.0;
      }
    }
    if (_biomeBannerAlpha > 0) {
      _biomeBannerAlpha = (_biomeBannerAlpha - dt * 0.32).clamp(0.0, 1.0);
      if (_biomeBannerAlpha <= 0) _biomeBannerText = null;
    }

    // 8. Recolección de bidones y frutas
    bool pickedFuelThisFrame = false;
    bool pickedFruitThisFrame = false;
    for (final p in _pickups) {
      if (p.collected) continue;
      final py = _terrainY(p.worldX) + p.yOffset;
      final dist = sqrt(pow(p.worldX - _carX, 2) + pow(py - _carY, 2));
      if (dist < 50.0) {
        p.collected = true;
        hudDirty = true;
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
      ref.read(audioServiceProvider).playPowerUp();
    }
    if (pickedFruitThisFrame) {
      ref.read(audioServiceProvider).playCoin();
    }

    // 9. Partículas (límite máximo para mantener 60 FPS en móvil)
    if (_puffs.length > 26) {
      _puffs.removeRange(0, _puffs.length - 26);
    }
    for (final pf in _puffs) {
      pf.worldX += pf.vx * dt;
      pf.worldY += pf.vy * dt;
      pf.radius += 7.0 * dt;
      pf.life -= 1.95 * dt;
    }
    _puffs.removeWhere((p) => p.life <= 0);

    for (final pop in _popups) {
      pop.screenY -= 0.14 * dt;
      pop.life -= 1.25 * dt;
    }
    _popups.removeWhere((p) => p.life <= 0);

    _ensureWorldSpawned();

    // Repintar SOLO el mundo a 60Hz y el HUD a ~10Hz (elimina el lag en Ciudad y móviles!)
    _frameTick.value++;
    if (hudDirty || _frame % 6 == 0) {
      _hudTick.value++;
    }
  }

  void _endGame() {
    if (_gameOver) return;
    _gameOver = true;
    _ticker?.stop();
    _audio.stopEngineLoop();
    _gasPointers.clear();
    _brakePointers.clear();
    _audio.playBomb();
    _hudTick.value++;
    _frameTick.value++;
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
    _ticker?.dispose();
    _audio.stopEngineLoop();
    _music.dispose();
    for (final img in _fruitUiImages.values) {
      img.dispose();
    }
    _fruitUiImages.clear();
    _frameTick.dispose();
    _hudTick.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = ref.watch(appStringsProvider);
    final isEn = s.locale.languageCode == 'en';

    return Scaffold(
      backgroundColor: const Color(0xFF90CAF9),
      body: SafeArea(
        child: Column(
          children: [
            // HUD superior actualizado únicamente a ~10Hz / cambios (cero rebuilds innecesarios)
            ValueListenableBuilder<int>(
              valueListenable: _hudTick,
              builder: (_, __, ___) {
                final lowFuel = _fuel < 0.25;
                return MinigameHudBar(
                  onClose: () {
                    _ticker?.stop();
                    _audio.stopEngineLoop();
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
                );
              },
            ),

            // Escena del juego aislada en su propio ValueListenableBuilder + pedales independientes
            Expanded(
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final w = constraints.maxWidth;
                  final h = constraints.maxHeight;

                  return Stack(
                    clipBehavior: Clip.hardEdge,
                    children: [
                      // Capa de juego a 60 FPS sin tocar los pedales ni el HUD
                      Positioned.fill(
                        child: ValueListenableBuilder<int>(
                          valueListenable: _frameTick,
                          builder: (_, __, ___) {
                            final biomeBlend = HillBiomeBlend.forMeters(
      _maxMeters,
      order: _biomeOrder,
      spanMeters: _biomeSpanMeters,
    );
                            // Margen izquierdo seguro para que el carrito y el Garabu SIEMPRE se vean completos al acelerar
                            final minCarScreenX = max(98.0, w * 0.27);
                            final desiredCarScreenX =
                                (w * 0.34 - _cameraLookAhead).clamp(minCarScreenX, w * 0.38);
                            final cameraX = _carX - desiredCarScreenX;
                            final baseGroundScreenY = h * 0.65;
                            final cameraY = _smoothedCamY;

                            double worldToScreenX(double wx) => wx - cameraX;
                            double worldToScreenY(double wy) =>
                                baseGroundScreenY - (wy - cameraY);

                            final carScreenX = worldToScreenX(_carX);
                            final carScreenY = worldToScreenY(_carY);
                            final kmh = (_vx.abs() * 0.16).round();

                            return Stack(
                              clipBehavior: Clip.hardEdge,
                              children: [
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
                                      hazards: _hazards,
                                      fruitImages: _fruitUiImages,
                                      clockFrame: _frame,
                                    ),
                                  ),
                                ),

                                // Tu Garabu sentado conduciendo (cacheado en GPU via RepaintBoundary)
                                Positioned(
                                  left: carScreenX - 27,
                                  top: carScreenY - 52,
                                  child: IgnorePointer(
                                    child: Transform(
                                      alignment: const Alignment(0, 1.0),
                                      transform: Matrix4.identity()..rotateZ(-_angle),
                                      child: _cachedPetDriver,
                                    ),
                                  ),
                                ),

                                // Bioma actual + velocidad
                                Positioned(
                                  left: 12,
                                  top: 8,
                                  child: IgnorePointer(
                                    child: Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 9,
                                        vertical: 4,
                                      ),
                                      decoration: BoxDecoration(
                                        color: Colors.white.withValues(alpha: 0.85),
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

                                // Banner suave al cambiar de escenario cada 1,000m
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
                                              color: GarabuTheme.deepEspresso
                                                  .withValues(alpha: 0.82),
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

                                // Textos flotantes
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
                                            fontSize: 17,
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
                              ],
                            );
                          },
                        ),
                      ),

                      // Pedal izquierdo: FRENO / REVERSA (sin vibración, multitáctil exacto, tono oscuro al presionar)
                      Positioned(
                        left: 14,
                        bottom: 16,
                        child: _buildPedalButton(
                          label: s.tr('FRENO', 'BRAKE'),
                          icon: Icons.fast_rewind_rounded,
                          pressed: _brakeDown,
                          idleColor: const Color(0xFFE53935),
                          pressedColor: const Color(0xFF8E0000),
                          onPointerAdd: (id) {
                            setState(() => _brakePointers.add(id));
                          },
                          onPointerRemove: (id) {
                            setState(() => _brakePointers.remove(id));
                          },
                        ),
                      ),

                      // Pedal derecho: ACELERADOR / GAS
                      Positioned(
                        right: 14,
                        bottom: 16,
                        child: _buildPedalButton(
                          label: s.tr('GAS', 'GAS'),
                          icon: Icons.fast_forward_rounded,
                          pressed: _gasDown,
                          idleColor: const Color(0xFF43A047),
                          pressedColor: const Color(0xFF1B5E20),
                          onPointerAdd: (id) {
                            setState(() => _gasPointers.add(id));
                          },
                          onPointerRemove: (id) {
                            setState(() => _gasPointers.remove(id));
                          },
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
    required Color idleColor,
    required Color pressedColor,
    required ValueChanged<int> onPointerAdd,
    required ValueChanged<int> onPointerRemove,
  }) {
    return Listener(
      behavior: HitTestBehavior.opaque,
      onPointerDown: (e) => onPointerAdd(e.pointer),
      onPointerUp: (e) => onPointerRemove(e.pointer),
      onPointerCancel: (e) => onPointerRemove(e.pointer),
      child: Transform.translate(
        offset: Offset(0, pressed ? 4.0 : 0.0),
        child: Container(
          width: 108,
          height: 74,
          decoration: BoxDecoration(
            color: pressed ? pressedColor : idleColor.withValues(alpha: 0.90),
            borderRadius: BorderRadius.circular(20),
            border: Border.all(
              color: pressed ? const Color(0xFFFFF59D) : Colors.white,
              width: pressed ? 3.2 : 2.2,
            ),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: pressed ? 0.08 : 0.24),
                blurRadius: pressed ? 2 : 9,
                offset: Offset(0, pressed ? 1 : 5),
              ),
            ],
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                icon,
                color: pressed ? const Color(0xFFFFF59D) : Colors.white,
                size: 26,
              ),
              const SizedBox(height: 2),
              Text(
                label,
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w900,
                  color: pressed ? const Color(0xFFFFF59D) : Colors.white,
                  letterSpacing: 0.7,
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
  final List<_HillHazard> hazards;
  final Map<String, ui.Image> fruitImages;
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
    required this.hazards,
    required this.fruitImages,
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

    // 2. Sol / estrellas / luna / planeta
    _drawSkyBodies(canvas, w, h);

    // 3. Nubes en coordenadas de mundo (jamás se reinician ni cambian de tamaño al desplazarse!)
    final cloudAlpha = (1.0 - biome.nightAlpha * 0.72).clamp(0.15, 0.90);
    final cloudFill = Paint()..color = Colors.white.withValues(alpha: cloudAlpha);
    final cloudStroke = Paint()
      ..color = GarabuTheme.deepEspresso.withValues(alpha: 0.13 * cloudAlpha)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.3;
    const cloudSpacing = 225.0;
    final cloudScroll = cameraX * 0.14;
    final firstCloud = ((cloudScroll - 130.0) / cloudSpacing).floor();
    final lastCloud = ((cloudScroll + w + 130.0) / cloudSpacing).ceil();
    for (int slot = firstCloud; slot <= lastCloud; slot++) {
      final hash = (slot * 1103515245 + 12345).abs();
      final cx = slot * cloudSpacing - cloudScroll + (hash % 45);
      final cy = 48.0 + ((hash ~/ 7) % 74);
      final r = 27.0 + ((hash ~/ 19) % 14);
      _drawFluffyCloud(canvas, Offset(cx, cy), r, cloudFill, cloudStroke);
    }

    // 4. Capas de fondo con paralaje (ciudad optimizada en 1 solo Path para ventanas = 60 FPS!)
    _drawParallaxLayers(canvas, w, h);

    // 5. Terreno jugable (paso de 14px para fluidez total)
    final groundPath = Path();
    final surfaceBandPath = Path();
    final topEdgePath = Path();
    final surfacePoints = <Offset>[];

    for (double sx = -14; sx <= w + 28; sx += 14) {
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

      for (int i = surfacePoints.length - 1; i >= 0; i--) {
        surfaceBandPath.lineTo(surfacePoints[i].dx, surfacePoints[i].dy + 13.0);
      }
      surfaceBandPath.close();

      canvas.drawPath(groundPath, Paint()..color = biome.soil);

      // Piedritas bajo tierra agrupadas en 1 solo Path (ultra liviano)
      final detailPath = Path();
      final firstCol = ((cameraX - 40) / 96).floor();
      final lastCol = ((cameraX + w + 60) / 96).ceil();
      for (int c = firstCol; c <= lastCol; c++) {
        final wx = c * 96.0 + (c.abs() % 3) * 14.0;
        final sx = _sx(wx);
        final topY = _sy(terrainY(wx));
        final dy = 36.0 + ((c * 37).abs() % 64);
        final r = 4.0 + ((c * 13).abs() % 4);
        detailPath.addOval(
          Rect.fromCenter(center: Offset(sx, topY + dy), width: r * 2.2, height: r * 1.3),
        );
      }
      canvas.drawPath(detailPath, Paint()..color = biome.soilDetail);

      canvas.drawPath(surfaceBandPath, Paint()..color = biome.surface);

      // Líneas punteadas blancas en Ciudad (asfalto) agrupadas en 1 Path
      if (biome.roadAlpha > 0.05) {
        final dashPath = Path();
        for (int i = 0; i < surfacePoints.length - 2; i += 3) {
          dashPath.moveTo(surfacePoints[i].dx, surfacePoints[i].dy + 6.5);
          dashPath.lineTo(surfacePoints[i + 1].dx, surfacePoints[i + 1].dy + 6.5);
        }
        canvas.drawPath(
          dashPath,
          Paint()
            ..color = Colors.white.withValues(alpha: 0.78 * biome.roadAlpha)
            ..style = PaintingStyle.stroke
            ..strokeWidth = 2.4
            ..strokeCap = StrokeCap.round,
        );
      }

      canvas.drawPath(
        topEdgePath,
        Paint()
          ..color = GarabuTheme.deepEspresso.withValues(alpha: 0.85)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.2
          ..strokeJoin = StrokeJoin.round,
      );
    }

    // 6. Decoración del bioma
    _drawBiomeProps(canvas, w);

    // 7. Obstáculos / peligros únicos de cada escenario (arenas movedizas, baches, troncos, hielo, lava...)
    _drawHazards(canvas, w);

    // 8. Bidones de gasolina rojos y frutas dibujadas directamente en Canvas (0 widgets = 60 FPS reales)
    final imgPaint = Paint()..filterQuality = FilterQuality.low;
    for (final p in pickups) {
      if (p.collected) continue;
      final sx = _sx(p.worldX);
      if (sx < -42 || sx > w + 42) continue;
      final sy = _sy(terrainY(p.worldX) + p.yOffset);
      if (p.isFuel) {
        _drawFuelCan(canvas, Offset(sx, sy));
      } else {
        final fKey = p.fruitKey ?? 'manzana';
        final img = fruitImages[fKey];
        if (img != null) {
          final src = Rect.fromLTWH(0, 0, img.width.toDouble(), img.height.toDouble());
          final dst = Rect.fromCenter(center: Offset(sx, sy), width: 34, height: 34);
          canvas.drawImageRect(img, src, dst, imgPaint);
        } else {
          final c = GarabuFruitSprite.colorForKey(fKey);
          canvas.drawCircle(Offset(sx, sy), 14, Paint()..color = c.withValues(alpha: 0.28));
          canvas.drawCircle(
            Offset(sx, sy),
            14,
            Paint()
              ..color = c
              ..style = PaintingStyle.stroke
              ..strokeWidth = 2.0,
          );
        }
      }
    }

    // 9. Partículas
    for (final pf in puffs) {
      final px = _sx(pf.worldX);
      final py = _sy(pf.worldY);
      canvas.drawCircle(
        Offset(px, py),
        pf.radius,
        Paint()..color = pf.color.withValues(alpha: (pf.life * 0.72).clamp(0.0, 1.0)),
      );
    }

    // 10. Carrito doodle con llantas pegadas exactamente a la superficie
    _drawDoodleCar(canvas);
  }

  /// Construye un Path de banda que sigue EXACTAMENTE la curvatura del terreno `_terrainY`.
  Path _curvedBandPath(double centerWorldX, double width, double topOffset, double bottomOffset, {int steps = 9}) {
    final halfW = width * 0.5;
    final leftWx = centerWorldX - halfW;
    final p = Path();
    for (int i = 0; i <= steps; i++) {
      final t = i / steps;
      final wx = leftWx + width * t;
      final sx = _sx(wx);
      final sy = _sy(terrainY(wx)) + topOffset;
      if (i == 0) {
        p.moveTo(sx, sy);
      } else {
        p.lineTo(sx, sy);
      }
    }
    for (int i = steps; i >= 0; i--) {
      final t = i / steps;
      final wx = leftWx + width * t;
      final sx = _sx(wx);
      final taper = sin(t * pi); // bordes redondeados que se funden con el suelo
      final sy = _sy(terrainY(wx)) + topOffset + (bottomOffset - topOffset) * (0.28 + 0.72 * taper);
      p.lineTo(sx, sy);
    }
    p.close();
    return p;
  }

  void _drawHazards(Canvas canvas, double w) {
    final ink = Paint()
      ..color = GarabuTheme.deepEspresso
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.0
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    for (final hz in hazards) {
      final sx = _sx(hz.worldX);
      if (sx < -hz.width - 24 || sx > w + hz.width + 24) continue;
      final sy = _sy(terrainY(hz.worldX));
      final halfW = hz.width * 0.5;
      final slope = atan2(
        _sy(terrainY(hz.worldX + 10)) - _sy(terrainY(hz.worldX - 10)),
        20.0,
      );

      switch (hz.type) {
        case HillHazardType.rock:
          canvas.save();
          canvas.translate(sx, sy);
          canvas.rotate(slope);
          final rock = Path()
            ..moveTo(-16, 2)
            ..lineTo(-11, -14)
            ..lineTo(2, -17)
            ..lineTo(16, -6)
            ..lineTo(15, 2)
            ..close();
          canvas.drawPath(rock, Paint()..color = const Color(0xFF90A4AE));
          canvas.drawPath(rock, ink..strokeWidth = 2.0);
          canvas.restore();
          break;

        case HillHazardType.quicksand:
          // Arenas movedizas adaptadas punto por punto a la curvatura exacta de la duna
          final qsPath = _curvedBandPath(hz.worldX, hz.width, -1.0, 15.5, steps: 10);
          canvas.drawPath(qsPath, Paint()..color = const Color(0xFFB8762E));
          canvas.drawPath(qsPath, ink..strokeWidth = 1.6);
          // Onditas animadas siguiendo también la curva del terreno
          final wavePaint = Paint()
            ..color = const Color(0xFFFFE082)
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.7
            ..strokeCap = StrokeCap.round;
          final shift = sin(clockFrame * 0.12) * 5.0;
          final wave1 = Path();
          for (int k = 0; k <= 4; k++) {
            final wx = hz.worldX - halfW * 0.65 + (halfW * 0.55) * (k / 4) + shift;
            final pt = Offset(_sx(wx), _sy(terrainY(wx)) + 5.5 + (k.isOdd ? 1.5 : 0.0));
            if (k == 0) {
              wave1.moveTo(pt.dx, pt.dy);
            } else {
              wave1.lineTo(pt.dx, pt.dy);
            }
          }
          canvas.drawPath(wave1, wavePaint);
          final wave2 = Path();
          for (int k = 0; k <= 4; k++) {
            final wx = hz.worldX + halfW * 0.08 + (halfW * 0.55) * (k / 4) - shift;
            final pt = Offset(_sx(wx), _sy(terrainY(wx)) + 8.0 + (k.isOdd ? -1.5 : 0.0));
            if (k == 0) {
              wave2.moveTo(pt.dx, pt.dy);
            } else {
              wave2.lineTo(pt.dx, pt.dy);
            }
          }
          canvas.drawPath(wave2, wavePaint);
          break;

        case HillHazardType.pothole:
        case HillHazardType.crater:
          // Bache / cráter siguiendo la curvatura exacta del asfalto o superficie lunar
          final dip = _curvedBandPath(hz.worldX, hz.width, 0.0, 17.0, steps: 8);
          canvas.drawPath(
            dip,
            Paint()
              ..color = hz.type == HillHazardType.pothole
                  ? const Color(0xFF1E272C)
                  : const Color(0xFF3A3F52),
          );
          canvas.drawPath(dip, ink..strokeWidth = 1.8);
          // Cono naranja de advertencia alineado sobre la carretera antes del bache
          if (hz.type == HillHazardType.pothole) {
            final coneWx = hz.worldX - halfW - 10;
            final cx = _sx(coneWx);
            final cy = _sy(terrainY(coneWx));
            final coneSlope = atan2(
              _sy(terrainY(coneWx + 6)) - _sy(terrainY(coneWx - 6)),
              12.0,
            );
            canvas.save();
            canvas.translate(cx, cy);
            canvas.rotate(coneSlope);
            final cone = Path()
              ..moveTo(0, -16)
              ..lineTo(-7, 0)
              ..lineTo(7, 0)
              ..close();
            canvas.drawPath(cone, Paint()..color = const Color(0xFFFF6D00));
            canvas.drawLine(
              const Offset(-4, -6),
              const Offset(4, -6),
              Paint()
                ..color = Colors.white
                ..strokeWidth = 2.4,
            );
            canvas.drawPath(cone, ink..strokeWidth = 1.4);
            canvas.restore();
          }
          break;

        case HillHazardType.log:
          canvas.save();
          canvas.translate(sx, sy);
          canvas.rotate(slope);
          canvas.drawCircle(const Offset(0, -9), 11, Paint()..color = const Color(0xFF6D4C41));
          canvas.drawCircle(const Offset(0, -9), 7, Paint()..color = const Color(0xFFBCAAA4));
          canvas.drawCircle(const Offset(0, -9), 3, Paint()..color = const Color(0xFF8D6E63));
          canvas.drawCircle(const Offset(0, -9), 11, ink..strokeWidth = 2.0);
          canvas.restore();
          break;

        case HillHazardType.ice:
          final icePath = _curvedBandPath(hz.worldX, hz.width, -1.5, 11.5, steps: 9);
          canvas.drawPath(
            icePath,
            Paint()..color = const Color(0xFF80D8FF).withValues(alpha: 0.90),
          );
          final shine = Path();
          for (int k = 0; k <= 4; k++) {
            final wx = hz.worldX - halfW * 0.55 + (halfW * 0.65) * (k / 4);
            final pt = Offset(_sx(wx), _sy(terrainY(wx)) + 2.5);
            if (k == 0) {
              shine.moveTo(pt.dx, pt.dy);
            } else {
              shine.lineTo(pt.dx, pt.dy);
            }
          }
          canvas.drawPath(
            shine,
            Paint()
              ..color = Colors.white
              ..style = PaintingStyle.stroke
              ..strokeWidth = 2.0
              ..strokeCap = StrokeCap.round,
          );
          break;

        case HillHazardType.lava:
          final lavaPath = _curvedBandPath(hz.worldX, hz.width, -1.0, 14.0, steps: 8);
          canvas.drawPath(lavaPath, Paint()..color = const Color(0xFFFF3D00));
          final bubbleWx = hz.worldX + sin(clockFrame * 0.15) * 10;
          canvas.drawCircle(
            Offset(_sx(bubbleWx), _sy(terrainY(bubbleWx)) - 2),
            4.5,
            Paint()..color = const Color(0xFFFFD600),
          );
          break;

        case HillHazardType.updraft:
          final windPaint = Paint()
            ..color = Colors.white.withValues(alpha: 0.55)
            ..style = PaintingStyle.stroke
            ..strokeWidth = 2.4
            ..strokeCap = StrokeCap.round;
          final lift = (clockFrame * 3.0) % 70.0;
          for (int k = -1; k <= 1; k++) {
            final lineWx = hz.worldX + k * 24.0;
            final wx = _sx(lineWx);
            final baseY = _sy(terrainY(lineWx));
            final wy = baseY - 10 - ((lift + (k + 1) * 22) % 90);
            canvas.drawLine(Offset(wx, wy), Offset(wx, wy - 24), windPaint);
          }
          break;
      }
    }
  }

  void _drawSkyBodies(Canvas canvas, double w, double h) {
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

    if (biome.nightAlpha > 0.05) {
      final starPaint = Paint()
        ..color = Colors.white.withValues(alpha: 0.85 * biome.nightAlpha);
      for (int i = 0; i < 22; i++) {
        final sx = ((i * 83.0 + 19.0) - cameraX * 0.025) % (w + 20);
        final sy = 16.0 + ((i * 41) % (h * 0.40).round());
        final twinkle = 1.2 + 0.8 * sin(clockFrame * 0.08 + i).abs();
        canvas.drawCircle(Offset(sx < 0 ? sx + w : sx, sy), twinkle, starPaint);
      }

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
    final farPath = Path()..moveTo(0, h);
    for (double sx = 0; sx <= w + 24; sx += 24) {
      final wx = sx + cameraX * 0.25;
      final fy = h * 0.55 - sin(wx * 0.0026) * 36 - cos(wx * 0.0052) * 18;
      farPath.lineTo(sx, fy);
    }
    farPath.lineTo(w, h);
    farPath.close();
    canvas.drawPath(farPath, Paint()..color = biome.farHill.withValues(alpha: 0.78));

    // Ciudad optimizada: TODOS los edificios en 1 Path y TODAS las ventanas en 1 solo Path (cero lag!)
    final cityAlpha = (biome.current.index == 2 ? (1.0 - biome.t) : 0.0) +
        (biome.next.index == 2 ? biome.t : 0.0);
    if (cityAlpha > 0.05) {
      final bldPath = Path();
      final winPath = Path();
      final firstB = ((cameraX * 0.32 - 90) / 86).floor();
      final lastB = ((cameraX * 0.32 + w + 90) / 86).ceil();
      for (int i = firstB; i <= lastB; i++) {
        final bx = i * 86.0 - cameraX * 0.32;
        final bh = 56.0 + ((i * 43).abs() % 82);
        final bw = 54.0 + ((i * 19).abs() % 20);
        final top = h * 0.62 - bh;
        bldPath.addRect(Rect.fromLTWH(bx, top, bw, bh + 120));
        for (double wy = top + 12; wy < h * 0.56; wy += 22) {
          winPath.addRect(Rect.fromLTWH(bx + 10, wy, 9, 8));
          winPath.addRect(Rect.fromLTWH(bx + 28, wy, 9, 8));
        }
      }
      canvas.drawPath(
        bldPath,
        Paint()..color = const Color(0xFF39325A).withValues(alpha: 0.65 * cityAlpha),
      );
      canvas.drawPath(
        winPath,
        Paint()..color = const Color(0xFFFFE082).withValues(alpha: 0.72 * cityAlpha),
      );
    }

    final midPath = Path()..moveTo(0, h);
    for (double sx = 0; sx <= w + 22; sx += 22) {
      final wx = sx + cameraX * 0.45;
      final my = h * 0.64 - sin(wx * 0.0038 + 1.4) * 28 - cos(wx * 0.0071) * 12;
      midPath.lineTo(sx, my);
    }
    midPath.lineTo(w, h);
    midPath.close();
    canvas.drawPath(midPath, Paint()..color = biome.midHill.withValues(alpha: 0.62));
  }

  void _drawBiomeProps(Canvas canvas, double w) {
    final firstProp = ((cameraX - 60) / 230).floor();
    final lastProp = ((cameraX + w + 80) / 230).ceil();

    void paintSet(int biomeIdx, double alpha) {
      if (alpha <= 0.04) return;
      final ink = Paint()
        ..color = GarabuTheme.deepEspresso.withValues(alpha: 0.72 * alpha)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.8
        ..strokeCap = StrokeCap.round;

      for (int i = firstProp; i <= lastProp; i++) {
        final wx = i * 230.0 + ((i * 53).abs() % 65);
        final sx = _sx(wx);
        final sy = _sy(terrainY(wx));

        switch (biomeIdx) {
          case 0:
            canvas.drawLine(Offset(sx, sy), Offset(sx, sy - 26), ink..strokeWidth = 3.2);
            canvas.drawCircle(
              Offset(sx, sy - 34),
              15,
              Paint()..color = const Color(0xFF81C784).withValues(alpha: 0.85 * alpha),
            );
            canvas.drawCircle(Offset(sx, sy - 34), 15, ink..strokeWidth = 1.8);
            break;
          case 1:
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
          case 2:
            canvas.drawLine(Offset(sx, sy), Offset(sx, sy - 42), ink..strokeWidth = 2.6);
            canvas.drawLine(Offset(sx, sy - 42), Offset(sx + 10, sy - 42), ink..strokeWidth = 2.4);
            canvas.drawCircle(
              Offset(sx + 10, sy - 40),
              5,
              Paint()..color = const Color(0xFFFFE082).withValues(alpha: 0.9 * alpha),
            );
            break;
          case 3:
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
          case 4:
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
          case 5:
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
          case 6:
            final fy = sy - 26 - sin(clockFrame * 0.08 + i) * 10;
            canvas.drawCircle(
              Offset(sx, fy),
              5.5,
              Paint()..color = const Color(0xFFFFF59D).withValues(alpha: 0.35 * alpha),
            );
            canvas.drawCircle(
              Offset(sx, fy),
              2.5,
              Paint()..color = const Color(0xFFFFF59D).withValues(alpha: 0.95 * alpha),
            );
            break;
          case 7:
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
          case 8:
            canvas.drawCircle(
              Offset(sx, sy - 28),
              4.2,
              Paint()..color = const Color(0xFFFF80AB).withValues(alpha: 0.72 * alpha),
            );
            break;
          case 9:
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

    final cosA = cos(carAngle);
    final rearWheelScreen = Offset(_sx(carX - cosA * wheelHalfSpan), _sy(rearWheelWorldY));
    final frontWheelScreen = Offset(_sx(carX + cosA * wheelHalfSpan), _sy(frontWheelWorldY));

    Offset chassisPoint(double lx, double ly) {
      final rot = -carAngle;
      return Offset(
        cx + lx * cos(rot) - ly * sin(rot),
        cy + lx * sin(rot) + ly * cos(rot),
      );
    }

    final strutPaint = Paint()
      ..color = const Color(0xFF5D4037)
      ..strokeWidth = 3.2
      ..strokeCap = StrokeCap.round;
    canvas.drawLine(chassisPoint(-28, 4), rearWheelScreen, strutPaint);
    canvas.drawLine(chassisPoint(28, 4), frontWheelScreen, strutPaint);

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

    canvas.save();
    canvas.translate(cx, cy);
    canvas.rotate(-carAngle);

    final ink = Paint()
      ..color = GarabuTheme.deepEspresso
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.6
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    canvas.drawRRect(
      RRect.fromRectAndRadius(const Rect.fromLTWH(-52, -4, 14, 7), const Radius.circular(3)),
      Paint()..color = const Color(0xFF90A4AE),
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(const Rect.fromLTWH(-52, -4, 14, 7), const Radius.circular(3)),
      ink,
    );

    canvas.drawLine(const Offset(-22, -16), const Offset(-28, -32), ink..strokeWidth = 2.8);
    canvas.drawLine(const Offset(-28, -32), const Offset(-14, -32), ink..strokeWidth = 2.8);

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

    canvas.drawLine(
      const Offset(-38, -3),
      const Offset(42, -3),
      Paint()
        ..color = const Color(0xFFFFF8E1)
        ..strokeWidth = 4.0
        ..strokeCap = StrokeCap.round,
    );

    canvas.drawCircle(const Offset(43, -4), 4.4, Paint()..color = const Color(0xFFFFD54F));
    canvas.drawCircle(const Offset(43, -4), 4.4, ink..strokeWidth = 1.6);

    canvas.restore();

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
