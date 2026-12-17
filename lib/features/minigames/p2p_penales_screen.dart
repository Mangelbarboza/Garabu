import 'dart:async';
import 'dart:math';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/l10n/app_strings.dart';
import '../../core/services/audio_service.dart';
import '../../core/services/offline_sync_service.dart';
import '../../core/theme/garabu_theme.dart';
import '../canvas/presentation/widgets/eye_widget.dart';
import '../lobby/domain/couple_model.dart';
import '../pet/domain/pet_model.dart';
import 'widgets/garabu_minigame_widgets.dart';
import 'widgets/p2p_game_shell.dart';

class P2PPenalesScreen extends ConsumerStatefulWidget {
  final PetModel pet;
  final CoupleModel couple;

  const P2PPenalesScreen({super.key, required this.pet, required this.couple});

  @override
  ConsumerState<P2PPenalesScreen> createState() => _P2PPenalesScreenState();
}

class _P2PPenalesScreenState extends ConsumerState<P2PPenalesScreen>
    with SingleTickerProviderStateMixin {
  // 5 zonas de la portería: 0=izq-arriba, 1=centro, 2=der-arriba, 3=izq-abajo, 4=der-abajo
  static const List<Offset> _zoneTargets = [
    Offset(0.20, 0.28),
    Offset(0.50, 0.34),
    Offset(0.80, 0.28),
    Offset(0.20, 0.74),
    Offset(0.80, 0.74),
  ];

  final Random _rng = Random();
  late final Map<String, Uint8List> _fruits;
  late final P2PRoomController _room;
  late final AnimationController _cloudCtrl;

  int _round = 1; // 1..6 (3 tiros cada uno, + muerte súbita si empatan)
  int _hostGoals = 0;
  int _guestGoals = 0;
  int? _myChoice;
  int? _rivalChoice;
  bool _revealing = false;
  bool? _lastWasGoal;
  String _ballFruit = 'manzana';
  bool _finished = false;
  Timer? _nextRoundTimer;

  // Rondas 1..3: Host patea sus 3 tiros seguidos. Rondas 4..6: Guest patea sus 3 tiros seguidos.
  // Si empatan tras 6 tiros, muerte súbita alternada en parejas (7=Host, 8=Guest, ...).
  int get _shooterId {
    if (_round <= 3) return 1;
    if (_round <= 6) return 2;
    return _round.isOdd ? 1 : 2;
  }

  int get _shotNumberInTurn {
    if (_round <= 3) return _round;
    if (_round <= 6) return _round - 3;
    return ((_round - 7) ~/ 2) + 1;
  }

  int get _myId => _room.isHost ? 1 : 2;
  bool get _amShooter => _shooterId == _myId;

  void _updatePenalesTensionMusic() {
    final s = ref.read(appStringsProvider);
    if (_round >= 6 || (_round == 5 && (_hostGoals - _guestGoals).abs() <= 1)) {
      _room.setChaosLevel(
        2,
        label: _round > 6
            ? s.tr('¡Muerte Súbita!', 'Sudden Death!')
            : s.tr('¡Tiro Decisivo!', 'Decisive Shot!'),
      );
    } else if (_round >= 4) {
      _room.setChaosLevel(1, label: s.tr('¡Cambio de Turno!', 'Switch Sides!'));
    }
  }

  @override
  void initState() {
    super.initState();
    _fruits = decodePetFruits(widget.pet);
    _cloudCtrl = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 26),
    )..repeat();
    _room = P2PRoomController(
      ref: ref,
      couple: widget.couple,
      pet: widget.pet,
      gameKey: 'p2p_penales',
      onChanged: () {
        if (mounted) setState(() {});
      },
      onMessage: _onP2PMessage,
      onLiveConnected: _resetMatch,
      onStartBot: _resetMatch,
    );
    _room.connect();
  }

  @override
  void dispose() {
    _nextRoundTimer?.cancel();
    _cloudCtrl.dispose();
    _room.dispose();
    super.dispose();
  }

  void _resetMatch() {
    _nextRoundTimer?.cancel();
    _room.resetRewardFlag();
    _room.resetMusic();
    setState(() {
      _round = 1;
      _hostGoals = 0;
      _guestGoals = 0;
      _myChoice = null;
      _rivalChoice = null;
      _revealing = false;
      _lastWasGoal = null;
      _ballFruit = kRequiredFruitGameKeys[_rng.nextInt(kRequiredFruitGameKeys.length)];
      _finished = false;
    });
  }

  void _onP2PMessage(Map<String, dynamic> msg) {
    final t = msg['t'];
    if (t == 'pick') {
      final zone = (msg['z'] as num?)?.toInt();
      if (zone != null) {
        setState(() => _rivalChoice = zone);
        _tryResolveRound();
      }
    } else if (t == 'rematch') {
      _resetMatch();
    }
  }

  void _pickZone(int zone) {
    if (!_room.isReadyToPlay || _finished || _revealing) return;
    if (_room.isLocalMode) {
      ref.read(audioServiceProvider).playWhoosh();
      if (_myChoice == null) {
        setState(() => _myChoice = zone);
      } else if (_rivalChoice == null) {
        setState(() => _rivalChoice = zone);
        _tryResolveRound();
      }
      return;
    }
    if (_myChoice != null) return;
    ref.read(audioServiceProvider).playWhoosh();
    setState(() => _myChoice = zone);

    if (_room.isBotMode) {
      _rivalChoice = _rng.nextInt(_zoneTargets.length);
      _tryResolveRound();
    } else {
      _room.send({'t': 'pick', 'z': zone});
      _tryResolveRound();
    }
  }

  void _tryResolveRound() {
    if (_myChoice == null || _rivalChoice == null || _revealing) return;
    final shooterZone = _amShooter ? _myChoice! : _rivalChoice!;
    final keeperZone = _amShooter ? _rivalChoice! : _myChoice!;
    final isGoal = shooterZone != keeperZone;

    setState(() {
      _revealing = true;
      _lastWasGoal = isGoal;
      if (isGoal) {
        if (_shooterId == 1) {
          _hostGoals++;
        } else {
          _guestGoals++;
        }
      }
    });

    if ((isGoal && _amShooter) || (!isGoal && !_amShooter)) {
      ref.read(audioServiceProvider).playWhistle();
    } else {
      ref.read(audioServiceProvider).playBomb();
    }

    _nextRoundTimer?.cancel();
    _nextRoundTimer = Timer(const Duration(milliseconds: 1450), () {
      if (!mounted) return;
      final remainingForGuest = _round >= 4 && _round <= 6 ? (6 - _round) : 0;
      final guestCannotCatchUp = _round >= 4 && _round <= 6 && (_guestGoals + remainingForGuest) < _hostGoals;
      final guestAlreadyWon = _round >= 4 && _round <= 6 && _guestGoals > _hostGoals;
      final finishedAfterSix = _round >= 6 && _round.isEven && _hostGoals != _guestGoals;

      if (guestCannotCatchUp || guestAlreadyWon || finishedAfterSix) {
        setState(() => _finished = true);
        final myG = _room.isHost ? _hostGoals : _guestGoals;
        final rivalG = _room.isHost ? _guestGoals : _hostGoals;
        final iWon = myG > rivalG;
        if (iWon) ref.read(audioServiceProvider).playWin();
        _room.claimMatchReward(iWon: iWon);
      } else {
        setState(() {
          _round++;
          _myChoice = null;
          _rivalChoice = null;
          _revealing = false;
          _lastWasGoal = null;
          _ballFruit = kRequiredFruitGameKeys[_rng.nextInt(kRequiredFruitGameKeys.length)];
        });
        _updatePenalesTensionMusic();
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final myGoals = _room.isHost ? _hostGoals : _guestGoals;
    final rivalGoals = _room.isHost ? _guestGoals : _hostGoals;
    final iWon = myGoals > rivalGoals;

    final shooterZone = _revealing ? (_amShooter ? _myChoice : _rivalChoice) : null;
    final keeperZone = _revealing ? (_amShooter ? _rivalChoice : _myChoice) : null;
    final keeperTarget = keeperZone != null ? _zoneTargets[keeperZone] : const Offset(0.5, 0.64);
    final ballTarget = shooterZone != null ? _zoneTargets[shooterZone] : const Offset(0.5, 1.38);

    return Scaffold(
      backgroundColor: const Color(0xFF81D4FA),
      body: Stack(
        children: [
          // Fondo completo de estadio: cielo degradado, nubes moviéndose, tribuna/arbusto y cancha de pasto
          Positioned.fill(
            child: AnimatedBuilder(
              animation: _cloudCtrl,
              builder: (_, __) => CustomPaint(
                painter: _PenaltyStadiumPainter(cloudT: _cloudCtrl.value),
              ),
            ),
          ),

          SafeArea(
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
                    // Rol actual compacto
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.94),
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(
                          color: _revealing
                              ? (_lastWasGoal == true
                                  ? const Color(0xFFFFA000)
                                  : const Color(0xFF0288D1))
                              : (_amShooter ? const Color(0xFF43A047) : const Color(0xFF0288D1)),
                          width: 1.8,
                        ),
                      ),
                      child: Text(
                        _revealing
                            ? (_lastWasGoal == true ? '¡GOLAZO!' : '¡ATAJADÓN!')
                            : (_room.isLocalMode
                                ? (_myChoice == null
                                    ? '${_room.myName}: ${_amShooter ? 'elige dónde patear' : 'elige dónde atajar'}'
                                    : '${_room.rivalName}: ${_amShooter ? 'elige dónde atajar' : 'elige dónde patear'}')
                                : (_myChoice != null
                                    ? 'Esperando a ${_room.rivalName}...'
                                    : (_round > 6
                                        ? (_amShooter
                                            ? 'Muerte Súbita · ¡Patea!'
                                            : 'Muerte Súbita · ¡Ataja!')
                                        : (_amShooter
                                            ? 'Tiro $_shotNumberInTurn/3 · ¡Patea!'
                                            : 'Tiro $_shotNumberInTurn/3 · ¡Ataja!')))),
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w900,
                          color: GarabuTheme.deepEspresso,
                        ),
                      ),
                    ),

                    // Portería sobre la línea de meta + punto penal abajo
                    Expanded(
                      child: Center(
                        child: Padding(
                          padding: const EdgeInsets.fromLTRB(20, 12, 20, 62),
                          child: AspectRatio(
                            aspectRatio: 1.28,
                            child: LayoutBuilder(
                              builder: (context, c) {
                                final w = c.maxWidth;
                                final h = c.maxHeight;
                                return Stack(
                                  clipBehavior: Clip.none,
                                  children: [
                                    // Red tejida y marco de portería estilo garabato
                                    Positioned.fill(
                                      child: CustomPaint(
                                        painter: _GoalNetPainter(
                                          shake: _revealing && _lastWasGoal == true,
                                        ),
                                      ),
                                    ),

                                    // 5 dianas para elegir dónde tirar o lanzarse
                                    for (int i = 0; i < _zoneTargets.length; i++)
                                      Positioned(
                                        left: _zoneTargets[i].dx * w - 28,
                                        top: _zoneTargets[i].dy * h - 28,
                                        child: GestureDetector(
                                          onTap: () => _pickZone(i),
                                          child: AnimatedContainer(
                                            duration: const Duration(milliseconds: 160),
                                            width: 56,
                                            height: 56,
                                            decoration: BoxDecoration(
                                              color: _myChoice == i
                                                  ? (_amShooter
                                                      ? const Color(0xFF43A047)
                                                          .withValues(alpha: 0.30)
                                                      : const Color(0xFF0288D1)
                                                          .withValues(alpha: 0.30))
                                                  : Colors.white.withValues(alpha: 0.80),
                                              shape: BoxShape.circle,
                                              border: Border.all(
                                                color: _myChoice == i
                                                    ? (_amShooter
                                                        ? const Color(0xFF2E7D32)
                                                        : const Color(0xFF0277BD))
                                                    : GarabuTheme.deepEspresso
                                                        .withValues(alpha: 0.35),
                                                width: _myChoice == i ? 3 : 1.8,
                                              ),
                                            ),
                                            child: Icon(
                                              _amShooter
                                                  ? Icons.gps_fixed_rounded
                                                  : Icons.pan_tool_rounded,
                                              size: 24,
                                              color: _myChoice == i
                                                  ? GarabuTheme.deepEspresso
                                                  : GarabuTheme.primaryBrown
                                                      .withValues(alpha: 0.72),
                                            ),
                                          ),
                                        ),
                                      ),

                                    // Portero Garabu lanzándose al punto elegido
                                    AnimatedPositioned(
                                      duration: const Duration(milliseconds: 340),
                                      curve: Curves.easeOutBack,
                                      left: keeperTarget.dx * w - 42,
                                      top: keeperTarget.dy * h - 42,
                                      child: IgnorePointer(
                                        child: GarabuPetAvatar(
                                          pet: widget.pet,
                                          size: 84,
                                          emotion: _revealing && _lastWasGoal == false
                                              ? PetEmotion.happy
                                              : PetEmotion.neutral,
                                          mouthOpen: _revealing,
                                        ),
                                      ),
                                    ),

                                    // Sombra del balón sobre el césped en el punto penal
                                    if (!_revealing)
                                      Positioned(
                                        left: w * 0.5 - 18,
                                        top: h * 1.38 + 18,
                                        child: Container(
                                          width: 36,
                                          height: 10,
                                          decoration: BoxDecoration(
                                            color: Colors.black.withValues(alpha: 0.22),
                                            borderRadius: BorderRadius.circular(10),
                                          ),
                                        ),
                                      ),

                                    // Balón (fruta dibujada) saliendo desde el punto penal hacia la portería
                                    AnimatedPositioned(
                                      duration: const Duration(milliseconds: 360),
                                      curve: Curves.easeOutCubic,
                                      left: ballTarget.dx * w - (_revealing ? 21 : 26),
                                      top: ballTarget.dy * h - (_revealing ? 21 : 26),
                                      child: IgnorePointer(
                                        child: AnimatedContainer(
                                          duration: const Duration(milliseconds: 360),
                                          width: _revealing ? 42 : 52,
                                          height: _revealing ? 42 : 52,
                                          padding: const EdgeInsets.all(4),
                                          decoration: BoxDecoration(
                                            color: Colors.white,
                                            shape: BoxShape.circle,
                                            border: Border.all(
                                              color: GarabuTheme.deepEspresso,
                                              width: 2.2,
                                            ),
                                            boxShadow: [
                                              BoxShadow(
                                                color: Colors.black.withValues(alpha: 0.20),
                                                blurRadius: 8,
                                              ),
                                            ],
                                          ),
                                          child: GarabuFruitSprite(
                                            fruitKey: _ballFruit,
                                            decodedFruits: _fruits,
                                            pet: widget.pet,
                                            size: _revealing ? 32 : 42,
                                          ),
                                        ),
                                      ),
                                    ),
                                  ],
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
                    title: iWon ? '¡Campeón de Penales!' : '¡Ganó ${_room.rivalName}!',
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
        ],
      ),
    );
  }
}

class _PenaltyStadiumPainter extends CustomPainter {
  final double cloudT;

  const _PenaltyStadiumPainter({required this.cloudT});

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final horizonY = h * 0.48;

    // 1. Cielo degradado luminoso
    canvas.drawRect(
      Rect.fromLTWH(0, 0, w, horizonY + 12),
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFF64B5F6), Color(0xFFB3E5FC), Color(0xFFE1F5FE)],
        ).createShader(Rect.fromLTWH(0, 0, w, horizonY + 12)),
    );

    // 2. Sol garabato
    final sunPos = Offset(w * 0.84, h * 0.14);
    canvas.drawCircle(sunPos, 34, Paint()..color = const Color(0xFFFFF59D).withValues(alpha: 0.4));
    canvas.drawCircle(sunPos, 22, Paint()..color = const Color(0xFFFFD54F));

    // 3. Nubes reales moviéndose suavemente en el cielo
    final cloudFill = Paint()..color = Colors.white.withValues(alpha: 0.88);
    final cloudStroke = Paint()
      ..color = GarabuTheme.deepEspresso.withValues(alpha: 0.14)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.4;

    final cloudSpecs = [
      (baseX: 0.10, y: h * 0.13, r: 24.0, speed: 1.0),
      (baseX: 0.52, y: h * 0.21, r: 29.0, speed: 1.0),
      (baseX: 0.88, y: h * 0.17, r: 21.0, speed: 1.0),
    ];
    final span = w + 160.0;
    for (final c in cloudSpecs) {
      final cx = ((c.baseX * span + cloudT * span * c.speed) % span) - 80.0;
      _drawCloud(canvas, Offset(cx, c.y), c.r, cloudFill, cloudStroke);
    }

    // 4. Colinas/arbustos suaves al fondo del estadio
    final bushPath = Path()..moveTo(0, horizonY + 10);
    for (double x = 0; x <= w + 30; x += 32) {
      bushPath.quadraticBezierTo(
        x + 16,
        horizonY - 22 - (sin(x * 0.05) * 6),
        x + 32,
        horizonY + 4,
      );
    }
    bushPath
      ..lineTo(w, horizonY + 24)
      ..lineTo(0, horizonY + 24)
      ..close();
    canvas.drawPath(bushPath, Paint()..color = const Color(0xFF4CAF50).withValues(alpha: 0.65));

    // 5. Césped de la cancha en franjas con perspectiva
    canvas.drawRect(
      Rect.fromLTWH(0, horizonY, w, h - horizonY),
      Paint()..color = const Color(0xFF66BB6A),
    );
    const stripes = 7;
    final fieldH = h - horizonY;
    final stripeH = fieldH / stripes;
    for (int i = 0; i < stripes; i++) {
      if (i.isOdd) {
        canvas.drawRect(
          Rect.fromLTWH(0, horizonY + i * stripeH, w, stripeH),
          Paint()..color = const Color(0xFF57AE5B),
        );
      }
    }

    // 6. Líneas blancas de cancha, área grande, semicírculo y punto penal
    final linePaint = Paint()
      ..color = Colors.white.withValues(alpha: 0.88)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3.0
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    // Línea de meta horizontal
    canvas.drawLine(Offset(0, horizonY + fieldH * 0.18), Offset(w, horizonY + fieldH * 0.18), linePaint);

    // Área grande en perspectiva (trapecio)
    final boxTopY = horizonY + fieldH * 0.18;
    final boxBotY = horizonY + fieldH * 0.64;
    final boxPath = Path()
      ..moveTo(w * 0.14, boxTopY)
      ..lineTo(w * 0.04, boxBotY)
      ..lineTo(w * 0.96, boxBotY)
      ..lineTo(w * 0.86, boxTopY);
    canvas.drawPath(boxPath, linePaint);

    // Media luna del área
    canvas.drawArc(
      Rect.fromCenter(center: Offset(w * 0.5, boxBotY), width: w * 0.42, height: fieldH * 0.16),
      0,
      pi,
      false,
      linePaint,
    );

    // Punto penal blanco
    canvas.drawCircle(
      Offset(w * 0.5, horizonY + fieldH * 0.49),
      5.5,
      Paint()..color = Colors.white,
    );
  }

  void _drawCloud(Canvas canvas, Offset c, double r, Paint fill, Paint stroke) {
    final p = Path()
      ..moveTo(c.dx - r * 1.1, c.dy + r * 0.35)
      ..cubicTo(c.dx - r * 1.4, c.dy + r * 0.35, c.dx - r * 1.3, c.dy - r * 0.25, c.dx - r * 0.72, c.dy - r * 0.25)
      ..cubicTo(c.dx - r * 0.55, c.dy - r * 0.85, c.dx + r * 0.25, c.dy - r * 0.90, c.dx + r * 0.48, c.dy - r * 0.32)
      ..cubicTo(c.dx + r * 1.15, c.dy - r * 0.42, c.dx + r * 1.42, c.dy + r * 0.35, c.dx + r * 0.92, c.dy + r * 0.35)
      ..close();
    canvas.drawPath(p, fill);
    canvas.drawPath(p, stroke);
  }

  @override
  bool shouldRepaint(covariant _PenaltyStadiumPainter oldDelegate) =>
      oldDelegate.cloudT != cloudT;
}

class _GoalNetPainter extends CustomPainter {
  final bool shake;

  const _GoalNetPainter({this.shake = false});

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;

    // Interior semitransparente de la red
    final inner = RRect.fromRectAndCorners(
      Rect.fromLTWH(4, 4, w - 8, h - 4),
      topLeft: const Radius.circular(14),
      topRight: const Radius.circular(14),
    );
    canvas.drawRRect(inner, Paint()..color = Colors.white.withValues(alpha: 0.42));

    // Malla de red estilo boceto
    final netPaint = Paint()
      ..color = GarabuTheme.deepEspresso.withValues(alpha: 0.18)
      ..strokeWidth = 1.3;
    const step = 18.0;
    final wobble = shake ? 4.0 : 0.0;
    for (double x = 14; x < w - 10; x += step) {
      canvas.drawLine(Offset(x, 6), Offset(x + wobble, h - 2), netPaint);
    }
    for (double y = 16; y < h - 4; y += step) {
      canvas.drawLine(Offset(6, y), Offset(w - 6, y + wobble * 0.5), netPaint);
    }

    // Postes blancos gruesos con borde tinta garabato
    final framePath = Path()
      ..moveTo(4, h)
      ..lineTo(4, 14)
      ..quadraticBezierTo(4, 4, 14, 4)
      ..lineTo(w - 14, 4)
      ..quadraticBezierTo(w - 4, 4, w - 4, 14)
      ..lineTo(w - 4, h);

    canvas.drawPath(
      framePath,
      Paint()
        ..color = Colors.white
        ..style = PaintingStyle.stroke
        ..strokeWidth = 9.0
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );
    canvas.drawPath(
      framePath,
      Paint()
        ..color = GarabuTheme.deepEspresso
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.6
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );
  }

  @override
  bool shouldRepaint(covariant _GoalNetPainter oldDelegate) => oldDelegate.shake != shake;
}
