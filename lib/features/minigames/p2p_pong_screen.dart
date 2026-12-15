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

enum _PongPowerUpType {
  doubleFake, // 2 bolitas (1 real + 1 fake ligeramente más transparente)
  freeze,     // Congela la bolita ~1.25 segundos
  turbo,      // Sube muchísimo la velocidad con estela de fuego
  bigPaddle,  // Paleta gigante temporal para quien tocó último
  curve,      // Trayectoria curva impredecible
}

class _PongOrb {
  final double x;
  final double y;
  final _PongPowerUpType type;

  const _PongOrb({required this.x, required this.y, required this.type});
}

class P2PPongScreen extends ConsumerStatefulWidget {
  final PetModel pet;
  final CoupleModel couple;

  const P2PPongScreen({super.key, required this.pet, required this.couple});

  @override
  ConsumerState<P2PPongScreen> createState() => _P2PPongScreenState();
}

class _P2PPongScreenState extends ConsumerState<P2PPongScreen> {
  static const int _winScore = 7;
  static const double _basePaddleHalfW = 0.13;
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
  int _lastHitter = 1; // 1 = host, 2 = guest

  // Power-ups en cancha y efectos activos
  _PongOrb? _orb;
  int _orbCooldownFrames = 180;
  int _freezeFrames = 0;
  int _turboFrames = 0;
  int _curveFrames = 0;
  int _bigHostFrames = 0;
  int _bigGuestFrames = 0;

  // Bola falsa (power-up Bola Doble)
  bool _hasFakeBall = false;
  double _fakeX = 0.5;
  double _fakeY = 0.5;
  double _fakeVx = 0.0;
  double _fakeVy = 0.0;

  String? _powerBanner;
  int _powerBannerFrames = 0;

  double _hostX = 0.5; // abajo (y = 0.90)
  double _guestX = 0.5; // arriba (y = 0.10)
  double _myLocalX = 0.5;

  int _hostScore = 0;
  int _guestScore = 0;
  int _rally = 0;
  bool _finished = false;

  double get _hostHalfW => _bigHostFrames > 0 ? _basePaddleHalfW * 1.48 : _basePaddleHalfW;
  double get _guestHalfW => _bigGuestFrames > 0 ? _basePaddleHalfW * 1.48 : _basePaddleHalfW;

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
      _clearPowerUps();
      _serve(towardHost: true);
    });
  }

  void _clearPowerUps() {
    _orb = null;
    _orbCooldownFrames = 170;
    _freezeFrames = 0;
    _turboFrames = 0;
    _curveFrames = 0;
    _bigHostFrames = 0;
    _bigGuestFrames = 0;
    _hasFakeBall = false;
    _powerBanner = null;
    _powerBannerFrames = 0;
  }

  void _serve({required bool towardHost}) {
    _ballX = 0.5;
    _ballY = 0.5;
    final dirX = _rng.nextBool() ? 1.0 : -1.0;
    _ballVx = dirX * (0.0065 + _rng.nextDouble() * 0.003);
    _ballVy = towardHost ? 0.0115 : -0.0115;
    _rally = 0;
    _freezeFrames = 0;
    _turboFrames = 0;
    _curveFrames = 0;
    _hasFakeBall = false;
    _fruitKey = _pickFruit();
  }

  void _activatePowerUp(_PongPowerUpType type) {
    ref.read(audioServiceProvider).playMerge();
    _powerBannerFrames = 95;
    switch (type) {
      case _PongPowerUpType.doubleFake:
        _hasFakeBall = true;
        _fakeX = _ballX;
        _fakeY = _ballY;
        // Bola falsa sale en dirección angular distinta para despistar al rival
        _fakeVx = -_ballVx * 1.12 + (_rng.nextBool() ? 0.004 : -0.004);
        _fakeVy = _ballVy * 0.96;
        _powerBanner = '¡Bola Doble!';
        break;
      case _PongPowerUpType.freeze:
        _freezeFrames = 78; // ~1.25 segundos congelada
        _powerBanner = '¡Congelada!';
        break;
      case _PongPowerUpType.turbo:
        _turboFrames = 185;
        final sp = sqrt(_ballVx * _ballVx + _ballVy * _ballVy);
        final targetSp = (sp * 1.58).clamp(0.022, 0.036);
        final scale = sp > 0.0001 ? targetSp / sp : 1.0;
        _ballVx *= scale;
        _ballVy *= scale;
        _powerBanner = '¡Súper Turbo!';
        break;
      case _PongPowerUpType.bigPaddle:
        if (_lastHitter == 1) {
          _bigHostFrames = 360;
        } else {
          _bigGuestFrames = 360;
        }
        _powerBanner = '¡Paleta XL!';
        break;
      case _PongPowerUpType.curve:
        _curveFrames = 240;
        _powerBanner = '¡Bola Curva!';
        break;
    }
  }

  void _onP2PMessage(Map<String, dynamic> msg) {
    final t = msg['t'];
    if (t == 'p' && _room.isHost) {
      final halfW = _guestHalfW;
      _guestX = ((msg['x'] as num?)?.toDouble() ?? 0.5).clamp(halfW + 0.01, 0.99 - halfW);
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
      _freezeFrames = (msg['fz'] as num?)?.toInt() ?? 0;
      _turboFrames = (msg['tb'] as num?)?.toInt() ?? 0;
      _curveFrames = (msg['cv'] as num?)?.toInt() ?? 0;
      _bigHostFrames = (msg['bh'] as num?)?.toInt() ?? 0;
      _bigGuestFrames = (msg['bg'] as num?)?.toInt() ?? 0;
      _hasFakeBall = msg['fk'] == 1;
      if (_hasFakeBall) {
        _fakeX = (msg['fx'] as num?)?.toDouble() ?? _fakeX;
        _fakeY = (msg['fy'] as num?)?.toDouble() ?? _fakeY;
      }
      final orbIdx = (msg['ot'] as num?)?.toInt();
      if (orbIdx != null && orbIdx >= 0 && orbIdx < _PongPowerUpType.values.length) {
        _orb = _PongOrb(
          x: (msg['ox'] as num?)?.toDouble() ?? 0.5,
          y: (msg['oy'] as num?)?.toDouble() ?? 0.5,
          type: _PongPowerUpType.values[orbIdx],
        );
      } else {
        _orb = null;
      }
      final pb = msg['pb'] as String?;
      if (pb != null) {
        _powerBanner = pb;
        _powerBannerFrames = 70;
      }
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

    if (_powerBannerFrames > 0) {
      _powerBannerFrames--;
      if (_powerBannerFrames == 0) _powerBanner = null;
    }

    if (_room.isHost) {
      if (_turboFrames > 0) _turboFrames--;
      if (_curveFrames > 0) _curveFrames--;
      if (_bigHostFrames > 0) _bigHostFrames--;
      if (_bigGuestFrames > 0) _bigGuestFrames--;

      // Spawner de power-ups en zona media de la cancha
      if (_orb == null) {
        _orbCooldownFrames--;
        if (_orbCooldownFrames <= 0) {
          const types = _PongPowerUpType.values;
          _orb = _PongOrb(
            x: 0.22 + _rng.nextDouble() * 0.56,
            y: 0.34 + _rng.nextDouble() * 0.32,
            type: types[_rng.nextInt(types.length)],
          );
          _orbCooldownFrames = 310 + _rng.nextInt(140);
        }
      }

      if (_room.isBotMode) {
        final target = _ballVy < 0 ? _ballX : 0.5;
        final gHalf = _guestHalfW;
        _guestX = (_guestX + (target - _guestX).clamp(-0.0138, 0.0138))
            .clamp(gHalf + 0.01, 0.99 - gHalf);
      }

      bool hitEvent = false;
      bool scored = false;
      String? triggeredPowerName;

      if (_freezeFrames > 0) {
        _freezeFrames--;
      } else {
        if (_curveFrames > 0) {
          _ballVx += sin(_frame * 0.16) * 0.00055;
        }

        _ballX += _ballVx;
        _ballY += _ballVy;
        _ballAngle += _ballVx * 14 + _ballVy * 8;

        if (_ballX < _ballR) {
          _ballX = _ballR;
          _ballVx = _ballVx.abs();
          ref.read(audioServiceProvider).hapticLight();
        } else if (_ballX > 1.0 - _ballR) {
          _ballX = 1.0 - _ballR;
          _ballVx = -_ballVx.abs();
          ref.read(audioServiceProvider).hapticLight();
        }

        // Colisión con orbe de Power-Up
        if (_orb != null) {
          final dx = _ballX - _orb!.x;
          final dy = _ballY - _orb!.y;
          if (dx * dx + dy * dy <= 0.095 * 0.095) {
            final type = _orb!.type;
            _orb = null;
            _activatePowerUp(type);
            triggeredPowerName = _powerBanner;
          }
        }

        // Movimiento de la bola falsa (si está activa)
        if (_hasFakeBall) {
          _fakeX += _fakeVx;
          _fakeY += _fakeVy;
          if (_fakeX < _ballR) {
            _fakeX = _ballR;
            _fakeVx = _fakeVx.abs();
          } else if (_fakeX > 1.0 - _ballR) {
            _fakeX = 1.0 - _ballR;
            _fakeVx = -_fakeVx.abs();
          }
          if (_fakeY < 0.04 || _fakeY > 0.96) {
            _hasFakeBall = false;
          }
        }

        // Rebote paleta Host (abajo y = 0.90)
        final hHalf = _hostHalfW;
        if (_ballVy > 0 &&
            _ballY >= 0.865 &&
            _ballY <= 0.93 &&
            (_ballX - _hostX).abs() <= hHalf + _ballR) {
          final offset = ((_ballX - _hostX) / hHalf).clamp(-1.0, 1.0);
          final maxSp = _turboFrames > 0 ? 0.036 : 0.029;
          final nextSpeed =
              (sqrt(_ballVx * _ballVx + _ballVy * _ballVy) * 1.055).clamp(0.012, maxSp);
          final angle = -pi / 2 + offset * 0.95;
          _ballVx = cos(angle) * nextSpeed;
          _ballVy = sin(angle) * nextSpeed;
          _ballY = 0.86;
          _lastHitter = 1;
          _rally++;
          hitEvent = true;
          ref.read(audioServiceProvider).playTap();
        }

        // Rebote paleta Guest (arriba y = 0.10)
        final gHalf = _guestHalfW;
        if (_ballVy < 0 &&
            _ballY <= 0.135 &&
            _ballY >= 0.07 &&
            (_ballX - _guestX).abs() <= gHalf + _ballR) {
          final offset = ((_ballX - _guestX) / gHalf).clamp(-1.0, 1.0);
          final maxSp = _turboFrames > 0 ? 0.036 : 0.029;
          final nextSpeed =
              (sqrt(_ballVx * _ballVx + _ballVy * _ballVy) * 1.055).clamp(0.012, maxSp);
          final angle = pi / 2 - offset * 0.95;
          _ballVx = cos(angle) * nextSpeed;
          _ballVy = sin(angle) * nextSpeed;
          _ballY = 0.14;
          _lastHitter = 2;
          _rally++;
          hitEvent = true;
          ref.read(audioServiceProvider).playTap();
        }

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
      }

      if (_room.isLiveP2P &&
          (_frame % 2 == 0 || hitEvent || scored || triggeredPowerName != null)) {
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
          'fz': _freezeFrames,
          'tb': _turboFrames,
          'cv': _curveFrames,
          'bh': _bigHostFrames,
          'bg': _bigGuestFrames,
          'fk': _hasFakeBall ? 1 : 0,
          if (_hasFakeBall) 'fx': double.parse(_fakeX.toStringAsFixed(4)),
          if (_hasFakeBall) 'fy': double.parse(_fakeY.toStringAsFixed(4)),
          if (_orb != null) 'ot': _orb!.type.index,
          if (_orb != null) 'ox': double.parse(_orb!.x.toStringAsFixed(3)),
          if (_orb != null) 'oy': double.parse(_orb!.y.toStringAsFixed(3)),
          if (triggeredPowerName != null) 'pb': triggeredPowerName,
          if (hitEvent) 'hit': 1,
        });
      }
    } else {
      if (_freezeFrames <= 0) {
        _ballX = (_ballX + _ballVx * 0.45).clamp(0.03, 0.97);
        _ballY = (_ballY + _ballVy * 0.45).clamp(0.0, 1.0);
        _ballAngle += _ballVx * 10;
      }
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

  Color _orbColor(_PongPowerUpType t) {
    switch (t) {
      case _PongPowerUpType.doubleFake:
        return const Color(0xFFAB47BC);
      case _PongPowerUpType.freeze:
        return const Color(0xFF29B6F6);
      case _PongPowerUpType.turbo:
        return const Color(0xFFFF7043);
      case _PongPowerUpType.bigPaddle:
        return const Color(0xFF66BB6A);
      case _PongPowerUpType.curve:
        return const Color(0xFFFFCA28);
    }
  }

  IconData _orbIcon(_PongPowerUpType t) {
    switch (t) {
      case _PongPowerUpType.doubleFake:
        return Icons.filter_2_rounded;
      case _PongPowerUpType.freeze:
        return Icons.ac_unit_rounded;
      case _PongPowerUpType.turbo:
        return Icons.bolt_rounded;
      case _PongPowerUpType.bigPaddle:
        return Icons.unfold_more_double_rounded;
      case _PongPowerUpType.curve:
        return Icons.waves_rounded;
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
    final myHalfW = mirror ? _guestHalfW : _hostHalfW;
    final rivalHalfW = mirror ? _hostHalfW : _guestHalfW;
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
                            final myPaddleW = myHalfW * 2 * w;
                            final rivalPaddleW = rivalHalfW * 2 * w;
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

                                    // Orbe de Power-Up en cancha
                                    if (_orb != null)
                                      Positioned(
                                        left: (mirror ? 1.0 - _orb!.x : _orb!.x) * w - 21,
                                        top: (mirror ? 1.0 - _orb!.y : _orb!.y) * h - 21,
                                        child: Transform.scale(
                                          scale: 0.94 + sin(_frame * 0.14) * 0.08,
                                          child: Container(
                                            width: 42,
                                            height: 42,
                                            decoration: BoxDecoration(
                                              color: _orbColor(_orb!.type),
                                              shape: BoxShape.circle,
                                              border: Border.all(color: Colors.white, width: 2.5),
                                              boxShadow: [
                                                BoxShadow(
                                                  color: _orbColor(_orb!.type)
                                                      .withValues(alpha: 0.65),
                                                  blurRadius: 12,
                                                  spreadRadius: 2,
                                                ),
                                              ],
                                            ),
                                            child: Icon(
                                              _orbIcon(_orb!.type),
                                              color: Colors.white,
                                              size: 22,
                                            ),
                                          ),
                                        ),
                                      ),

                                    // Banner breve del Power-Up activado
                                    if (_powerBanner != null)
                                      Positioned(
                                        top: h * 0.41,
                                        left: 0,
                                        right: 0,
                                        child: Center(
                                          child: Container(
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 14,
                                              vertical: 5,
                                            ),
                                            decoration: BoxDecoration(
                                              color: Colors.black.withValues(alpha: 0.55),
                                              borderRadius: BorderRadius.circular(14),
                                              border: Border.all(
                                                color: const Color(0xFFFFD54F),
                                                width: 1.6,
                                              ),
                                            ),
                                            child: Text(
                                              _powerBanner!,
                                              style: const TextStyle(
                                                color: Colors.white,
                                                fontSize: 13,
                                                fontWeight: FontWeight.w900,
                                              ),
                                            ),
                                          ),
                                        ),
                                      ),

                                    // Paleta rival arriba
                                    Positioned(
                                      left: rivalX * w - rivalPaddleW / 2,
                                      top: 0.10 * h - 8,
                                      child: Container(
                                        width: rivalPaddleW,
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
                                      left: myX * w - myPaddleW / 2,
                                      top: 0.90 * h - 8,
                                      child: Container(
                                        width: myPaddleW,
                                        height: 16,
                                        decoration: BoxDecoration(
                                          color: const Color(0xFFFFB74D),
                                          borderRadius: BorderRadius.circular(10),
                                          border: Border.all(color: Colors.white, width: 2),
                                        ),
                                      ),
                                    ),

                                    // Pelota FAKE ligeramente más transparente (power-up Bola Doble)
                                    if (_hasFakeBall)
                                      Positioned(
                                        left: (mirror ? 1.0 - _fakeX : _fakeX) * w - ballPx / 2,
                                        top: (mirror ? 1.0 - _fakeY : _fakeY) * h - ballPx / 2,
                                        child: Opacity(
                                          opacity: 0.56,
                                          child: Transform.rotate(
                                            angle: -_ballAngle,
                                            child: Container(
                                              width: ballPx,
                                              height: ballPx,
                                              padding: const EdgeInsets.all(2),
                                              decoration: BoxDecoration(
                                                color: Colors.white,
                                                shape: BoxShape.circle,
                                                border: Border.all(
                                                  color: const Color(0xFFCE93D8),
                                                  width: 1.8,
                                                ),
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
                                      ),

                                    // Pelota REAL con aura visual según Power-Up (hielo, turbo o curva)
                                    Positioned(
                                      left: bx * w - ballPx / 2,
                                      top: by * h - ballPx / 2,
                                      child: Transform.rotate(
                                        angle: _ballAngle,
                                        child: Container(
                                          width: ballPx,
                                          height: ballPx,
                                          padding: const EdgeInsets.all(2),
                                          decoration: BoxDecoration(
                                            color: _freezeFrames > 0
                                                ? const Color(0xFFB3E5FC)
                                                : Colors.white,
                                            shape: BoxShape.circle,
                                            border: _freezeFrames > 0
                                                ? Border.all(
                                                    color: const Color(0xFF29B6F6), width: 2.6)
                                                : (_turboFrames > 0
                                                    ? Border.all(
                                                        color: const Color(0xFFFF7043), width: 2.6)
                                                    : (_curveFrames > 0
                                                        ? Border.all(
                                                            color: const Color(0xFFFFCA28),
                                                            width: 2.2)
                                                        : null)),
                                            boxShadow: [
                                              if (_freezeFrames > 0)
                                                BoxShadow(
                                                  color: const Color(0xFF29B6F6)
                                                      .withValues(alpha: 0.75),
                                                  blurRadius: 12,
                                                  spreadRadius: 2,
                                                )
                                              else if (_turboFrames > 0)
                                                BoxShadow(
                                                  color: const Color(0xFFFF7043)
                                                      .withValues(alpha: 0.8),
                                                  blurRadius: 12,
                                                  spreadRadius: 2,
                                                ),
                                            ],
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
    final halfW = _room.isHost ? _hostHalfW : _guestHalfW;
    final clamped = nx.clamp(halfW + 0.01, 0.99 - halfW);
    _myLocalX = clamped;
    if (_room.isHost) {
      _hostX = clamped;
    } else {
      _guestX = 1.0 - clamped;
    }
  }
}
