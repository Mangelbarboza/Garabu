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

enum MiniGolfZoneKind {
  lava, // Único obstáculo que reinicia al último punto seguro (+1 golpe)
  sand, // Arena: frena fuerte, NUNCA reinicia
  ice, // Hielo: resbala con fricción mínima
  mud, // Barro: frena mucho y pega la bola, NUNCA reinicia
  boost, // Rampa turbo: acelera en la dirección (fx, fy)
  wind, // Viento: empuja suavemente en (fx, fy)
  slope, // Pendiente inclinada: jala en dirección (fx, fy)
}

class MiniGolfRect {
  final double left;
  final double top;
  final double width;
  final double height;
  final MiniGolfZoneKind? zoneKind;
  final double fx;
  final double fy;

  const MiniGolfRect({
    required this.left,
    required this.top,
    required this.width,
    required this.height,
    this.zoneKind,
    this.fx = 0,
    this.fy = 0,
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

class MiniGolfPortalPair {
  final Offset entry;
  final Offset exit;
  final double radius;

  const MiniGolfPortalPair({
    required this.entry,
    required this.exit,
    this.radius = 0.044,
  });
}

class MiniGolfMovingWall {
  final double centerX;
  final double centerY;
  final double width;
  final double height;
  final double rangeX;
  final double speed;
  final double phaseOffset;

  const MiniGolfMovingWall({
    required this.centerX,
    required this.centerY,
    required this.width,
    required this.height,
    required this.rangeX,
    this.speed = 1.6,
    this.phaseOffset = 0,
  });

  MiniGolfRect rectAt(double t) {
    final cx = centerX + sin(t * speed + phaseOffset) * rangeX;
    return MiniGolfRect(
      left: cx - width / 2,
      top: centerY - height / 2,
      width: width,
      height: height,
    );
  }
}

class MiniGolfHoleCourse {
  final int holeNumber;
  final Offset tee;
  final Offset cup;
  final Offset? botWaypoint;
  final List<MiniGolfRect> walls;
  final List<MiniGolfRect> hazards;
  final List<MiniGolfBumper> bumpers;
  final List<MiniGolfPortalPair> portals;
  final List<MiniGolfMovingWall> movingWalls;
  final int par;

  const MiniGolfHoleCourse({
    required this.holeNumber,
    required this.tee,
    required this.cup,
    this.botWaypoint,
    required this.walls,
    required this.hazards,
    required this.bumpers,
    this.portals = const [],
    this.movingWalls = const [],
    required this.par,
  });
}

/// Generador procedural determinístico con 10 tipos de obstáculos variados (2 a 4 por hoyo)
/// **siempre resolubles**. Todos los pasillos libres tienen ancho >= 0.28.
/// La arena y el barro solo frenan (NO reinician); únicamente la LAVA reinicia la bola.
MiniGolfHoleCourse generateMiniGolfHole(int seed, int holeIndex) {
  final rng = Random(seed * 31 + holeIndex * 997 + 17);
  // Orden barajado determinístico de 10 arquetipos distintos para que nunca se repitan seguidos
  final order = [for (int i = 0; i < 10; i++) i]..shuffle(Random(seed * 13 + 7));
  final archetype = order[holeIndex % order.length];
  final mirrorX = rng.nextBool();
  double mx(double x) => mirrorX ? (1.0 - x) : x;
  double mfx(double fx) => mirrorX ? -fx : fx;
  MiniGolfRect mirrorRect(
    double l,
    double t,
    double w,
    double h, {
    MiniGolfZoneKind? zoneKind,
    double fx = 0,
    double fy = 0,
  }) {
    final left = mirrorX ? (1.0 - l - w) : l;
    return MiniGolfRect(
      left: left,
      top: t,
      width: w,
      height: h,
      zoneKind: zoneKind,
      fx: mfx(fx),
      fy: fy,
    );
  }

  switch (archetype) {
    case 0:
      // 1) Dunas y Bumpers (arena que frena + bumpers + pendiente suave)
      return MiniGolfHoleCourse(
        holeNumber: holeIndex + 1,
        tee: const Offset(0.50, 0.87),
        cup: Offset(mx(0.42 + rng.nextDouble() * 0.22), 0.14),
        walls: const [],
        hazards: [
          mirrorRect(0.08, 0.42, 0.24, 0.18, zoneKind: MiniGolfZoneKind.sand),
          mirrorRect(0.68, 0.56, 0.22, 0.16, zoneKind: MiniGolfZoneKind.slope, fx: -0.00045, fy: 0),
        ],
        bumpers: [
          MiniGolfBumper(x: mx(0.36), y: 0.44, radius: 0.050),
          MiniGolfBumper(x: mx(0.66), y: 0.32, radius: 0.048),
        ],
        par: 2,
      );

    case 1:
      // 2) Volcán Central (isla de LAVA que reinicia + pasillo turbo a un lado + arena al otro)
      return MiniGolfHoleCourse(
        holeNumber: holeIndex + 1,
        tee: const Offset(0.50, 0.88),
        cup: const Offset(0.50, 0.14),
        botWaypoint: Offset(mx(0.20), 0.50),
        walls: const [],
        hazards: [
          const MiniGolfRect(
            left: 0.34,
            top: 0.39,
            width: 0.32,
            height: 0.22,
            zoneKind: MiniGolfZoneKind.lava,
          ),
          mirrorRect(0.10, 0.40, 0.16, 0.20, zoneKind: MiniGolfZoneKind.boost, fx: 0, fy: -0.0014),
          mirrorRect(0.72, 0.42, 0.18, 0.18, zoneKind: MiniGolfZoneKind.sand),
        ],
        bumpers: [
          MiniGolfBumper(x: mx(0.22), y: 0.22, radius: 0.042),
        ],
        par: 3,
      );

    case 2:
      // 3) Pista de Hielo + Viento Cruzado + Muro guía
      return MiniGolfHoleCourse(
        holeNumber: holeIndex + 1,
        tee: Offset(mx(0.30), 0.88),
        cup: Offset(mx(0.70), 0.14),
        botWaypoint: Offset(mx(0.74), 0.54),
        walls: [
          mirrorRect(0.06, 0.52, 0.50, 0.055),
        ],
        hazards: [
          mirrorRect(0.14, 0.22, 0.44, 0.22, zoneKind: MiniGolfZoneKind.ice),
          mirrorRect(0.58, 0.44, 0.32, 0.20, zoneKind: MiniGolfZoneKind.wind, fx: -0.00055, fy: 0),
        ],
        bumpers: const [],
        par: 3,
      );

    case 3:
      // 4) Portales Gemelos + Muro central con pasillo alterno
      return MiniGolfHoleCourse(
        holeNumber: holeIndex + 1,
        tee: Offset(mx(0.28), 0.87),
        cup: Offset(mx(0.72), 0.14),
        botWaypoint: Offset(mx(0.76), 0.54),
        walls: [
          mirrorRect(0.06, 0.48, 0.54, 0.055),
        ],
        hazards: [
          mirrorRect(0.64, 0.62, 0.24, 0.14, zoneKind: MiniGolfZoneKind.sand),
        ],
        bumpers: const [],
        portals: [
          MiniGolfPortalPair(
            entry: Offset(mx(0.26), 0.64),
            exit: Offset(mx(0.28), 0.28),
          ),
        ],
        par: 2,
      );

    case 4:
      // 5) Molino / Barrera Móvil + Barro lateral + Turbo
      return MiniGolfHoleCourse(
        holeNumber: holeIndex + 1,
        tee: const Offset(0.50, 0.88),
        cup: const Offset(0.50, 0.13),
        walls: [
          mirrorRect(0.06, 0.32, 0.22, 0.05),
          mirrorRect(0.72, 0.32, 0.22, 0.05),
        ],
        hazards: [
          mirrorRect(0.10, 0.58, 0.22, 0.16, zoneKind: MiniGolfZoneKind.mud),
          mirrorRect(0.42, 0.62, 0.16, 0.16, zoneKind: MiniGolfZoneKind.boost, fx: 0, fy: -0.0013),
        ],
        bumpers: const [],
        movingWalls: const [
          MiniGolfMovingWall(
            centerX: 0.50,
            centerY: 0.46,
            width: 0.26,
            height: 0.05,
            rangeX: 0.22,
            speed: 1.7,
          ),
        ],
        par: 3,
      );

    case 5:
      // 6) Slalom de Muros + Pendiente + Barro
      return MiniGolfHoleCourse(
        holeNumber: holeIndex + 1,
        tee: Offset(mx(0.26), 0.88),
        cup: Offset(mx(0.74), 0.13),
        botWaypoint: Offset(mx(0.78), 0.62),
        walls: [
          mirrorRect(0.06, 0.60, 0.52, 0.055),
          mirrorRect(0.42, 0.33, 0.52, 0.055),
        ],
        hazards: [
          mirrorRect(0.12, 0.40, 0.24, 0.14, zoneKind: MiniGolfZoneKind.slope, fx: 0.0005, fy: -0.0002),
          mirrorRect(0.68, 0.68, 0.22, 0.12, zoneKind: MiniGolfZoneKind.mud),
        ],
        bumpers: [
          MiniGolfBumper(x: mx(0.22), y: 0.22, radius: 0.042),
        ],
        par: 3,
      );

    case 6:
      // 7) Cañón de Lava Doble (dos bolsillos laterales de lava + pista de hielo al centro)
      return MiniGolfHoleCourse(
        holeNumber: holeIndex + 1,
        tee: const Offset(0.50, 0.88),
        cup: Offset(mx(0.50), 0.14),
        walls: const [],
        hazards: [
          const MiniGolfRect(left: 0.07, top: 0.36, width: 0.24, height: 0.24, zoneKind: MiniGolfZoneKind.lava),
          const MiniGolfRect(left: 0.69, top: 0.36, width: 0.24, height: 0.24, zoneKind: MiniGolfZoneKind.lava),
          const MiniGolfRect(left: 0.37, top: 0.38, width: 0.26, height: 0.26, zoneKind: MiniGolfZoneKind.ice),
        ],
        bumpers: [
          MiniGolfBumper(x: mx(0.36), y: 0.24, radius: 0.042),
          MiniGolfBumper(x: mx(0.64), y: 0.24, radius: 0.042),
        ],
        par: 2,
      );

    case 7:
      // 8) Pinball Frutal + Viento + Arena
      return MiniGolfHoleCourse(
        holeNumber: holeIndex + 1,
        tee: const Offset(0.50, 0.88),
        cup: Offset(mx(0.50), 0.14),
        botWaypoint: Offset(mx(0.22), 0.48),
        walls: [
          mirrorRect(0.06, 0.26, 0.24, 0.05),
          mirrorRect(0.70, 0.26, 0.24, 0.05),
        ],
        hazards: [
          mirrorRect(0.10, 0.60, 0.22, 0.14, zoneKind: MiniGolfZoneKind.sand),
          mirrorRect(0.56, 0.56, 0.32, 0.16, zoneKind: MiniGolfZoneKind.wind, fx: -0.0005, fy: -0.0002),
        ],
        bumpers: const [
          MiniGolfBumper(x: 0.50, y: 0.50, radius: 0.052),
          MiniGolfBumper(x: 0.30, y: 0.38, radius: 0.044),
          MiniGolfBumper(x: 0.70, y: 0.38, radius: 0.044),
        ],
        par: 3,
      );

    case 8:
      // 9) Doble Barrera Móvil + Hielo + Lava lateral
      return MiniGolfHoleCourse(
        holeNumber: holeIndex + 1,
        tee: const Offset(0.50, 0.88),
        cup: const Offset(0.50, 0.13),
        walls: const [],
        hazards: [
          mirrorRect(0.07, 0.52, 0.20, 0.18, zoneKind: MiniGolfZoneKind.lava),
          mirrorRect(0.34, 0.20, 0.32, 0.18, zoneKind: MiniGolfZoneKind.ice),
        ],
        bumpers: const [],
        movingWalls: const [
          MiniGolfMovingWall(
            centerX: 0.50,
            centerY: 0.64,
            width: 0.24,
            height: 0.046,
            rangeX: 0.20,
            speed: 1.5,
            phaseOffset: 0.0,
          ),
          MiniGolfMovingWall(
            centerX: 0.50,
            centerY: 0.38,
            width: 0.24,
            height: 0.046,
            rangeX: 0.20,
            speed: 1.5,
            phaseOffset: pi,
          ),
        ],
        par: 3,
      );

    default:
      // 10) Autopista Turbo + Portales + Pendiente + Lava en esquina
      return MiniGolfHoleCourse(
        holeNumber: holeIndex + 1,
        tee: Offset(mx(0.26), 0.87),
        cup: Offset(mx(0.74), 0.15),
        botWaypoint: Offset(mx(0.24), 0.36),
        walls: [
          mirrorRect(0.46, 0.34, 0.055, 0.34),
        ],
        hazards: [
          mirrorRect(0.14, 0.44, 0.16, 0.22, zoneKind: MiniGolfZoneKind.boost, fx: 0, fy: -0.0014),
          mirrorRect(0.68, 0.58, 0.22, 0.18, zoneKind: MiniGolfZoneKind.lava),
          mirrorRect(0.54, 0.24, 0.32, 0.16, zoneKind: MiniGolfZoneKind.slope, fx: 0.0004, fy: -0.00025),
        ],
        bumpers: [
          MiniGolfBumper(x: mx(0.26), y: 0.20, radius: 0.044),
        ],
        portals: [
          MiniGolfPortalPair(
            entry: Offset(mx(0.74), 0.80),
            exit: Offset(mx(0.68), 0.42),
          ),
        ],
        par: 3,
      );
  }
}

/// Proporción vertical del campo (AspectRatio = 0.64 -> alto = 1.5625 * ancho) para física circular exacta.
const double kGolfAspect = 1.0 / 0.64;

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
  int portalCooldown = 0;
  bool hitLavaThisShot = false;
  int stuckTicks = 0;

  _GolfBall({required this.x, required this.y})
      : safeX = x,
        safeY = y;

  bool get isMoving => (vx * vx + vy * vy) > 0.0000024;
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
  int _lastShooter = 1;
  int _simTicks = 0;
  bool _simulating = false;
  bool _finished = false;
  int _turnSecLeft = _turnTimeSec;
  double _animTime = 0.0;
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
      if (!_finished && !_inSetup) {
        if (_simulating) {
          _b1.vx = 0;
          _b1.vy = 0;
          _b2.vx = 0;
          _b2.vy = 0;
          _simulating = false;
        }
        _applyShot(p, vx, vy);
      }
    } else if (t == 'settle') {
      // Sincronía autoritativa de fin de turno para evitar desfase por lava/barreras
      if (!_finished && !_inSetup) {
        final holeIdx = (msg['hi'] as num?)?.toInt();
        if (holeIdx == _holeIndex) {
          setState(() {
            _simulating = false;
            _b1.x = (msg['x1'] as num?)?.toDouble() ?? _b1.x;
            _b1.y = (msg['y1'] as num?)?.toDouble() ?? _b1.y;
            _b1.vx = 0;
            _b1.vy = 0;
            _b1.inHole = msg['i1'] == 1;
            _b1.holeStrokes = (msg['s1'] as num?)?.toInt() ?? _b1.holeStrokes;
            _b1.totalStrokes = (msg['t1'] as num?)?.toInt() ?? _b1.totalStrokes;
            _b2.x = (msg['x2'] as num?)?.toDouble() ?? _b2.x;
            _b2.y = (msg['y2'] as num?)?.toDouble() ?? _b2.y;
            _b2.vx = 0;
            _b2.vy = 0;
            _b2.inHole = msg['i2'] == 1;
            _b2.holeStrokes = (msg['s2'] as num?)?.toInt() ?? _b2.holeStrokes;
            _b2.totalStrokes = (msg['t2'] as num?)?.toInt() ?? _b2.totalStrokes;
            _turn = (msg['nt'] as num?)?.toInt() ?? _turn;
          });
          if (_b1.inHole && _b2.inHole) {
            _handleBothBallsInHole();
          } else {
            _startTurnTimer();
          }
        }
      }
    }
  }

  bool _isPointInLava(double x, double y) {
    for (final hz in _course.hazards) {
      if (hz.zoneKind == MiniGolfZoneKind.lava && hz.contains(x, y)) return true;
    }
    return false;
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
      // Guardar posición segura de AMBAS bolas antes del golpe (por si una empuja a la otra a lava)
      if (!_isPointInLava(_b1.x, _b1.y)) {
        _b1.safeX = _b1.x;
        _b1.safeY = _b1.y;
      }
      if (!_isPointInLava(_b2.x, _b2.y)) {
        _b2.safeX = _b2.x;
        _b2.safeY = _b2.y;
      }
      _b1.hitLavaThisShot = false;
      _b2.hitLavaThisShot = false;
      _b1.stuckTicks = 0;
      _b2.stuckTicks = 0;

      ball.vx = vx.clamp(-0.044, 0.044);
      ball.vy = vy.clamp(-0.044, 0.044);
      ball.holeStrokes++;
      ball.totalStrokes++;
      _lastShooter = player;
      _simTicks = 0;
      _simulating = true;
      _dragStart = null;
      _dragCurrent = null;
    });
  }

  void _stepSingleBall(_GolfBall b, int ownerId) {
    if (b.inHole || b.hitLavaThisShot) return;
    if (b.portalCooldown > 0) b.portalCooldown--;

    final prevX = b.x;
    final prevY = b.y;

    // Verificar zonas de terreno (en unidades isotrópicas)
    bool hasExternalPush = false;
    double friction = 0.976;
    for (final hz in _course.hazards) {
      if (hz.contains(b.x, b.y)) {
        switch (hz.zoneKind) {
          case MiniGolfZoneKind.lava:
            // ÚNICO obstáculo que reinicia al último punto seguro (+1 golpe, sin trabar turnos)
            ref.read(audioServiceProvider).playBomb();
            ref.read(audioServiceProvider).hapticMedium();
            final rx = _isPointInLava(b.safeX, b.safeY) ? _course.tee.dx : b.safeX;
            final ry = _isPointInLava(b.safeX, b.safeY) ? _course.tee.dy : b.safeY;
            b.x = rx;
            b.y = ry;
            b.vx = 0;
            b.vy = 0;
            b.hitLavaThisShot = true;
            b.holeStrokes++;
            b.totalStrokes++;
            _showBanner(ref.read(appStringsProvider).tr('¡Lava! +1', 'Lava hazard! +1'));
            return;
          case MiniGolfZoneKind.sand:
            // Arena: solo frena con fuerza, NUNCA reinicia
            friction = 0.865;
            break;
          case MiniGolfZoneKind.mud:
            // Barro espeso: frena mucho, NUNCA reinicia
            friction = 0.825;
            break;
          case MiniGolfZoneKind.ice:
            // Hielo: fricción mínima, se desliza lejos
            friction = 0.993;
            break;
          case MiniGolfZoneKind.boost:
            if (_simTicks < 220 && b.stuckTicks < 18) {
              b.vx = (b.vx + hz.fx).clamp(-0.044, 0.044);
              b.vy = (b.vy + hz.fy * kGolfAspect).clamp(-0.044, 0.044);
              hasExternalPush = true;
            }
            break;
          case MiniGolfZoneKind.wind:
          case MiniGolfZoneKind.slope:
            if (_simTicks < 200 && b.stuckTicks < 18 && b.isMoving) {
              b.vx = (b.vx + hz.fx).clamp(-0.040, 0.040);
              b.vy = (b.vy + hz.fy * kGolfAspect).clamp(-0.040, 0.040);
              hasExternalPush = true;
            }
            break;
          case null:
            break;
        }
      }
    }

    if (!b.isMoving && !hasExternalPush) return;

    // Integración isotrópica: vx y vy están en unidades de ancho -> vy se divide entre kGolfAspect
    b.x += b.vx;
    b.y += b.vy / kGolfAspect;
    b.vx *= friction;
    b.vy *= friction;

    // Portales gemelos (distancia circular isotrópica)
    if (b.portalCooldown == 0) {
      for (final p in _course.portals) {
        final dA = hypot(b.x - p.entry.dx, (b.y - p.entry.dy) * kGolfAspect);
        final dB = hypot(b.x - p.exit.dx, (b.y - p.exit.dy) * kGolfAspect);
        if (dA < p.radius) {
          b.x = p.exit.dx;
          b.y = p.exit.dy;
          b.portalCooldown = 28;
          ref.read(audioServiceProvider).playPowerUp();
          break;
        } else if (dB < p.radius) {
          b.x = p.entry.dx;
          b.y = p.entry.dy;
          b.portalCooldown = 28;
          ref.read(audioServiceProvider).playPowerUp();
          break;
        }
      }
    }

    // Bordes exteriores de la pista
    const ballRY = _ballR / kGolfAspect;
    if (b.x < 0.06 + _ballR) {
      b.x = 0.06 + _ballR;
      b.vx = b.vx.abs() * 0.84;
      ref.read(audioServiceProvider).playClack();
    } else if (b.x > 0.94 - _ballR) {
      b.x = 0.94 - _ballR;
      b.vx = -b.vx.abs() * 0.84;
      ref.read(audioServiceProvider).playClack();
    }
    if (b.y < 0.06 + ballRY) {
      b.y = 0.06 + ballRY;
      b.vy = b.vy.abs() * 0.84;
      ref.read(audioServiceProvider).playClack();
    } else if (b.y > 0.94 - ballRY) {
      b.y = 0.94 - ballRY;
      b.vy = -b.vy.abs() * 0.84;
      ref.read(audioServiceProvider).playClack();
    }

    // Colisión isotrópica con muros rectangulares fijos + barreras móviles
    final allWalls = <MiniGolfRect>[
      ..._course.walls,
      for (final mw in _course.movingWalls) mw.rectAt(_animTime),
    ];
    for (final w in allWalls) {
      final closestX = b.x.clamp(w.left, w.right);
      final closestY = b.y.clamp(w.top, w.bottom);
      final dx = b.x - closestX;
      final dy = (b.y - closestY) * kGolfAspect;
      final distSq = dx * dx + dy * dy;
      if (distSq < _ballR * _ballR) {
        final dist = max(sqrt(distSq), 0.0001);
        final nx = dx / dist;
        final ny = dy / dist;
        b.x = closestX + nx * (_ballR + 0.001);
        b.y = closestY + (ny * (_ballR + 0.001)) / kGolfAspect;
        final dot = b.vx * nx + b.vy * ny;
        if (dot < 0) {
          b.vx = (b.vx - 2 * dot * nx) * 0.84;
          b.vy = (b.vy - 2 * dot * ny) * 0.84;
          ref.read(audioServiceProvider).playClack();
        }
      }
    }

    // Colisión isotrópica con bumpers elásticos
    for (final bmp in _course.bumpers) {
      final dx = b.x - bmp.x;
      final dy = (b.y - bmp.y) * kGolfAspect;
      final minD = _ballR + bmp.radius;
      final dSq = dx * dx + dy * dy;
      if (dSq < minD * minD) {
        final d = max(sqrt(dSq), 0.0001);
        final nx = dx / d;
        final ny = dy / d;
        b.x = bmp.x + nx * (minD + 0.002);
        b.y = bmp.y + (ny * (minD + 0.002)) / kGolfAspect;
        final sp = max(0.016, sqrt(b.vx * b.vx + b.vy * b.vy) * 1.12).clamp(0.016, 0.042);
        b.vx = nx * sp;
        b.vy = ny * sp;
        ref.read(audioServiceProvider).playBounce();
      }
    }

    // Captura isotrópica en el hoyo
    final cDx = _course.cup.dx - b.x;
    final cDy = (_course.cup.dy - b.y) * kGolfAspect;
    final cDist = sqrt(cDx * cDx + cDy * cDy);
    final sp = sqrt(b.vx * b.vx + b.vy * b.vy);
    if (cDist < _cupR && sp < 0.028) {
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
      return;
    }

    // Detectar si quedó atascada contra un borde siendo empujada por viento/pendiente
    final moved = hypot(b.x - prevX, (b.y - prevY) * kGolfAspect);
    if (moved < 0.00035) {
      b.stuckTicks++;
    } else {
      b.stuckTicks = 0;
    }

    if (!b.isMoving || b.stuckTicks >= 20) {
      b.vx = 0;
      b.vy = 0;
    }
  }

  double hypot(double a, double b) => sqrt(a * a + b * b);

  void _resolveBallToBall() {
    if (_b1.inHole || _b2.inHole || _b1.hitLavaThisShot || _b2.hitLavaThisShot) return;
    final dx = _b2.x - _b1.x;
    final dy = (_b2.y - _b1.y) * kGolfAspect;
    const minD = _ballR * 2;
    final dSq = dx * dx + dy * dy;
    if (dSq > 0.000001 && dSq < minD * minD) {
      final d = sqrt(dSq);
      final nx = dx / d;
      final ny = dy / d;
      final overlap = (minD - d) * 0.52;
      _b1.x -= nx * overlap;
      _b1.y -= (ny * overlap) / kGolfAspect;
      _b2.x += nx * overlap;
      _b2.y += (ny * overlap) / kGolfAspect;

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

  void _handleBothBallsInHole() {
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
  }

  void _tickPhysics() {
    if (!mounted || _finished || _inSetup) return;
    _animTime += 0.016;

    if (!_simulating) {
      // Mantiene animadas las barreras móviles, lava, viento y portales mientras apuntas
      if (_course.movingWalls.isNotEmpty || _course.portals.isNotEmpty || _course.hazards.isNotEmpty) {
        setState(() {});
      }
      return;
    }

    _simTicks++;
    _stepSingleBall(_b1, 1);
    _stepSingleBall(_b2, 2);
    _resolveBallToBall();

    // Tope de seguridad: ningún tiro puede bloquear el turno más de 5 segundos
    if (_simTicks >= 310) {
      _b1.vx = 0;
      _b1.vy = 0;
      _b2.vx = 0;
      _b2.vy = 0;
    }

    if (!_b1.isMoving && !_b2.isMoving) {
      _simulating = false;
      // Límite de 8 golpes por hoyo
      if (!_b1.inHole && _b1.holeStrokes >= _maxStrokesPerHole) _b1.inHole = true;
      if (!_b2.inHole && _b2.holeStrokes >= _maxStrokesPerHole) _b2.inHole = true;

      if (_b1.inHole && _b2.inHole) {
        if (_room.isLiveP2P && _lastShooter == _myId) {
          _sendSettleSync(_turn);
        }
        _handleBothBallsInHole();
      } else {
        // Siguiente turno: alterna si el otro aún no embocó
        final next = _lastShooter == 1 ? 2 : 1;
        final nextBall = next == 1 ? _b1 : _b2;
        if (!nextBall.inHole) {
          _turn = next;
        } else {
          _turn = _lastShooter;
        }
        if (_room.isLiveP2P && _lastShooter == _myId) {
          _sendSettleSync(_turn);
        }
        _startTurnTimer();
        if (_room.isBotMode && _turn == 2 && !_b2.inHole) {
          _scheduleBotShot();
        }
      }
    }

    setState(() {});
  }

  void _sendSettleSync(int nextTurn) {
    _room.send({
      't': 'settle',
      'hi': _holeIndex,
      'x1': double.parse(_b1.x.toStringAsFixed(4)),
      'y1': double.parse(_b1.y.toStringAsFixed(4)),
      'i1': _b1.inHole ? 1 : 0,
      's1': _b1.holeStrokes,
      't1': _b1.totalStrokes,
      'x2': double.parse(_b2.x.toStringAsFixed(4)),
      'y2': double.parse(_b2.y.toStringAsFixed(4)),
      'i2': _b2.inHole ? 1 : 0,
      's2': _b2.holeStrokes,
      't2': _b2.totalStrokes,
      'nt': nextTurn,
    });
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
      final dy = (target.dy - _b2.y) * kGolfAspect;
      final dist = max(sqrt(dx * dx + dy * dy), 0.001);
      final jitterAngle = (_rng.nextDouble() - 0.5) * 0.14;
      final baseAngle = atan2(dy, dx) + jitterAngle;
      // Velocidad calibrada en unidades isotrópicas para fricción 0.976
      final power = (dist * 0.028).clamp(0.012, 0.040);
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
                  final pullDy = (st.dy - cur.dy) / w; // Isotrópico: ambos divididos entre w
                  final len = sqrt(pullDx * pullDx + pullDy * pullDy);
                  setState(() {
                    _dragStart = null;
                    _dragCurrent = null;
                  });
                  if (len < 0.025) return;
                  final clamped = min(len, 0.36);
                  final power = (clamped / 0.36) * 0.042;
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
                            animTime: _animTime,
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
  final double animTime;

  _MiniGolfCoursePainter({
    required this.course,
    required this.activeBall,
    required this.dragStart,
    required this.dragCurrent,
    required this.isMyTurn,
    required this.animTime,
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

    // Zonas de terreno (Lava, Arena, Barro, Hielo, Turbo, Viento, Pendiente)
    for (final hz in course.hazards) {
      final r = Rect.fromLTWH(hz.left * w, hz.top * h, hz.width * w, hz.height * h);
      final rr = RRect.fromRectAndRadius(r, const Radius.circular(12));
      switch (hz.zoneKind) {
        case MiniGolfZoneKind.lava:
          canvas.drawRRect(rr, Paint()..color = const Color(0xFFE64A19));
          canvas.drawRRect(
            rr,
            Paint()
              ..color = const Color(0xFFFFCA28)
              ..style = PaintingStyle.stroke
              ..strokeWidth = 2.4,
          );
          // Burbujas animadas de magma
          for (int b = 0; b < 4; b++) {
            final pulse = (sin(animTime * 3.0 + b * 1.7) + 1) * 0.5;
            final bx = r.left + r.width * (0.22 + (b % 2) * 0.52);
            final by = r.top + r.height * (0.28 + (b ~/ 2) * 0.44);
            canvas.drawCircle(
              Offset(bx, by),
              3.0 + pulse * 5.0,
              Paint()..color = const Color(0xFFFFD54F).withValues(alpha: 0.55 + pulse * 0.35),
            );
          }
          break;

        case MiniGolfZoneKind.sand:
          canvas.drawRRect(rr, Paint()..color = const Color(0xFFFFE082));
          canvas.drawRRect(
            rr,
            Paint()
              ..color = const Color(0xFFC89B45)
              ..style = PaintingStyle.stroke
              ..strokeWidth = 2,
          );
          // Granitos de arena
          final dotP = Paint()..color = const Color(0xFFB78834).withValues(alpha: 0.55);
          for (int i = 0; i < 9; i++) {
            canvas.drawCircle(
              Offset(r.left + r.width * ((i * 29 % 80 + 10) / 100),
                  r.top + r.height * ((i * 47 % 76 + 12) / 100)),
              1.6,
              dotP,
            );
          }
          break;

        case MiniGolfZoneKind.mud:
          canvas.drawRRect(rr, Paint()..color = const Color(0xFF6D4C41));
          canvas.drawRRect(
            rr,
            Paint()
              ..color = const Color(0xFF3E2723)
              ..style = PaintingStyle.stroke
              ..strokeWidth = 2,
          );
          for (int i = 0; i < 5; i++) {
            canvas.drawCircle(
              Offset(r.left + r.width * (0.2 + i * 0.15), r.top + r.height * (0.3 + (i % 2) * 0.35)),
              3.5,
              Paint()..color = const Color(0xFF4E342E),
            );
          }
          break;

        case MiniGolfZoneKind.ice:
          canvas.drawRRect(rr, Paint()..color = const Color(0xFFB3E5FC));
          canvas.drawRRect(
            rr,
            Paint()
              ..color = const Color(0xFF29B6F6)
              ..style = PaintingStyle.stroke
              ..strokeWidth = 2,
          );
          final shine = Paint()
            ..color = Colors.white.withValues(alpha: 0.72)
            ..strokeWidth = 2.2
            ..strokeCap = StrokeCap.round;
          canvas.drawLine(
            Offset(r.left + 10, r.bottom - 12),
            Offset(r.left + r.width * 0.45, r.top + 10),
            shine,
          );
          canvas.drawLine(
            Offset(r.left + r.width * 0.48, r.bottom - 10),
            Offset(r.right - 10, r.top + 12),
            shine,
          );
          break;

        case MiniGolfZoneKind.boost:
          canvas.drawRRect(rr, Paint()..color = const Color(0xFF00C853).withValues(alpha: 0.38));
          canvas.drawRRect(
            rr,
            Paint()
              ..color = const Color(0xFF00E676)
              ..style = PaintingStyle.stroke
              ..strokeWidth = 2,
          );
          _drawDirectionalChevrons(canvas, r, hz.fx, hz.fy, const Color(0xFF00E676), animTime * 3.5);
          break;

        case MiniGolfZoneKind.wind:
          canvas.drawRRect(rr, Paint()..color = Colors.white.withValues(alpha: 0.22));
          canvas.drawRRect(
            rr,
            Paint()
              ..color = const Color(0xFF81D4FA)
              ..style = PaintingStyle.stroke
              ..strokeWidth = 1.5,
          );
          _drawDirectionalChevrons(canvas, r, hz.fx, hz.fy, const Color(0xFFE1F5FE), animTime * 4.5);
          break;

        case MiniGolfZoneKind.slope:
          canvas.drawRRect(rr, Paint()..color = const Color(0xFF558B2F).withValues(alpha: 0.45));
          canvas.drawRRect(
            rr,
            Paint()
              ..color = const Color(0xFFDCEDC8)
              ..style = PaintingStyle.stroke
              ..strokeWidth = 1.6,
          );
          _drawDirectionalChevrons(canvas, r, hz.fx, hz.fy, const Color(0xFFFFF59D), animTime * 1.4);
          break;

        case null:
          break;
      }
    }

    // Portales gemelos
    for (final p in course.portals) {
      for (final isEntry in [true, false]) {
        final c = isEntry ? Offset(p.entry.dx * w, p.entry.dy * h) : Offset(p.exit.dx * w, p.exit.dy * h);
        final r = p.radius * w;
        final col = isEntry ? const Color(0xFF7C4DFF) : const Color(0xFF00BCD4);
        canvas.drawCircle(c, r, Paint()..color = col.withValues(alpha: 0.28));
        canvas.drawCircle(
          c,
          r * (0.62 + 0.12 * sin(animTime * 5 + (isEntry ? 0 : pi))),
          Paint()..color = col.withValues(alpha: 0.65),
        );
        canvas.drawCircle(
          c,
          r,
          Paint()
            ..color = Colors.white
            ..style = PaintingStyle.stroke
            ..strokeWidth = 2.2,
        );
      }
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

    // Muros fijos de madera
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

    // Barreras móviles (con riel punteado)
    for (final mw in course.movingWalls) {
      final trackY = mw.centerY * h;
      canvas.drawLine(
        Offset((mw.centerX - mw.rangeX) * w, trackY),
        Offset((mw.centerX + mw.rangeX) * w, trackY),
        Paint()
          ..color = GarabuTheme.deepEspresso.withValues(alpha: 0.35)
          ..strokeWidth = 3,
      );
      final cur = mw.rectAt(animTime);
      final r = Rect.fromLTWH(cur.left * w, cur.top * h, cur.width * w, cur.height * h);
      canvas.drawRRect(
        RRect.fromRectAndRadius(r, const Radius.circular(8)),
        Paint()..color = const Color(0xFFFFB300),
      );
      canvas.drawRRect(
        RRect.fromRectAndRadius(r, const Radius.circular(8)),
        Paint()
          ..color = GarabuTheme.deepEspresso
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.4,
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

  void _drawDirectionalChevrons(
    Canvas canvas,
    Rect r,
    double fx,
    double fy,
    Color color,
    double phase,
  ) {
    final angle = atan2(fy, fx);
    final dir = Offset(cos(angle), sin(angle));
    final perp = Offset(-dir.dy, dir.dx);
    final p = Paint()
      ..color = color.withValues(alpha: 0.90)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.4
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    final span = min(r.width, r.height) * 0.42;
    for (int i = -1; i <= 1; i++) {
      final offsetNorm = ((i * 0.34 + (phase % 1.0) * 0.34) % 1.0) - 0.5;
      final c = r.center + dir * (offsetNorm * max(r.width, r.height) * 0.65);
      if (!r.contains(c)) continue;
      final tip = c + dir * 5.0;
      final wing1 = c - dir * 4.5 + perp * (span * 0.34).clamp(4.0, 9.0);
      final wing2 = c - dir * 4.5 - perp * (span * 0.34).clamp(4.0, 9.0);
      final path = Path()
        ..moveTo(wing1.dx, wing1.dy)
        ..lineTo(tip.dx, tip.dy)
        ..lineTo(wing2.dx, wing2.dy);
      canvas.drawPath(path, p);
    }
  }

  @override
  bool shouldRepaint(covariant _MiniGolfCoursePainter oldDelegate) => true;
}
