import 'dart:async';
import 'dart:math';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/services/audio_service.dart';
import '../../core/services/offline_sync_service.dart';
import '../../core/theme/garabu_theme.dart';
import '../lobby/domain/couple_model.dart';
import '../pet/domain/pet_model.dart';
import 'widgets/garabu_minigame_widgets.dart';
import 'widgets/p2p_game_shell.dart';

class P2PPongScreen extends ConsumerStatefulWidget {
  final PetModel pet;
  final CoupleModel couple;

  const P2PPongScreen({super.key, required this.pet, required this.couple});

  @override
  ConsumerState<P2PPongScreen> createState() => _P2PPongScreenState();
}

class _P2PPongScreenState extends ConsumerState<P2PPongScreen> {
  static const int _winScore = 7;
  static const double _paddleHalfW = 0.13;
  static const double _ballR = 0.036;

  final Random _rng = Random();
  late final Map<String, Uint8List> _fruits;
  late final P2PRoomController _room;

  Timer? _loop;
  int _frame = 0;

  double _ballX = 0.5;
  double _ballY = 0.5;
  double _ballVx = 0.008;
  double _ballVy = 0.011;
  double _ballAngle = 0.0;
  String _fruitKey = 'naranja';

  double _hostX = 0.5; // abajo (y = 0.90)
  double _guestX = 0.5; // arriba (y = 0.10)
  double _myLocalX = 0.5;

  int _hostScore = 0;
  int _guestScore = 0;
  int _rally = 0;
  bool _finished = false;

  @override
  void initState() {
    super.initState();
    _fruits = decodePetFruits(widget.pet);
    _room = P2PRoomController(
      ref: ref,
      couple: widget.couple,
      pet: widget.pet,
      gameKey: 'p2p_pong',
      onChanged: () {
        if (mounted) setState(() {});
      },
      onMessage: _onP2PMessage,
      onLiveConnected: _resetMatch,
      onStartBot: _resetMatch,
    );
    _room.connect();
    _loop = Timer.periodic(const Duration(milliseconds: 16), (_) => _onTick());
  }

  @override
  void dispose() {
    _loop?.cancel();
    _room.dispose();
    super.dispose();
  }

  String _pickFruit() => kRequiredFruitGameKeys[_rng.nextInt(kRequiredFruitGameKeys.length)];

  void _resetMatch() {
    _room.resetRewardFlag();
    setState(() {
      _hostScore = 0;
      _guestScore = 0;
      _hostX = 0.5;
      _guestX = 0.5;
      _myLocalX = 0.5;
      _finished = false;
      _serve(towardHost: true);
    });
  }

  void _serve({required bool towardHost}) {
    _ballX = 0.5;
    _ballY = 0.5;
    final dirX = _rng.nextBool() ? 1.0 : -1.0;
    _ballVx = dirX * (0.0065 + _rng.nextDouble() * 0.003);
    _ballVy = towardHost ? 0.0115 : -0.0115;
    _rally = 0;
    _fruitKey = _pickFruit();
  }

  void _onP2PMessage(Map<String, dynamic> msg) {
    final t = msg['t'];
    if (t == 'p' && _room.isHost) {
      _guestX = ((msg['x'] as num?)?.toDouble() ?? 0.5).clamp(0.14, 0.86);
    } else if (t == 's' && !_room.isHost) {
      final prevS1 = _hostScore;
      final prevS2 = _guestScore;
      _ballX = (msg['bx'] as num?)?.toDouble() ?? _ballX;
      _ballY = (msg['by'] as num?)?.toDouble() ?? _ballY;
      _ballVx = (msg['vx'] as num?)?.toDouble() ?? _ballVx;
      _ballVy = (msg['vy'] as num?)?.toDouble() ?? _ballVy;
      _hostX = (msg['hx'] as num?)?.toDouble() ?? _hostX;
      _hostScore = (msg['s1'] as num?)?.toInt() ?? _hostScore;
      _guestScore = (msg['s2'] as num?)?.toInt() ?? _guestScore;
      _rally = (msg['rl'] as num?)?.toInt() ?? _rally;
      _fruitKey = (msg['f'] as String?) ?? _fruitKey;
      if (msg['hit'] == 1) ref.read(audioServiceProvider).playTap();
      if (_hostScore != prevS1 || _guestScore != prevS2) {
        if (_guestScore > prevS2) {
          ref.read(audioServiceProvider).playCoin();
        } else {
          ref.read(audioServiceProvider).playBomb();
        }
        _checkWin();
      }
      if (mounted) setState(() {});
    } else if (t == 'r') {
      _resetMatch();
    }
  }

  void _onTick() {
    if (!mounted || !_room.isReadyToPlay || _finished) return;
    _frame++;

    if (_room.isHost) {
      if (_room.isBotMode) {
        final target = _ballVy < 0 ? _ballX : 0.5;
        _guestX = (_guestX + (target - _guestX).clamp(-0.0135, 0.0135)).clamp(0.14, 0.86);
      }

      _ballX += _ballVx;
      _ballY += _ballVy;
      _ballAngle += _ballVx * 14 + _ballVy * 8;

      bool hitEvent = false;
      if (_ballX < _ballR) {
        _ballX = _ballR;
        _ballVx = _ballVx.abs();
        ref.read(audioServiceProvider).hapticLight();
      } else if (_ballX > 1.0 - _ballR) {
        _ballX = 1.0 - _ballR;
        _ballVx = -_ballVx.abs();
        ref.read(audioServiceProvider).hapticLight();
      }

      // Rebote paleta Host (abajo y = 0.90)
      if (_ballVy > 0 && _ballY >= 0.865 && _ballY <= 0.93 && (_ballX - _hostX).abs() <= _paddleHalfW + _ballR) {
        final offset = ((_ballX - _hostX) / _paddleHalfW).clamp(-1.0, 1.0);
        final nextSpeed = (sqrt(_ballVx * _ballVx + _ballVy * _ballVy) * 1.055).clamp(0.012, 0.029);
        final angle = -pi / 2 + offset * 0.95;
        _ballVx = cos(angle) * nextSpeed;
        _ballVy = sin(angle) * nextSpeed;
        _ballY = 0.86;
        _rally++;
        hitEvent = true;
        ref.read(audioServiceProvider).playTap();
      }

      // Rebote paleta Guest (arriba y = 0.10)
      if (_ballVy < 0 && _ballY <= 0.135 && _ballY >= 0.07 && (_ballX - _guestX).abs() <= _paddleHalfW + _ballR) {
        final offset = ((_ballX - _guestX) / _paddleHalfW).clamp(-1.0, 1.0);
        final nextSpeed = (sqrt(_ballVx * _ballVx + _ballVy * _ballVy) * 1.055).clamp(0.012, 0.029);
        final angle = pi / 2 - offset * 0.95;
        _ballVx = cos(angle) * nextSpeed;
        _ballVy = sin(angle) * nextSpeed;
        _ballY = 0.14;
        _rally++;
        hitEvent = true;
        ref.read(audioServiceProvider).playTap();
      }

      bool scored = false;
      if (_ballY < -0.02) {
        _hostScore++;
        scored = true;
        ref.read(audioServiceProvider).playCoin();
        _serve(towardHost: false);
        _checkWin();
      } else if (_ballY > 1.02) {
        _guestScore++;
        scored = true;
        ref.read(audioServiceProvider).playBomb();
        _serve(towardHost: true);
        _checkWin();
      }

      if (_room.isLiveP2P && (_frame % 2 == 0 || hitEvent || scored)) {
        _room.send({
          't': 's',
          'bx': double.parse(_ballX.toStringAsFixed(4)),
          'by': double.parse(_ballY.toStringAsFixed(4)),
          'vx': double.parse(_ballVx.toStringAsFixed(4)),
          'vy': double.parse(_ballVy.toStringAsFixed(4)),
          'hx': double.parse(_hostX.toStringAsFixed(4)),
          's1': _hostScore,
          's2': _guestScore,
          'rl': _rally,
          'f': _fruitKey,
          if (hitEvent) 'hit': 1,
        });
      }
    } else {
      _ballX = (_ballX + _ballVx * 0.45).clamp(0.03, 0.97);
      _ballY = (_ballY + _ballVy * 0.45).clamp(0.0, 1.0);
      _ballAngle += _ballVx * 10;
      if (_frame % 2 == 0) {
        _room.send({'t': 'p', 'x': double.parse((1.0 - _myLocalX).toStringAsFixed(4))});
      }
    }

    setState(() {});
  }

  void _checkWin() {
    if (_hostScore >= _winScore || _guestScore >= _winScore) {
      _finished = true;
      final myS = _room.isHost ? _hostScore : _guestScore;
      final rivalS = _room.isHost ? _guestScore : _hostScore;
      final iWon = myS > rivalS;
      if (iWon) ref.read(audioServiceProvider).playWin();
      _room.claimMatchReward(iWon: iWon);
    }
  }

  @override
  Widget build(BuildContext context) {
    final mirror = !_room.isHost;
    final myScore = mirror ? _guestScore : _hostScore;
    final rivalScore = mirror ? _hostScore : _guestScore;
    final bx = mirror ? 1.0 - _ballX : _ballX;
    final by = mirror ? 1.0 - _ballY : _ballY;
    final myX = mirror ? 1.0 - _guestX : _hostX;
    final rivalX = mirror ? 1.0 - _hostX : _guestX;
    final iWon = myScore > rivalScore;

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
                  myScore: myScore,
                  rivalScore: rivalScore,
                ),
                Expanded(
                  child: Center(
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(14, 4, 14, 14),
                      child: AspectRatio(
                        aspectRatio: 0.64,
                        child: LayoutBuilder(
                          builder: (context, c) {
                            final w = c.maxWidth;
                            final h = c.maxHeight;
                            final paddleW = _paddleHalfW * 2 * w;
                            final ballPx = _ballR * 2 * w;

                            return Listener(
                              behavior: HitTestBehavior.opaque,
                              onPointerDown: (e) => _movePaddle(e.localPosition.dx / w),
                              onPointerMove: (e) => _movePaddle(e.localPosition.dx / w),
                              child: Container(
                                decoration: BoxDecoration(
                                  color: const Color(0xFF1F2A38),
                                  borderRadius: BorderRadius.circular(26),
                                  border: Border.all(color: GarabuTheme.deepEspresso, width: 3),
                                ),
                                clipBehavior: Clip.antiAlias,
                                child: Stack(
                                  children: [
                                    // Red central punteada
                                    Positioned(
                                      top: h / 2 - 1,
                                      left: 16,
                                      right: 16,
                                      child: Row(
                                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                        children: List.generate(
                                          14,
                                          (_) => Container(
                                            width: 10,
                                            height: 2,
                                            color: Colors.white.withValues(alpha: 0.28),
                                          ),
                                        ),
                                      ),
                                    ),
                                    if (_rally >= 3)
                                      Center(
                                        child: Text(
                                          'x$_rally',
                                          style: TextStyle(
                                            fontSize: 44,
                                            fontWeight: FontWeight.w900,
                                            color: Colors.white.withValues(alpha: 0.12),
                                          ),
                                        ),
                                      ),
                                    // Paleta rival arriba
                                    Positioned(
                                      left: rivalX * w - paddleW / 2,
                                      top: 0.10 * h - 8,
                                      child: Container(
                                        width: paddleW,
                                        height: 16,
                                        decoration: BoxDecoration(
                                          color: const Color(0xFFF06292),
                                          borderRadius: BorderRadius.circular(10),
                                          border: Border.all(color: Colors.white, width: 2),
                                        ),
                                      ),
                                    ),
                                    // Paleta propia abajo
                                    Positioned(
                                      left: myX * w - paddleW / 2,
                                      top: 0.90 * h - 8,
                                      child: Container(
                                        width: paddleW,
                                        height: 16,
                                        decoration: BoxDecoration(
                                          color: const Color(0xFFFFB74D),
                                          borderRadius: BorderRadius.circular(10),
                                          border: Border.all(color: Colors.white, width: 2),
                                        ),
                                      ),
                                    ),
                                    // Pelota fruta girando
                                    Positioned(
                                      left: bx * w - ballPx / 2,
                                      top: by * h - ballPx / 2,
                                      child: Transform.rotate(
                                        angle: _ballAngle,
                                        child: Container(
                                          width: ballPx,
                                          height: ballPx,
                                          padding: const EdgeInsets.all(2),
                                          decoration: const BoxDecoration(
                                            color: Colors.white,
                                            shape: BoxShape.circle,
                                          ),
                                          child: GarabuFruitSprite(
                                            fruitKey: _fruitKey,
                                            decodedFruits: _fruits,
                                            pet: widget.pet,
                                            size: ballPx - 4,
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
            if (_finished)
              P2PResultOverlay(
                title: iWon ? '¡Ganaste Ping-Pong!' : '¡Ganó ${_room.rivalName}!',
                scoreLine: '$myScore — $rivalScore',
                iWon: iWon,
                onRematch: () {
                  _room.send({'t': 'r'});
                  _resetMatch();
                },
                onExit: () => Navigator.of(context).pop(),
              ),
          ],
        ),
      ),
    );
  }

  void _movePaddle(double nx) {
    if (_finished || !_room.isReadyToPlay) return;
    final clamped = nx.clamp(0.14, 0.86);
    _myLocalX = clamped;
    if (_room.isHost) {
      _hostX = clamped;
    } else {
      _guestX = 1.0 - clamped;
    }
  }
}
