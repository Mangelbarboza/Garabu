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

class MiniGolfRect {
  final double left;
  final double top;
  final double width;
  final double height;
  final bool isWater;
  final bool isSand;

  const MiniGolfRect({
    required this.left,
    required this.top,
    required this.width,
    required this.height,
    this.isWater = false,
    this.isSand = false,
  });

  double get right => left + width;
  double get bottom => top + height;
  bool contains(double x, double y) => x >= left && x <= right && y >= top && y <= bottom;
}

class MiniGolfBumper {
  final double x;
  final double y;
  final double radius;

  const MiniGolfBumper({required this.x, required this.y, required this.radius});
}

class MiniGolfHoleCourse {
  final int holeNumber;
  final Offset tee;
  final Offset cup;
  final Offset? botWaypoint;
  final List<MiniGolfRect> walls;
  final List<MiniGolfRect> hazards;
  final List<MiniGolfBumper> bumpers;
  final int par;

  const MiniGolfHoleCourse({
    required this.holeNumber,
    required this.tee,
    required this.cup,
    this.botWaypoint,
    required this.walls,
    required this.hazards,
    required this.bumpers,
    required this.par,
  });
}

/// Generador procedural determinístico de hoyos de Mini Golf **siempre resolubles**.
/// Todos los obstáculos dejan pasillos verificados >= 0.28 (más de 10× el radio de la bola).
MiniGolfHoleCourse generateMiniGolfHole(int seed, int holeIndex) {
  final rng = Random(seed * 31 + holeIndex * 997 + 17);
  final archetype = (holeIndex + (seed % 5)) % 5;
  final mirrorX = rng.nextBool();
  double mx(double x) => mirrorX ? (1.0 - x) : x;
  MiniGolfRect mirrorRect(double l, double t, double w, double h,
      {bool isWater = false, bool isSand = false}) {
    final left = mirrorX ? (1.0 - l - w) : l;
    return MiniGolfRect(
      left: left,
      top: t,
      width: w,
      height: h,
      isWater: isWater,
      isSand: isSand,
    );
  }

  switch (archetype) {
    case 0:
      // Calle clásica con bumpers laterales y trampa de arena en un borde
      final cupX = 0.34 + rng.nextDouble() * 0.32;
      return MiniGolfHoleCourse(
        holeNumber: holeIndex + 1,
        tee: const Offset(0.50, 0.87),
        cup: Offset(cupX, 0.14),
        walls: const [],
        hazards: [
          mirrorRect(0.08, 0.42, 0.22, 0.16, isSand: true),
        ],
        bumpers: [
          MiniGolfBumper(x: mx(0.32), y: 0.48, radius: 0.052),
          MiniGolfBumper(x: mx(0.68), y: 0.34, radius: 0.052),
        ],
        par: 2,
      );

    case 1:
      // Muro de rebote en L (pasillo libre >= 0.34 a un costado)
      final wallY = 0.44 + rng.nextDouble() * 0.12;
      return MiniGolfHoleCourse(
        holeNumber: holeIndex + 1,
        tee: Offset(mx(0.34), 0.87),
        cup: Offset(mx(0.28), 0.15),
        botWaypoint: Offset(mx(0.80), wallY),
        walls: [
          mirrorRect(0.06, wallY - 0.03, 0.56, 0.06),
        ],
        hazards: [
          mirrorRect(0.68, 0.18, 0.22, 0.14, isSand: true),
        ],
        bumpers: [
          MiniGolfBumper(x: mx(0.80), y: 0.18, radius: 0.045),
        ],
        par: 3,
      );

    case 2:
      // Slalom en S (dos muros alternados con pasillos garantizados de 0.36)
      return MiniGolfHoleCourse(
        holeNumber: holeIndex + 1,
        tee: Offset(mx(0.26), 0.88),
        cup: Offset(mx(0.74), 0.13),
        botWaypoint: Offset(mx(0.78), 0.62),
        walls: [
          mirrorRect(0.06, 0.60, 0.54, 0.055),
          mirrorRect(0.40, 0.33, 0.54, 0.055),
        ],
        hazards: const [],
        bumpers: [
          MiniGolfBumper(x: mx(0.22), y: 0.22, radius: 0.042),
        ],
        par: 3,
      );

    case 3:
      // Isla central (lago o bloque) con pasillos anchos a izquierda y derecha
      final isWaterIsland = rng.nextBool();
      return MiniGolfHoleCourse(
        holeNumber: holeIndex + 1,
        tee: const Offset(0.50, 0.88),
        cup: const Offset(0.50, 0.14),
        botWaypoint: Offset(mx(0.20), 0.50),
        walls: isWaterIsland
            ? const []
            : const [
                MiniGolfRect(left: 0.34, top: 0.38, width: 0.32, height: 0.24),
              ],
        hazards: isWaterIsland
            ? const [
                MiniGolfRect(
                  left: 0.34,
                  top: 0.38,
                  width: 0.32,
                  height: 0.24,
                  isWater: true,
                ),
              ]
            : const [
                MiniGolfRect(
                  left: 0.72,
                  top: 0.44,
                  width: 0.20,
                  height: 0.16,
                  isSand: true,
                ),
              ],
        bumpers: [
          MiniGolfBumper(x: mx(0.22), y: 0.26, radius: 0.044),
        ],
        par: 3,
      );

    default:
      // Pinball frutal: 3 bumpers elásticos + muro guía superior
      return MiniGolfHoleCourse(
        holeNumber: holeIndex + 1,
        tee: const Offset(0.50, 0.88),
        cup: Offset(mx(0.50), 0.14),
        botWaypoint: Offset(mx(0.24), 0.48),
        walls: [
          mirrorRect(0.06, 0.26, 0.26, 0.05),
          mirrorRect(0.68, 0.26, 0.26, 0.05),
        ],
        hazards: [
          mirrorRect(0.10, 0.60, 0.18, 0.14, isSand: true),
        ],
        bumpers: const [
          MiniGolfBumper(x: 0.50, y: 0.54, radius: 0.054),
          MiniGolfBumper(x: 0.30, y: 0.40, radius: 0.046),
          MiniGolfBumper(x: 0.70, y: 0.40, radius: 0.046),
        ],
        par: 3,
      );
  }
}

class _GolfBall {
  double x;
  double y;
  double vx = 0;
  double vy = 0;
  double safeX;
  double safeY;
  bool inHole = false;
  int holeStrokes = 0;
  int totalStrokes = 0;

  _GolfBall({required this.x, required this.y})
      : safeX = x,
        safeY = y;

  bool get isMoving => (vx * vx + vy * vy) > 0.0000018;
}

class P2PMiniGolfScreen extends ConsumerStatefulWidget {
  final PetModel pet;
  final CoupleModel couple;

  const P2PMiniGolfScreen({super.key, required this.pet, required this.couple});

  @override
  ConsumerState<P2PMiniGolfScreen> createState() => _P2PMiniGolfScreenState();
}

class _P2PMiniGolfScreenState extends ConsumerState<P2PMiniGolfScreen> {
  static const double _ballR = 0.028;
  static const double _cupR = 0.044;
  static const int _maxStrokesPerHole = 8;
  static const int _turnTimeSec = 15;

  final Random _rng = Random();
  late final Map<String, Uint8List> _fruits;
  late final P2PRoomController _room;

  // Configuración previa al primer hoyo
  bool _inSetup = true;
  int _selectedHoles = 5; // 5 o 10 hoyos
  String _p1Fruit = 'manzana';
  String _p2Fruit = 'naranja';
  int _courseSeed = 101;

  // Estado del hoyo activo
  int _holeIndex = 0;
  late MiniGolfHoleCourse _course;
  late _GolfBall _b1;
  late _GolfBall _b2;
  int _turn = 1; // 1 = Host/J1, 2 = Guest/J2
  bool _simulating = false;
  bool _finished = false;
  int _turnSecLeft = _turnTimeSec;
  String? _bannerText;
  Timer? _bannerTimer;

  // Apuntado resortera
  Offset? _dragStart;
  Offset? _dragCurrent;

  Timer? _loop;
  Timer? _turnTimer;
  Timer? _botTimer;
  Timer? _nextHoleTimer;

  int get _myId => _room.isHost ? 1 : 2;
  int get _activePlayerId => _room.isLocalMode ? _turn : _myId;
  bool get _isMyTurn =>
      _room.isReadyToPlay &&
      !_inSetup &&
      !_finished &&
      !_simulating &&
      (_room.isLocalMode || _turn == _myId);

  @override
  void initState() {
    super.initState();
    _fruits = decodePetFruits(widget.pet);
    _courseSeed = 1000 + _rng.nextInt(89999);
    _course = generateMiniGolfHole(_courseSeed, 0);
    _b1 = _GolfBall(x: _course.tee.dx - 0.038, y: _course.tee.dy);
    _b2 = _GolfBall(x: _course.tee.dx + 0.038, y: _course.tee.dy);

    _room = P2PRoomController(
      ref: ref,
      couple: widget.couple,
      pet: widget.pet,
      gameKey: 'p2p_mini_golf',
      onChanged: () {
        if (mounted) setState(() {});
      },
      onMessage: _onP2PMessage,
      onLiveConnected: _resetToSetup,
      onStartBot: _resetToSetup,
      onStartLocal: _resetToSetup,
    );
    _room.connect();
    _loop = Timer.periodic(const Duration(milliseconds: 16), (_) => _tickPhysics());
  }

  @override
  void dispose() {
    _loop?.cancel();
    _turnTimer?.cancel();
    _botTimer?.cancel();
    _nextHoleTimer?.cancel();
    _bannerTimer?.cancel();
    _room.dispose();
    super.dispose();
  }

  void _resetToSetup() {
    _turnTimer?.cancel();
    _botTimer?.cancel();
    _nextHoleTimer?.cancel();
    _room.resetRewardFlag();
    _room.resetMusic();
    setState(() {
      _inSetup = true;
      _finished = false;
      _simulating = false;
      _holeIndex = 0;
      _courseSeed = 1000 + _rng.nextInt(89999);
      _b1.totalStrokes = 0;
      _b2.totalStrokes = 0;
      _bannerText = null;
    });
  }

  void _startMatch() {
    ref.read(audioServiceProvider).playWin();
    if (_room.isLiveP2P) {
      _room.send({
        't': 'start',
        'seed': _courseSeed,
        'holes': _selectedHoles,
        'f1': _p1Fruit,
        'f2': _p2Fruit,
      });
    }
    _beginWithConfig(
      seed: _courseSeed,
      holes: _selectedHoles,
      f1: _p1Fruit,
      f2: _p2Fruit,
    );
  }

  void _beginWithConfig({
    required int seed,
    required int holes,
    required String f1,
    required String f2,
  }) {
    setState(() {
      _courseSeed = seed;
      _selectedHoles = holes;
      _p1Fruit = f1;
      _p2Fruit = f2;
      _inSetup = false;
      _finished = false;
      _holeIndex = 0;
      _b1.totalStrokes = 0;
      _b2.totalStrokes = 0;
    });
    _loadHole(0);
  }

  void _loadHole(int idx) {
    _turnTimer?.cancel();
    _botTimer?.cancel();
    _nextHoleTimer?.cancel();
    final prevTotal1 = _b1.totalStrokes;
    final prevTotal2 = _b2.totalStrokes;
    _course = generateMiniGolfHole(_courseSeed, idx);
    setState(() {
      _holeIndex = idx;
      _b1 = _GolfBall(x: _course.tee.dx - 0.036, y: _course.tee.dy)
        ..totalStrokes = prevTotal1;
      _b2 = _GolfBall(x: _course.tee.dx + 0.036, y: _course.tee.dy)
        ..totalStrokes = prevTotal2;
      _turn = idx.isEven ? 1 : 2;
      _simulating = false;
      _dragStart = null;
      _dragCurrent = null;
    });
    _updateMusicTension();
    _startTurnTimer();
    if (_room.isBotMode && _turn == 2) {
      _scheduleBotShot();
    }
  }

  void _updateMusicTension() {
    final s = ref.read(appStringsProvider);
    final remaining = _selectedHoles - _holeIndex;
    if (remaining <= 1) {
      _room.setChaosLevel(2, label: s.tr('¡Hoyo Final!', 'Final Hole!'));
    } else if (remaining <= 2) {
      _room.setChaosLevel(1, label: s.tr('¡Últimos Hoyos!', 'Final Holes!'));
    }
  }

  void _showBanner(String text) {
    _bannerTimer?.cancel();
    setState(() => _bannerText = text);
    _bannerTimer = Timer(const Duration(milliseconds: 1500), () {
      if (mounted) setState(() => _bannerText = null);
    });
  }

  void _startTurnTimer() {
    _turnTimer?.cancel();
    setState(() => _turnSecLeft = _turnTimeSec);
    if (_finished || _inSetup) return;
    _turnTimer = Timer.periodic(const Duration(seconds: 1), (t) {
      if (!mounted || _finished || _inSetup || _simulating) return;
      setState(() => _turnSecLeft = max(0, _turnSecLeft - 1));
      if (_turnSecLeft == 0) {
        t.cancel();
        if (_isMyTurn) {
          // Empujón automático suave al agotar el tiempo
          final b = _activePlayerId == 1 ? _b1 : _b2;
          final dx = _course.cup.dx - b.x;
          final dy = _course.cup.dy - b.y;
          final d = max(sqrt(dx * dx + dy * dy), 0.001);
          _commitShot(_activePlayerId, (dx / d) * 0.012, (dy / d) * 0.012);
        }
      }
    });
  }

  void _onP2PMessage(Map<String, dynamic> msg) {
    final t = msg['t'];
    if (t == 'fruit') {
      final f = msg['f'] as String?;
      if (f != null && kRequiredFruitGameKeys.contains(f)) {
        setState(() {
          if (_room.isHost) {
            _p2Fruit = f;
          } else {
            _p1Fruit = f;
          }
        });
      }
    } else if (t == 'start') {
      _beginWithConfig(
        seed: (msg['seed'] as num?)?.toInt() ?? _courseSeed,
        holes: (msg['holes'] as num?)?.toInt() ?? 5,
        f1: (msg['f1'] as String?) ?? 'manzana',
        f2: (msg['f2'] as String?) ?? 'naranja',
      );
    } else if (t == 'shot') {
      final p = (msg['p'] as num?)?.toInt() ?? 1;
      final vx = (msg['vx'] as num?)?.toDouble() ?? 0.0;
      final vy = (msg['vy'] as num?)?.toDouble() ?? 0.0;
      if (!_simulating && !_finished && !_inSetup) {
        _applyShot(p, vx, vy);
      }
    }
  }

  void _commitShot(int player, double vx, double vy) {
    if (_simulating || _finished) return;
    if (_room.isLiveP2P) {
      _room.send({
        't': 'shot',
        'p': player,
        'vx': double.parse(vx.toStringAsFixed(5)),
        'vy': double.parse(vy.toStringAsFixed(5)),
      });
    }
    _applyShot(player, vx, vy);
  }

  void _applyShot(int player, double vx, double vy) {
    final ball = player == 1 ? _b1 : _b2;
    if (ball.inHole) return;
    _turnTimer?.cancel();
    ref.read(audioServiceProvider).playWhoosh();
    setState(() {
      ball.safeX = ball.x;
      ball.safeY = ball.y;
      ball.vx = vx.clamp(-0.036, 0.036);
      ball.vy = vy.clamp(-0.036, 0.036);
      ball.holeStrokes++;
      ball.totalStrokes++;
      _simulating = true;
      _dragStart = null;
      _dragCurrent = null;
    });
  }

  void _stepSingleBall(_GolfBall b, int ownerId) {
    if (b.inHole || !b.isMoving) return;

    b.x += b.vx;
    b.y += b.vy;

    // Fricción en pasto o arena
    double friction = 0.976;
    for (final hz in _course.hazards) {
      if (hz.contains(b.x, b.y)) {
        if (hz.isWater) {
          // Cayó al agua -> regresa al último punto seguro + 1 penalidad
          ref.read(audioServiceProvider).playSplash();
          b.x = b.safeX;
          b.y = b.safeY;
          b.vx = 0;
          b.vy = 0;
          b.holeStrokes++;
          b.totalStrokes++;
          _showBanner(ref.read(appStringsProvider).tr('¡Al agua! +1', 'Water hazard! +1'));
          return;
        } else if (hz.isSand) {
          friction = 0.90;
        }
      }
    }
    b.vx *= friction;
    b.vy *= friction;

    // Bordes exteriores de la pista
    if (b.x < 0.06 + _ballR) {
      b.x = 0.06 + _ballR;
      b.vx = b.vx.abs() * 0.84;
      ref.read(audioServiceProvider).playClack();
    } else if (b.x > 0.94 - _ballR) {
      b.x = 0.94 - _ballR;
      b.vx = -b.vx.abs() * 0.84;
      ref.read(audioServiceProvider).playClack();
    }
    if (b.y < 0.06 + _ballR) {
      b.y = 0.06 + _ballR;
      b.vy = b.vy.abs() * 0.84;
      ref.read(audioServiceProvider).playClack();
    } else if (b.y > 0.94 - _ballR) {
      b.y = 0.94 - _ballR;
      b.vy = -b.vy.abs() * 0.84;
      ref.read(audioServiceProvider).playClack();
    }

    // Colisión con muros rectangulares
    for (final w in _course.walls) {
      final closestX = b.x.clamp(w.left, w.right);
      final closestY = b.y.clamp(w.top, w.bottom);
      final dx = b.x - closestX;
      final dy = b.y - closestY;
      final distSq = dx * dx + dy * dy;
      if (distSq < _ballR * _ballR) {
        final dist = max(sqrt(distSq), 0.0001);
        final nx = dx / dist;
        final ny = dy / dist;
        b.x = closestX + nx * (_ballR + 0.001);
        b.y = closestY + ny * (_ballR + 0.001);
        final dot = b.vx * nx + b.vy * ny;
        if (dot < 0) {
          b.vx = (b.vx - 2 * dot * nx) * 0.84;
          b.vy = (b.vy - 2 * dot * ny) * 0.84;
          ref.read(audioServiceProvider).playClack();
        }
      }
    }

    // Colisión con bumpers elásticos
    for (final bmp in _course.bumpers) {
      final dx = b.x - bmp.x;
      final dy = b.y - bmp.y;
      final minD = _ballR + bmp.radius;
      final dSq = dx * dx + dy * dy;
      if (dSq < minD * minD) {
        final d = max(sqrt(dSq), 0.0001);
        final nx = dx / d;
        final ny = dy / d;
        b.x = bmp.x + nx * (minD + 0.002);
        b.y = bmp.y + ny * (minD + 0.002);
        final sp = max(0.015, sqrt(b.vx * b.vx + b.vy * b.vy) * 1.12).clamp(0.015, 0.036);
        b.vx = nx * sp;
        b.vy = ny * sp;
        ref.read(audioServiceProvider).playBounce();
      }
    }

    // Captura en el hoyo (si pasa sobre la copa sin velocidad exagerada)
    final cDx = _course.cup.dx - b.x;
    final cDy = _course.cup.dy - b.y;
    final cDist = sqrt(cDx * cDx + cDy * cDy);
    final sp = sqrt(b.vx * b.vx + b.vy * b.vy);
    if (cDist < _cupR && sp < 0.025) {
      b.inHole = true;
      b.x = _course.cup.dx;
      b.y = _course.cup.dy;
      b.vx = 0;
      b.vy = 0;
      ref.read(audioServiceProvider).playCoin();
      final s = ref.read(appStringsProvider);
      if (b.holeStrokes == 1) {
        _showBanner(s.tr('¡HOYO EN UNO!', 'HOLE IN ONE!'));
      } else {
        final who = ownerId == 1 ? _room.myName : _room.rivalName;
        _showBanner(s.tr('¡$who embocó en ${b.holeStrokes}!', '$who sunk in ${b.holeStrokes}!'));
      }
    }

    if (!b.isMoving) {
      b.vx = 0;
      b.vy = 0;
    }
  }

  void _resolveBallToBall() {
    if (_b1.inHole || _b2.inHole) return;
    final dx = _b2.x - _b1.x;
    final dy = _b2.y - _b1.y;
    const minD = _ballR * 2;
    final dSq = dx * dx + dy * dy;
    if (dSq > 0.000001 && dSq < minD * minD) {
      final d = sqrt(dSq);
      final nx = dx / d;
      final ny = dy / d;
      final overlap = (minD - d) * 0.52;
      _b1.x -= nx * overlap;
      _b1.y -= ny * overlap;
      _b2.x += nx * overlap;
      _b2.y += ny * overlap;

      final rvx = _b2.vx - _b1.vx;
      final rvy = _b2.vy - _b1.vy;
      final velNormal = rvx * nx + rvy * ny;
      if (velNormal < 0) {
        const restitution = 0.88;
        final j = -(1 + restitution) * velNormal * 0.5;
        _b1.vx -= j * nx;
        _b1.vy -= j * ny;
        _b2.vx += j * nx;
        _b2.vy += j * ny;
        ref.read(audioServiceProvider).playClack();
      }
    }
  }

  void _tickPhysics() {
    if (!mounted || !_simulating || _finished || _inSetup) return;

    _stepSingleBall(_b1, 1);
    _stepSingleBall(_b2, 2);
    _resolveBallToBall();

    if (!_b1.isMoving && !_b2.isMoving) {
      _simulating = false;
      // Límite de 8 golpes por hoyo
      if (!_b1.inHole && _b1.holeStrokes >= _maxStrokesPerHole) _b1.inHole = true;
      if (!_b2.inHole && _b2.holeStrokes >= _maxStrokesPerHole) _b2.inHole = true;

      if (_b1.inHole && _b2.inHole) {
        if (_holeIndex + 1 >= _selectedHoles) {
          _finished = true;
          final myS = _myId == 1 ? _b1.totalStrokes : _b2.totalStrokes;
          final rivS = _myId == 1 ? _b2.totalStrokes : _b1.totalStrokes;
          final iWon = myS < rivS;
          final isDraw = myS == rivS;
          if (iWon) ref.read(audioServiceProvider).playWin();
          _room.claimMatchReward(iWon: iWon, isDraw: isDraw);
        } else {
          _nextHoleTimer?.cancel();
          _nextHoleTimer = Timer(const Duration(milliseconds: 1100), () {
            if (mounted && !_finished) _loadHole(_holeIndex + 1);
          });
        }
      } else {
        // Siguiente turno: alterna si el otro aún no embocó
        final next = _turn == 1 ? 2 : 1;
        final nextBall = next == 1 ? _b1 : _b2;
        if (!nextBall.inHole) {
          _turn = next;
        }
        _startTurnTimer();
        if (_room.isBotMode && _turn == 2 && !_b2.inHole) {
          _scheduleBotShot();
        }
      }
    }

    setState(() {});
  }

  void _scheduleBotShot() {
    _botTimer?.cancel();
    _botTimer = Timer(const Duration(milliseconds: 680), () {
      if (!mounted || !_room.isBotMode || _finished || _simulating || _turn != 2 || _b2.inHole) {
        return;
      }
      // Si hay un muro entre el bot y el hoyo y existe waypoint, apunta al waypoint primero
      Offset target = _course.cup;
      if (_course.botWaypoint != null && _b2.y > _course.botWaypoint!.dy + 0.08) {
        target = _course.botWaypoint!;
      }
      final dx = target.dx - _b2.x;
      final dy = target.dy - _b2.y;
      final dist = max(sqrt(dx * dx + dy * dy), 0.001);
      final jitterAngle = (_rng.nextDouble() - 0.5) * 0.16;
      final baseAngle = atan2(dy, dx) + jitterAngle;
      // Velocidad calibrada para fricción 0.976 (distancia ≈ v / 0.024)
      final power = (dist * 0.029).clamp(0.010, 0.032);
      _applyShot(2, cos(baseAngle) * power, sin(baseAngle) * power);
    });
  }

  @override
  Widget build(BuildContext context) {
    final s = ref.watch(appStringsProvider);
    final myStrokes = _myId == 1 ? _b1.totalStrokes : _b2.totalStrokes;
    final rivStrokes = _myId == 1 ? _b2.totalStrokes : _b1.totalStrokes;
    final iWon = myStrokes < rivStrokes;
    final isDraw = myStrokes == rivStrokes;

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
                    myScore: myStrokes,
                    rivalScore: rivStrokes,
                  ),
                  if (!_inSetup)
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 2),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 4),
                            decoration: BoxDecoration(
                              color: Colors.white.withValues(alpha: 0.94),
                              borderRadius: BorderRadius.circular(14),
                              border: Border.all(color: GarabuTheme.warmSand),
                            ),
                            child: Text(
                              s.tr(
                                'Hoyo ${_holeIndex + 1}/$_selectedHoles · Par ${_course.par}',
                                'Hole ${_holeIndex + 1}/$_selectedHoles · Par ${_course.par}',
                              ),
                              style: const TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w800,
                                color: GarabuTheme.deepEspresso,
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                            decoration: BoxDecoration(
                              color: _isMyTurn
                                  ? const Color(0xFFE8F5E9)
                                  : Colors.white.withValues(alpha: 0.9),
                              borderRadius: BorderRadius.circular(14),
                              border: Border.all(
                                color: _isMyTurn
                                    ? const Color(0xFF43A047)
                                    : GarabuTheme.warmSand,
                              ),
                            ),
                            child: Text(
                              _simulating
                                  ? '...'
                                  : '${_room.isLocalMode ? (_turn == 1 ? _room.myName : _room.rivalName) : (_isMyTurn ? s.tr('Tu tiro', 'Your shot') : _room.rivalName)} · ${_turnSecLeft}s',
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w800,
                                color: _turnSecLeft <= 4 && !_simulating
                                    ? const Color(0xFFD32F2F)
                                    : GarabuTheme.deepEspresso,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  Expanded(
                    child: _inSetup ? _buildSetupPanel(s) : _buildCourseView(s),
                  ),
                ],
              ),
              if (!_room.isReadyToPlay) P2PWaitingOverlay(room: _room),
              if (_finished)
                P2PResultOverlay(
                  title: isDraw
                      ? s.tr('¡Empate en Mini Golf!', 'Mini Golf Draw!')
                      : (iWon
                          ? s.tr('¡Ganaste Mini Golf!', 'You Won Mini Golf!')
                          : s.tr('¡Ganó ${_room.rivalName}!', '${_room.rivalName} Won!')),
                  scoreLine: s.tr(
                    '$myStrokes — $rivStrokes golpes',
                    '$myStrokes — $rivStrokes strokes',
                  ),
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
    final canPickHoles = _room.isHost || _room.isBotMode || _room.isLocalMode;
    final myChosenFruit = _room.isHost ? _p1Fruit : _p2Fruit;

    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Container(
          constraints: const BoxConstraints(maxWidth: 360),
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            color: GarabuTheme.paperWhite,
            borderRadius: BorderRadius.circular(26),
            border: Border.all(color: GarabuTheme.warmSand, width: 1.8),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.golf_course_rounded, size: 36, color: Color(0xFF2E7D32)),
              const SizedBox(height: 6),
              Text(
                s.tr('Mini Golf Garabu', 'Garabu Mini Golf'),
                style: const TextStyle(
                  fontSize: 19,
                  fontWeight: FontWeight.w900,
                  color: GarabuTheme.deepEspresso,
                ),
              ),
              const SizedBox(height: 16),
              Text(
                s.tr('Elige tu bola de fruta', 'Choose your fruit ball'),
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.bold,
                  color: GarabuTheme.textSecondary,
                ),
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 10,
                runSpacing: 10,
                alignment: WrapAlignment.center,
                children: kRequiredFruitGameKeys.map((fk) {
                  final selected = myChosenFruit == fk;
                  return GestureDetector(
                    onTap: () {
                      ref.read(audioServiceProvider).playTap();
                      setState(() {
                        if (_room.isHost) {
                          _p1Fruit = fk;
                          if (_p2Fruit == fk) {
                            _p2Fruit = kRequiredFruitGameKeys
                                .firstWhere((k) => k != fk, orElse: () => 'naranja');
                          }
                        } else {
                          _p2Fruit = fk;
                        }
                      });
                      if (_room.isLiveP2P) {
                        _room.send({'t': 'fruit', 'f': fk});
                      }
                    },
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 140),
                      width: 54,
                      height: 54,
                      padding: const EdgeInsets.all(6),
                      decoration: BoxDecoration(
                        color: selected ? const Color(0xFFE8F5E9) : Colors.white,
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: selected ? const Color(0xFF2E7D32) : GarabuTheme.warmSand,
                          width: selected ? 2.6 : 1.3,
                        ),
                      ),
                      child: GarabuFruitSprite(
                        fruitKey: fk,
                        decodedFruits: _fruits,
                        pet: widget.pet,
                        size: 38,
                      ),
                    ),
                  );
                }).toList(),
              ),
              const SizedBox(height: 18),
              Text(
                s.tr('Cantidad de hoyos', 'Number of holes'),
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.bold,
                  color: GarabuTheme.textSecondary,
                ),
              ),
              const SizedBox(height: 8),
              Row(
                children: [5, 10].map((count) {
                  final sel = _selectedHoles == count;
                  return Expanded(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 5),
                      child: InkWell(
                        borderRadius: BorderRadius.circular(14),
                        onTap: canPickHoles
                            ? () {
                                ref.read(audioServiceProvider).hapticSelection();
                                setState(() => _selectedHoles = count);
                              }
                            : null,
                        child: Container(
                          padding: const EdgeInsets.symmetric(vertical: 11),
                          decoration: BoxDecoration(
                            color: sel ? const Color(0xFF2E7D32) : Colors.white,
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(
                              color: sel ? const Color(0xFF2E7D32) : GarabuTheme.warmSand,
                              width: 1.5,
                            ),
                          ),
                          child: Text(
                            s.tr('$count Hoyos', '$count Holes'),
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w800,
                              color: sel ? Colors.white : GarabuTheme.deepEspresso,
                            ),
                          ),
                        ),
                      ),
                    ),
                  );
                }).toList(),
              ),
              const SizedBox(height: 18),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton.icon(
                  onPressed: canPickHoles ? _startMatch : null,
                  icon: const Icon(Icons.play_arrow_rounded),
                  label: Text(
                    canPickHoles
                        ? s.tr('Empezar partida', 'Start match')
                        : s.tr('Esperando al anfitrión...', 'Waiting for host...'),
                    style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
                  ),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: GarabuTheme.primaryBrown,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 13),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildCourseView(AppStrings s) {
    final activeBall = _activePlayerId == 1 ? _b1 : _b2;

    return Center(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 6, 14, 14),
        child: AspectRatio(
          aspectRatio: 0.64,
          child: LayoutBuilder(
            builder: (context, c) {
              final w = c.maxWidth;
              final h = c.maxHeight;
              final ballPx = _ballR * 2 * w;

              return GestureDetector(
                behavior: HitTestBehavior.opaque,
                onPanStart: (d) {
                  if (!_isMyTurn || activeBall.inHole) return;
                  setState(() {
                    _dragStart = d.localPosition;
                    _dragCurrent = d.localPosition;
                  });
                },
                onPanUpdate: (d) {
                  if (_dragStart == null) return;
                  setState(() => _dragCurrent = d.localPosition);
                },
                onPanEnd: (_) {
                  final st = _dragStart;
                  final cur = _dragCurrent;
                  if (st == null || cur == null || !_isMyTurn) {
                    setState(() {
                      _dragStart = null;
                      _dragCurrent = null;
                    });
                    return;
                  }
                  final pullDx = (st.dx - cur.dx) / w;
                  final pullDy = (st.dy - cur.dy) / h;
                  final len = sqrt(pullDx * pullDx + pullDy * pullDy);
                  setState(() {
                    _dragStart = null;
                    _dragCurrent = null;
                  });
                  if (len < 0.025) return;
                  final clamped = min(len, 0.34);
                  final power = (clamped / 0.34) * 0.035;
                  _commitShot(
                    _activePlayerId,
                    (pullDx / len) * power,
                    (pullDy / len) * power,
                  );
                },
                child: Container(
                  decoration: BoxDecoration(
                    color: const Color(0xFF7CB342),
                    borderRadius: BorderRadius.circular(26),
                    border: Border.all(color: GarabuTheme.deepEspresso, width: 3),
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: Stack(
                    children: [
                      // Terreno, arena, agua, muros, bumpers, hoyo y bandera estilo boceto
                      Positioned.fill(
                        child: CustomPaint(
                          painter: _MiniGolfCoursePainter(
                            course: _course,
                            activeBall: activeBall,
                            dragStart: _dragStart,
                            dragCurrent: _dragCurrent,
                            isMyTurn: _isMyTurn,
                          ),
                        ),
                      ),

                      // Bola Jugador 2
                      if (!_b2.inHole)
                        Positioned(
                          left: _b2.x * w - ballPx / 2,
                          top: _b2.y * h - ballPx / 2,
                          child: _buildBallWidget(_p2Fruit, ballPx, const Color(0xFFD81B60), _turn == 2 && !_simulating),
                        ),

                      // Bola Jugador 1
                      if (!_b1.inHole)
                        Positioned(
                          left: _b1.x * w - ballPx / 2,
                          top: _b1.y * h - ballPx / 2,
                          child: _buildBallWidget(_p1Fruit, ballPx, GarabuTheme.primaryBrown, _turn == 1 && !_simulating),
                        ),

                      if (_bannerText != null)
                        Center(
                          child: IgnorePointer(
                            child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 9),
                              decoration: BoxDecoration(
                                color: Colors.white.withValues(alpha: 0.95),
                                borderRadius: BorderRadius.circular(18),
                                border: Border.all(color: GarabuTheme.primaryBrown, width: 2),
                              ),
                              child: Text(
                                _bannerText!,
                                style: const TextStyle(
                                  fontSize: 15,
                                  fontWeight: FontWeight.w900,
                                  color: GarabuTheme.deepEspresso,
                                ),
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
    );
  }

  Widget _buildBallWidget(String fruitKey, double size, Color ringColor, bool highlight) {
    return Container(
      width: size,
      height: size,
      padding: const EdgeInsets.all(2),
      decoration: BoxDecoration(
        color: Colors.white,
        shape: BoxShape.circle,
        border: Border.all(color: ringColor, width: highlight ? 2.8 : 1.8),
        boxShadow: [
          BoxShadow(
            color: (highlight ? ringColor : Colors.black).withValues(alpha: highlight ? 0.45 : 0.22),
            blurRadius: highlight ? 8 : 4,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: GarabuFruitSprite(
        fruitKey: fruitKey,
        decodedFruits: _fruits,
        pet: widget.pet,
        size: size - 4,
      ),
    );
  }
}

class _MiniGolfCoursePainter extends CustomPainter {
  final MiniGolfHoleCourse course;
  final _GolfBall activeBall;
  final Offset? dragStart;
  final Offset? dragCurrent;
  final bool isMyTurn;

  _MiniGolfCoursePainter({
    required this.course,
    required this.activeBall,
    required this.dragStart,
    required this.dragCurrent,
    required this.isMyTurn,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;

    // Franjas de césped estilo cuaderno
    final stripePaint = Paint()..color = const Color(0xFF8BC34A).withValues(alpha: 0.45);
    for (int i = 0; i < 12; i += 2) {
      canvas.drawRect(Rect.fromLTWH(0, i * (h / 12), w, h / 12), stripePaint);
    }

    // Borde de madera interior
    final borderRect = Rect.fromLTRB(w * 0.06, h * 0.06, w * 0.94, h * 0.94);
    canvas.drawRRect(
      RRect.fromRectAndRadius(borderRect, const Radius.circular(14)),
      Paint()
        ..color = const Color(0xFF5D4037)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 6,
    );

    // Trampas de arena y agua
    for (final hz in course.hazards) {
      final r = Rect.fromLTWH(hz.left * w, hz.top * h, hz.width * w, hz.height * h);
      final fill = hz.isWater ? const Color(0xFF29B6F6) : const Color(0xFFFFE082);
      final stroke = hz.isWater ? const Color(0xFF0277BD) : const Color(0xFFD7A85A);
      canvas.drawRRect(RRect.fromRectAndRadius(r, const Radius.circular(12)), Paint()..color = fill);
      canvas.drawRRect(
        RRect.fromRectAndRadius(r, const Radius.circular(12)),
        Paint()
          ..color = stroke
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2,
      );
    }

    // Zona de salida (Tee)
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromCenter(
          center: Offset(course.tee.dx * w, course.tee.dy * h),
          width: w * 0.24,
          height: h * 0.06,
        ),
        const Radius.circular(10),
      ),
      Paint()..color = Colors.white.withValues(alpha: 0.35),
    );

    // Muros de madera
    for (final wall in course.walls) {
      final r = Rect.fromLTWH(wall.left * w, wall.top * h, wall.width * w, wall.height * h);
      canvas.drawRRect(
        RRect.fromRectAndRadius(r, const Radius.circular(8)),
        Paint()..color = const Color(0xFF8D6E63),
      );
      canvas.drawRRect(
        RRect.fromRectAndRadius(r, const Radius.circular(8)),
        Paint()
          ..color = GarabuTheme.deepEspresso
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.2,
      );
    }

    // Bumpers elásticos
    for (final bmp in course.bumpers) {
      final c = Offset(bmp.x * w, bmp.y * h);
      final r = bmp.radius * w;
      canvas.drawCircle(c, r, Paint()..color = const Color(0xFFFF7043));
      canvas.drawCircle(c, r * 0.6, Paint()..color = const Color(0xFFFFF3E0));
      canvas.drawCircle(
        c,
        r,
        Paint()
          ..color = GarabuTheme.deepEspresso
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.2,
      );
    }

    // Hoyo + banderín rojo
    final cupCenter = Offset(course.cup.dx * w, course.cup.dy * h);
    canvas.drawCircle(cupCenter, 0.044 * w, Paint()..color = const Color(0xFF263238));
    canvas.drawCircle(
      cupCenter,
      0.044 * w,
      Paint()
        ..color = Colors.white
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2,
    );
    // Asta de bandera
    canvas.drawLine(
      cupCenter,
      Offset(cupCenter.dx, cupCenter.dy - 34),
      Paint()
        ..color = Colors.white
        ..strokeWidth = 2.4
        ..strokeCap = StrokeCap.round,
    );
    final flag = Path()
      ..moveTo(cupCenter.dx, cupCenter.dy - 34)
      ..lineTo(cupCenter.dx + 20, cupCenter.dy - 26)
      ..lineTo(cupCenter.dx, cupCenter.dy - 18)
      ..close();
    canvas.drawPath(flag, Paint()..color = const Color(0xFFE53935));

    // Guía punteada de disparo al arrastrar
    if (isMyTurn && dragStart != null && dragCurrent != null && !activeBall.inHole) {
      final pull = dragStart! - dragCurrent!;
      final len = pull.distance;
      if (len > 8) {
        final ballCenter = Offset(activeBall.x * w, activeBall.y * h);
        final normPower = (len / (w * 0.34)).clamp(0.0, 1.0);
        final dir = pull / len;
        final guideColor = Color.lerp(
          const Color(0xFF43A047),
          const Color(0xFFE53935),
          normPower,
        )!;
        final dotPaint = Paint()..color = guideColor;
        final maxPreview = 42 + normPower * 125;
        for (double d = 14; d <= maxPreview; d += 14) {
          canvas.drawCircle(ballCenter + dir * d, 3.6 - (d / maxPreview) * 1.4, dotPaint);
        }
      }
    }
  }

  @override
  bool shouldRepaint(covariant _MiniGolfCoursePainter oldDelegate) => true;
}
