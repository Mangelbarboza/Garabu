import 'dart:async';
import 'dart:math';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/services/audio_service.dart';
import '../../core/services/offline_sync_service.dart';
import '../../core/theme/garabu_theme.dart';
import '../canvas/presentation/widgets/eye_widget.dart';
import '../lobby/domain/couple_model.dart';
import '../pet/domain/pet_model.dart';
import 'widgets/garabu_minigame_widgets.dart';
import 'widgets/p2p_game_shell.dart';

class _ChapaDisc {
  final int id;
  final int team; // 0 = balón fruta, 1 = Host (abajo), 2 = Guest (arriba)
  double x;
  double y;
  double vx = 0;
  double vy = 0;
  final double radius;

  _ChapaDisc({
    required this.id,
    required this.team,
    required this.x,
    required this.y,
    required this.radius,
  });
}

class _GoalConfetti {
  double x;
  double y;
  double vx;
  double vy;
  double size;
  final Color color;
  double life = 1.0;

  _GoalConfetti({
    required this.x,
    required this.y,
    required this.vx,
    required this.vy,
    required this.size,
    required this.color,
  });
}

class P2PFutbolChapasScreen extends ConsumerStatefulWidget {
  final PetModel pet;
  final CoupleModel couple;

  const P2PFutbolChapasScreen({super.key, required this.pet, required this.couple});

  @override
  ConsumerState<P2PFutbolChapasScreen> createState() => _P2PFutbolChapasScreenState();
}

class _P2PFutbolChapasScreenState extends ConsumerState<P2PFutbolChapasScreen>
    with SingleTickerProviderStateMixin {
  static const int _winGoals = 3;
  static const double _goalHalfW = 0.21;

  final Random _rng = Random();
  late final Map<String, Uint8List> _fruits;
  late final P2PRoomController _room;

  final List<_ChapaDisc> _discs = [];
  int _turn = 1; // 1 = Host, 2 = Guest
  bool _isSimulating = false;
  int _hostGoals = 0;
  int _guestGoals = 0;
  bool _finished = false;
  String _ballFruit = 'manzana';

  // Regla de pase: si el balón golpeado cae sobre otra chapa del mismo equipo, sigues jugando
  int? _launchedDiscId;
  bool _ballTouchedByShooter = false;
  bool _passReceivedByTeammate = false;
  int _chainedPasses = 0;
  String? _eventToast;
  Timer? _toastTimer;

  // Efecto corto y sutil de luz en tus chapas al empezar tu turno (jamás constante)
  late final AnimationController _turnGlowCtrl;

  // Efecto celebratorio al meter gol (confeti + onda en portería)
  final List<_GoalConfetti> _goalConfetti = [];
  double _goalWaveProgress = 0.0;
  bool _goalCelebrationActive = false;
  int _lastGoalBy = 0;
  Timer? _goalResetTimer;

  // Apuntado tipo resortera
  int? _draggingDiscIndex;
  Offset? _dragCurrentNorm;

  Timer? _loop;
  Timer? _botTimer;

  int get _myId => _room.isHost ? 1 : 2;
  int get _activeTeam => _room.isLocalMode ? _turn : _myId;
  bool get _isMyTurn =>
      _room.isReadyToPlay &&
      !_finished &&
      !_isSimulating &&
      !_goalCelebrationActive &&
      (_room.isLocalMode || _turn == _myId);

  @override
  void initState() {
    super.initState();
    _fruits = decodePetFruits(widget.pet);
    _turnGlowCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 900),
    );
    _placeFormation();
    _room = P2PRoomController(
      ref: ref,
      couple: widget.couple,
      pet: widget.pet,
      gameKey: 'p2p_futbol_chapas',
      onChanged: () {
        if (mounted) setState(() {});
      },
      onMessage: _onP2PMessage,
      onLiveConnected: _resetMatch,
      onStartBot: _resetMatch,
    );
    _room.connect();
    _loop = Timer.periodic(const Duration(milliseconds: 16), (_) => _tickPhysics());
  }

  @override
  void dispose() {
    _loop?.cancel();
    _botTimer?.cancel();
    _toastTimer?.cancel();
    _goalResetTimer?.cancel();
    _turnGlowCtrl.dispose();
    _room.dispose();
    super.dispose();
  }

  void _triggerMyTurnGlow() {
    if ((_room.isLocalMode || _turn == _myId) && !_finished) {
      _turnGlowCtrl.forward(from: 0.0);
    }
  }

  void _showToast(String text) {
    _toastTimer?.cancel();
    _eventToast = text;
    _toastTimer = Timer(const Duration(milliseconds: 1450), () {
      if (mounted) setState(() => _eventToast = null);
    });
  }

  void _placeFormation() {
    _discs
      ..clear()
      ..add(_ChapaDisc(id: 0, team: 0, x: 0.5, y: 0.5, radius: 0.045))
      ..add(_ChapaDisc(id: 1, team: 1, x: 0.50, y: 0.86, radius: 0.072))
      ..add(_ChapaDisc(id: 2, team: 1, x: 0.28, y: 0.68, radius: 0.072))
      ..add(_ChapaDisc(id: 3, team: 1, x: 0.72, y: 0.68, radius: 0.072))
      ..add(_ChapaDisc(id: 4, team: 2, x: 0.50, y: 0.14, radius: 0.072))
      ..add(_ChapaDisc(id: 5, team: 2, x: 0.28, y: 0.32, radius: 0.072))
      ..add(_ChapaDisc(id: 6, team: 2, x: 0.72, y: 0.32, radius: 0.072));
  }

  void _resetMatch() {
    _botTimer?.cancel();
    _goalResetTimer?.cancel();
    _toastTimer?.cancel();
    _room.resetRewardFlag();
    setState(() {
      _hostGoals = 0;
      _guestGoals = 0;
      _turn = 1;
      _isSimulating = false;
      _goalCelebrationActive = false;
      _goalConfetti.clear();
      _goalWaveProgress = 0.0;
      _eventToast = null;
      _chainedPasses = 0;
      _finished = false;
      _draggingDiscIndex = null;
      _dragCurrentNorm = null;
      _ballFruit = kRequiredFruitGameKeys[_rng.nextInt(kRequiredFruitGameKeys.length)];
      _placeFormation();
    });
    _triggerMyTurnGlow();
  }

  void _onP2PMessage(Map<String, dynamic> msg) {
    final t = msg['t'];
    if (t == 'flick') {
      final idx = (msg['i'] as num?)?.toInt() ?? -1;
      final vx = (msg['vx'] as num?)?.toDouble() ?? 0.0;
      final vy = (msg['vy'] as num?)?.toDouble() ?? 0.0;
      if (idx >= 1 && idx < _discs.length && !_isSimulating && !_finished) {
        _launchDisc(idx, vx, vy);
      }
    } else if (t == 'rematch') {
      _resetMatch();
    }
  }

  void _launchDisc(int index, double vx, double vy) {
    ref.read(audioServiceProvider).playWhoosh();
    setState(() {
      _discs[index].vx = vx;
      _discs[index].vy = vy;
      _launchedDiscId = _discs[index].id;
      _ballTouchedByShooter = false;
      _passReceivedByTeammate = false;
      _isSimulating = true;
      _draggingDiscIndex = null;
      _dragCurrentNorm = null;
    });
  }

  void _spawnGoalEffect(int goalBy) {
    _goalConfetti.clear();
    _goalWaveProgress = 0.01;
    _goalCelebrationActive = true;
    _lastGoalBy = goalBy;
    final goalY = goalBy == 1 ? 0.04 : 0.96;
    const palette = [
      Color(0xFFFFD54F),
      Color(0xFFFF7043),
      Color(0xFF4FC3F7),
      Color(0xFFFFFFFF),
      Color(0xFFAED581),
    ];
    for (int i = 0; i < 24; i++) {
      final angle = (goalBy == 1 ? pi * 0.5 : -pi * 0.5) + (_rng.nextDouble() - 0.5) * 2.2;
      final speed = 0.008 + _rng.nextDouble() * 0.022;
      _goalConfetti.add(_GoalConfetti(
        x: 0.5 + (_rng.nextDouble() - 0.5) * 0.30,
        y: goalY,
        vx: cos(angle) * speed,
        vy: sin(angle) * speed,
        size: 5 + _rng.nextDouble() * 5,
        color: palette[i % palette.length],
      ));
    }
  }

  void _tickPhysics() {
    if (!mounted) return;

    // Animar celebración de gol aunque la física de chapas esté pausada
    if (_goalCelebrationActive) {
      _goalWaveProgress = (_goalWaveProgress + 0.042).clamp(0.0, 1.0);
      for (final c in _goalConfetti) {
        c.x += c.vx;
        c.y += c.vy;
        c.vx *= 0.96;
        c.vy *= 0.96;
        c.life -= 0.024;
      }
      _goalConfetti.removeWhere((c) => c.life <= 0);
      setState(() {});
      return;
    }

    if (!_isSimulating || _finished) return;

    bool anyMoving = false;
    int goalBy = 0;

    for (final d in _discs) {
      d.x += d.vx;
      d.y += d.vy;
      d.vx *= 0.968;
      d.vy *= 0.968;
      if (d.vx.abs() < 0.0005 && d.vy.abs() < 0.0005) {
        d.vx = 0;
        d.vy = 0;
      } else {
        anyMoving = true;
      }

      if (d.x - d.radius < 0) {
        d.x = d.radius;
        d.vx = d.vx.abs() * 0.85;
      } else if (d.x + d.radius > 1.0) {
        d.x = 1.0 - d.radius;
        d.vx = -d.vx.abs() * 0.85;
      }

      final inGoalX = (d.x - 0.5).abs() < (_goalHalfW - d.radius * 0.3);

      if (d.y - d.radius < 0) {
        if (d.team == 0 && inGoalX) {
          if (d.y < -0.01) goalBy = 1;
        } else {
          d.y = d.radius;
          d.vy = d.vy.abs() * 0.85;
        }
      } else if (d.y + d.radius > 1.0) {
        if (d.team == 0 && inGoalX) {
          if (d.y > 1.01) goalBy = 2;
        } else {
          d.y = 1.0 - d.radius;
          d.vy = -d.vy.abs() * 0.85;
        }
      }
    }

    // Colisiones elásticas + detección de PASE (el balón toca otra chapa de tu mismo equipo)
    for (int i = 0; i < _discs.length; i++) {
      for (int j = i + 1; j < _discs.length; j++) {
        final a = _discs[i];
        final b = _discs[j];
        final dx = b.x - a.x;
        final dy = b.y - a.y;
        final distSq = dx * dx + dy * dy;
        final minDist = a.radius + b.radius;
        if (distSq < minDist * minDist) {
          final dist = max(sqrt(distSq), 0.0001);
          final nx = dx / dist;
          final ny = dy / dist;
          final overlap = (minDist - dist) * 0.52;
          a.x -= nx * overlap;
          a.y -= ny * overlap;
          b.x += nx * overlap;
          b.y += ny * overlap;

          // Detectar toque del balón para regla de pase
          if (a.team == 0 || b.team == 0) {
            final other = a.team == 0 ? b : a;
            if (other.id == _launchedDiscId) {
              _ballTouchedByShooter = true;
            } else if (other.team == _turn) {
              if (_ballTouchedByShooter) {
                _passReceivedByTeammate = true;
              }
            } else if (other.team != 0) {
              // El rival interceptó el balón -> se corta el pase
              _passReceivedByTeammate = false;
            }
          }

          final rvx = b.vx - a.vx;
          final rvy = b.vy - a.vy;
          final velNormal = rvx * nx + rvy * ny;
          if (velNormal < 0) {
            final massA = a.team == 0 ? 0.55 : 1.0;
            final massB = b.team == 0 ? 0.55 : 1.0;
            const e = 0.90;
            final jImp = -(1 + e) * velNormal / (1 / massA + 1 / massB);
            a.vx -= (jImp * nx) / massA;
            a.vy -= (jImp * ny) / massA;
            b.vx += (jImp * nx) / massB;
            b.vy += (jImp * ny) / massB;
            ref.read(audioServiceProvider).hapticLight();
          }
        }
      }
    }

    if (goalBy != 0) {
      _isSimulating = false;
      _chainedPasses = 0;
      if (goalBy == 1) {
        _hostGoals++;
      } else {
        _guestGoals++;
      }
      if (goalBy == _myId) {
        ref.read(audioServiceProvider).playWhistle();
      } else {
        ref.read(audioServiceProvider).playBomb();
      }
      _spawnGoalEffect(goalBy);

      final matchOver = _hostGoals >= _winGoals || _guestGoals >= _winGoals;
      _goalResetTimer?.cancel();
      _goalResetTimer = Timer(const Duration(milliseconds: 1150), () {
        if (!mounted) return;
        setState(() {
          _goalCelebrationActive = false;
          _goalConfetti.clear();
          if (matchOver) {
            _finished = true;
            final myG = _myId == 1 ? _hostGoals : _guestGoals;
            final rivalG = _myId == 1 ? _guestGoals : _hostGoals;
            _room.claimMatchReward(iWon: myG > rivalG);
          } else {
            _ballFruit = kRequiredFruitGameKeys[_rng.nextInt(kRequiredFruitGameKeys.length)];
            _placeFormation();
            _turn = goalBy == 1 ? 2 : 1;
            _triggerMyTurnGlow();
          }
        });
        if (!matchOver && _room.isBotMode && _turn == 2) {
          _scheduleBotFlick();
        }
      });
      setState(() {});
      return;
    }

    if (!anyMoving) {
      _isSimulating = false;
      if (_passReceivedByTeammate && _chainedPasses < 3) {
        // ¡Pase exitoso a otra chapa compañera! Conserva el turno
        _chainedPasses++;
        ref.read(audioServiceProvider).playCombo();
        _showToast(_turn == _myId ? '¡PASE! Sigues tú' : '¡Pase de ${_room.rivalName}!');
        _triggerMyTurnGlow();
      } else {
        _chainedPasses = 0;
        _turn = _turn == 1 ? 2 : 1;
        _triggerMyTurnGlow();
      }
      if (_room.isBotMode && _turn == 2) _scheduleBotFlick();
    }

    setState(() {});
  }

  void _scheduleBotFlick() {
    _botTimer?.cancel();
    _botTimer = Timer(const Duration(milliseconds: 620), () {
      if (!mounted ||
          !_room.isBotMode ||
          _finished ||
          _isSimulating ||
          _goalCelebrationActive ||
          _turn != 2) {
        return;
      }
      final ball = _discs.first;
      int bestIdx = 4;
      double bestDist = 999;
      for (int i = 4; i <= 6; i++) {
        final d = sqrt(pow(_discs[i].x - ball.x, 2) + pow(_discs[i].y - ball.y, 2));
        if (d < bestDist) {
          bestDist = d;
          bestIdx = i;
        }
      }
      final shooter = _discs[bestIdx];
      final dx = ball.x - shooter.x + (_rng.nextDouble() - 0.5) * 0.04;
      final dy = ball.y - shooter.y + 0.03;
      final len = max(sqrt(dx * dx + dy * dy), 0.001);
      const power = 0.034;
      _launchDisc(bestIdx, (dx / len) * power, (dy / len) * power);
    });
  }

  @override
  Widget build(BuildContext context) {
    final mirror = !_room.isHost;
    final myGoals = mirror ? _guestGoals : _hostGoals;
    final rivalGoals = mirror ? _hostGoals : _guestGoals;
    final iWon = myGoals > rivalGoals;

    return Scaffold(
      backgroundColor: GarabuTheme.background,
      body: SafeArea(
        child: Stack(
          children: [
            Column(
              children: [
                P2PTopBar(
                  room: _room,
                  onClose: () => Navigator.of(context).pop(),
                  myScore: myGoals,
                  rivalScore: rivalGoals,
                ),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 5),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.94),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(
                      color: _eventToast != null
                          ? const Color(0xFFFF8F00)
                          : (_isMyTurn ? const Color(0xFF43A047) : GarabuTheme.warmSand),
                      width: 1.5,
                    ),
                  ),
                  child: Text(
                    _eventToast ??
                        (_isSimulating
                            ? 'En juego...'
                            : (_room.isLocalMode
                                ? 'Turno de ${_turn == 1 ? _room.myName : _room.rivalName}'
                                : (_isMyTurn
                                    ? 'Arrastra una chapa para tirar'
                                    : 'Turno de ${_room.rivalName}'))),
                    style: const TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.bold,
                      color: GarabuTheme.deepEspresso,
                    ),
                  ),
                ),
                Expanded(
                  child: Center(
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(14, 8, 14, 14),
                      child: AspectRatio(
                        aspectRatio: 0.64,
                        child: LayoutBuilder(
                          builder: (context, c) {
                            final w = c.maxWidth;
                            final h = c.maxHeight;

                            Offset toDisp(double x, double y) =>
                                Offset((mirror ? 1.0 - x : x) * w, (mirror ? 1.0 - y : y) * h);
                            Offset fromDisp(Offset p) =>
                                Offset(mirror ? 1.0 - (p.dx / w) : p.dx / w, mirror ? 1.0 - (p.dy / h) : p.dy / h);

                            return GestureDetector(
                              behavior: HitTestBehavior.opaque,
                              onPanStart: (d) {
                                if (!_isMyTurn) return;
                                final p = fromDisp(d.localPosition);
                                int? hitIdx;
                                double best = 0.13;
                                for (int i = 1; i < _discs.length; i++) {
                                  if (_discs[i].team != _activeTeam) continue;
                                  final dist = sqrt(pow(_discs[i].x - p.dx, 2) + pow(_discs[i].y - p.dy, 2));
                                  if (dist < best) {
                                    best = dist;
                                    hitIdx = i;
                                  }
                                }
                                if (hitIdx != null) {
                                  setState(() {
                                    _draggingDiscIndex = hitIdx;
                                    _dragCurrentNorm = p;
                                  });
                                }
                              },
                              onPanUpdate: (d) {
                                if (_draggingDiscIndex == null) return;
                                setState(() => _dragCurrentNorm = fromDisp(d.localPosition));
                              },
                              onPanEnd: (_) {
                                final idx = _draggingDiscIndex;
                                final cur = _dragCurrentNorm;
                                if (idx == null || cur == null) return;
                                final disc = _discs[idx];
                                final pullX = disc.x - cur.dx;
                                final pullY = disc.y - cur.dy;
                                final len = sqrt(pullX * pullX + pullY * pullY);
                                if (len < 0.025) {
                                  setState(() {
                                    _draggingDiscIndex = null;
                                    _dragCurrentNorm = null;
                                  });
                                  return;
                                }
                                final clamped = min(len, 0.24);
                                final power = (clamped / 0.24) * 0.042;
                                final vx = (pullX / len) * power;
                                final vy = (pullY / len) * power;
                                _room.send({
                                  't': 'flick',
                                  'i': idx,
                                  'vx': double.parse(vx.toStringAsFixed(5)),
                                  'vy': double.parse(vy.toStringAsFixed(5)),
                                });
                                _launchDisc(idx, vx, vy);
                              },
                              child: Container(
                                decoration: BoxDecoration(
                                  color: const Color(0xFF81C784),
                                  borderRadius: BorderRadius.circular(24),
                                  border: Border.all(color: GarabuTheme.deepEspresso, width: 3),
                                ),
                                clipBehavior: Clip.antiAlias,
                                child: Stack(
                                  children: [
                                    Positioned.fill(
                                      child: CustomPaint(painter: _SoccerPitchPainter()),
                                    ),

                                    // Flecha de disparo al arrastrar
                                    if (_draggingDiscIndex != null && _dragCurrentNorm != null)
                                      Positioned.fill(
                                        child: CustomPaint(
                                          painter: _SlingshotArrowPainter(
                                            origin: toDisp(
                                              _discs[_draggingDiscIndex!].x,
                                              _discs[_draggingDiscIndex!].y,
                                            ),
                                            dragPos: toDisp(
                                              _dragCurrentNorm!.dx,
                                              _dragCurrentNorm!.dy,
                                            ),
                                          ),
                                        ),
                                      ),

                                    // Chapas de ambos equipos + balón fruta (con brillito sutil y breve al inicio de tu turno)
                                    AnimatedBuilder(
                                      animation: _turnGlowCtrl,
                                      builder: (_, __) {
                                        final pulse = _turnGlowCtrl.isAnimating
                                            ? sin(_turnGlowCtrl.value * pi)
                                            : 0.0;
                                        return Stack(
                                          children: [
                                            for (int i = 0; i < _discs.length; i++)
                                              Positioned(
                                                left: toDisp(_discs[i].x, _discs[i].y).dx -
                                                    _discs[i].radius * w,
                                                top: toDisp(_discs[i].x, _discs[i].y).dy -
                                                    _discs[i].radius * w,
                                                child: _buildDiscWidget(
                                                  _discs[i],
                                                  _discs[i].radius * 2 * w,
                                                  turnGlowAlpha: (_discs[i].team == _activeTeam)
                                                      ? pulse
                                                      : 0.0,
                                                ),
                                              ),
                                          ],
                                        );
                                      },
                                    ),

                                    // Efecto de ¡GOL! (onda en portería + confeti + letrero animado)
                                    if (_goalCelebrationActive) ...[
                                      Positioned.fill(
                                        child: IgnorePointer(
                                          child: CustomPaint(
                                            painter: _GoalCelebrationPainter(
                                              confetti: _goalConfetti,
                                              waveProgress: _goalWaveProgress,
                                              goalAtTop: mirror ? _lastGoalBy == 2 : _lastGoalBy == 1,
                                            ),
                                          ),
                                        ),
                                      ),
                                      Center(
                                        child: IgnorePointer(
                                          child: TweenAnimationBuilder<double>(
                                            tween: Tween(begin: 0.6, end: 1.05),
                                            duration: const Duration(milliseconds: 340),
                                            curve: Curves.elasticOut,
                                            builder: (_, sc, child) =>
                                                Transform.scale(scale: sc, child: child),
                                            child: Container(
                                              padding: const EdgeInsets.symmetric(
                                                horizontal: 24,
                                                vertical: 10,
                                              ),
                                              decoration: BoxDecoration(
                                                color: _lastGoalBy == _myId
                                                    ? const Color(0xFFFFD54F)
                                                    : const Color(0xFFD81B60),
                                                borderRadius: BorderRadius.circular(24),
                                                border: Border.all(color: Colors.white, width: 3),
                                                boxShadow: [
                                                  BoxShadow(
                                                    color: Colors.black.withValues(alpha: 0.28),
                                                    blurRadius: 14,
                                                  ),
                                                ],
                                              ),
                                              child: Text(
                                                '¡GOL!',
                                                style: TextStyle(
                                                  fontSize: 30,
                                                  fontWeight: FontWeight.w900,
                                                  letterSpacing: 1.5,
                                                  color: _lastGoalBy == _myId
                                                      ? GarabuTheme.deepEspresso
                                                      : Colors.white,
                                                ),
                                              ),
                                            ),
                                          ),
                                        ),
                                      ),
                                    ],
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
            if (_finished)
              P2PResultOverlay(
                title: iWon ? '¡Goleada!' : '¡Ganó ${_room.rivalName}!',
                scoreLine: '$myGoals — $rivalGoals',
                iWon: iWon,
                onRematch: () {
                  _room.send({'t': 'rematch'});
                  _resetMatch();
                },
                onExit: () => Navigator.of(context).pop(),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildDiscWidget(_ChapaDisc disc, double diameter, {double turnGlowAlpha = 0.0}) {
    if (disc.team == 0) {
      return Container(
        width: diameter,
        height: diameter,
        padding: const EdgeInsets.all(2),
        decoration: BoxDecoration(
          color: Colors.white,
          shape: BoxShape.circle,
          border: Border.all(color: GarabuTheme.deepEspresso, width: 2),
        ),
        child: GarabuFruitSprite(
          fruitKey: _ballFruit,
          decodedFruits: _fruits,
          pet: widget.pet,
          size: diameter - 4,
        ),
      );
    }

    final isMine = disc.team == _myId;
    final ringColor = isMine ? GarabuTheme.primaryBrown : const Color(0xFFD81B60);
    return Container(
      width: diameter,
      height: diameter,
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: Colors.white,
        shape: BoxShape.circle,
        border: Border.all(
          color: turnGlowAlpha > 0.05
              ? Color.lerp(ringColor, const Color(0xFFFFEE58), turnGlowAlpha * 0.75)!
              : ringColor,
          width: 3,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.18),
            blurRadius: 5,
            offset: const Offset(0, 2),
          ),
          if (turnGlowAlpha > 0.02)
            BoxShadow(
              color: const Color(0xFFFFF59D).withValues(alpha: 0.65 * turnGlowAlpha),
              blurRadius: 12 * turnGlowAlpha,
              spreadRadius: 3.5 * turnGlowAlpha,
            ),
        ],
      ),
      child: ClipOval(
        child: GarabuPetAvatar(
          pet: widget.pet,
          size: diameter - 6,
          emotion: PetEmotion.happy,
          eyesOpen: true,
        ),
      ),
    );
  }
}

class _GoalCelebrationPainter extends CustomPainter {
  final List<_GoalConfetti> confetti;
  final double waveProgress;
  final bool goalAtTop;

  const _GoalCelebrationPainter({
    required this.confetti,
    required this.waveProgress,
    required this.goalAtTop,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;

    // Onda expansiva desde la portería donde cayó el gol
    final origin = Offset(w * 0.5, goalAtTop ? 8 : h - 8);
    final waveAlpha = (1.0 - waveProgress).clamp(0.0, 1.0);
    if (waveAlpha > 0.02) {
      canvas.drawCircle(
        origin,
        24 + waveProgress * w * 0.62,
        Paint()
          ..color = const Color(0xFFFFF59D).withValues(alpha: 0.65 * waveAlpha)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 6 * waveAlpha,
      );
    }

    for (final c in confetti) {
      final a = c.life.clamp(0.0, 1.0);
      canvas.drawCircle(
        Offset(c.x * w, c.y * h),
        c.size * 0.5,
        Paint()..color = c.color.withValues(alpha: a),
      );
    }
  }

  @override
  bool shouldRepaint(covariant _GoalCelebrationPainter oldDelegate) => true;
}

class _SoccerPitchPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;

    const stripes = 8;
    final sh = h / stripes;
    for (int i = 0; i < stripes; i++) {
      if (i.isOdd) {
        canvas.drawRect(
          Rect.fromLTWH(0, i * sh, w, sh),
          Paint()..color = const Color(0xFF66BB6A).withValues(alpha: 0.45),
        );
      }
    }

    final line = Paint()
      ..color = Colors.white.withValues(alpha: 0.78)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.2;
    canvas.drawLine(Offset(0, h / 2), Offset(w, h / 2), line);
    canvas.drawCircle(Offset(w / 2, h / 2), w * 0.16, line);

    final gw = _P2PFutbolChapasScreenState._goalHalfW * 2 * w;
    final gl = (w - gw) / 2;
    canvas.drawRect(Rect.fromLTWH(gl, 0, gw, 7), Paint()..color = const Color(0xFFD81B60));
    canvas.drawRect(Rect.fromLTWH(gl, h - 7, gw, 7), Paint()..color = GarabuTheme.primaryBrown);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class _SlingshotArrowPainter extends CustomPainter {
  final Offset origin;
  final Offset dragPos;

  _SlingshotArrowPainter({required this.origin, required this.dragPos});

  @override
  void paint(Canvas canvas, Size size) {
    final delta = origin - dragPos;
    final len = min(delta.distance, 110.0);
    if (len < 6) return;
    final dir = delta / delta.distance;
    final tip = origin + dir * len;

    final p = Paint()
      ..color = const Color(0xFFFFD54F)
      ..strokeWidth = 4.0
      ..strokeCap = StrokeCap.round;
    canvas.drawLine(origin, tip, p);
    canvas.drawCircle(tip, 6, Paint()..color = const Color(0xFFFF8F00));
  }

  @override
  bool shouldRepaint(covariant _SlingshotArrowPainter oldDelegate) =>
      oldDelegate.origin != origin || oldDelegate.dragPos != dragPos;
}
