import 'dart:async';
import 'dart:math';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/services/audio_service.dart';
import '../../core/services/offline_sync_service.dart';
import '../../core/theme/garabu_theme.dart';
import '../../core/widgets/notebook_background.dart';
import '../canvas/presentation/widgets/eye_widget.dart';
import '../lobby/domain/couple_model.dart';
import '../pet/domain/pet_model.dart';
import 'widgets/garabu_minigame_widgets.dart';
import 'widgets/p2p_game_shell.dart';

enum _DuelPhase { waiting, fakeBomb, goFruit, roundResult }

class P2PDueloReflejosScreen extends ConsumerStatefulWidget {
  final PetModel pet;
  final CoupleModel couple;

  const P2PDueloReflejosScreen({super.key, required this.pet, required this.couple});

  @override
  ConsumerState<P2PDueloReflejosScreen> createState() => _P2PDueloReflejosScreenState();
}

class _P2PDueloReflejosScreenState extends ConsumerState<P2PDueloReflejosScreen> {
  static const int _winRounds = 3; // Mejor de 5

  final Random _rng = Random();
  late final Map<String, Uint8List> _fruits;
  late final P2PRoomController _room;

  _DuelPhase _phase = _DuelPhase.waiting;
  String _fruitKey = 'manzana';
  int _hostScore = 0;
  int _guestScore = 0;
  bool _finished = false;
  String _resultLabel = '';
  DateTime? _goShownAt;

  Timer? _roundTimer;
  Timer? _botReactTimer;

  int get _myId => _room.isHost ? 1 : 2;

  @override
  void initState() {
    super.initState();
    _fruits = decodePetFruits(widget.pet);
    _room = P2PRoomController(
      ref: ref,
      couple: widget.couple,
      pet: widget.pet,
      gameKey: 'p2p_duelo_reflejos',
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
    _roundTimer?.cancel();
    _botReactTimer?.cancel();
    _room.dispose();
    super.dispose();
  }

  void _resetMatch() {
    _roundTimer?.cancel();
    _botReactTimer?.cancel();
    _room.resetRewardFlag();
    setState(() {
      _hostScore = 0;
      _guestScore = 0;
      _finished = false;
      _resultLabel = '';
      _phase = _DuelPhase.waiting;
    });
    if (_room.isHost) {
      _scheduleRoundAsHost();
    }
  }

  void _scheduleRoundAsHost() {
    _roundTimer?.cancel();
    _botReactTimer?.cancel();
    if (_finished) return;

    final hasFake = _rng.nextDouble() < 0.35;
    final waitMs = 1300 + _rng.nextInt(1900);
    final fruit = kRequiredFruitGameKeys[_rng.nextInt(kRequiredFruitGameKeys.length)];

    setState(() {
      _phase = _DuelPhase.waiting;
      _fruitKey = fruit;
      _resultLabel = '';
    });
    _room.send({'t': 'wait', 'f': fruit});

    _roundTimer = Timer(Duration(milliseconds: waitMs), () {
      if (!mounted || _finished) return;
      if (hasFake) {
        setState(() => _phase = _DuelPhase.fakeBomb);
        _room.send({'t': 'fake'});
        ref.read(audioServiceProvider).hapticLight();
        _roundTimer = Timer(const Duration(milliseconds: 950), () {
          if (!mounted || _finished || _phase != _DuelPhase.fakeBomb) return;
          _triggerGoAsHost(fruit);
        });
      } else {
        _triggerGoAsHost(fruit);
      }
    });
  }

  void _triggerGoAsHost(String fruit) {
    setState(() {
      _phase = _DuelPhase.goFruit;
      _fruitKey = fruit;
      _goShownAt = DateTime.now();
    });
    _room.send({'t': 'go', 'f': fruit});
    ref.read(audioServiceProvider).playWhistle();

    if (_room.isBotMode) {
      final botMs = 260 + _rng.nextInt(260);
      _botReactTimer?.cancel();
      _botReactTimer = Timer(Duration(milliseconds: botMs), () {
        if (!mounted || _phase != _DuelPhase.goFruit) return;
        _resolveRoundAsHost(winner: 2, label: '${_room.rivalName} (${botMs}ms)');
      });
    }
  }

  void _resolveRoundAsHost({required int winner, required String label}) {
    if (_phase == _DuelPhase.roundResult || _finished) return;
    _roundTimer?.cancel();
    _botReactTimer?.cancel();

    setState(() {
      _phase = _DuelPhase.roundResult;
      _resultLabel = label;
      if (winner == 1) {
        _hostScore++;
      } else {
        _guestScore++;
      }
    });

    if (winner == 1) {
      ref.read(audioServiceProvider).playCoin();
    } else {
      ref.read(audioServiceProvider).playBomb();
    }

    _room.send({
      't': 'res',
      'w': winner,
      's1': _hostScore,
      's2': _guestScore,
      'lbl': label,
    });

    _roundTimer = Timer(const Duration(milliseconds: 1450), () {
      if (!mounted) return;
      if (_hostScore >= _winRounds || _guestScore >= _winRounds) {
        setState(() => _finished = true);
        final iWon = _hostScore > _guestScore;
        if (iWon) ref.read(audioServiceProvider).playWin();
        _room.claimMatchReward(iWon: iWon);
      } else {
        _scheduleRoundAsHost();
      }
    });
  }

  void _onP2PMessage(Map<String, dynamic> msg) {
    final t = msg['t'];
    if (t == 'wait' && !_room.isHost) {
      setState(() {
        _phase = _DuelPhase.waiting;
        _fruitKey = (msg['f'] as String?) ?? 'manzana';
        _resultLabel = '';
      });
    } else if (t == 'fake' && !_room.isHost) {
      setState(() => _phase = _DuelPhase.fakeBomb);
      ref.read(audioServiceProvider).hapticLight();
    } else if (t == 'go' && !_room.isHost) {
      setState(() {
        _phase = _DuelPhase.goFruit;
        _fruitKey = (msg['f'] as String?) ?? _fruitKey;
        _goShownAt = DateTime.now();
      });
      ref.read(audioServiceProvider).playTap();
    } else if (t == 'tap' && _room.isHost) {
      final wasEarly = msg['early'] == 1;
      final ms = (msg['ms'] as num?)?.toInt() ?? 0;
      if (wasEarly || _phase == _DuelPhase.waiting || _phase == _DuelPhase.fakeBomb) {
        _resolveRoundAsHost(winner: 1, label: '¡${_room.rivalName} se adelantó!');
      } else if (_phase == _DuelPhase.goFruit) {
        _resolveRoundAsHost(winner: 2, label: '${_room.rivalName} (${ms}ms)');
      }
    } else if (t == 'res' && !_room.isHost) {
      final w = (msg['w'] as num?)?.toInt() ?? 1;
      setState(() {
        _phase = _DuelPhase.roundResult;
        _hostScore = (msg['s1'] as num?)?.toInt() ?? _hostScore;
        _guestScore = (msg['s2'] as num?)?.toInt() ?? _guestScore;
        _resultLabel = (msg['lbl'] as String?) ?? '';
      });
      if (w == 2) {
        ref.read(audioServiceProvider).playCoin();
      } else {
        ref.read(audioServiceProvider).playBomb();
      }
      if (_hostScore >= _winRounds || _guestScore >= _winRounds) {
        _roundTimer?.cancel();
        _roundTimer = Timer(const Duration(milliseconds: 1100), () {
          if (!mounted) return;
          setState(() => _finished = true);
          final iWon = _guestScore > _hostScore;
          if (iWon) ref.read(audioServiceProvider).playWin();
          _room.claimMatchReward(iWon: iWon);
        });
      }
    } else if (t == 'rematch') {
      _resetMatch();
    }
  }

  void _onLocalPlayerTap(int player) {
    if (!_room.isReadyToPlay || _finished || _phase == _DuelPhase.roundResult) return;
    if (_phase == _DuelPhase.waiting || _phase == _DuelPhase.fakeBomb) {
      final winner = player == 1 ? 2 : 1;
      final loserName = player == 1 ? _room.myName : _room.rivalName;
      _resolveRoundAsHost(
        winner: winner,
        label: _phase == _DuelPhase.fakeBomb
            ? '¡$loserName tocó bomba!'
            : '¡$loserName se adelantó!',
      );
      return;
    }
    if (_phase == _DuelPhase.goFruit) {
      final ms = _goShownAt != null
          ? DateTime.now().difference(_goShownAt!).inMilliseconds.clamp(50, 9999)
          : 200;
      final winnerName = player == 1 ? _room.myName : _room.rivalName;
      _resolveRoundAsHost(winner: player, label: '$winnerName (${ms}ms)');
    }
  }

  void _onUserTap() {
    if (!_room.isReadyToPlay || _finished || _phase == _DuelPhase.roundResult) return;

    if (_phase == _DuelPhase.waiting || _phase == _DuelPhase.fakeBomb) {
      // Tocó antes de tiempo o en bomba falsa -> punto al rival
      if (_room.isHost) {
        _resolveRoundAsHost(
          winner: 2,
          label: _phase == _DuelPhase.fakeBomb ? '¡Era bomba!' : '¡Muy pronto!',
        );
      } else {
        _room.send({'t': 'tap', 'early': 1, 'ms': 0});
      }
      return;
    }

    if (_phase == _DuelPhase.goFruit) {
      final ms = _goShownAt != null
          ? DateTime.now().difference(_goShownAt!).inMilliseconds.clamp(50, 9999)
          : 200;
      if (_room.isHost) {
        _resolveRoundAsHost(winner: 1, label: '${_room.myName} (${ms}ms)');
      } else {
        _room.send({'t': 'tap', 'early': 0, 'ms': ms});
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final myScore = _myId == 1 ? _hostScore : _guestScore;
    final rivalScore = _myId == 1 ? _guestScore : _hostScore;
    final iWon = myScore > rivalScore;

    Color arenaBg = Colors.white.withValues(alpha: 0.72);
    Color arenaBorder = GarabuTheme.warmSand;
    if (_phase == _DuelPhase.goFruit) {
      arenaBg = const Color(0xFFE8F5E9);
      arenaBorder = const Color(0xFF43A047);
    } else if (_phase == _DuelPhase.fakeBomb) {
      arenaBg = const Color(0xFFFFEBEE);
      arenaBorder = const Color(0xFFE53935);
    }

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
                  Expanded(
                    child: LayoutBuilder(
                      builder: (context, constraints) => GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTapDown: (d) {
                          if (_room.isLocalMode) {
                            final isTop = d.localPosition.dy < constraints.maxHeight * 0.5;
                            _onLocalPlayerTap(isTop ? 2 : 1);
                          } else {
                            _onUserTap();
                          }
                        },
                        child: Padding(
                          padding: const EdgeInsets.all(20),
                          child: AnimatedContainer(
                            duration: const Duration(milliseconds: 140),
                            width: double.infinity,
                            decoration: BoxDecoration(
                              color: arenaBg,
                              borderRadius: BorderRadius.circular(28),
                              border: Border.all(color: arenaBorder, width: 3),
                            ),
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                              children: [
                                if (_room.isLocalMode)
                                  RotatedBox(
                                    quarterTurns: 2,
                                    child: Text(
                                      '${_room.rivalName} · toca arriba',
                                      style: const TextStyle(
                                        fontSize: 12,
                                        fontWeight: FontWeight.w800,
                                        color: Color(0xFFD81B60),
                                      ),
                                    ),
                                  ),
                                // Garabu rival arriba
                                GarabuPetAvatar(
                                  pet: widget.pet,
                                  size: 84,
                                  emotion: _phase == _DuelPhase.goFruit
                                      ? PetEmotion.happy
                                      : PetEmotion.neutral,
                                  mouthOpen: _phase == _DuelPhase.goFruit,
                                ),

                                // Señal central: espera / bomba falsa / ¡FRUTA YA!
                                SizedBox(
                                  height: 118,
                                  child: Center(
                                    child: _buildCenterSignal(),
                                  ),
                                ),

                                // Tu Garabu abajo
                                GarabuPetAvatar(
                                  pet: widget.pet,
                                  size: 92,
                                  emotion: _phase == _DuelPhase.goFruit
                                      ? PetEmotion.happy
                                      : PetEmotion.neutral,
                                  mouthOpen: _phase == _DuelPhase.goFruit,
                                ),
                                if (_room.isLocalMode)
                                  Text(
                                    '${_room.myName} · toca abajo',
                                    style: const TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w800,
                                      color: GarabuTheme.primaryBrown,
                                    ),
                                  ),
                              ],
                            ),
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
                  title: iWon ? '¡Reflejos de Rayo!' : '¡Ganó ${_room.rivalName}!',
                  scoreLine: '$myScore — $rivalScore',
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
      ),
    );
  }

  Widget _buildCenterSignal() {
    switch (_phase) {
      case _DuelPhase.waiting:
        return Container(
          padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 12),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: GarabuTheme.warmSand, width: 2),
          ),
          child: const Text(
            'Espera...',
            style: TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.bold,
              color: GarabuTheme.textSecondary,
            ),
          ),
        );
      case _DuelPhase.fakeBomb:
        return Container(
          width: 94,
          height: 94,
          decoration: BoxDecoration(
            color: const Color(0xFF37474F),
            shape: BoxShape.circle,
            border: Border.all(color: const Color(0xFFFF5252), width: 3.5),
          ),
          child: const Center(
            child: Icon(Icons.dangerous_rounded, color: Color(0xFFFF5252), size: 46),
          ),
        );
      case _DuelPhase.goFruit:
        return Container(
          width: 108,
          height: 108,
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: Colors.white,
            shape: BoxShape.circle,
            border: Border.all(color: const Color(0xFF43A047), width: 4),
            boxShadow: [
              BoxShadow(
                color: const Color(0xFF43A047).withValues(alpha: 0.35),
                blurRadius: 18,
              ),
            ],
          ),
          child: GarabuFruitSprite(
            fruitKey: _fruitKey,
            decodedFruits: _fruits,
            pet: widget.pet,
            size: 74,
          ),
        );
      case _DuelPhase.roundResult:
        return Container(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: GarabuTheme.primaryBrown, width: 2),
          ),
          child: Text(
            _resultLabel,
            style: const TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.w900,
              color: GarabuTheme.deepEspresso,
            ),
          ),
        );
    }
  }
}
