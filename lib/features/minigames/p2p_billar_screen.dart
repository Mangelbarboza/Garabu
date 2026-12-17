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

class P2PBillarScreen extends ConsumerStatefulWidget {
  final PetModel pet;
  final CoupleModel couple;

  const P2PBillarScreen({super.key, required this.pet, required this.couple});

  @override
  ConsumerState<P2PBillarScreen> createState() => _P2PBillarScreenState();
}

class _P2PBillarScreenState extends ConsumerState<P2PBillarScreen> {
  // Mesa normalizada: x in [0..1], y in [0..1] (renderizada vertical ~0.58)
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

  // Registro por tiro
  final List<int> _pocketedThisTurn = [];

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
    const dy = _ballR * 1.78;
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

  void _tickPhysics() {
    if (!mounted || !_simulating || _winner != 0) return;

    // 2 subpasos por frame para evitar atravesar bolas en tiros potentes
    for (int sub = 0; sub < 2; sub++) {
      for (final b in _balls) {
        if (b.pocketed) continue;
        b.x += b.vx * 0.5;
        b.y += b.vy * 0.5;
        b.vx *= 0.991;
        b.vy *= 0.991;

        // Revisar troneras
        bool sunk = false;
        for (final pk in _pockets) {
          final dx = b.x - pk.dx;
          final dy = b.y - pk.dy;
          if (dx * dx + dy * dy < _pocketR * _pocketR) {
            b.pocketed = true;
            b.vx = 0;
            b.vy = 0;
            _pocketedThisTurn.add(b.number);
            if (b.isCue) {
              ref.read(audioServiceProvider).playBomb();
            } else {
              ref.read(audioServiceProvider).playCoin();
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
        if (b.y < _rail + _ballR) {
          b.y = _rail + _ballR;
          b.vy = b.vy.abs() * 0.86;
        } else if (b.y > 1.0 - _rail - _ballR) {
          b.y = 1.0 - _rail - _ballR;
          b.vy = -b.vy.abs() * 0.86;
        }
      }

      // Colisiones elásticas bola-bola
      const minD = _ballR * 2.0;
      const minDSq = minD * minD;
      for (int i = 0; i < _balls.length; i++) {
        final a = _balls[i];
        if (a.pocketed) continue;
        for (int j = i + 1; j < _balls.length; j++) {
          final b = _balls[j];
          if (b.pocketed) continue;
          final dx = b.x - a.x;
          final dy = b.y - a.y;
          final dSq = dx * dx + dy * dy;
          if (dSq > 0.0000001 && dSq < minDSq) {
            final d = sqrt(dSq);
            final nx = dx / d;
            final ny = dy / d;
            final overlap = (minD - d) * 0.51;
            a.x -= nx * overlap;
            a.y -= ny * overlap;
            b.x += nx * overlap;
            b.y += ny * overlap;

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
          final toPkY = pk.dy - t.y;
          final dPk = max(sqrt(toPkX * toPkX + toPkY * toPkY), 0.001);
          final ghostX = t.x - (toPkX / dPk) * (_ballR * 2.0);
          final ghostY = t.y - (toPkY / dPk) * (_ballR * 2.0);
          final toGhostX = ghostX - _cueBall.x;
          final toGhostY = ghostY - _cueBall.y;
          final dCue = max(sqrt(toGhostX * toGhostX + toGhostY * toGhostY), 0.001);
          final dot = (toGhostX / dCue) * (toPkX / dPk) + (toGhostY / dCue) * (toPkY / dPk);
          if (dot < 0.25) continue;
          final score = dot * 2.0 - dPk - dCue * 0.5;
          if (score > bestScore) {
            bestScore = score;
            bestAngle = atan2(toGhostY, toGhostX);
            bestPower = (0.022 + (dCue + dPk) * 0.018).clamp(0.020, 0.038);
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
                                            rail: _rail,
                                            ballR: _ballR,
                                            pocketR: _pocketR,
                                            showAim: _isMyTurn && !_ballInHand && _isDraggingAim && _aimPower > 0.05,
                                            aimAngle: _aimAngle,
                                            aimPower: _aimPower,
                                            ballInHand: _ballInHand && _isMyTurn,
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
  final double rail;
  final double ballR;
  final double pocketR;
  final bool showAim;
  final double aimAngle;
  final double aimPower;
  final bool ballInHand;

  _PoolTablePainter({
    required this.balls,
    required this.pockets,
    required this.rail,
    required this.ballR,
    required this.pocketR,
    required this.showAim,
    required this.aimAngle,
    required this.aimPower,
    required this.ballInHand,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;

    // Paño verde clásico
    final feltRect = Rect.fromLTRB(w * rail, h * rail, w * (1 - rail), h * (1 - rail));
    canvas.drawRRect(
      RRect.fromRectAndRadius(feltRect, const Radius.circular(14)),
      Paint()..color = const Color(0xFF2E7D32),
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(feltRect, const Radius.circular(14)),
      Paint()
        ..color = const Color(0xFF1B5E20)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 4,
    );

    // Línea de saque sutil
    canvas.drawLine(
      Offset(w * (rail + 0.03), h * 0.77),
      Offset(w * (1 - rail - 0.03), h * 0.77),
      Paint()
        ..color = Colors.white.withValues(alpha: 0.16)
        ..strokeWidth = 1.4,
    );

    // 6 troneras
    for (final p in pockets) {
      canvas.drawCircle(
        Offset(p.dx * w, p.dy * h),
        pocketR * w * 0.72,
        Paint()..color = const Color(0xFF181818),
      );
    }

    // Guía de puntería + taco
    if (showAim && balls.isNotEmpty && !balls.first.pocketed) {
      final cue = Offset(balls.first.x * w, balls.first.y * h);
      final dir = Offset(cos(aimAngle), sin(aimAngle));
      final guideColor = Color.lerp(Colors.white, const Color(0xFFFFD54F), aimPower)!;
      for (double d = 18; d < 220; d += 12) {
        final pt = cue + dir * d;
        if (!feltRect.contains(pt)) break;
        canvas.drawCircle(pt, 2.2, Paint()..color = guideColor.withValues(alpha: 0.85));
      }
      // Taco de madera retirándose según potencia
      final pullDist = 14 + aimPower * 44;
      final tip = cue - dir * pullDist;
      final butt = cue - dir * (pullDist + 125);
      canvas.drawLine(
        tip,
        butt,
        Paint()
          ..color = const Color(0xFFD7A86E)
          ..strokeWidth = 5.5
          ..strokeCap = StrokeCap.round,
      );
      canvas.drawLine(
        tip,
        tip - dir * 8,
        Paint()
          ..color = const Color(0xFF42A5F5)
          ..strokeWidth = 5.5
          ..strokeCap = StrokeCap.round,
      );
    }

    // Bolas
    final rPx = ballR * w;
    for (final b in balls) {
      if (b.pocketed) continue;
      final c = Offset(b.x * w, b.y * h);
      canvas.drawCircle(
        c + const Offset(1.5, 2.5),
        rPx,
        Paint()..color = Colors.black.withValues(alpha: 0.28),
      );
      if (b.isStripe) {
        canvas.drawCircle(c, rPx, Paint()..color = Colors.white);
        canvas.save();
        canvas.clipPath(Path()..addOval(Rect.fromCircle(center: c, radius: rPx)));
        canvas.drawRect(
          Rect.fromCenter(center: c, width: rPx * 2.2, height: rPx * 1.1),
          Paint()..color = b.color,
        );
        canvas.restore();
      } else {
        canvas.drawCircle(c, rPx, Paint()..color = b.color);
      }

      if (b.number > 0) {
        canvas.drawCircle(c, rPx * 0.44, Paint()..color = Colors.white);
        final tp = TextPainter(
          text: TextSpan(
            text: '${b.number}',
            style: const TextStyle(
              fontSize: 8.5,
              fontWeight: FontWeight.w900,
              color: Color(0xFF212121),
            ),
          ),
          textDirection: TextDirection.ltr,
        )..layout();
        tp.paint(canvas, c - Offset(tp.width / 2, tp.height / 2));
      } else if (ballInHand) {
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
          ..color = Colors.black.withValues(alpha: 0.45)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.1,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _PoolTablePainter oldDelegate) => true;
}
