import 'dart:async';
import 'dart:math';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/l10n/app_strings.dart';
import '../../core/services/audio_service.dart';
import '../../core/services/offline_sync_service.dart';
import '../../core/theme/garabu_theme.dart';
import '../../core/widgets/notebook_background.dart';
import '../lobby/domain/couple_model.dart';
import '../pet/domain/pet_model.dart';
import 'widgets/garabu_minigame_widgets.dart';
import 'widgets/p2p_game_shell.dart';

/// Tamaños de disco en Disco Garabu (peso real: grande empuja fácil al pequeño).
enum DiscoSize { small, medium, large }

extension DiscoSizeSpec on DiscoSize {
  /// Radio normalizado respecto al ancho del tablero (0..1).
  double get radius {
    switch (this) {
      case DiscoSize.small:
        return 0.036;
      case DiscoSize.medium:
        return 0.052;
      case DiscoSize.large:
        return 0.070;
    }
  }

  /// Masa física usada en impulsos elásticos (grande = 4x más pesado que pequeño).
  double get mass {
    switch (this) {
      case DiscoSize.small:
        return 0.85;
      case DiscoSize.medium:
        return 1.85;
      case DiscoSize.large:
        return 3.60;
    }
  }

  int get code {
    switch (this) {
      case DiscoSize.small:
        return 0;
      case DiscoSize.medium:
        return 1;
      case DiscoSize.large:
        return 2;
    }
  }

  static DiscoSize fromCode(int code) {
    if (code == 0) return DiscoSize.small;
    if (code == 2) return DiscoSize.large;
    return DiscoSize.medium;
  }
}

/// Disco activo sobre el tablero (coordenadas normalizadas X: 0..1, Y: 0..1).
/// El área de puntuación ocupa Y ∈ [kBoardTop, kBoardBottom].
class DiscoPiece {
  final int id;
  final int owner; // 1 = Host/J1 (lanza desde abajo hacia zona superior), 2 = Guest/J2 (lanza desde arriba hacia zona inferior)
  final DiscoSize size;
  double x;
  double y;
  double vx;
  double vy;
  bool eliminated;

  DiscoPiece({
    required this.id,
    required this.owner,
    required this.size,
    required this.x,
    required this.y,
    this.vx = 0,
    this.vy = 0,
    this.eliminated = false,
  });

  double get radius => size.radius;
  double get mass => size.mass;
}

/// Relación alto/ancho fija de la pista para física circular exacta en cualquier pantalla.
const double kDiscoAspect = 1.45;

/// Límites verticales del área de puntuación (entre las dos zonas oscuras de lanzamiento).
const double kDiscoBoardTop = 0.16;
const double kDiscoBoardBottom = 0.84;
const double kDiscoBoardMid = 0.50;

/// Genera la cola balanceada y determinista de 8 discos (2 grandes, 3 medianos, 3 pequeños).
List<DiscoSize> generateDiscoQueue(int seed, int owner) {
  final rng = Random(seed ^ (owner * 7919));
  final queue = <DiscoSize>[
    DiscoSize.large,
    DiscoSize.large,
    DiscoSize.medium,
    DiscoSize.medium,
    DiscoSize.medium,
    DiscoSize.small,
    DiscoSize.small,
    DiscoSize.small,
  ];
  queue.shuffle(rng);
  return queue;
}

/// Calcula el puntaje actual de un disco según la zona de color y el círculo multiplicador.
int scoreForDiscoPiece({
  required DiscoPiece piece,
  required Offset bonusCenter,
  required double bonusRadius,
  required int bonusMultiplier,
}) {
  if (piece.eliminated) return 0;
  // Si quedó fuera del tablero de puntuación (en las bandas de lanzamiento), vale 0.
  if (piece.y < kDiscoBoardTop || piece.y > kDiscoBoardBottom) return 0;

  // Zona de bonificación compartida (2X o 3X): si el centro del disco cae dentro, multiplica.
  if (bonusMultiplier > 1) {
    final dx = piece.x - bonusCenter.dx;
    final dy = (piece.y - bonusCenter.dy) * kDiscoAspect;
    if (sqrt(dx * dx + dy * dy) <= bonusRadius) {
      return bonusMultiplier;
    }
  }

  // Zona de color propia (siempre la mitad OPUESTA a desde donde lanzas):
  // Owner 1 lanza desde abajo -> su zona es la mitad SUPERIOR [kDiscoBoardTop, kDiscoBoardMid]
  // Owner 2 lanza desde arriba -> su zona es la mitad INFERIOR [kDiscoBoardMid, kDiscoBoardBottom]
  if (piece.owner == 1 && piece.y <= kDiscoBoardMid) return 1;
  if (piece.owner == 2 && piece.y > kDiscoBoardMid) return 1;
  return 0;
}

/// Aplica un paso de colisión elástica con masa real entre dos discos (grande empuja fuerte al pequeño).
bool resolveDiscoCollision(DiscoPiece a, DiscoPiece b, {double restitution = 0.86}) {
  final dx = b.x - a.x;
  final dy = (b.y - a.y) * kDiscoAspect;
  final distSq = dx * dx + dy * dy;
  final minDist = a.radius + b.radius;
  if (distSq >= minDist * minDist || distSq < 1e-9) return false;

  final dist = sqrt(distSq);
  final nx = dx / dist;
  final ny = dy / dist;

  final invMassA = 1.0 / a.mass;
  final invMassB = 1.0 / b.mass;
  final invMassSum = invMassA + invMassB;

  // Separación posicional ponderada por masa inversa (el disco grande casi no retrocede)
  final overlap = minDist - dist;
  a.x -= nx * overlap * (invMassA / invMassSum);
  a.y -= (ny * overlap * (invMassA / invMassSum)) / kDiscoAspect;
  b.x += nx * overlap * (invMassB / invMassSum);
  b.y += (ny * overlap * (invMassB / invMassSum)) / kDiscoAspect;

  // Impulso elástico a lo largo de la normal
  final rvx = b.vx - a.vx;
  final rvy = b.vy - a.vy;
  final velAlongNormal = rvx * nx + rvy * ny;
  if (velAlongNormal > 0) return true;

  final j = -(1.0 + restitution) * velAlongNormal / invMassSum;
  final ix = j * nx;
  final iy = j * ny;
  a.vx -= ix * invMassA;
  a.vy -= iy * invMassA;
  b.vx += ix * invMassB;
  b.vy += iy * invMassB;
  return true;
}

class _CollisionRipple {
  final Offset pos;
  final Color color;
  double progress = 0.0;
  _CollisionRipple({required this.pos, required this.color});
}

class P2PDiscoGarabuScreen extends ConsumerStatefulWidget {
  final PetModel pet;
  final CoupleModel couple;

  const P2PDiscoGarabuScreen({
    super.key,
    required this.pet,
    required this.couple,
  });

  @override
  ConsumerState<P2PDiscoGarabuScreen> createState() => _P2PDiscoGarabuScreenState();
}

class _P2PDiscoGarabuScreenState extends ConsumerState<P2PDiscoGarabuScreen> {
  static const int _turnSeconds = 15;
  static const double _bonusRadius = 0.135;
  static const double _maxShotSpeed = 2.15;

  late final Map<String, Uint8List> _fruits;
  late final P2PRoomController _room;

  // Configuración de partida
  bool _setupPhase = true;
  int _bonusMultiplier = 2; // 2 = 2X, 3 = 3X, 1 = Sin bonus
  String _p1Fruit = 'manzana';
  String _p2Fruit = 'uva';

  // Estado de ronda
  List<DiscoSize> _p1Queue = [];
  List<DiscoSize> _p2Queue = [];
  final List<DiscoPiece> _pieces = [];
  final List<_CollisionRipple> _ripples = [];
  int _nextPieceId = 1;

  int _turn = 1; // 1 = Host/J1, 2 = Guest/J2
  int _p1Score = 0;
  int _p2Score = 0;
  int _p1Delta = 0;
  int _p2Delta = 0;
  int _winner = 0; // 0 en curso, 1 J1, 2 J2, 3 empate

  Offset _bonusCenter = const Offset(0.32, 0.50);

  // Preparación / lanzamiento del disco actual
  double _launchX = 0.50;
  bool _isAiming = false;
  Offset _aimVector = Offset.zero; // dirección y fuerza del disparo (en coord del tablero del tirador)
  Offset? _dragStartLocal;
  bool _simulating = false;
  int _lastChaos = 0;

  int _secondsLeft = _turnSeconds;
  Timer? _turnTimer;
  Timer? _physicsTimer;
  Timer? _botTimer;
  Timer? _deltaClearTimer;
  int _soundCooldownMs = 0;

  int get _myId => _room.isHost ? 1 : 2;
  bool get _flipView => _room.isLiveP2P && !_room.isHost;

  bool get _canAimNow =>
      _room.isReadyToPlay &&
      !_setupPhase &&
      _winner == 0 &&
      !_simulating &&
      (_room.isLocalMode || _turn == _myId);

  DiscoSize? get _activeNextDisc {
    final q = _turn == 1 ? _p1Queue : _p2Queue;
    return q.isEmpty ? null : q.first;
  }

  int get _totalRemainingDiscs => _p1Queue.length + _p2Queue.length;

  @override
  void initState() {
    super.initState();
    _fruits = decodePetFruits(widget.pet);
    _initDefaultFruits();
    _room = P2PRoomController(
      ref: ref,
      couple: widget.couple,
      pet: widget.pet,
      gameKey: 'p2p_disco_garabu',
      onChanged: () {
        if (mounted) setState(() {});
      },
      onMessage: _handleMessage,
      onLiveConnected: () {
        setState(() => _setupPhase = true);
      },
      onStartBot: () {
        setState(() => _setupPhase = true);
      },
      onStartLocal: () {
        setState(() => _setupPhase = true);
      },
    );
    _room.connect();
  }

  void _initDefaultFruits() {
    final available = kRequiredFruitGameKeys.where((k) => _fruits.containsKey(k)).toList();
    if (available.isNotEmpty) {
      _p1Fruit = available.first;
      _p2Fruit = available.length > 1 ? available[1] : available.first;
    }
  }

  @override
  void dispose() {
    _turnTimer?.cancel();
    _physicsTimer?.cancel();
    _botTimer?.cancel();
    _deltaClearTimer?.cancel();
    _room.dispose();
    super.dispose();
  }

  void _startMatch({
    required int seed,
    required int bonusMultiplier,
    required String p1Fruit,
    required String p2Fruit,
    bool broadcast = false,
  }) {
    _turnTimer?.cancel();
    _physicsTimer?.cancel();
    _botTimer?.cancel();
    _deltaClearTimer?.cancel();

    final rng = Random(seed);
    final bx = 0.25 + rng.nextDouble() * 0.50;
    final by = 0.42 + rng.nextDouble() * 0.16;

    setState(() {
      _bonusMultiplier = bonusMultiplier;
      _p1Fruit = p1Fruit;
      _p2Fruit = p2Fruit;
      _bonusCenter = Offset(bx, by);
      _p1Queue = generateDiscoQueue(seed, 1);
      _p2Queue = generateDiscoQueue(seed, 2);
      _pieces.clear();
      _ripples.clear();
      _nextPieceId = 1;
      _turn = 1;
      _p1Score = 0;
      _p2Score = 0;
      _p1Delta = 0;
      _p2Delta = 0;
      _winner = 0;
      _launchX = 0.50;
      _isAiming = false;
      _aimVector = Offset.zero;
      _simulating = false;
      _setupPhase = false;
      _lastChaos = 0;
      _secondsLeft = _turnSeconds;
    });

    _room.resetMusic();
    ref.read(audioServiceProvider).playTap();

    if (broadcast && _room.isLiveP2P) {
      _room.send({
        't': 'start',
        'seed': seed,
        'bm': bonusMultiplier,
        'f1': p1Fruit,
        'f2': p2Fruit,
      });
    }

    _restartTurnTimer();
    _maybeScheduleBot();
  }

  void _handleMessage(Map<String, dynamic> msg) {
    final t = msg['t'] as String?;
    if (t == 'start') {
      _startMatch(
        seed: (msg['seed'] as num?)?.toInt() ?? 42,
        bonusMultiplier: (msg['bm'] as num?)?.toInt() ?? 2,
        p1Fruit: (msg['f1'] as String?) ?? _p1Fruit,
        p2Fruit: (msg['f2'] as String?) ?? _p2Fruit,
      );
    } else if (t == 'fruit') {
      final f = msg['f'] as String?;
      if (f != null && mounted) {
        setState(() => _p2Fruit = f);
      }
    } else if (t == 'shot') {
      final owner = (msg['o'] as num?)?.toInt() ?? _turn;
      final lx = (msg['lx'] as num?)?.toDouble() ?? 0.5;
      final vx = (msg['vx'] as num?)?.toDouble() ?? 0.0;
      final vy = (msg['vy'] as num?)?.toDouble() ?? 0.0;
      if (!_simulating && _winner == 0 && owner == _turn) {
        _launchDisc(owner: owner, launchX: lx, vx: vx, vy: vy, fromRemote: true);
      }
    } else if (t == 'restart') {
      setState(() => _setupPhase = true);
    }
  }

  void _restartTurnTimer() {
    _turnTimer?.cancel();
    if (_winner != 0 || _setupPhase || _simulating) return;
    _secondsLeft = _turnSeconds;
    _turnTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted || _simulating || _winner != 0 || _setupPhase) {
        timer.cancel();
        return;
      }
      setState(() => _secondsLeft = max(0, _secondsLeft - 1));
      if (_secondsLeft == 0) {
        timer.cancel();
        // Solo el jugador cuyo turno venció dispara un tiro suave automático
        if (_room.isLocalMode || _turn == _myId) {
          final dirY = _turn == 1 ? -0.95 : 0.95;
          _launchDisc(owner: _turn, launchX: _launchX, vx: 0.0, vy: dirY, fromRemote: false);
        }
      }
    });
  }

  void _maybeScheduleBot() {
    _botTimer?.cancel();
    if (!_room.isBotMode || _setupPhase || _winner != 0 || _simulating) return;
    if (_turn != 2) return;

    _botTimer = Timer(const Duration(milliseconds: 780), () {
      if (!mounted || _winner != 0 || _simulating || _turn != 2) return;
      _runSmartBotShot();
    });
  }

  void _runSmartBotShot() {
    final rng = Random();
    final nextSize = _p2Queue.isNotEmpty ? _p2Queue.first : DiscoSize.medium;

    // 1. Buscar un disco rival (J1) que esté puntuando (en zona superior o en 2X) para sacarlo si tenemos disco grande/mediano
    DiscoPiece? threatTarget;
    int bestThreatScore = 0;
    for (final p in _pieces) {
      if (p.eliminated || p.owner != 1) continue;
      final sc = scoreForDiscoPiece(
        piece: p,
        bonusCenter: _bonusCenter,
        bonusRadius: _bonusRadius,
        bonusMultiplier: _bonusMultiplier,
      );
      if (sc > bestThreatScore) {
        bestThreatScore = sc;
        threatTarget = p;
      }
    }

    double lx;
    double targetX;
    double targetY;
    double speedFactor = 1.0;

    if (threatTarget != null &&
        (nextSize == DiscoSize.large || (bestThreatScore >= 2 && rng.nextDouble() < 0.72))) {
      // Disparo agresivo para empujar al disco rival fuera de su zona o del 2X
      lx = (threatTarget.x + (rng.nextDouble() - 0.5) * 0.14).clamp(0.14, 0.86);
      targetX = threatTarget.x + (rng.nextDouble() - 0.5) * 0.025;
      targetY = threatTarget.y;
      speedFactor = 1.38;
    } else if (_bonusMultiplier > 1 && rng.nextDouble() < 0.58) {
      // Apuntar al centro de la zona 2X / 3X
      lx = (_bonusCenter.dx + (rng.nextDouble() - 0.5) * 0.22).clamp(0.14, 0.86);
      targetX = _bonusCenter.dx + (rng.nextDouble() - 0.5) * 0.06;
      targetY = _bonusCenter.dy + (rng.nextDouble() - 0.5) * 0.04;
    } else {
      // Apuntar con precisión a la zona inferior (zona de J2: Y ∈ 0.56..0.77)
      lx = 0.22 + rng.nextDouble() * 0.56;
      targetX = 0.20 + rng.nextDouble() * 0.60;
      targetY = 0.58 + rng.nextDouble() * 0.18;
    }

    const startY = 0.08;
    final dx = targetX - lx;
    final dy = (targetY - startY) * kDiscoAspect;
    final dist = sqrt(dx * dx + dy * dy).clamp(0.15, 1.55);
    // Con fricción exponencial k = 1.55 / s, distancia recorrida ≈ v0 / k
    final neededSpeed = (dist * 1.56 * speedFactor).clamp(0.55, _maxShotSpeed);
    final vx = (dx / dist) * neededSpeed;
    final vy = (dy / dist) * neededSpeed;

    _launchDisc(owner: 2, launchX: lx, vx: vx, vy: vy, fromRemote: false);
  }

  void _launchDisc({
    required int owner,
    required double launchX,
    required double vx,
    required double vy,
    required bool fromRemote,
  }) {
    final queue = owner == 1 ? _p1Queue : _p2Queue;
    if (queue.isEmpty) return;

    final size = queue.removeAt(0);
    final startY = owner == 1 ? 0.92 : 0.08;

    if (!fromRemote && _room.isLiveP2P) {
      _room.send({
        't': 'shot',
        'o': owner,
        'lx': double.parse(launchX.toStringAsFixed(4)),
        'vx': double.parse(vx.toStringAsFixed(4)),
        'vy': double.parse(vy.toStringAsFixed(4)),
      });
    }

    _turnTimer?.cancel();
    ref.read(audioServiceProvider).playWhoosh();
    ref.read(audioServiceProvider).hapticLight();

    setState(() {
      _isAiming = false;
      _aimVector = Offset.zero;
      _simulating = true;
      _pieces.add(
        DiscoPiece(
          id: _nextPieceId++,
          owner: owner,
          size: size,
          x: launchX.clamp(size.radius + 0.02, 1.0 - size.radius - 0.02),
          y: startY,
          vx: vx,
          vy: vy,
        ),
      );
    });

    _startPhysicsLoop();
  }

  void _startPhysicsLoop() {
    _physicsTimer?.cancel();
    const dt = 0.016; // 60 Hz determinista (igual en ambos dispositivos)
    const subSteps = 3;
    const subDt = dt / subSteps;

    _physicsTimer = Timer.periodic(const Duration(milliseconds: 16), (timer) {
      if (!mounted) {
        timer.cancel();
        return;
      }
      _soundCooldownMs = max(0, _soundCooldownMs - 16);

      bool anyMoving = false;
      for (int s = 0; s < subSteps; s++) {
        // 1. Integrar movimiento y fricción de mesa (isotrópico en unidades de ancho)
        for (final p in _pieces) {
          if (p.eliminated) continue;
          p.x += p.vx * subDt;
          p.y += (p.vy / kDiscoAspect) * subDt;

          // Fricción suave tipo mesa de tejo / aire
          final decay = exp(-1.55 * subDt);
          p.vx *= decay;
          p.vy *= decay;

          if (p.vx * p.vx + p.vy * p.vy < 0.00055) {
            p.vx = 0;
            p.vy = 0;
          } else {
            anyMoving = true;
          }

          // Rebote en bandas laterales izquierda y derecha
          if (p.x - p.radius < 0.02) {
            p.x = 0.02 + p.radius;
            p.vx = p.vx.abs() * 0.80;
            _triggerWallClack(Offset(p.x, p.y));
          } else if (p.x + p.radius > 0.98) {
            p.x = 0.98 - p.radius;
            p.vx = -p.vx.abs() * 0.80;
            _triggerWallClack(Offset(p.x, p.y));
          }

          // Si sale muy lejos por arriba o por abajo, cae fuera de la mesa
          if (p.y < -0.06 || p.y > 1.06) {
            p.eliminated = true;
            p.vx = 0;
            p.vy = 0;
            ref.read(audioServiceProvider).playSplash();
          }
        }

        // 2. Colisiones disco-disco con peso real por tamaño
        for (int i = 0; i < _pieces.length; i++) {
          final a = _pieces[i];
          if (a.eliminated) continue;
          for (int j = i + 1; j < _pieces.length; j++) {
            final b = _pieces[j];
            if (b.eliminated) continue;
            final relSpeedSq = (a.vx - b.vx) * (a.vx - b.vx) + (a.vy - b.vy) * (a.vy - b.vy);
            if (resolveDiscoCollision(a, b) && relSpeedSq > 0.012) {
              final hitPos = Offset((a.x + b.x) / 2, (a.y + b.y) / 2);
              _ripples.add(
                _CollisionRipple(
                  pos: hitPos,
                  color: a.mass >= b.mass ? _colorForOwner(a.owner) : _colorForOwner(b.owner),
                ),
              );
              if (_soundCooldownMs == 0) {
                _soundCooldownMs = 65;
                ref.read(audioServiceProvider).playClack();
                if (relSpeedSq > 0.35) {
                  ref.read(audioServiceProvider).hapticMedium();
                } else {
                  ref.read(audioServiceProvider).hapticSelection();
                }
              }
            }
          }
        }
      }

      // Animar ondas de choque
      for (final r in _ripples) {
        r.progress += dt * 3.2;
      }
      _ripples.removeWhere((r) => r.progress >= 1.0);

      setState(() {});

      if (!anyMoving) {
        timer.cancel();
        _finishTurnAfterSettle();
      }
    });
  }

  void _triggerWallClack(Offset pos) {
    _ripples.add(_CollisionRipple(pos: pos, color: GarabuTheme.warmSand));
    if (_soundCooldownMs == 0) {
      _soundCooldownMs = 80;
      ref.read(audioServiceProvider).playBounce();
    }
  }

  void _finishTurnAfterSettle() {
    // Regla oficial Disc-O: cualquier disco que terminó fuera del tablero de puntuación se retira
    bool removedAny = false;
    for (final p in _pieces) {
      if (!p.eliminated && (p.y < kDiscoBoardTop || p.y > kDiscoBoardBottom)) {
        p.eliminated = true;
        removedAny = true;
      }
    }
    _pieces.removeWhere((p) => p.eliminated);
    if (removedAny) {
      ref.read(audioServiceProvider).playPop();
    }

    // Recalcular puntajes dinámicos (gana +1 / +2 o pierde -1 / -2 si lo sacaron)
    final prevP1 = _p1Score;
    final prevP2 = _p2Score;
    int s1 = 0;
    int s2 = 0;
    for (final p in _pieces) {
      final pts = scoreForDiscoPiece(
        piece: p,
        bonusCenter: _bonusCenter,
        bonusRadius: _bonusRadius,
        bonusMultiplier: _bonusMultiplier,
      );
      if (p.owner == 1) {
        s1 += pts;
      } else {
        s2 += pts;
      }
    }

    final d1 = s1 - prevP1;
    final d2 = s2 - prevP2;
    if (d1 > 0 || d2 > 0) {
      ref.read(audioServiceProvider).playCoin();
    }

    // ¿Terminaron todos los 16 discos?
    int win = 0;
    if (_p1Queue.isEmpty && _p2Queue.isEmpty) {
      if (s1 > s2) {
        win = 1;
      } else if (s2 > s1) {
        win = 2;
      } else {
        win = 3; // empate
      }
    }

    // Siguiente turno
    int nextTurn = _turn == 1 ? 2 : 1;
    if (nextTurn == 1 && _p1Queue.isEmpty) nextTurn = 2;
    if (nextTurn == 2 && _p2Queue.isEmpty) nextTurn = 1;

    setState(() {
      _simulating = false;
      _p1Score = s1;
      _p2Score = s2;
      _p1Delta = d1;
      _p2Delta = d2;
      _winner = win;
      _turn = nextTurn;
      _launchX = 0.50;
    });

    _deltaClearTimer?.cancel();
    if (d1 != 0 || d2 != 0) {
      _deltaClearTimer = Timer(const Duration(milliseconds: 1900), () {
        if (mounted) {
          setState(() {
            _p1Delta = 0;
            _p2Delta = 0;
          });
        }
      });
    }

    _updateChaosMusic();

    if (win != 0) {
      _turnTimer?.cancel();
      ref.read(audioServiceProvider).playWin();
      final iWon = _room.isLocalMode ? win != 3 : win == _myId;
      _room.claimMatchReward(
        iWon: iWon,
        isDraw: win == 3,
      );
    } else {
      _restartTurnTimer();
      _maybeScheduleBot();
    }
  }

  void _updateChaosMusic() {
    if (_winner != 0) return;
    final rem = _totalRemainingDiscs;
    if (rem <= 2 && _lastChaos < 2) {
      _lastChaos = 2;
      _room.setChaosLevel(2);
    } else if (rem <= 6 && _lastChaos < 1) {
      _lastChaos = 1;
      _room.setChaosLevel(1);
    }
  }

  Color _colorForOwner(int owner) {
    return owner == 1 ? const Color(0xFFE91E63) : const Color(0xFF0288D1);
  }

  // Transformaciones de pantalla ↔ tablero normalizado (para que en Online tú siempre lances desde abajo)
  Offset _toScreen(Offset norm, Size size) {
    final nx = _flipView ? 1.0 - norm.dx : norm.dx;
    final ny = _flipView ? 1.0 - norm.dy : norm.dy;
    return Offset(nx * size.width, ny * size.height);
  }

  void _onPanStart(DragStartDetails details, Size boardSize) {
    if (!_canAimNow) return;
    final local = details.localPosition;
    final activeStartY = _turn == 1 ? 0.92 : 0.08;
    final discScreen = _toScreen(Offset(_launchX, activeStartY), boardSize);

    // Si tocó cerca de la banda de lanzamiento, ajusta X o empieza a apuntar
    final inLaunchBand = (_flipView ? _turn == 2 : _turn == 1)
        ? local.dy >= boardSize.height * 0.78
        : local.dy <= boardSize.height * 0.22;

    if (!inLaunchBand && (local - discScreen).distance > 96) return;

    // Permitir posicionar el disco horizontalmente si tocó en la banda
    if (inLaunchBand) {
      final rawX = (local.dx / boardSize.width).clamp(0.10, 0.90);
      _launchX = _flipView ? 1.0 - rawX : rawX;
    }

    setState(() {
      _isAiming = true;
      _dragStartLocal = local;
      _aimVector = Offset.zero;
    });
    ref.read(audioServiceProvider).hapticSelection();
  }

  void _onPanUpdate(DragUpdateDetails details, Size boardSize) {
    if (!_isAiming || _dragStartLocal == null || !_canAimNow) return;
    final delta = _dragStartLocal! - details.localPosition; // Resortera: jala atrás para disparar adelante

    // Convertir delta de pantalla a unidades isotrópicas de ancho
    final worldDx = (_flipView ? -delta.dx : delta.dx) / boardSize.width;
    final worldDy = (_flipView ? -delta.dy : delta.dy) / boardSize.width;

    // Asegurar que apunte hacia el tablero (hacia arriba para J1, hacia abajo para J2)
    final forwardDy = _turn == 1 ? min(-0.02, worldDy) : max(0.02, worldDy);
    var vec = Offset(worldDx, forwardDy);
    const maxPull = 0.36;
    if (vec.distance > maxPull) {
      vec = Offset.fromDirection(vec.direction, maxPull);
    }

    setState(() => _aimVector = vec);
  }

  void _onPanEnd(DragEndDetails details) {
    if (!_isAiming || !_canAimNow) return;
    final pull = _aimVector.distance;
    if (pull < 0.045) {
      setState(() {
        _isAiming = false;
        _aimVector = Offset.zero;
      });
      return;
    }

    final ratio = (pull / 0.36).clamp(0.16, 1.0);
    final speed = 0.38 + ratio * (_maxShotSpeed - 0.38);
    final dir = Offset(_aimVector.dx / pull, _aimVector.dy / pull);
    _launchDisc(
      owner: _turn,
      launchX: _launchX,
      vx: dir.dx * speed,
      vy: dir.dy * speed,
      fromRemote: false,
    );
  }

  @override
  Widget build(BuildContext context) {
    final s = ref.watch(appStringsProvider);
    final myScore = _myId == 1 ? _p1Score : _p2Score;
    final rivScore = _myId == 1 ? _p2Score : _p1Score;
    final iWon = _room.isLocalMode ? _winner != 3 : _winner == _myId;
    final isDraw = _winner == 3;
    final p1Label = _room.isLocalMode ? 'J1' : (_room.isHost ? _room.myName : _room.rivalName);
    final p2Label = _room.isLocalMode ? 'J2' : (_room.isHost ? _room.rivalName : _room.myName);

    return Scaffold(
      backgroundColor: GarabuTheme.background,
      body: NotebookBackground(
        child: SafeArea(
          child: Stack(
            children: [
              Column(
                children: [
                  P2PTopBar(
                    room: _room,
                    onClose: () => Navigator.of(context).pop(),
                    myScore: myScore,
                    rivalScore: rivScore,
                  ),
                  Expanded(
                    child: _setupPhase ? _buildSetupPanel(s) : _buildArena(s),
                  ),
                ],
              ),
              if (!_room.isReadyToPlay) P2PWaitingOverlay(room: _room),
              if (_winner != 0)
                P2PResultOverlay(
                  title: isDraw
                      ? s.tr('¡Empate cerrado!', 'Close draw!')
                      : (_room.isLocalMode
                          ? s.tr('¡Gana Jugador $_winner!', 'Player $_winner Wins!')
                          : (iWon
                              ? s.tr('¡Ganaste Disco Garabu!', 'You Won Disc-O!')
                              : s.tr('¡Ganó ${_room.rivalName}!', '${_room.rivalName} Won!'))),
                  scoreLine: '$p1Label $_p1Score  —  $_p2Score $p2Label',
                  iWon: iWon,
                  isDraw: isDraw,
                  onExit: () => Navigator.of(context).pop(),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildSetupPanel(AppStrings s) {
    final isHostControls = !_room.isLiveP2P || _room.isHost;
    final myFruit = _room.isLiveP2P && !_room.isHost ? _p2Fruit : _p1Fruit;

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(18, 12, 18, 22),
      child: Column(
        children: [
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(22),
              border: Border.all(color: GarabuTheme.warmSand, width: 1.5),
            ),
            child: Column(
              children: [
                Text(
                  s.tr('Elige tu fruta para los discos', 'Pick your fruit emblem'),
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w800,
                    color: GarabuTheme.deepEspresso,
                  ),
                ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 10,
                  runSpacing: 10,
                  alignment: WrapAlignment.center,
                  children: [
                    for (final key in kRequiredFruitGameKeys)
                      GestureDetector(
                        onTap: () {
                          ref.read(audioServiceProvider).playTap();
                          setState(() {
                            if (_room.isLiveP2P && !_room.isHost) {
                              _p2Fruit = key;
                              _room.send({'t': 'fruit', 'f': key});
                            } else {
                              _p1Fruit = key;
                              if (_p2Fruit == key) {
                                _p2Fruit = kRequiredFruitGameKeys.firstWhere((k) => k != key);
                              }
                            }
                          });
                        },
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 160),
                          width: 56,
                          height: 56,
                          padding: const EdgeInsets.all(6),
                          decoration: BoxDecoration(
                            color: myFruit == key
                                ? const Color(0xFFE91E63).withValues(alpha: 0.16)
                                : GarabuTheme.paperWhite,
                            shape: BoxShape.circle,
                            border: Border.all(
                              color: myFruit == key ? const Color(0xFFE91E63) : GarabuTheme.warmSand,
                              width: myFruit == key ? 2.6 : 1.3,
                            ),
                          ),
                          child: GarabuFruitSprite(
                            fruitKey: key,
                            decodedFruits: _fruits,
                            pet: widget.pet,
                            size: 40,
                          ),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 18),
                Text(
                  s.tr('Zona multiplicadora', 'Bonus zone'),
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w800,
                    color: GarabuTheme.deepEspresso,
                  ),
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    for (final opt in [
                      (val: 2, label: '2X'),
                      (val: 3, label: '3X'),
                      (val: 1, label: s.tr('Sin zona', 'None')),
                    ])
                      Expanded(
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 4),
                          child: ChoiceChip(
                            selected: _bonusMultiplier == opt.val,
                            label: SizedBox(
                              width: double.infinity,
                              child: Text(
                                opt.label,
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  fontWeight: FontWeight.w800,
                                  color: _bonusMultiplier == opt.val
                                      ? Colors.white
                                      : GarabuTheme.deepEspresso,
                                ),
                              ),
                            ),
                            selectedColor: const Color(0xFFE91E63),
                            backgroundColor: GarabuTheme.paperWhite,
                            onSelected: isHostControls
                                ? (_) {
                                    ref.read(audioServiceProvider).playTap();
                                    setState(() => _bonusMultiplier = opt.val);
                                  }
                                : null,
                          ),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 14),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                  decoration: BoxDecoration(
                    color: GarabuTheme.paperWhite,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: GarabuTheme.warmSand),
                  ),
                  child: Row(
                    children: [
                      const Icon(Icons.bolt_rounded, color: Color(0xFFE91E63), size: 20),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          s.tr(
                            '8 discos de 3 tamaños: los grandes pesan más y empujan fácil a los chicos. Llega a tu zona opuesta (+1) o al círculo bonus.',
                            '8 discs in 3 sizes: heavy large discs push small ones easily. Land in your far zone (+1) or the bonus ring.',
                          ),
                          style: const TextStyle(
                            fontSize: 12,
                            color: GarabuTheme.textSecondary,
                            height: 1.35,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          SizedBox(
            width: double.infinity,
            child: ElevatedButton.icon(
              onPressed: isHostControls
                  ? () => _startMatch(
                        seed: Random().nextInt(999999) + 1,
                        bonusMultiplier: _bonusMultiplier,
                        p1Fruit: _p1Fruit,
                        p2Fruit: _p2Fruit,
                        broadcast: true,
                      )
                  : null,
              icon: const Icon(Icons.play_arrow_rounded),
              label: Text(
                isHostControls
                    ? s.tr('¡Empezar Disco Garabu!', 'Start Disc-O!')
                    : s.tr('Esperando inicio del anfitrión…', 'Waiting for host to start…'),
                style: const TextStyle(fontSize: 15.5, fontWeight: FontWeight.w900),
              ),
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFFE91E63),
                foregroundColor: Colors.white,
                elevation: 0,
                padding: const EdgeInsets.symmetric(vertical: 15),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildArena(AppStrings s) {
    final topOwner = _flipView ? 1 : 2;
    final bottomOwner = _flipView ? 2 : 1;
    final topScore = topOwner == 1 ? _p1Score : _p2Score;
    final bottomScore = bottomOwner == 1 ? _p1Score : _p2Score;
    final topDelta = topOwner == 1 ? _p1Delta : _p2Delta;
    final bottomDelta = bottomOwner == 1 ? _p1Delta : _p2Delta;
    final topQueue = topOwner == 1 ? _p1Queue : _p2Queue;
    final bottomQueue = bottomOwner == 1 ? _p1Queue : _p2Queue;

    final p1Label = _room.isLocalMode ? 'J1' : (_room.isHost ? _room.myName : _room.rivalName);
    final p2Label = _room.isLocalMode ? 'J2' : (_room.isHost ? _room.rivalName : _room.myName);
    final topLabel = topOwner == 1 ? p1Label : p2Label;
    final bottomLabel = bottomOwner == 1 ? p1Label : p2Label;

    final turnText = _winner != 0
        ? (_winner == 3
            ? s.tr('¡Empate!', 'Draw!')
            : (_room.isLocalMode
                ? s.tr('¡Gana J$_winner!', 'P$_winner Wins!')
                : (_winner == _myId ? s.tr('¡Ganaste!', 'You Win!') : s.tr('Perdiste', 'You Lose'))))
        : (_simulating
            ? s.tr('Deslizando…', 'Sliding…')
            : (_canAimNow
                ? (_room.isLocalMode
                    ? s.tr('Turno J$_turn · Arrastra para lanzar', 'P$_turn turn · Drag to flick')
                    : s.tr('Tu turno · Jala hacia atrás', 'Your turn · Pull back to flick'))
                : s.tr('Turno de ${_turn == 1 ? p1Label : p2Label}',
                    '${_turn == 1 ? p1Label : p2Label}\'s turn')));

    return Column(
      children: [
        // Marcador dinámico estilo Disc-O con insignias +1 / -1 y cronómetro
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 4, 12, 6),
          child: Row(
            children: [
              _buildScorePill(
                label: bottomLabel,
                score: bottomScore,
                delta: bottomDelta,
                color: _colorForOwner(bottomOwner),
                isActive: _winner == 0 && _turn == bottomOwner,
                fruitKey: bottomOwner == 1 ? _p1Fruit : _p2Fruit,
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Column(
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                      decoration: BoxDecoration(
                        color: _secondsLeft <= 4 && _winner == 0
                            ? const Color(0xFFFFEBEE)
                            : Colors.white,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: _secondsLeft <= 4 && _winner == 0
                              ? const Color(0xFFE53935)
                              : GarabuTheme.warmSand,
                        ),
                      ),
                      child: Text(
                        _winner == 0 ? '${_secondsLeft}s' : 'FIN',
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w900,
                          color: _secondsLeft <= 4 && _winner == 0
                              ? const Color(0xFFC62828)
                              : GarabuTheme.deepEspresso,
                        ),
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      turnText,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        color: GarabuTheme.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 6),
              _buildScorePill(
                label: topLabel,
                score: topScore,
                delta: topDelta,
                color: _colorForOwner(topOwner),
                isActive: _winner == 0 && _turn == topOwner,
                fruitKey: topOwner == 1 ? _p1Fruit : _p2Fruit,
              ),
            ],
          ),
        ),

        // Pista principal de Disco Garabu (aspect ratio fijo 1:1.45 para física circular exacta)
        Expanded(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 2, 12, 10),
            child: Center(
              child: AspectRatio(
                aspectRatio: 1 / kDiscoAspect,
                child: LayoutBuilder(
              builder: (context, constraints) {
                final size = Size(constraints.maxWidth, constraints.maxHeight);
                final discScreenPos = _activeNextDisc != null && !_simulating && _winner == 0
                    ? _toScreen(Offset(_launchX, _turn == 1 ? 0.92 : 0.08), size)
                    : null;

                return ClipRRect(
                  borderRadius: BorderRadius.circular(24),
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onPanStart: (d) => _onPanStart(d, size),
                    onPanUpdate: (d) => _onPanUpdate(d, size),
                    onPanEnd: _onPanEnd,
                    child: Stack(
                      children: [
                        // Fondo, zonas de puntuación, zona 2X, trayectorias y colas de discos
                        Positioned.fill(
                          child: CustomPaint(
                            painter: _DiscoArenaPainter(
                              flipView: _flipView,
                              pieces: _pieces,
                              ripples: _ripples,
                              bonusCenter: _bonusCenter,
                              bonusRadius: _bonusRadius,
                              bonusMultiplier: _bonusMultiplier,
                              topQueue: topQueue,
                              bottomQueue: bottomQueue,
                              topOwner: topOwner,
                              bottomOwner: bottomOwner,
                              activeTurn: _turn,
                              activeNextDisc: (!_simulating && _winner == 0) ? _activeNextDisc : null,
                              launchX: _launchX,
                              isAiming: _isAiming,
                              aimVector: _aimVector,
                            ),
                          ),
                        ),

                        // Frutas dibujadas centradas dentro de cada disco en el tablero
                        for (final p in _pieces)
                          if (!p.eliminated)
                            Positioned(
                              left: _toScreen(Offset(p.x, p.y), size).dx - p.radius * size.width * 0.62,
                              top: _toScreen(Offset(p.x, p.y), size).dy - p.radius * size.width * 0.62,
                              child: IgnorePointer(
                                child: GarabuFruitSprite(
                                  fruitKey: p.owner == 1 ? _p1Fruit : _p2Fruit,
                                  decodedFruits: _fruits,
                                  pet: widget.pet,
                                  size: p.radius * size.width * 1.24,
                                ),
                              ),
                            ),

                        // Fruta en el disco listo para lanzar
                        if (discScreenPos != null && _activeNextDisc != null)
                          Positioned(
                            left: discScreenPos.dx - _activeNextDisc!.radius * size.width * 0.62,
                            top: discScreenPos.dy - _activeNextDisc!.radius * size.width * 0.62,
                            child: IgnorePointer(
                              child: GarabuFruitSprite(
                                fruitKey: _turn == 1 ? _p1Fruit : _p2Fruit,
                                decodedFruits: _fruits,
                                pet: widget.pet,
                                size: _activeNextDisc!.radius * size.width * 1.24,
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
        ),
      ],
    );
  }

  Widget _buildScorePill({
    required String label,
    required int score,
    required int delta,
    required Color color,
    required bool isActive,
    required String fruitKey,
  }) {
    return AnimatedContainer(
      duration: const Duration(milliseconds: 200),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: isActive ? color.withValues(alpha: 0.14) : Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: isActive ? color : GarabuTheme.warmSand,
          width: isActive ? 2.0 : 1.2,
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          GarabuFruitSprite(
            fruitKey: fruitKey,
            decodedFruits: _fruits,
            pet: widget.pet,
            size: 22,
          ),
          const SizedBox(width: 6),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 10.5,
                  fontWeight: FontWeight.w700,
                  color: GarabuTheme.textSecondary,
                ),
              ),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    '$score',
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w900,
                      color: color,
                    ),
                  ),
                  if (delta != 0) ...[
                    const SizedBox(width: 4),
                    Text(
                      delta > 0 ? '+$delta' : '$delta',
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w900,
                        color: delta > 0 ? const Color(0xFF2E7D32) : const Color(0xFFC62828),
                      ),
                    ),
                  ],
                ],
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _DiscoArenaPainter extends CustomPainter {
  final bool flipView;
  final List<DiscoPiece> pieces;
  final List<_CollisionRipple> ripples;
  final Offset bonusCenter;
  final double bonusRadius;
  final int bonusMultiplier;
  final List<DiscoSize> topQueue;
  final List<DiscoSize> bottomQueue;
  final int topOwner;
  final int bottomOwner;
  final int activeTurn;
  final DiscoSize? activeNextDisc;
  final double launchX;
  final bool isAiming;
  final Offset aimVector;

  _DiscoArenaPainter({
    required this.flipView,
    required this.pieces,
    required this.ripples,
    required this.bonusCenter,
    required this.bonusRadius,
    required this.bonusMultiplier,
    required this.topQueue,
    required this.bottomQueue,
    required this.topOwner,
    required this.bottomOwner,
    required this.activeTurn,
    required this.activeNextDisc,
    required this.launchX,
    required this.isAiming,
    required this.aimVector,
  });

  Color _ownerColor(int owner) =>
      owner == 1 ? const Color(0xFFE91E63) : const Color(0xFF0288D1);

  Offset _map(Offset n, Size s) {
    final nx = flipView ? 1.0 - n.dx : n.dx;
    final ny = flipView ? 1.0 - n.dy : n.dy;
    return Offset(nx * s.width, ny * s.height);
  }

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;

    // 1. Fondo oscuro de las bandas de lanzamiento (arriba y abajo)
    canvas.drawRect(Rect.fromLTWH(0, 0, w, h), Paint()..color = const Color(0xFF231917));

    // 2. Dos zonas de puntuación centrales (mitad superior y mitad inferior)
    final topY = kDiscoBoardTop * h;
    final midY = kDiscoBoardMid * h;
    final botY = kDiscoBoardBottom * h;

    // En coordenadas del mundo: mitad superior pertenece a J1 (Rosa), mitad inferior a J2 (Azul).
    // Si flipView == true, la mitad superior en pantalla es la de J2 (Azul) y la inferior la de J1 (Rosa).
    final upperZoneOwner = flipView ? 2 : 1;
    final lowerZoneOwner = flipView ? 1 : 2;
    final upperColor = _ownerColor(upperZoneOwner);
    final lowerColor = _ownerColor(lowerZoneOwner);

    final upperRect = Rect.fromLTWH(0, topY, w, midY - topY);
    final lowerRect = Rect.fromLTWH(0, midY, w, botY - midY);

    canvas.drawRect(
      upperRect,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            upperColor.withValues(alpha: 0.34),
            upperColor.withValues(alpha: 0.16),
          ],
        ).createShader(upperRect),
    );
    canvas.drawRect(
      lowerRect,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            lowerColor.withValues(alpha: 0.16),
            lowerColor.withValues(alpha: 0.34),
          ],
        ).createShader(lowerRect),
    );

    // Base crema suave para mantener look Garabu legible
    canvas.drawRect(
      Rect.fromLTWH(0, topY, w, botY - topY),
      Paint()..color = GarabuTheme.paperWhite.withValues(alpha: 0.14),
    );

    // Cuadrícula sutil de cuaderno en el área de puntuación
    final gridPaint = Paint()
      ..color = Colors.white.withValues(alpha: 0.10)
      ..strokeWidth = 1.0;
    for (double x = w * 0.125; x < w; x += w * 0.125) {
      canvas.drawLine(Offset(x, topY), Offset(x, botY), gridPaint);
    }
    for (double y = topY + 28; y < botY; y += 28) {
      canvas.drawLine(Offset(0, y), Offset(w, y), gridPaint);
    }

    // Líneas divisorias nítidas
    final borderPaint = Paint()
      ..color = Colors.white.withValues(alpha: 0.78)
      ..strokeWidth = 2.4;
    canvas.drawLine(Offset(0, topY), Offset(w, topY), borderPaint);
    canvas.drawLine(Offset(0, midY), Offset(w, midY), borderPaint..strokeWidth = 2.0);
    canvas.drawLine(Offset(0, botY), Offset(w, botY), borderPaint..strokeWidth = 2.4);

    // Indicadores discretos de qué mitad suma para quién
    _drawZoneHint(canvas, Offset(12, topY + 8), upperColor, '+1');
    _drawZoneHint(canvas, Offset(12, botY - 24), lowerColor, '+1');

    // 3. Zona compartida multiplicadora (2X / 3X)
    if (bonusMultiplier > 1) {
      final bc = _map(bonusCenter, size);
      final br = bonusRadius * w;

      canvas.drawCircle(
        bc,
        br,
        Paint()
          ..shader = RadialGradient(
            colors: [
              const Color(0xFFFFD54F).withValues(alpha: 0.45),
              const Color(0xFFE91E63).withValues(alpha: 0.25),
            ],
          ).createShader(Rect.fromCircle(center: bc, radius: br)),
      );
      canvas.drawCircle(
        bc,
        br,
        Paint()
          ..color = Colors.white.withValues(alpha: 0.92)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 3.0,
      );

      final tp = TextPainter(
        text: TextSpan(
          text: '${bonusMultiplier}X',
          style: TextStyle(
            fontSize: br * 0.72,
            fontWeight: FontWeight.w900,
            color: Colors.white.withValues(alpha: 0.88),
            letterSpacing: -1,
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      tp.paint(canvas, bc - Offset(tp.width / 2, tp.height / 2));
    }

    // 4. Colas de discos restantes (tamaños visibles arriba a la derecha y abajo a la izquierda)
    _drawQueueDots(
      canvas: canvas,
      queue: topQueue,
      color: _ownerColor(topOwner),
      y: topY * 0.76,
      startRight: true,
      width: w,
    );
    _drawQueueDots(
      canvas: canvas,
      queue: bottomQueue,
      color: _ownerColor(bottomOwner),
      y: botY + (h - botY) * 0.72,
      startRight: false,
      width: w,
    );

    // 5. Ondas de colisión
    for (final r in ripples) {
      final rp = _map(r.pos, size);
      final rad = 10 + r.progress * 38;
      canvas.drawCircle(
        rp,
        rad,
        Paint()
          ..color = r.color.withValues(alpha: (1.0 - r.progress).clamp(0.0, 1.0) * 0.65)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.6,
      );
    }

    // 6. Guía punteada de disparo si se está apuntando
    if (isAiming && activeNextDisc != null && aimVector.distance > 0.04) {
      final startNorm = Offset(launchX, activeTurn == 1 ? 0.92 : 0.08);
      final startScreen = _map(startNorm, size);
      final pullRatio = (aimVector.distance / 0.36).clamp(0.0, 1.0);
      final dirNorm = Offset(aimVector.dx / aimVector.distance, aimVector.dy / aimVector.distance);

      final guideColor = Color.lerp(
        const Color(0xFF66BB6A),
        const Color(0xFFFF5252),
        pullRatio,
      )!;

      for (int i = 1; i <= 8; i++) {
        final step = i * 0.055 * (0.45 + pullRatio * 0.85);
        final pt = _map(
          Offset(startNorm.dx + dirNorm.dx * step, startNorm.dy + (dirNorm.dy * step) / kDiscoAspect),
          size,
        );
        canvas.drawCircle(
          pt,
          (4.6 - i * 0.35).clamp(1.8, 5.0),
          Paint()..color = guideColor.withValues(alpha: (0.95 - i * 0.09).clamp(0.15, 0.95)),
        );
      }

      // Flecha elástica corta desde el disco
      final tipStep = 0.09 + pullRatio * 0.16;
      final tipScreen = _map(
        Offset(startNorm.dx + dirNorm.dx * tipStep, startNorm.dy + (dirNorm.dy * tipStep) / kDiscoAspect),
        size,
      );
      canvas.drawLine(
        startScreen,
        tipScreen,
        Paint()
          ..color = guideColor
          ..strokeWidth = 3.2
          ..strokeCap = StrokeCap.round,
      );
    }

    // 7. Discos colocados sobre el tablero
    for (final p in pieces) {
      if (p.eliminated) continue;
      final center = _map(Offset(p.x, p.y), size);
      final r = p.radius * w;
      final pts = scoreForDiscoPiece(
        piece: p,
        bonusCenter: bonusCenter,
        bonusRadius: bonusRadius,
        bonusMultiplier: bonusMultiplier,
      );
      _drawDisc(canvas, center, r, _ownerColor(p.owner), scoring: pts > 0, bonusPts: pts);
    }

    // 8. Disco listo en la zona de lanzamiento
    if (activeNextDisc != null) {
      final startNorm = Offset(launchX, activeTurn == 1 ? 0.92 : 0.08);
      final center = _map(startNorm, size);
      final r = activeNextDisc!.radius * w;
      // Halo pulsante sutil indicando turno
      canvas.drawCircle(
        center,
        r + 6,
        Paint()
          ..color = _ownerColor(activeTurn).withValues(alpha: 0.28)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.5,
      );
      _drawDisc(canvas, center, r, _ownerColor(activeTurn), scoring: false, bonusPts: 0);
    }
  }

  void _drawZoneHint(Canvas canvas, Offset pos, Color color, String text) {
    final tp = TextPainter(
      text: TextSpan(
        text: text,
        style: TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w900,
          color: Colors.white.withValues(alpha: 0.8),
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(pos.dx - 4, pos.dy - 2, tp.width + 8, tp.height + 4),
        const Radius.circular(6),
      ),
      Paint()..color = color.withValues(alpha: 0.65),
    );
    tp.paint(canvas, pos);
  }

  void _drawQueueDots({
    required Canvas canvas,
    required List<DiscoSize> queue,
    required Color color,
    required double y,
    required bool startRight,
    required double width,
  }) {
    // Mostramos los discos pendientes (excluyendo el activo que ya está listo en el centro si es su turno)
    double cursor = startRight ? width - 16 : 16;
    for (int i = 0; i < queue.length; i++) {
      final dSize = queue[i];
      final r = dSize == DiscoSize.large ? 8.5 : (dSize == DiscoSize.medium ? 6.2 : 4.2);
      final cx = startRight ? cursor - r : cursor + r;
      canvas.drawCircle(Offset(cx, y), r, Paint()..color = color.withValues(alpha: 0.35));
      canvas.drawCircle(
        Offset(cx, y),
        r,
        Paint()
          ..color = color.withValues(alpha: 0.85)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.6,
      );
      cursor += startRight ? -(r * 2 + 6) : (r * 2 + 6);
    }
  }

  void _drawDisc(
    Canvas canvas,
    Offset center,
    double r,
    Color color, {
    required bool scoring,
    required int bonusPts,
  }) {
    // Sombra suave
    canvas.drawCircle(
      center + const Offset(0, 3),
      r,
      Paint()..color = Colors.black.withValues(alpha: 0.25),
    );

    // Anillo exterior vibrante
    canvas.drawCircle(center, r, Paint()..color = color);
    canvas.drawCircle(
      center,
      r * 0.78,
      Paint()..color = Colors.white.withValues(alpha: 0.92),
    );
    canvas.drawCircle(
      center,
      r,
      Paint()
        ..color = scoring ? const Color(0xFFFFF59D) : GarabuTheme.deepEspresso.withValues(alpha: 0.8)
        ..style = PaintingStyle.stroke
        ..strokeWidth = scoring ? 2.8 : 2.0,
    );

    // Insignia +2 / +3 si está dentro de la zona bonus
    if (bonusPts >= 2) {
      final tp = TextPainter(
        text: TextSpan(
          text: '+$bonusPts',
          style: const TextStyle(
            fontSize: 10.5,
            fontWeight: FontWeight.w900,
            color: Colors.white,
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      final badge = Offset(center.dx + r * 0.58, center.dy - r * 0.72);
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromCenter(center: badge, width: tp.width + 8, height: tp.height + 4),
          const Radius.circular(8),
        ),
        Paint()..color = const Color(0xFFFF8F00),
      );
      tp.paint(canvas, badge - Offset(tp.width / 2, tp.height / 2));
    }
  }

  @override
  bool shouldRepaint(covariant _DiscoArenaPainter oldDelegate) => true;
}
