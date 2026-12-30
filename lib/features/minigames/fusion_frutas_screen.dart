import 'dart:async';
import 'dart:math';
import 'package:flutter/foundation.dart' show defaultTargetPlatform, kIsWeb, TargetPlatform;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/l10n/app_strings.dart';
import '../../core/services/audio_service.dart';
import '../../core/services/offline_sync_service.dart';
import '../../core/theme/garabu_theme.dart';
import '../../core/utils/image_utils.dart';
import '../../core/widgets/garabu_image.dart';
import '../../core/widgets/notebook_background.dart';
import '../auth/data/auth_repository.dart';
import '../lobby/data/lobby_repository.dart';
import '../lobby/domain/couple_model.dart';
import '../pet/data/pet_repository.dart';
import '../pet/domain/pet_model.dart';

/// FEATURE FLAG: cambia a `false` para desactivar la gravedad por inclinación del celular
/// en Fusión de Frutas y volver a gravedad vertical fija.
const bool kEnableFusionTiltGravity = true;

class SuikaTierSpec {
  final int tier;
  final String key;
  final String label;
  final double radius;
  final int mergePoints;
  final Color color;

  const SuikaTierSpec({
    required this.tier,
    required this.key,
    required this.label,
    required this.radius,
    required this.mergePoints,
    required this.color,
  });
}

const List<SuikaTierSpec> kSuikaTiers = [
  SuikaTierSpec(tier: 0, key: 'uva', label: 'Uva', radius: 18, mergePoints: 5, color: Color(0xFF8E24AA)),
  SuikaTierSpec(tier: 1, key: 'manzana', label: 'Manzana', radius: 24, mergePoints: 12, color: Color(0xFFE53935)),
  SuikaTierSpec(tier: 2, key: 'pera', label: 'Pera', radius: 31, mergePoints: 25, color: Color(0xFF7CB342)),
  SuikaTierSpec(tier: 3, key: 'naranja', label: 'Naranja', radius: 38, mergePoints: 50, color: Color(0xFFFB8C00)),
  SuikaTierSpec(tier: 4, key: 'banano', label: 'Banano', radius: 46, mergePoints: 100, color: Color(0xFFFBC02D)),
  SuikaTierSpec(tier: 5, key: 'pina', label: 'Piña', radius: 55, mergePoints: 200, color: Color(0xFFFDD835)),
  SuikaTierSpec(tier: 6, key: 'agua', label: 'Vaso de Agua', radius: 64, mergePoints: 500, color: Color(0xFF29B6F6)),
  SuikaTierSpec(tier: 7, key: 'agua', label: 'Vaso Dorado', radius: 73, mergePoints: 1000, color: Color(0xFFFFB300)),
  SuikaTierSpec(tier: 8, key: 'agua', label: 'Vaso Estelar', radius: 82, mergePoints: 2000, color: Color(0xFF7E57C2)),
  SuikaTierSpec(tier: 9, key: 'agua', label: 'Vaso Leyenda', radius: 92, mergePoints: 4000, color: Color(0xFFFF4081)),
];

class SuikaFruitBody {
  final int id;
  final int tier;
  final int radiantRank; // Para evoluciones infinitas sobre Vaso Leyenda
  double x;
  double y;
  double vx;
  double vy;
  double angle;
  final DateTime spawnedAt;

  SuikaFruitBody({
    required this.id,
    required this.tier,
    this.radiantRank = 0,
    required this.x,
    required this.y,
    this.vx = 0,
    this.vy = 0,
    this.angle = 0,
    required this.spawnedAt,
  });

  double get radius => kSuikaTiers[tier].radius;
}

class _MergePopup {
  final Offset pos;
  final String text;
  final Color color;
  double opacity = 1.0;
  double dy = 0.0;

  _MergePopup({
    required this.pos,
    required this.text,
    required this.color,
  });
}

/// Resuelve un paso de física 2D (gravedad, paredes y fusiones) para pruebas y juego.
class SuikaPhysicsStepResult {
  final int pointsEarned;
  final bool createdWaterGlass;
  final List<Offset> mergePositions;
  final List<int> mergedTiers;

  const SuikaPhysicsStepResult({
    required this.pointsEarned,
    required this.createdWaterGlass,
    required this.mergePositions,
    required this.mergedTiers,
  });
}

SuikaPhysicsStepResult stepSuikaPhysics({
  required List<SuikaFruitBody> bodies,
  required double boardWidth,
  required double boardHeight,
  required double dt,
  required int Function() nextId,
  double gravityX = 0.0,
  double gravityY = 1050.0,
}) {
  const int subSteps = 4;
  final subDt = dt / subSteps;

  int pointsEarned = 0;
  bool createdWaterGlass = false;
  final mergePositions = <Offset>[];
  final mergedTiers = <int>[];

  for (int step = 0; step < subSteps; step++) {
    // 1. Integración de velocidad y posición (las frutas grandes pesan más y ruedan con inercia real)
    for (final b in bodies) {
      final weightFactor = (1.0 - (b.tier * 0.045)).clamp(0.58, 1.0);
      b.vx += gravityX * weightFactor * subDt;
      b.vy += gravityY * subDt;
      b.vx *= 0.996;
      b.x += b.vx * subDt;
      b.y += b.vy * subDt;
      b.angle += (b.vx * subDt) / max(b.radius, 1.0);

      // Paredes laterales
      if (b.x - b.radius < 0) {
        b.x = b.radius;
        b.vx = -b.vx * 0.25;
      } else if (b.x + b.radius > boardWidth) {
        b.x = boardWidth - b.radius;
        b.vx = -b.vx * 0.25;
      }

      // Techo (cuando el usuario voltea el celular boca abajo, las frutas suben hacia la línea roja)
      if (b.y - b.radius < 0) {
        b.y = b.radius;
        if (b.vy < 0) b.vy = -b.vy * 0.15;
      }

      // Suelo
      if (b.y + b.radius > boardHeight) {
        b.y = boardHeight - b.radius;
        if (b.vy.abs() < 25) {
          b.vy = 0;
        } else {
          b.vy = -b.vy * 0.18;
        }
        b.vx *= 0.92;
      }
    }

    // 2. Colisiones círculo-círculo + detección de fusiones
    final toRemove = <int>{};
    final toAdd = <SuikaFruitBody>[];

    for (int i = 0; i < bodies.length; i++) {
      if (toRemove.contains(i)) continue;
      final a = bodies[i];

      for (int j = i + 1; j < bodies.length; j++) {
        if (toRemove.contains(j) || toRemove.contains(i)) continue;
        final b = bodies[j];

        final dx = b.x - a.x;
        final dy = b.y - a.y;
        final distSq = dx * dx + dy * dy;
        final minDist = a.radius + b.radius;

        if (distSq < minDist * minDist) {
          // ¿Mismo nivel? ¡FUSIONAR!
          if (a.tier == b.tier) {
            toRemove.add(i);
            toRemove.add(j);
            final midX = (a.x + b.x) / 2;
            final midY = (a.y + b.y) / 2;

            if (a.tier < kSuikaTiers.length - 1) {
              final nextTier = a.tier + 1;
              final nextSpec = kSuikaTiers[nextTier];
              pointsEarned += nextSpec.mergePoints;
              if (nextTier >= 6) {
                createdWaterGlass = true;
              }
              mergePositions.add(Offset(midX, midY));
              mergedTiers.add(nextTier);

              final clampedX = midX.clamp(nextSpec.radius, boardWidth - nextSpec.radius);
              final clampedY = midY.clamp(nextSpec.radius, boardHeight - nextSpec.radius);
              toAdd.add(
                SuikaFruitBody(
                  id: nextId(),
                  tier: nextTier,
                  x: clampedX,
                  y: clampedY,
                  vx: (a.vx + b.vx) * 0.25,
                  vy: -85,
                  spawnedAt: DateTime.now(),
                ),
              );
            } else {
              // Dos Vasos Leyenda evolucionan a un rango radiante superior en vez de desaparecer
              final topSpec = kSuikaTiers.last;
              final nextRank = max(a.radiantRank, b.radiantRank) + 1;
              pointsEarned += 5000 * nextRank;
              createdWaterGlass = true;
              mergePositions.add(Offset(midX, midY));
              mergedTiers.add(kSuikaTiers.length - 1);

              final clampedX = midX.clamp(topSpec.radius, boardWidth - topSpec.radius);
              final clampedY = midY.clamp(topSpec.radius, boardHeight - topSpec.radius);
              toAdd.add(
                SuikaFruitBody(
                  id: nextId(),
                  tier: kSuikaTiers.length - 1,
                  radiantRank: nextRank,
                  x: clampedX,
                  y: clampedY,
                  vx: (a.vx + b.vx) * 0.2,
                  vy: -95,
                  spawnedAt: DateTime.now(),
                ),
              );
            }
            continue;
          }

          // Resolución física elástica normal
          final dist = max(sqrt(distSq), 0.0001);
          final nx = dx / dist;
          final ny = dy / dist;
          final overlap = minDist - dist;

          // Separar proporcionalmente al área/masa
          final massA = a.radius * a.radius;
          final massB = b.radius * b.radius;
          final totalMass = massA + massB;
          final ratioA = massB / totalMass;
          final ratioB = massA / totalMass;

          a.x -= nx * overlap * ratioA;
          a.y -= ny * overlap * ratioA;
          b.x += nx * overlap * ratioB;
          b.y += ny * overlap * ratioB;

          // Impulso a lo largo de la normal
          final rvx = b.vx - a.vx;
          final rvy = b.vy - a.vy;
          final velAlongNormal = rvx * nx + rvy * ny;
          if (velAlongNormal < 0) {
            const restitution = 0.16;
            final impulse = -(1 + restitution) * velAlongNormal / (1 / massA + 1 / massB);
            final ix = impulse * nx;
            final iy = impulse * ny;
            a.vx -= ix / massA;
            a.vy -= iy / massA;
            b.vx += ix / massB;
            b.vy += iy / massB;

            // Amortiguación tangencial (fricción)
            final tx = -ny;
            final ty = nx;
            final velTangent = rvx * tx + rvy * ty;
            final frictionImpulse = -velTangent * 0.08 / (1 / massA + 1 / massB);
            a.vx -= (frictionImpulse * tx) / massA;
            a.vy -= (frictionImpulse * ty) / massA;
            b.vx += (frictionImpulse * tx) / massB;
            b.vy += (frictionImpulse * ty) / massB;
          }
        }
      }
    }

    if (toRemove.isNotEmpty) {
      final sortedRemove = toRemove.toList()..sort((a, b) => b.compareTo(a));
      for (final idx in sortedRemove) {
        bodies.removeAt(idx);
      }
      bodies.addAll(toAdd);
    }
  }

  return SuikaPhysicsStepResult(
    pointsEarned: pointsEarned,
    createdWaterGlass: createdWaterGlass,
    mergePositions: mergePositions,
    mergedTiers: mergedTiers,
  );
}

class FusionFrutasScreen extends ConsumerStatefulWidget {
  final PetModel pet;
  final CoupleModel? couple;

  const FusionFrutasScreen({
    super.key,
    required this.pet,
    this.couple,
  });

  @override
  ConsumerState<FusionFrutasScreen> createState() => _FusionFrutasScreenState();
}

class _FusionFrutasScreenState extends ConsumerState<FusionFrutasScreen> {
  final Random _random = Random();
  final Map<String, Uint8List> _decodedSprites = {};

  final List<SuikaFruitBody> _bodies = [];
  final List<_MergePopup> _popups = [];

  Timer? _tickTimer;
  int _nextBodyId = 1;
  int _score = 0;
  int _waterGlassesMade = 0;
  bool _hasShownWaterCelebration = false;
  bool _isGameOver = false;

  int _currentTier = 0;
  int _nextTier = 1;
  double _aimX = 160.0;
  double _boardWidth = 320.0;
  double _boardHeight = 440.0;
  static const double _dangerLineY = 66.0;

  DateTime? _lastDropTime;
  double _dangerSeconds = 0.0;
  double _glowPhase = 0.0;

  // Sensor de inclinación (controlado por kEnableFusionTiltGravity)
  static const EventChannel _tiltChannel = EventChannel('com.garabu.app/tilt');
  StreamSubscription<dynamic>? _tiltSub;
  double _tiltGx = 0.0;
  double _tiltGy = 1050.0;
  late final GameMusicHandle _music;

  @override
  void initState() {
    super.initState();
    _music = GameMusicHandle.start(ref, GameMusicMode.chill);
    for (final tier in kSuikaTiers) {
      final raw = widget.pet.drawnFruits[tier.key];
      if (raw != null && raw.isNotEmpty) {
        final bytes = decodeDataUri(raw);
        if (bytes != null) {
          _decodedSprites[tier.key] = bytes;
        }
      }
    }
    _attachTiltSensor();
    _resetGame();
  }

  void _attachTiltSensor() {
    if (!kEnableFusionTiltGravity) return;
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) return;
    try {
      _tiltSub = _tiltChannel.receiveBroadcastStream().listen((event) {
        if (event is List && event.length >= 2) {
          final ax = (event[0] as num).toDouble(); // >0 inclinado a la izq, <0 a la der
          final ay = (event[1] as num).toDouble(); // ~9.8 vertical normal, <0 boca abajo
          // Gravedad ponderada para que se sientan con peso (ruedan sin flotar ni ser demasiado fáciles)
          final targetGx = (-ax / 9.81).clamp(-1.0, 1.0) * 560.0;
          final normY = (ay / 9.81).clamp(-1.0, 1.0);
          final targetGy = normY >= -0.15
              ? (normY.clamp(0.28, 1.0) * 1050.0)
              : (normY * 920.0); // Si voltea el celular boca abajo, suben hacia la línea roja
          // Filtro suave para evitar temblores
          _tiltGx = _tiltGx * 0.78 + targetGx * 0.22;
          _tiltGy = _tiltGy * 0.78 + targetGy * 0.22;
        }
      }, onError: (_) {});
    } catch (_) {}
  }

  @override
  void dispose() {
    _tiltSub?.cancel();
    _tickTimer?.cancel();
    _music.dispose();
    super.dispose();
  }

  int _rollDropTier() {
    // Solo caen las primeras 4 frutas (Uva, Manzana, Pera, Naranja)
    final r = _random.nextDouble();
    if (r < 0.36) return 0;
    if (r < 0.68) return 1;
    if (r < 0.88) return 2;
    return 3;
  }

  void _resetGame() {
    _tickTimer?.cancel();
    _music.resetToInitial();
    setState(() {
      _bodies.clear();
      _popups.clear();
      _score = 0;
      _waterGlassesMade = 0;
      _hasShownWaterCelebration = false;
      _isGameOver = false;
      _dangerSeconds = 0.0;
      _currentTier = _rollDropTier();
      _nextTier = _rollDropTier();
      _aimX = _boardWidth / 2;
    });

    _tickTimer = Timer.periodic(const Duration(milliseconds: 16), (_) {
      if (!mounted || _isGameOver) return;
      _onPhysicsTick();
    });
  }

  void _dropCurrentFruit() {
    if (_isGameOver) return;
    final now = DateTime.now();
    if (_lastDropTime != null && now.difference(_lastDropTime!).inMilliseconds < 420) {
      return;
    }
    _lastDropTime = now;

    final spec = kSuikaTiers[_currentTier];
    final clampedX = _aimX.clamp(spec.radius + 2, _boardWidth - spec.radius - 2);
    ref.read(audioServiceProvider).playPop();

    setState(() {
      _bodies.add(
        SuikaFruitBody(
          id: _nextBodyId++,
          tier: _currentTier,
          x: clampedX,
          y: max(spec.radius + 4, 24.0),
          vx: (_random.nextDouble() - 0.5) * 14,
          vy: 40,
          spawnedAt: now,
        ),
      );
      _currentTier = _nextTier;
      _nextTier = _rollDropTier();
    });
  }

  void _onPhysicsTick() {
    const dt = 0.016;
    _glowPhase += dt * 2.4;
    final result = stepSuikaPhysics(
      bodies: _bodies,
      boardWidth: _boardWidth,
      boardHeight: _boardHeight,
      dt: dt,
      nextId: () => _nextBodyId++,
      gravityX: kEnableFusionTiltGravity ? _tiltGx : 0.0,
      gravityY: kEnableFusionTiltGravity ? _tiltGy : 1050.0,
    );

    if (result.pointsEarned > 0) {
      _score += result.pointsEarned;
      final s = ref.read(appStringsProvider);
      if (_score >= 6000 || result.createdWaterGlass) {
        _music.setChaosLevel(4, label: s.tr('¡Vaso Supremo!', 'Supreme Glass!'));
      } else if (_score >= 3800) {
        _music.setChaosLevel(3, label: '3,800 pts');
      } else if (_score >= 2000) {
        _music.setChaosLevel(2, label: '2,000 pts');
      } else if (_score >= 900) {
        _music.setChaosLevel(1, label: '900 pts');
      }
      if (result.createdWaterGlass) {
        ref.read(audioServiceProvider).playPowerUp();
      } else if (result.mergedTiers.any((t) => t >= 4)) {
        ref.read(audioServiceProvider).playCombo();
      } else {
        ref.read(audioServiceProvider).playMerge();
      }
      for (int i = 0; i < result.mergePositions.length; i++) {
        final tier = kSuikaTiers[result.mergedTiers[i]];
        _popups.add(
          _MergePopup(
            pos: result.mergePositions[i],
            text: tier.tier >= 6
                ? '★ ${tier.label}! +${tier.mergePoints}'
                : '+${tier.mergePoints}',
            color: tier.color,
          ),
        );
      }
    }

    if (result.createdWaterGlass) {
      _waterGlassesMade++;
      if (!_hasShownWaterCelebration) {
        _hasShownWaterCelebration = true;
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('¡Lograste el Vaso de Agua! +500 pts — ¡Sigue sumando récord!'),
              backgroundColor: Color(0xFF0288D1),
              duration: Duration(seconds: 3),
            ),
          );
        }
      }
    }

    // Actualizar popups flotantes
    for (final p in _popups) {
      p.dy -= 1.0;
      p.opacity = (p.opacity - 0.025).clamp(0.0, 1.0);
    }
    _popups.removeWhere((p) => p.opacity <= 0.05);

    // Comprobar si alguna fruta asentada cruzó la línea superior
    final now = DateTime.now();
    bool anyOverLine = false;
    for (final b in _bodies) {
      if (now.difference(b.spawnedAt).inMilliseconds > 1500 &&
          b.y - b.radius < _dangerLineY) {
        anyOverLine = true;
        break;
      }
    }

    if (anyOverLine) {
      _dangerSeconds += dt;
      if (_dangerSeconds >= 2.0) {
        _finishGame();
        return;
      }
    } else {
      _dangerSeconds = max(0.0, _dangerSeconds - dt * 2.0);
    }

    setState(() {});
  }

  Future<void> _finishGame() async {
    if (_isGameOver) return;
    setState(() => _isGameOver = true);
    _tickTimer?.cancel();

    final earnedCoins = (10 + (_score / 120.0).round() + (_waterGlassesMade * 5)).clamp(10, 30);
    final authUser = ref.read(currentUserProvider);
    final userId = authUser?.id ?? widget.couple?.user1Id;
    final s = ref.read(appStringsProvider);

    final offlineNotifier = ValueNotifier<bool>(false);
    bool notifierDisposed = false;
    unawaited(
      ref
          .read(offlineSyncServiceProvider)
          .submitSoloGameReward(
            petRepo: ref.read(petRepositoryProvider),
            lobbyRepo: ref.read(lobbyRepositoryProvider),
            reward: PendingSoloReward(
              petId: widget.pet.id,
              coupleId: widget.couple?.id,
              userId: userId,
              gameKey: 'fusion_frutas',
              score: _score,
              coins: earnedCoins,
              exp: 50,
              createdAt: DateTime.now(),
            ),
          )
          .then((savedOffline) {
            if (!notifierDisposed) offlineNotifier.value = savedOffline;
            return savedOffline;
          })
          .catchError((_) => false),
    );

    if (!mounted) {
      notifierDisposed = true;
      offlineNotifier.dispose();
      return;
    }

    final u1 = widget.couple?.user1Name ?? s.tr('Jugador 1', 'Player 1');
    final u2 = widget.couple?.user2Name ?? s.tr('Pareja', 'Partner');
    final recU1 = max(
      widget.couple?.gameRecords['fusion_frutas_${widget.couple?.user1Id}'] ?? 0,
      userId == widget.couple?.user1Id ? _score : 0,
    );
    final recU2 = max(
      widget.couple?.gameRecords['fusion_frutas_${widget.couple?.user2Id}'] ?? 0,
      userId == widget.couple?.user2Id ? _score : 0,
    );

    await showDialog(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => AlertDialog(
        backgroundColor: GarabuTheme.paperWhite,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
        title: Row(
          children: [
            Icon(
              _waterGlassesMade > 0 ? Icons.emoji_events_rounded : Icons.water_drop_rounded,
              color: const Color(0xFF0288D1),
              size: 28,
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                _waterGlassesMade > 0
                    ? s.tr('¡Meta de Agua Lograda!', 'Water Goal Reached!')
                    : s.tr('¡Recipiente Lleno!', 'Container Full!'),
                style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 18),
              ),
            ),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              '$_score',
              style: const TextStyle(
                fontSize: 42,
                fontWeight: FontWeight.bold,
                color: GarabuTheme.primaryBrown,
              ),
            ),
            Text(
              _waterGlassesMade > 0
                  ? s.tr(
                      'Puntos · Vasos de Agua logrados: $_waterGlassesMade',
                      'Points · Water Glasses made: $_waterGlassesMade',
                    )
                  : s.tr(
                      'Puntos · ¡Fusiona hasta crear el Vaso de Agua!',
                      'Points · Merge until you make the Water Glass!',
                    ),
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 12.5, color: GarabuTheme.textSecondary),
            ),
            const SizedBox(height: 14),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              decoration: BoxDecoration(
                color: const Color(0xFFFFF8E1),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: const Color(0xFFFFD54F)),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const Icon(Icons.monetization_on_rounded, color: Color(0xFFFFA000), size: 20),
                  const SizedBox(width: 6),
                  Text(
                    s.tr('+$earnedCoins Monedas · +50 EXP', '+$earnedCoins Coins · +50 EXP'),
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.bold,
                      color: Color(0xFFE65100),
                    ),
                  ),
                ],
              ),
            ),
            if (widget.couple != null) ...[
              const SizedBox(height: 12),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: GarabuTheme.warmSand),
                ),
                child: Column(
                  children: [
                    Text(
                      s.tr('Récords', 'Records'),
                      style: const TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.bold,
                        color: GarabuTheme.textSecondary,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      widget.couple!.isSoloMode
                          ? '$u1: $recU1 pts'
                          : '$u1: $recU1 pts  |  $u2: $recU2 pts',
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.bold,
                        color: GarabuTheme.deepEspresso,
                      ),
                    ),
                  ],
                ),
              ),
            ],
            ValueListenableBuilder<bool>(
              valueListenable: offlineNotifier,
              builder: (_, savedOffline, __) {
                if (!savedOffline) return const SizedBox.shrink();
                return Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text(
                    s.tr(
                      'Sin conexión: tus monedas se sincronizarán al volver internet.',
                      'Offline: your coins will sync when back online.',
                    ),
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      fontSize: 11.5,
                      color: Color(0xFF0277BD),
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                );
              },
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () {
              Navigator.of(ctx).pop();
              Navigator.of(context).pop();
            },
            child: Text(
              s.tr('Volver a Casa', 'Back Home'),
              style: const TextStyle(color: GarabuTheme.textSecondary),
            ),
          ),
          ElevatedButton(
            onPressed: () {
              Navigator.of(ctx).pop();
              _resetGame();
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: GarabuTheme.primaryBrown,
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
            ),
            child: Text(
              s.tr('Reintentar', 'Retry'),
              style: const TextStyle(fontWeight: FontWeight.bold),
            ),
          ),
        ],
      ),
    );
    notifierDisposed = true;
    offlineNotifier.dispose();
  }

  Widget _buildSpriteForTier(int tierIndex, double diameter, {int radiantRank = 0, bool isPreview = false}) {
    final spec = kSuikaTiers[tierIndex];
    final bytes = _decodedSprites[spec.key];
    final rawUrl = widget.pet.drawnFruits[spec.key];
    final isEpic = tierIndex >= 6 && !isPreview;
    final pulse = isEpic ? (0.5 + 0.5 * sin(_glowPhase * 2.0)) : 0.0;

    final innerSprite = bytes != null
        ? Image.memory(bytes, fit: BoxFit.contain, gaplessPlayback: true)
        : (rawUrl != null && rawUrl.isNotEmpty)
            ? GarabuImage(imageUrl: rawUrl, fit: BoxFit.contain)
            : Center(
                child: Icon(
                  tierIndex >= 6 ? Icons.local_drink_rounded : Icons.eco_rounded,
                  color: spec.color,
                  size: diameter * 0.5,
                ),
              );

    return SizedBox(
      width: diameter,
      height: diameter,
      child: Stack(
        clipBehavior: Clip.none,
        alignment: Alignment.center,
        children: [
          if (isEpic && tierIndex >= 7)
            Positioned.fill(
              child: CustomPaint(
                painter: _EpicRaysPainter(
                  color: spec.color,
                  phase: _glowPhase,
                  rayCount: tierIndex >= 9 ? 14 : (tierIndex == 8 ? 10 : 8),
                ),
              ),
            ),
          Container(
            width: diameter,
            height: diameter,
            decoration: BoxDecoration(
              gradient: isEpic
                  ? RadialGradient(
                      colors: [
                        Colors.white.withValues(alpha: 0.92),
                        spec.color.withValues(alpha: 0.26 + pulse * 0.14),
                        spec.color.withValues(alpha: 0.45),
                      ],
                    )
                  : null,
              color: isEpic ? null : spec.color.withValues(alpha: 0.14),
              shape: BoxShape.circle,
              border: Border.all(
                color: isEpic ? spec.color : spec.color.withValues(alpha: 0.65),
                width: isEpic ? (tierIndex >= 8 ? 3.2 : 2.5) : 1.8,
              ),
              boxShadow: isEpic
                  ? [
                      BoxShadow(
                        color: spec.color.withValues(alpha: 0.38 + pulse * 0.28),
                        blurRadius: tierIndex >= 8 ? 18 : 11,
                        spreadRadius: tierIndex >= 8 ? 3 : 1,
                      ),
                    ]
                  : null,
            ),
            padding: EdgeInsets.all(diameter * 0.09),
            child: innerSprite,
          ),
          if (isEpic && tierIndex >= 7)
            Positioned(
              top: -4,
              right: -2,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
                decoration: BoxDecoration(
                  color: spec.color,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: Colors.white, width: 1.4),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.auto_awesome_rounded, size: 11, color: Colors.white),
                    if (tierIndex >= 8 || radiantRank > 0) ...[
                      const SizedBox(width: 2),
                      Text(
                        radiantRank > 0 ? 'x${radiantRank + 1}' : (tierIndex == 9 ? 'MAX' : '★'),
                        style: const TextStyle(
                          fontSize: 9.5,
                          fontWeight: FontWeight.bold,
                          color: Colors.white,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final currentSpec = kSuikaTiers[_currentTier];
    final u1 = widget.couple?.user1Name ?? 'P1';
    final u2 = widget.couple?.user2Name ?? 'P2';
    final recU1 = widget.couple?.gameRecords['fusion_frutas_${widget.couple?.user1Id}'] ?? 0;
    final recU2 = widget.couple?.gameRecords['fusion_frutas_${widget.couple?.user2Id}'] ?? 0;

    return Scaffold(
      backgroundColor: GarabuTheme.background,
      body: NotebookBackground(
        child: SafeArea(
          child: Column(
            children: [
              // Barra Superior: Volver, Título, Puntaje y Siguiente fruta
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                child: Row(
                  children: [
                    IconButton(
                      icon: const Icon(Icons.close_rounded, color: GarabuTheme.deepEspresso),
                      style: IconButton.styleFrom(backgroundColor: Colors.white.withValues(alpha: 0.9)),
                      onPressed: () {
                        _tickTimer?.cancel();
                        Navigator.of(context).pop();
                      },
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'Fusión de Frutas',
                            style: TextStyle(
                              fontSize: 16.5,
                              fontWeight: FontWeight.bold,
                              color: GarabuTheme.deepEspresso,
                            ),
                          ),
                          if (widget.couple != null)
                            Text(
                              '$u1: $recU1 | $u2: $recU2',
                              style: const TextStyle(fontSize: 11, color: GarabuTheme.textSecondary, fontWeight: FontWeight.w600),
                            ),
                        ],
                      ),
                    ),
                    // Siguiente fruta
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.92),
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: GarabuTheme.warmSand),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Text('Sig:', style: TextStyle(fontSize: 11, color: GarabuTheme.textSecondary, fontWeight: FontWeight.bold)),
                          const SizedBox(width: 4),
                          _buildSpriteForTier(_nextTier, 24),
                        ],
                      ),
                    ),
                    const SizedBox(width: 6),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                      decoration: BoxDecoration(
                        color: GarabuTheme.primaryBrown,
                        borderRadius: BorderRadius.circular(16),
                      ),
                      child: Text(
                        '$_score',
                        style: const TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.bold,
                          color: Colors.white,
                        ),
                      ),
                    ),
                  ],
                ),
              ),

              // Cadena evolutiva compacta (Uva -> ... -> Vaso de Agua)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 2),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.85),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: GarabuTheme.warmSand),
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                    children: [
                      for (int i = 0; i < 7; i++) ...[
                        _buildSpriteForTier(i, 22, isPreview: true),
                        if (i < 6)
                          const Icon(Icons.arrow_forward_rounded, size: 12, color: GarabuTheme.warmSand),
                      ],
                      const Icon(Icons.auto_awesome_rounded, size: 15, color: Color(0xFFFFB300)),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 6),

              // Recipiente principal de física 2D
              Expanded(
                child: Center(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(16, 4, 16, 14),
                    child: LayoutBuilder(
                      builder: (context, constraints) {
                        final w = min(constraints.maxWidth, 380.0);
                        final h = min(constraints.maxHeight, 520.0);
                        _boardWidth = w;
                        _boardHeight = h;

                        return GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          onPanDown: (d) {
                            setState(() {
                              _aimX = d.localPosition.dx.clamp(
                                currentSpec.radius + 2,
                                w - currentSpec.radius - 2,
                              );
                            });
                          },
                          onPanUpdate: (d) {
                            setState(() {
                              _aimX = d.localPosition.dx.clamp(
                                currentSpec.radius + 2,
                                w - currentSpec.radius - 2,
                              );
                            });
                          },
                          onPanEnd: (_) => _dropCurrentFruit(),
                          onTapUp: (d) {
                            setState(() {
                              _aimX = d.localPosition.dx.clamp(
                                currentSpec.radius + 2,
                                w - currentSpec.radius - 2,
                              );
                            });
                            _dropCurrentFruit();
                          },
                          child: Container(
                            width: w,
                            height: h,
                            decoration: BoxDecoration(
                              color: GarabuTheme.paperWhite.withValues(alpha: 0.92),
                              borderRadius: const BorderRadius.vertical(
                                top: Radius.circular(14),
                                bottom: Radius.circular(24),
                              ),
                              border: Border.all(
                                color: _dangerSeconds > 0.2
                                    ? const Color(0xFFE53935)
                                    : GarabuTheme.primaryBrown,
                                width: 3,
                              ),
                              boxShadow: [
                                BoxShadow(
                                  color: Colors.black.withValues(alpha: 0.08),
                                  blurRadius: 12,
                                  offset: const Offset(0, 4),
                                ),
                              ],
                            ),
                            clipBehavior: Clip.antiAlias,
                            child: Stack(
                              children: [
                                // Línea de peligro superior
                                Positioned(
                                  top: _dangerLineY,
                                  left: 0,
                                  right: 0,
                                  child: Container(
                                    height: 2,
                                    color: _dangerSeconds > 0.2
                                        ? const Color(0xFFE53935)
                                        : GarabuTheme.warmSand.withValues(alpha: 0.7),
                                  ),
                                ),

                                // Línea guía vertical de caída
                                if (!_isGameOver)
                                  Positioned(
                                    left: _aimX - 0.75,
                                    top: 24 + currentSpec.radius,
                                    bottom: 0,
                                    child: Container(
                                      width: 1.5,
                                      color: GarabuTheme.primaryBrown.withValues(alpha: 0.22),
                                    ),
                                  ),

                                // Vista previa de la fruta por soltar arriba
                                if (!_isGameOver)
                                  Positioned(
                                    left: _aimX.clamp(currentSpec.radius, w - currentSpec.radius) -
                                        currentSpec.radius,
                                    top: 8,
                                    child: Opacity(
                                      opacity: 0.9,
                                      child: _buildSpriteForTier(
                                        _currentTier,
                                        currentSpec.radius * 2,
                                        isPreview: true,
                                      ),
                                    ),
                                  ),

                                // Cuerpos físicos de las frutas
                                for (final b in _bodies)
                                  Positioned(
                                    left: b.x - b.radius,
                                    top: b.y - b.radius,
                                    child: Transform.rotate(
                                      angle: b.angle,
                                      child: _buildSpriteForTier(
                                        b.tier,
                                        b.radius * 2,
                                        radiantRank: b.radiantRank,
                                      ),
                                    ),
                                  ),

                                // Popups de fusión
                                for (final p in _popups)
                                  Positioned(
                                    left: (p.pos.dx - 32).clamp(4.0, w - 90),
                                    top: (p.pos.dy + p.dy).clamp(8.0, h - 30),
                                    child: Opacity(
                                      opacity: p.opacity,
                                      child: Text(
                                        p.text,
                                        style: TextStyle(
                                          fontSize: 15,
                                          fontWeight: FontWeight.bold,
                                          color: p.color,
                                          shadows: const [
                                            Shadow(color: Colors.white, blurRadius: 4),
                                          ],
                                        ),
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                          ),
                        );
                      },
                    ),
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

class _EpicRaysPainter extends CustomPainter {
  final Color color;
  final double phase;
  final int rayCount;

  _EpicRaysPainter({
    required this.color,
    required this.phase,
    required this.rayCount,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final baseR = size.width * 0.5;
    final rayPaint = Paint()
      ..color = color.withValues(alpha: 0.55)
      ..strokeWidth = 2.4
      ..strokeCap = StrokeCap.round;

    for (int i = 0; i < rayCount; i++) {
      final a = phase + (i * 2 * pi / rayCount);
      final inner = baseR + 2;
      final outer = baseR + (i.isEven ? 11.0 : 7.0) + sin(phase * 3 + i) * 2.5;
      canvas.drawLine(
        Offset(center.dx + cos(a) * inner, center.dy + sin(a) * inner),
        Offset(center.dx + cos(a) * outer, center.dy + sin(a) * outer),
        rayPaint,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _EpicRaysPainter oldDelegate) =>
      oldDelegate.phase != phase || oldDelegate.color != color || oldDelegate.rayCount != rayCount;
}
