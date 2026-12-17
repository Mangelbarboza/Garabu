import 'dart:async';
import 'dart:math';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/services/audio_service.dart';
import '../../core/services/offline_sync_service.dart';
import '../../core/theme/garabu_theme.dart';
import '../../core/widgets/notebook_background.dart';
import '../lobby/domain/couple_model.dart';
import '../pet/domain/pet_model.dart';
import 'widgets/garabu_minigame_widgets.dart';
import 'widgets/p2p_game_shell.dart';

class _DartHit {
  final double dx; // -1..1 relativo al centro de la diana
  final double dy;
  final bool isMine;
  final String fruitKey;
  final int points;

  const _DartHit({
    required this.dx,
    required this.dy,
    required this.isMine,
    required this.fruitKey,
    required this.points,
  });
}

class P2PTiroBlancoScreen extends ConsumerStatefulWidget {
  final PetModel pet;
  final CoupleModel couple;

  const P2PTiroBlancoScreen({super.key, required this.pet, required this.couple});

  @override
  ConsumerState<P2PTiroBlancoScreen> createState() => _P2PTiroBlancoScreenState();
}

class _P2PTiroBlancoScreenState extends ConsumerState<P2PTiroBlancoScreen> {
  static const int _totalDarts = 5;

  final Random _rng = Random();
  late final Map<String, Uint8List> _fruits;
  late final P2PRoomController _room;

  Timer? _loop;
  double _phase = 0.0;
  double _aimX = 0.0; // -1..1 oscilando
  double _aimY = 0.0;

  int _myDartsUsed = 0;
  int _rivalDartsUsed = 0;
  int _myScore = 0;
  int _rivalScore = 0;
  bool _finished = false;
  final List<_DartHit> _hits = [];
  Timer? _botTimer;

  @override
  void initState() {
    super.initState();
    _fruits = decodePetFruits(widget.pet);
    _room = P2PRoomController(
      ref: ref,
      couple: widget.couple,
      pet: widget.pet,
      gameKey: 'p2p_tiro_blanco',
      onChanged: () {
        if (mounted) setState(() {});
      },
      onMessage: _onP2PMessage,
      onLiveConnected: _resetMatch,
      onStartBot: _resetMatch,
    );
    _room.connect();
    _loop = Timer.periodic(const Duration(milliseconds: 16), (_) => _tick());
  }

  @override
  void dispose() {
    _loop?.cancel();
    _botTimer?.cancel();
    _room.dispose();
    super.dispose();
  }

  void _resetMatch() {
    _botTimer?.cancel();
    _room.resetRewardFlag();
    setState(() {
      _myDartsUsed = 0;
      _rivalDartsUsed = 0;
      _myScore = 0;
      _rivalScore = 0;
      _finished = false;
      _hits.clear();
    });
  }

  void _tick() {
    if (!mounted || !_room.isReadyToPlay || _finished) return;
    final speed = 1.0 + (_myDartsUsed * 0.25);
    _phase += 0.036 * speed;
    // Trayectoria en figura de 8 (Lissajous) para retar la precisión
    _aimX = sin(_phase * 1.15) * 0.88;
    _aimY = sin(_phase * 1.85) * 0.82;
    setState(() {});
  }

  int _scoreForDist(double dist) {
    if (dist <= 0.18) return 100;
    if (dist <= 0.42) return 70;
    if (dist <= 0.68) return 40;
    if (dist <= 0.94) return 20;
    return 0;
  }

  void _onP2PMessage(Map<String, dynamic> msg) {
    final t = msg['t'];
    if (t == 'dart') {
      final dx = (msg['x'] as num?)?.toDouble() ?? 0.0;
      final dy = (msg['y'] as num?)?.toDouble() ?? 0.0;
      final pts = (msg['p'] as num?)?.toInt() ?? 0;
      final fk = (msg['f'] as String?) ?? 'uva';
      setState(() {
        _rivalDartsUsed++;
        _rivalScore += pts;
        _hits.add(_DartHit(dx: dx, dy: dy, isMine: false, fruitKey: fk, points: pts));
      });
      ref.read(audioServiceProvider).playWhoosh();
      _checkFinish();
    } else if (t == 'rematch') {
      _resetMatch();
    }
  }

  void _shoot() {
    if (!_room.isReadyToPlay || _finished) return;
    final bool isPlayer1Turn =
        !_room.isLocalMode || _myDartsUsed <= _rivalDartsUsed;
    if (isPlayer1Turn && _myDartsUsed >= _totalDarts) return;
    if (!isPlayer1Turn && _rivalDartsUsed >= _totalDarts) return;

    final dx = _aimX;
    final dy = _aimY;
    final dist = sqrt(dx * dx + dy * dy);
    final pts = _scoreForDist(dist);
    final dartIdx = isPlayer1Turn ? _myDartsUsed : _rivalDartsUsed;
    final fk = kRequiredFruitGameKeys[dartIdx % kRequiredFruitGameKeys.length];

    if (pts >= 70) {
      ref.read(audioServiceProvider).playCombo();
    } else {
      ref.read(audioServiceProvider).playPop();
    }

    setState(() {
      if (isPlayer1Turn) {
        _myDartsUsed++;
        _myScore += pts;
        _hits.add(_DartHit(dx: dx, dy: dy, isMine: true, fruitKey: fk, points: pts));
      } else {
        _rivalDartsUsed++;
        _rivalScore += pts;
        _hits.add(_DartHit(dx: dx, dy: dy, isMine: false, fruitKey: fk, points: pts));
      }
    });

    if (_room.isBotMode) {
      _scheduleBotShot();
    } else if (!_room.isLocalMode) {
      _room.send({'t': 'dart', 'x': dx, 'y': dy, 'p': pts, 'f': fk});
    }
    _checkFinish();
  }

  void _scheduleBotShot() {
    if (_rivalDartsUsed >= _totalDarts) return;
    _botTimer?.cancel();
    _botTimer = Timer(const Duration(milliseconds: 450), () {
      if (!mounted || !_room.isBotMode || _finished || _rivalDartsUsed >= _totalDarts) return;
      final dx = (_rng.nextDouble() - 0.5) * 1.1;
      final dy = (_rng.nextDouble() - 0.5) * 1.1;
      final pts = _scoreForDist(sqrt(dx * dx + dy * dy));
      setState(() {
        _rivalDartsUsed++;
        _rivalScore += pts;
        _hits.add(_DartHit(dx: dx, dy: dy, isMine: false, fruitKey: 'uva', points: pts));
      });
      _checkFinish();
    });
  }

  void _checkFinish() {
    if (_myDartsUsed >= _totalDarts && _rivalDartsUsed >= _totalDarts && !_finished) {
      setState(() => _finished = true);
      final iWon = _myScore > _rivalScore;
      final isDraw = _myScore == _rivalScore;
      if (iWon) ref.read(audioServiceProvider).playWin();
      _room.claimMatchReward(iWon: iWon, isDraw: isDraw);
    }
  }

  @override
  Widget build(BuildContext context) {
    final iWon = _myScore > _rivalScore;
    final isDraw = _myScore == _rivalScore;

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
                    myScore: _myScore,
                    rivalScore: _rivalScore,
                  ),
                  if (_room.isLocalMode && !_finished)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 4),
                      child: Text(
                        _myDartsUsed <= _rivalDartsUsed
                            ? 'Turno de ${_room.myName}'
                            : 'Turno de ${_room.rivalName}',
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w800,
                          color: _myDartsUsed <= _rivalDartsUsed
                              ? GarabuTheme.primaryBrown
                              : const Color(0xFFD81B60),
                        ),
                      ),
                    ),
                  // Indicador de dardos restantes
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: List.generate(
                      _totalDarts,
                      (i) => Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 4),
                        child: Icon(
                          Icons.gps_fixed_rounded,
                          size: 18,
                          color: i < (_totalDarts - _myDartsUsed)
                              ? GarabuTheme.primaryBrown
                              : GarabuTheme.warmSand.withValues(alpha: 0.45),
                        ),
                      ),
                    ),
                  ),
                  Expanded(
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTapDown: (_) => _shoot(),
                      child: Center(
                        child: Padding(
                          padding: const EdgeInsets.all(22),
                          child: AspectRatio(
                            aspectRatio: 1,
                            child: LayoutBuilder(
                              builder: (context, c) {
                                final s = c.maxWidth;
                                final r = s / 2;
                                return Stack(
                                  clipBehavior: Clip.none,
                                  children: [
                                    // Diana concéntrica estilo boceto
                                    Positioned.fill(
                                      child: CustomPaint(painter: _TargetBoardPainter()),
                                    ),

                                    // Frutas-dardo clavadas en la diana (tuyas y de tu pareja)
                                    for (final hit in _hits)
                                      Positioned(
                                        left: r + hit.dx * (r * 0.92) - 16,
                                        top: r + hit.dy * (r * 0.92) - 16,
                                        child: Container(
                                          width: 32,
                                          height: 32,
                                          padding: const EdgeInsets.all(3),
                                          decoration: BoxDecoration(
                                            color: Colors.white,
                                            shape: BoxShape.circle,
                                            border: Border.all(
                                              color: hit.isMine
                                                  ? GarabuTheme.primaryBrown
                                                  : const Color(0xFFD81B60),
                                              width: 2.2,
                                            ),
                                          ),
                                          child: GarabuFruitSprite(
                                            fruitKey: hit.fruitKey,
                                            decodedFruits: _fruits,
                                            pet: widget.pet,
                                            size: 24,
                                          ),
                                        ),
                                      ),

                                    // Mira oscilante para disparar al tocar
                                    if (_myDartsUsed < _totalDarts && !_finished)
                                      Positioned(
                                        left: r + _aimX * (r * 0.92) - 20,
                                        top: r + _aimY * (r * 0.92) - 20,
                                        child: Container(
                                          width: 40,
                                          height: 40,
                                          decoration: BoxDecoration(
                                            shape: BoxShape.circle,
                                            border: Border.all(
                                              color: GarabuTheme.deepEspresso,
                                              width: 2.5,
                                            ),
                                          ),
                                          child: const Center(
                                            child: Icon(
                                              Icons.add_rounded,
                                              size: 22,
                                              color: Color(0xFFE53935),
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
                  ),
                  const SizedBox(height: 16),
                ],
              ),
              if (!_room.isReadyToPlay) P2PWaitingOverlay(room: _room),
              if (_finished)
                P2PResultOverlay(
                  title: isDraw
                      ? '¡Empate de Puntería!'
                      : (iWon ? '¡Ojo de Halcón!' : '¡Ganó ${_room.rivalName}!'),
                  scoreLine: '$_myScore — $_rivalScore',
                  iWon: iWon,
                  isDraw: isDraw,
                  onRematch: () {
                    _room.send({'t': 'rematch'});
                    _resetMatch();
                  },
                  onExit: () => Navigator.of(context).pop(),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _TargetBoardPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final c = Offset(size.width / 2, size.height / 2);
    final r = size.width * 0.46;
    final rings = [
      (1.0, const Color(0xFFFFF8E1)),
      (0.72, const Color(0xFF90CAF9)),
      (0.45, const Color(0xFFEF5350)),
      (0.20, const Color(0xFFFFCA28)),
    ];
    final ink = Paint()
      ..color = GarabuTheme.deepEspresso
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.0;

    for (final (factor, color) in rings) {
      canvas.drawCircle(c, r * factor, Paint()..color = color);
      canvas.drawCircle(c, r * factor, ink);
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
