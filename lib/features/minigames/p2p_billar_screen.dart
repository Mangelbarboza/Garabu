import 'dart:async';
import 'dart:math';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/l10n/app_strings.dart';
import '../../core/services/audio_service.dart';
import '../../core/theme/garabu_theme.dart';
import '../../core/widgets/notebook_background.dart';
import '../lobby/domain/couple_model.dart';
import '../pet/domain/pet_model.dart';
import 'widgets/p2p_game_shell.dart';

class _PoolBall {
  final int number; // 0 = cue, 1..7 = solids, 8 = eight-ball, 9..15 = stripes
  final Color color;
  double x;
  double y;
  double vx = 0;
  double vy = 0;
  double rollX = 0; // Rotación visual acumulada en X (radianes)
  double rollY = 0; // Rotación visual acumulada en Y (radianes)
  double spinAngle = 0; // Giro de franja para bolas rayadas
  bool pocketed = false;

  _PoolBall({
    required this.number,
    required this.color,
    required this.x,
    required this.y,
  });

  bool get isCue => number == 0;
  bool get isEight => number == 8;
  bool get isSolid => number >= 1 && number <= 7;
  bool get isStripe => number >= 9 && number <= 15;
  bool get isMoving => (vx * vx + vy * vy) > 0.0000014;
}

class _PocketSparkleEffect {
  final Offset startPos;
  final Offset pocketPos;
  final Color color;
  final int number;
  final bool isStripe;
  double progress = 0.0;

  _PocketSparkleEffect({
    required this.startPos,
    required this.pocketPos,
    required this.color,
    required this.number,
    required this.isStripe,
  });
}

class P2PBillarScreen extends ConsumerStatefulWidget {
  final PetModel pet;
  final CoupleModel couple;

  const P2PBillarScreen({super.key, required this.pet, required this.couple});

  @override
  ConsumerState<P2PBillarScreen> createState() => _P2PBillarScreenState();
}

class _P2PBillarScreenState extends ConsumerState<P2PBillarScreen> {
  // Mesa normalizada: x in [0..1], y in [0..1] con AspectRatio fijo 0.56 -> alto = 1.7857 * ancho
  static const double _tableAspect = 1.0 / 0.56;
  static const double _rail = 0.055;
  static const double _ballR = 0.032;
  static const double _pocketR = 0.060;

  static const List<Offset> _pockets = [
    Offset(0.055, 0.055),
    Offset(0.945, 0.055),
    Offset(0.045, 0.500),
    Offset(0.955, 0.500),
    Offset(0.055, 0.945),
    Offset(0.945, 0.945),
  ];

  static const List<Color> _ballPalette = [
    Colors.white, // 0 cue
    Color(0xFFFFC107), // 1 yellow
    Color(0xFF1E88E5), // 2 blue
    Color(0xFFE53935), // 3 red
    Color(0xFF8E24AA), // 4 purple
    Color(0xFFFB8C00), // 5 orange
    Color(0xFF2E7D32), // 6 green
    Color(0xFF6D4C41), // 7 maroon
    Color(0xFF212121), // 8 black
    Color(0xFFFFC107), // 9
    Color(0xFF1E88E5), // 10
    Color(0xFFE53935), // 11
    Color(0xFF8E24AA), // 12
    Color(0xFFFB8C00), // 13
    Color(0xFF2E7D32), // 14
    Color(0xFF6D4C41), // 15
  ];

  final Random _rng = Random();
  late final P2PRoomController _room;

  final List<_PoolBall> _balls = [];
  int _turn = 1; // 1 = Host/J1, 2 = Guest/J2
  int? _p1Group; // 1 = solids (1-7), 2 = stripes (9-15)
  bool _simulating = false;
  bool _ballInHand = false;
  int _winner = 0;
  String? _statusBanner;
  Timer? _bannerTimer;

  // Registro por tiro y efectos visuales
  final List<int> _pocketedThisTurn = [];
  final List<_PocketSparkleEffect> _pocketEffects = [];
  double _turnGlowProgress = 1.0; // 0 -> 1 en ~1.1s al iniciar cada turno

  // Apuntado con taco
  double _aimAngle = -pi / 2;
  double _aimPower = 0.0;
  bool _isDraggingAim = false;
  Offset? _dragOrigin;

  Timer? _loop;
  Timer? _botTimer;

  int get _myId => _room.isHost ? 1 : 2;
  bool get _isMyTurn =>
      _room.isReadyToPlay &&
      _winner == 0 &&
      !_simulating &&
      (_room.isLocalMode || _turn == _myId);

  _PoolBall get _cueBall => _balls.first;

  int? _groupFor(int player) {
    if (_p1Group == null) return null;
    return player == 1 ? _p1Group : (_p1Group == 1 ? 2 : 1);
  }

  int _remainingForGroup(int group) {
    return _balls
        .where((b) => !b.pocketed && (group == 1 ? b.isSolid : b.isStripe))
        .length;
  }

  int _scoreForPlayer(int player) {
    final g = _groupFor(player);
    if (g == null) return 0;
    return 7 - _remainingForGroup(g);
  }

  @override
  void initState() {
    super.initState();
    _setupRack();
    _room = P2PRoomController(
      ref: ref,
      couple: widget.couple,
      pet: widget.pet,
      gameKey: 'p2p_billar',
      onChanged: () {
        if (mounted) setState(() {});
      },
      onMessage: _onP2PMessage,
      onLiveConnected: _resetMatch,
      onStartBot: _resetMatch,
      onStartLocal: _resetMatch,
    );
    _room.connect();
    _loop = Timer.periodic(const Duration(milliseconds: 16), (_) => _tickPhysics());
  }

  @override
  void dispose() {
    _loop?.cancel();
    _botTimer?.cancel();
    _bannerTimer?.cancel();
    _room.dispose();
    super.dispose();
  }

  void _setupRack() {
    _balls.clear();
    _balls.add(_PoolBall(number: 0, color: _ballPalette[0], x: 0.50, y: 0.77));

    // Triángulo clásico de 15 bolas con la 8 en el centro
    const rackOrder = [
      1,
      9, 2,
      3, 8, 10,
      11, 4, 12, 5,
      6, 13, 7, 14, 15,
    ];
    int idx = 0;
    const startY = 0.30;
    const dx = _ballR * 2.04;
    const dy = (_ballR * 1.78) / _tableAspect;
    for (int row = 0; row < 5; row++) {
      final count = row + 1;
      for (int col = 0; col < count; col++) {
        final num = rackOrder[idx++];
        final bx = 0.50 + (col - (count - 1) / 2.0) * dx;
        final by = startY - row * dy;
        _balls.add(_PoolBall(number: num, color: _ballPalette[num], x: bx, y: by));
      }
    }
  }

  void _resetMatch() {
    _botTimer?.cancel();
    _room.resetRewardFlag();
    _room.resetMusic();
    setState(() {
      _setupRack();
      _turn = 1;
      _p1Group = null;
      _simulating = false;
      _ballInHand = false;
      _winner = 0;
      _pocketedThisTurn.clear();
      _pocketEffects.clear();
      _turnGlowProgress = 0.0;
      _aimAngle = -pi / 2;
      _aimPower = 0.0;
      _isDraggingAim = false;
      _statusBanner = null;
    });
  }

  void _showBanner(String text) {
    _bannerTimer?.cancel();
    setState(() => _statusBanner = text);
    _bannerTimer = Timer(const Duration(milliseconds: 1700), () {
      if (mounted) setState(() => _statusBanner = null);
    });
  }

  void _onP2PMessage(Map<String, dynamic> msg) {
    final t = msg['t'];
    if (t == 'place') {
      final x = (msg['x'] as num?)?.toDouble();
      final y = (msg['y'] as num?)?.toDouble();
      if (x != null && y != null) {
        setState(() {
          _cueBall.pocketed = false;
          _cueBall.x = x;
          _cueBall.y = y;
          _ballInHand = false;
        });
      }
    } else if (t == 'shot') {
      final vx = (msg['vx'] as num?)?.toDouble() ?? 0.0;
      final vy = (msg['vy'] as num?)?.toDouble() ?? 0.0;
      final cx = (msg['cx'] as num?)?.toDouble();
      final cy = (msg['cy'] as num?)?.toDouble();
      if (cx != null && cy != null) {
        _cueBall.x = cx;
        _cueBall.y = cy;
        _cueBall.pocketed = false;
        _ballInHand = false;
      }
      if (!_simulating && _winner == 0) {
        _applyShot(vx, vy);
      }
    }
  }

  void _commitShot(double vx, double vy) {
    if (_simulating || _winner != 0) return;
    if (_room.isLiveP2P) {
      _room.send({
        't': 'shot',
        'vx': double.parse(vx.toStringAsFixed(5)),
        'vy': double.parse(vy.toStringAsFixed(5)),
        'cx': double.parse(_cueBall.x.toStringAsFixed(4)),
        'cy': double.parse(_cueBall.y.toStringAsFixed(4)),
      });
    }
    _applyShot(vx, vy);
  }

  void _applyShot(double vx, double vy) {
    ref.read(audioServiceProvider).playClack();
    setState(() {
      _pocketedThisTurn.clear();
      _cueBall.vx = vx.clamp(-0.044, 0.044);
      _cueBall.vy = vy.clamp(-0.044, 0.044);
      _simulating = true;
      _ballInHand = false;
      _isDraggingAim = false;
      _aimPower = 0.0;
    });
  }

  void _triggerTurnGlow() {
    _turnGlowProgress = 0.0;
  }

  void _tickPhysics() {
    if (!mounted || _winner != 0) return;

    bool needsRepaint = false;

    // Animar destellos de bolas cayendo en tronera
    if (_pocketEffects.isNotEmpty) {
      for (final fx in _pocketEffects) {
        fx.progress += 0.038;
      }
      _pocketEffects.removeWhere((fx) => fx.progress >= 1.0);
      needsRepaint = true;
    }

    // Animar resplandor rápido de tus bolas al iniciar cada turno (~1.1s)
    if (_turnGlowProgress < 1.0) {
      _turnGlowProgress = min(1.0, _turnGlowProgress + 0.0145);
      needsRepaint = true;
    }

    if (!_simulating) {
      if (needsRepaint) setState(() {});
      return;
    }

    // 2 subpasos por frame en unidades isotrópicas de ancho (tiros 100% precisos en cualquier ángulo)
    const ballRY = _ballR / _tableAspect;
    for (int sub = 0; sub < 2; sub++) {
      for (final b in _balls) {
        if (b.pocketed) continue;
        final stepX = b.vx * 0.5;
        final stepY = b.vy * 0.5;
        b.x += stepX;
        b.y += stepY / _tableAspect;

        // Integración real de rodamiento 3D según distancia recorrida (isotrópica)
        b.rollX += stepX / _ballR;
        b.rollY += stepY / _ballR;
        final spd = sqrt(stepX * stepX + stepY * stepY);
        if (spd > 0.0001) {
          b.spinAngle += (stepX * 0.7 - stepY * 0.5) / _ballR;
        }

        b.vx *= 0.991;
        b.vy *= 0.991;

        // Revisar troneras (distancia circular isotrópica)
        bool sunk = false;
        for (final pk in _pockets) {
          final dx = b.x - pk.dx;
          final dy = (b.y - pk.dy) * _tableAspect;
          if (dx * dx + dy * dy < _pocketR * _pocketR) {
            _pocketEffects.add(
              _PocketSparkleEffect(
                startPos: Offset(b.x, b.y),
                pocketPos: pk,
                color: b.color,
                number: b.number,
                isStripe: b.isStripe,
              ),
            );
            b.pocketed = true;
            b.vx = 0;
            b.vy = 0;
            _pocketedThisTurn.add(b.number);
            if (b.isCue) {
              ref.read(audioServiceProvider).playBomb();
              ref.read(audioServiceProvider).hapticMedium();
            } else {
              ref.read(audioServiceProvider).playCoin();
              ref.read(audioServiceProvider).hapticLight();
            }
            sunk = true;
            break;
          }
        }
        if (sunk) continue;

        // Rebotes contra bandas
        if (b.x < _rail + _ballR) {
          b.x = _rail + _ballR;
          b.vx = b.vx.abs() * 0.86;
        } else if (b.x > 1.0 - _rail - _ballR) {
          b.x = 1.0 - _rail - _ballR;
          b.vx = -b.vx.abs() * 0.86;
        }
        if (b.y < _rail + ballRY) {
          b.y = _rail + ballRY;
          b.vy = b.vy.abs() * 0.86;
        } else if (b.y > 1.0 - _rail - ballRY) {
          b.y = 1.0 - _rail - ballRY;
          b.vy = -b.vy.abs() * 0.86;
        }
      }

      // Colisiones elásticas isotrópicas bola-bola (círculos perfectos, sin óvalos)
      const minD = _ballR * 2.0;
      const minDSq = minD * minD;
      for (int i = 0; i < _balls.length; i++) {
        final a = _balls[i];
        if (a.pocketed) continue;
        for (int j = i + 1; j < _balls.length; j++) {
          final b = _balls[j];
          if (b.pocketed) continue;
          final dx = b.x - a.x;
          final dy = (b.y - a.y) * _tableAspect;
          final dSq = dx * dx + dy * dy;
          if (dSq > 0.0000001 && dSq < minDSq) {
            final d = sqrt(dSq);
            final nx = dx / d;
            final ny = dy / d;
            final overlap = (minD - d) * 0.51;
            a.x -= nx * overlap;
            a.y -= (ny * overlap) / _tableAspect;
            b.x += nx * overlap;
            b.y += (ny * overlap) / _tableAspect;

            final rvx = b.vx - a.vx;
            final rvy = b.vy - a.vy;
            final vn = rvx * nx + rvy * ny;
            if (vn < 0) {
              final imp = -0.94 * vn;
              a.vx -= imp * nx;
              a.vy -= imp * ny;
              b.vx += imp * nx;
              b.vy += imp * ny;
              if (sub == 0 && vn.abs() > 0.004) {
                ref.read(audioServiceProvider).playClack();
              }
            }
          }
        }
      }
    }

    final anyMoving = _balls.any((b) => !b.pocketed && b.isMoving);
    if (!anyMoving) {
      for (final b in _balls) {
        b.vx = 0;
        b.vy = 0;
      }
      _resolveTurnOutcome();
    }
    setState(() {});
  }

  void _resolveTurnOutcome() {
    _simulating = false;
    final s = ref.read(appStringsProvider);
    final shooter = _turn;
    final other = shooter == 1 ? 2 : 1;
    final scratched = _pocketedThisTurn.contains(0);
    final sunkEight = _pocketedThisTurn.contains(8);
    final sunkSolids = _pocketedThisTurn.where((n) => n >= 1 && n <= 7).toList();
    final sunkStripes = _pocketedThisTurn.where((n) => n >= 9 && n <= 15).toList();

    // Asignar grupo si la mesa estaba abierta y no hubo falta
    if (_p1Group == null && !scratched && (sunkSolids.isNotEmpty || sunkStripes.isNotEmpty)) {
      final shooterGotSolids = sunkSolids.length >= sunkStripes.length;
      _p1Group = shooter == 1 ? (shooterGotSolids ? 1 : 2) : (shooterGotSolids ? 2 : 1);
      final groupLabel = shooterGotSolids
          ? s.tr('Lisas (1–7)', 'Solids (1–7)')
          : s.tr('Rayadas (9–15)', 'Stripes (9–15)');
      final who = shooter == 1 ? _room.myName : _room.rivalName;
      _showBanner('$who → $groupLabel');
    }

    // Revisar bola 8
    if (sunkEight) {
      final myGroup = _groupFor(shooter);
      final clearedGroup = myGroup != null && _remainingForGroup(myGroup) == 0;
      final shooterWon = clearedGroup && !scratched;
      _winner = shooterWon ? shooter : other;
      final iWon = _winner == _myId;
      if (iWon) {
        ref.read(audioServiceProvider).playWin();
      } else {
        ref.read(audioServiceProvider).playBomb();
      }
      _room.claimMatchReward(iWon: iWon);
      return;
    }

    if (scratched) {
      _cueBall.pocketed = false;
      _cueBall.x = 0.50;
      _cueBall.y = 0.77;
      _turn = other;
      _ballInHand = true;
      _showBanner(s.tr('¡Falta! Bola en mano', 'Scratch! Ball in hand'));
    } else {
      final myGroup = _groupFor(shooter);
      final sunkOwn = myGroup == null
          ? (sunkSolids.isNotEmpty || sunkStripes.isNotEmpty)
          : (myGroup == 1 ? sunkSolids.isNotEmpty : sunkStripes.isNotEmpty);
      if (!sunkOwn) {
        _turn = other;
      }
    }

    // Música de tensión al acercarse al final
    if (_p1Group != null) {
      final r1 = _remainingForGroup(1);
      final r2 = _remainingForGroup(2);
      final minRem = min(r1, r2);
      if (minRem == 0) {
        _room.setChaosLevel(2, label: s.tr('¡Bola 8!', '8-Ball!'));
      } else if (minRem <= 2) {
        _room.setChaosLevel(1, label: s.tr('¡Recta Final!', 'Final Balls!'));
      }
    }

    if (_room.isBotMode && _winner == 0 && _turn == 2) {
      _scheduleBotShot();
    }
    _triggerTurnGlow();
  }

  void _scheduleBotShot() {
    _botTimer?.cancel();
    _botTimer = Timer(const Duration(milliseconds: 780), () {
      if (!mounted || !_room.isBotMode || _winner != 0 || _simulating || _turn != 2) return;

      if (_ballInHand) {
        _cueBall.pocketed = false;
        _cueBall.x = 0.50;
        _cueBall.y = 0.76;
        _ballInHand = false;
      }

      final botGroup = _groupFor(2);
      List<_PoolBall> targets;
      if (botGroup == null) {
        targets = _balls.where((b) => !b.pocketed && !b.isCue && !b.isEight).toList();
      } else {
        targets = _balls
            .where((b) => !b.pocketed && (botGroup == 1 ? b.isSolid : b.isStripe))
            .toList();
        if (targets.isEmpty) {
          targets = _balls.where((b) => !b.pocketed && b.isEight).toList();
        }
      }
      if (targets.isEmpty) return;

      double bestAngle = -pi / 2;
      double bestScore = -999999;
      double bestPower = 0.028;

      for (final t in targets) {
        for (final pk in _pockets) {
          final toPkX = pk.dx - t.x;
          final toPkY = (pk.dy - t.y) * _tableAspect;
          final dPk = max(sqrt(toPkX * toPkX + toPkY * toPkY), 0.001);
          final ghostX = t.x - (toPkX / dPk) * (_ballR * 2.0);
          final ghostY = t.y - ((toPkY / dPk) * (_ballR * 2.0)) / _tableAspect;
          final toGhostX = ghostX - _cueBall.x;
          final toGhostY = (ghostY - _cueBall.y) * _tableAspect;
          final dCue = max(sqrt(toGhostX * toGhostX + toGhostY * toGhostY), 0.001);
          final dot = (toGhostX / dCue) * (toPkX / dPk) + (toGhostY / dCue) * (toPkY / dPk);
          if (dot < 0.25) continue;
          final score = dot * 2.0 - dPk - dCue * 0.5;
          if (score > bestScore) {
            bestScore = score;
            bestAngle = atan2(toGhostY, toGhostX);
            bestPower = (0.024 + (dCue + dPk) * 0.015).clamp(0.022, 0.042);
          }
        }
      }

      final jitter = (_rng.nextDouble() - 0.5) * 0.08;
      _applyShot(cos(bestAngle + jitter) * bestPower, sin(bestAngle + jitter) * bestPower);
    });
  }

  @override
  Widget build(BuildContext context) {
    final s = ref.watch(appStringsProvider);
    final myScore = _scoreForPlayer(_myId);
    final rivalScore = _scoreForPlayer(_myId == 1 ? 2 : 1);
    final iWon = _winner == _myId;
    final activeGroup = _groupFor(_turn);
    final groupTag = activeGroup == null
        ? s.tr('Mesa abierta', 'Open table')
        : (activeGroup == 1 ? s.tr('Lisas (1–7)', 'Solids (1–7)') : s.tr('Rayadas (9–15)', 'Stripes (9–15)'));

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
                    rivalScore: rivalScore,
                  ),
                  Padding(
                    padding: const EdgeInsets.only(bottom: 4),
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.94),
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(
                          color: _isMyTurn ? const Color(0xFF2E7D32) : GarabuTheme.warmSand,
                          width: 1.5,
                        ),
                      ),
                      child: Text(
                        _simulating
                            ? '...'
                            : '${_room.isLocalMode ? (_turn == 1 ? _room.myName : _room.rivalName) : (_isMyTurn ? s.tr('Tu turno', 'Your turn') : _room.rivalName)} · $groupTag',
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w800,
                          color: GarabuTheme.deepEspresso,
                        ),
                      ),
                    ),
                  ),
                  Expanded(
                    child: Center(
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(16, 4, 16, 14),
                        child: AspectRatio(
                          aspectRatio: 0.56,
                          child: LayoutBuilder(
                            builder: (context, c) {
                              final w = c.maxWidth;
                              final h = c.maxHeight;

                              return GestureDetector(
                                behavior: HitTestBehavior.opaque,
                                onPanStart: (d) {
                                  if (!_isMyTurn) return;
                                  if (_ballInHand) {
                                    final nx = (d.localPosition.dx / w)
                                        .clamp(_rail + _ballR + 0.01, 1.0 - _rail - _ballR - 0.01);
                                    final ny = (d.localPosition.dy / h)
                                        .clamp(_rail + _ballR + 0.01, 1.0 - _rail - _ballR - 0.01);
                                    setState(() {
                                      _cueBall.x = nx;
                                      _cueBall.y = ny;
                                    });
                                    return;
                                  }
                                  setState(() {
                                    _isDraggingAim = true;
                                    _dragOrigin = d.localPosition;
                                    _aimPower = 0.0;
                                  });
                                },
                                onPanUpdate: (d) {
                                  if (!_isMyTurn) return;
                                  if (_ballInHand) {
                                    final nx = (d.localPosition.dx / w)
                                        .clamp(_rail + _ballR + 0.01, 1.0 - _rail - _ballR - 0.01);
                                    final ny = (d.localPosition.dy / h)
                                        .clamp(_rail + _ballR + 0.01, 1.0 - _rail - _ballR - 0.01);
                                    setState(() {
                                      _cueBall.x = nx;
                                      _cueBall.y = ny;
                                    });
                                    return;
                                  }
                                  if (!_isDraggingAim || _dragOrigin == null) return;
                                  final pull = _dragOrigin! - d.localPosition;
                                  if (pull.distance > 6) {
                                    setState(() {
                                      _aimAngle = atan2(pull.dy, pull.dx);
                                      _aimPower = (pull.distance / (w * 0.42)).clamp(0.0, 1.0);
                                    });
                                  }
                                },
                                onPanEnd: (_) {
                                  if (!_isMyTurn) return;
                                  if (_ballInHand) {
                                    setState(() => _ballInHand = false);
                                    if (_room.isLiveP2P) {
                                      _room.send({'t': 'place', 'x': _cueBall.x, 'y': _cueBall.y});
                                    }
                                    return;
                                  }
                                  final pwr = _aimPower;
                                  final ang = _aimAngle;
                                  setState(() {
                                    _isDraggingAim = false;
                                    _aimPower = 0.0;
                                  });
                                  if (pwr < 0.07) return;
                                  final speed = 0.008 + pwr * 0.036;
                                  _commitShot(cos(ang) * speed, sin(ang) * speed);
                                },
                                child: Container(
                                  decoration: BoxDecoration(
                                    color: const Color(0xFF5D4037),
                                    borderRadius: BorderRadius.circular(24),
                                    border: Border.all(color: GarabuTheme.deepEspresso, width: 3),
                                    boxShadow: [
                                      BoxShadow(
                                        color: Colors.black.withValues(alpha: 0.14),
                                        blurRadius: 12,
                                        offset: const Offset(0, 5),
                                      ),
                                    ],
                                  ),
                                  clipBehavior: Clip.antiAlias,
                                  child: Stack(
                                    children: [
                                      Positioned.fill(
                                        child: CustomPaint(
                                          painter: _PoolTablePainter(
                                            balls: _balls,
                                            pockets: _pockets,
                                            pocketEffects: _pocketEffects,
                                            rail: _rail,
                                            ballR: _ballR,
                                            pocketR: _pocketR,
                                            showAim: _isMyTurn && !_ballInHand && _isDraggingAim && _aimPower > 0.05,
                                            aimAngle: _aimAngle,
                                            aimPower: _aimPower,
                                            ballInHand: _ballInHand && _isMyTurn,
                                            activeGroup: activeGroup,
                                            activeNeedsEight: activeGroup != null &&
                                                _remainingForGroup(activeGroup) == 0,
                                            turnGlowProgress: _turnGlowProgress,
                                          ),
                                        ),
                                      ),
                                      if (_statusBanner != null)
                                        Center(
                                          child: IgnorePointer(
                                            child: Container(
                                              padding: const EdgeInsets.symmetric(
                                                  horizontal: 16, vertical: 8),
                                              decoration: BoxDecoration(
                                                color: Colors.white.withValues(alpha: 0.94),
                                                borderRadius: BorderRadius.circular(16),
                                                border: Border.all(
                                                    color: GarabuTheme.primaryBrown, width: 2),
                                              ),
                                              child: Text(
                                                _statusBanner!,
                                                style: const TextStyle(
                                                  fontSize: 13.5,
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
                    ),
                  ),
                ],
              ),
              if (!_room.isReadyToPlay) P2PWaitingOverlay(room: _room),
              if (_winner != 0)
                P2PResultOverlay(
                  title: iWon
                      ? s.tr('¡Ganaste Billar 8!', 'You Won 8-Ball!')
                      : s.tr('¡Ganó ${_room.rivalName}!', '${_room.rivalName} Won!'),
                  scoreLine: '$myScore — $rivalScore',
                  iWon: iWon,
                  onExit: () => Navigator.of(context).pop(),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _PoolTablePainter extends CustomPainter {
  final List<_PoolBall> balls;
  final List<Offset> pockets;
  final List<_PocketSparkleEffect> pocketEffects;
  final double rail;
  final double ballR;
  final double pocketR;
  final bool showAim;
  final double aimAngle;
  final double aimPower;
  final bool ballInHand;
  final int? activeGroup;
  final bool activeNeedsEight;
  final double turnGlowProgress;

  _PoolTablePainter({
    required this.balls,
    required this.pockets,
    required this.pocketEffects,
    required this.rail,
    required this.ballR,
    required this.pocketR,
    required this.showAim,
    required this.aimAngle,
    required this.aimPower,
    required this.ballInHand,
    required this.activeGroup,
    required this.activeNeedsEight,
    required this.turnGlowProgress,
  });

  bool _isHighlightedForTurn(_PoolBall b) {
    if (b.pocketed || b.isCue) return false;
    if (activeGroup == null) return false;
    if (activeNeedsEight) return b.isEight;
    return activeGroup == 1 ? b.isSolid : b.isStripe;
  }

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;

    // Paño verde clásico con sombreado radial suave
    final feltRect = Rect.fromLTRB(w * rail, h * rail, w * (1 - rail), h * (1 - rail));
    canvas.drawRRect(
      RRect.fromRectAndRadius(feltRect, const Radius.circular(14)),
      Paint()
        ..shader = const RadialGradient(
          colors: [Color(0xFF388E3C), Color(0xFF236628)],
          radius: 0.9,
        ).createShader(feltRect),
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(feltRect, const Radius.circular(14)),
      Paint()
        ..color = const Color(0xFF144218)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 4.5,
    );

    // Línea de saque y punto central
    canvas.drawLine(
      Offset(w * (rail + 0.03), h * 0.77),
      Offset(w * (1 - rail - 0.03), h * 0.77),
      Paint()
        ..color = Colors.white.withValues(alpha: 0.16)
        ..strokeWidth = 1.4,
    );
    canvas.drawCircle(
      Offset(w * 0.50, h * 0.30),
      3.0,
      Paint()..color = Colors.white.withValues(alpha: 0.22),
    );

    // 6 troneras con aro metálico sutil y fondo profundo
    for (final p in pockets) {
      final pc = Offset(p.dx * w, p.dy * h);
      final pr = pocketR * w * 0.74;
      canvas.drawCircle(
        pc,
        pr + 2.5,
        Paint()..color = const Color(0xFFD7A86E).withValues(alpha: 0.55),
      );
      canvas.drawCircle(pc, pr, Paint()..color = const Color(0xFF101010));
      canvas.drawCircle(
        pc,
        pr * 0.78,
        Paint()
          ..color = Colors.black.withValues(alpha: 0.65)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2,
      );
    }

    // Animación de bolas entrando en tronera + lluvia de brillos
    final rPx = ballR * w;
    for (final fx in pocketEffects) {
      final t = fx.progress.clamp(0.0, 1.0);
      final pPos = Offset(fx.pocketPos.dx * w, fx.pocketPos.dy * h);
      final sPos = Offset(fx.startPos.dx * w, fx.startPos.dy * h);

      // Bola encogiéndose y girando al caer al hueco (primera mitad)
      if (t < 0.55) {
        final fallT = (t / 0.55).clamp(0.0, 1.0);
        final cur = Offset.lerp(sPos, pPos, fallT)!;
        final curR = rPx * (1.0 - fallT * 0.78);
        canvas.drawCircle(
          cur,
          curR,
          Paint()..color = (fx.isStripe ? Colors.white : fx.color).withValues(alpha: 1.0 - fallT * 0.7),
        );
      }

      // Aro luminoso expansivo en la tronera
      final glowColor = fx.number == 0 ? const Color(0xFFFF5252) : const Color(0xFFFFE082);
      canvas.drawCircle(
        pPos,
        rPx * (0.8 + t * 2.1),
        Paint()
          ..color = glowColor.withValues(alpha: (1.0 - t) * 0.85)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 3.0 * (1.0 - t * 0.5),
      );

      // 8 destellos / estrellitas saliendo de la tronera
      for (int i = 0; i < 8; i++) {
        final ang = (i * pi / 4) + t * 0.5;
        final dist = rPx * (0.4 + t * 2.6);
        final sp = pPos + Offset(cos(ang) * dist, sin(ang) * dist);
        final spSize = (4.2 * (1.0 - t)).clamp(0.8, 4.5);
        final col = i.isEven ? const Color(0xFFFFF59D) : (fx.number == 0 ? const Color(0xFFFF8A80) : fx.color);
        final pStar = Paint()
          ..color = col.withValues(alpha: (1.0 - t).clamp(0.0, 1.0))
          ..strokeWidth = 1.8
          ..strokeCap = StrokeCap.round;
        canvas.drawLine(sp + Offset(-spSize, 0), sp + Offset(spSize, 0), pStar);
        canvas.drawLine(sp + Offset(0, -spSize), sp + Offset(0, spSize), pStar);
      }
    }

    // Guía de puntería exacta con círculo fantasma + rayita corta de color de predicción + taco
    if (showAim && balls.isNotEmpty && !balls.first.pocketed) {
      final cue = Offset(balls.first.x * w, balls.first.y * h);
      final dir = Offset(cos(aimAngle), sin(aimAngle));
      final guideColor = Color.lerp(Colors.white, const Color(0xFFFFD54F), aimPower)!;

      // Buscar primer contacto preciso (paso fino de 2px) con otra bola o con banda
      Offset? hitPt;
      _PoolBall? hitBall;
      final innerFelt = Rect.fromLTRB(
        w * rail + rPx,
        h * rail + rPx,
        w * (1 - rail) - rPx,
        h * (1 - rail) - rPx,
      );
      final maxRay = sqrt(w * w + h * h);
      double lastDotD = 0;
      for (double d = 12; d < maxRay; d += 2.0) {
        final pt = cue + dir * d;
        if (!innerFelt.contains(pt)) {
          hitPt = pt;
          break;
        }
        bool collided = false;
        for (int i = 1; i < balls.length; i++) {
          final ob = balls[i];
          if (ob.pocketed) continue;
          final oc = Offset(ob.x * w, ob.y * h);
          if ((pt - oc).distance <= rPx * 2.0) {
            hitPt = pt;
            hitBall = ob;
            collided = true;
            break;
          }
        }
        if (collided) break;
        if (d - lastDotD >= 11) {
          lastDotD = d;
          canvas.drawCircle(pt, 2.0, Paint()..color = guideColor.withValues(alpha: 0.85));
        }
      }
      if (hitPt != null) {
        // Círculo fantasma exacto donde impacta la bola blanca
        canvas.drawCircle(
          hitPt,
          rPx,
          Paint()
            ..color = guideColor.withValues(alpha: 0.68)
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.6,
        );

        // Rayita corta de color prediciendo hacia dónde saldrá la bola impactada
        if (hitBall != null) {
          final targetCenter = Offset(hitBall.x * w, hitBall.y * h);
          final toTarget = targetCenter - hitPt;
          final dist = toTarget.distance;
          if (dist > 0.5) {
            final nDir = toTarget / dist;
            final predColor = hitBall.isEight
                ? const Color(0xFFFFD54F)
                : (Color.lerp(hitBall.color, Colors.white, 0.22) ?? hitBall.color);
            const predLen = 48.0; // Cortita a propósito para mantener el reto
            final pStart = targetCenter + nDir * (rPx + 2);
            final pEnd = pStart + nDir * predLen;
            final perp = Offset(-nDir.dy, nDir.dx);

            // Trazo principal corto + puntita de flecha
            canvas.drawLine(
              pStart,
              pEnd,
              Paint()
                ..color = predColor.withValues(alpha: 0.92)
                ..strokeWidth = 3.0
                ..strokeCap = StrokeCap.round,
            );
            final arrowTip = Path()
              ..moveTo(pEnd.dx + nDir.dx * 3, pEnd.dy + nDir.dy * 3)
              ..lineTo(pEnd.dx - nDir.dx * 6 + perp.dx * 5, pEnd.dy - nDir.dy * 6 + perp.dy * 5)
              ..lineTo(pEnd.dx - nDir.dx * 6 - perp.dx * 5, pEnd.dy - nDir.dy * 6 - perp.dy * 5)
              ..close();
            canvas.drawPath(arrowTip, Paint()..color = predColor.withValues(alpha: 0.95));

            // Mini desvío de la bola blanca (tangente súper corta y sutil)
            final dotN = dir.dx * nDir.dx + dir.dy * nDir.dy;
            final tang = dir - nDir * dotN;
            if (tang.distance > 0.12) {
              final tDir = tang / tang.distance;
              canvas.drawLine(
                hitPt,
                hitPt + tDir * 22.0,
                Paint()
                  ..color = Colors.white.withValues(alpha: 0.50)
                  ..strokeWidth = 1.8
                  ..strokeCap = StrokeCap.round,
              );
            }
          }
        }
      }

      // Taco de madera sombreado retirándose según potencia
      final pullDist = 14 + aimPower * 44;
      final tip = cue - dir * pullDist;
      final butt = cue - dir * (pullDist + 128);
      canvas.drawLine(
        tip + const Offset(2, 3),
        butt + const Offset(2, 3),
        Paint()
          ..color = Colors.black.withValues(alpha: 0.28)
          ..strokeWidth = 6.0
          ..strokeCap = StrokeCap.round,
      );
      canvas.drawLine(
        tip,
        butt,
        Paint()
          ..color = const Color(0xFFD7A86E)
          ..strokeWidth = 5.6
          ..strokeCap = StrokeCap.round,
      );
      canvas.drawLine(
        cue - dir * (pullDist + 62),
        butt,
        Paint()
          ..color = const Color(0xFF4E342E)
          ..strokeWidth = 6.2
          ..strokeCap = StrokeCap.round,
      );
      canvas.drawLine(
        tip,
        tip - dir * 8,
        Paint()
          ..color = const Color(0xFF42A5F5)
          ..strokeWidth = 5.6
          ..strokeCap = StrokeCap.round,
      );
    }

    // Resplandor sutil y rápido al inicio de cada tiro sobre las bolas del jugador activo
    final glowPulse = turnGlowProgress < 1.0 ? sin(turnGlowProgress * pi) : 0.0;

    // Bolas con rodamiento 3D, sombreado esférico y brillo especular
    for (final b in balls) {
      if (b.pocketed) continue;
      final c = Offset(b.x * w, b.y * h);

      // Resplandor rápido indicando cuáles son tus bolas al comenzar el tiro
      if (glowPulse > 0.02 && _isHighlightedForTurn(b)) {
        final haloR = rPx + 2.5 + turnGlowProgress * 6.5;
        canvas.drawCircle(
          c,
          haloR,
          Paint()
            ..color = const Color(0xFFFFF59D).withValues(alpha: glowPulse * 0.35),
        );
        canvas.drawCircle(
          c,
          haloR,
          Paint()
            ..color = Colors.white.withValues(alpha: glowPulse * 0.85)
            ..style = PaintingStyle.stroke
            ..strokeWidth = 2.0,
        );
      }

      // Sombra proyectada sobre el paño
      canvas.drawCircle(
        c + const Offset(1.8, 2.8),
        rPx,
        Paint()..color = Colors.black.withValues(alpha: 0.30),
      );

      // Cuerpo de la bola con recorte circular para que la franja y el número rueden dentro
      canvas.save();
      canvas.clipPath(Path()..addOval(Rect.fromCircle(center: c, radius: rPx)));

      if (b.isStripe) {
        canvas.drawCircle(c, rPx, Paint()..color = const Color(0xFFFAF8F3));
        canvas.save();
        canvas.translate(c.dx, c.dy);
        canvas.rotate(b.spinAngle);
        final bandShift = sin(b.rollY) * rPx * 0.42;
        canvas.drawRect(
          Rect.fromCenter(center: Offset(0, bandShift), width: rPx * 2.4, height: rPx * 1.08),
          Paint()..color = b.color,
        );
        canvas.restore();
      } else {
        canvas.drawCircle(c, rPx, Paint()..color = b.color);
      }

      // Proyección esférica del medallón numérico (o puntito de giro en la bola blanca)
      final ux = sin(b.rollX);
      final uy = sin(b.rollY);
      final uz = cos(b.rollX) * cos(b.rollY);

      if (b.number > 0) {
        if (uz > -0.25) {
          final vis = ((uz + 0.25) / 1.25).clamp(0.18, 1.0);
          final facePos = c + Offset(ux * rPx * 0.56, uy * rPx * 0.56);
          final medR = rPx * 0.43 * (0.65 + 0.35 * vis);
          canvas.drawCircle(facePos, medR, Paint()..color = Colors.white.withValues(alpha: 0.96));
          if (vis > 0.35) {
            final tp = TextPainter(
              text: TextSpan(
                text: '${b.number}',
                style: TextStyle(
                  fontSize: (8.5 * (0.72 + 0.28 * vis)).clamp(6.0, 9.0),
                  fontWeight: FontWeight.w900,
                  color: const Color(0xFF212121),
                ),
              ),
              textDirection: TextDirection.ltr,
            )..layout();
            tp.paint(canvas, facePos - Offset(tp.width / 2, tp.height / 2));
          }
        }
      } else {
        // Puntito rojo sutil de entrenamiento en la bola blanca para apreciar su giro al rodar
        if (uz > -0.15) {
          final dotPos = c + Offset(ux * rPx * 0.58, uy * rPx * 0.58);
          canvas.drawCircle(dotPos, rPx * 0.16, Paint()..color = const Color(0xFFE53935).withValues(alpha: 0.78));
        }
      }

      // Sombreado esférico 3D + reflejo brillante de luz
      canvas.drawCircle(
        c,
        rPx,
        Paint()
          ..shader = RadialGradient(
            center: const Alignment(-0.38, -0.38),
            radius: 0.95,
            colors: [
              Colors.white.withValues(alpha: 0.24),
              Colors.transparent,
              Colors.black.withValues(alpha: 0.36),
            ],
            stops: const [0.0, 0.52, 1.0],
          ).createShader(Rect.fromCircle(center: c, radius: rPx)),
      );
      canvas.drawOval(
        Rect.fromCenter(
          center: c + Offset(-rPx * 0.32, -rPx * 0.34),
          width: rPx * 0.44,
          height: rPx * 0.26,
        ),
        Paint()..color = Colors.white.withValues(alpha: 0.55),
      );
      canvas.restore();

      if (b.isCue && ballInHand) {
        canvas.drawCircle(
          c,
          rPx + 5,
          Paint()
            ..color = const Color(0xFFFFD54F)
            ..style = PaintingStyle.stroke
            ..strokeWidth = 2.2,
        );
      }

      canvas.drawCircle(
        c,
        rPx,
        Paint()
          ..color = Colors.black.withValues(alpha: 0.48)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.1,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _PoolTablePainter oldDelegate) => true;
}
