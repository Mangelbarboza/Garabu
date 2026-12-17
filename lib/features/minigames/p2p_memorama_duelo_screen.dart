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

class P2PMemoramaDueloScreen extends ConsumerStatefulWidget {
  final PetModel pet;
  final CoupleModel couple;

  const P2PMemoramaDueloScreen({super.key, required this.pet, required this.couple});

  @override
  ConsumerState<P2PMemoramaDueloScreen> createState() => _P2PMemoramaDueloScreenState();
}

class _P2PMemoramaDueloScreenState extends ConsumerState<P2PMemoramaDueloScreen> {
  final Random _rng = Random();
  late final Map<String, Uint8List> _fruits;
  late final P2PRoomController _room;

  List<String> _deck = [];
  List<bool> _matched = [];
  List<int> _flipped = [];
  bool _locked = false;
  int _turn = 1; // 1 = Host, 2 = Guest
  int _hostPairs = 0;
  int _guestPairs = 0;
  bool _finished = false;
  Timer? _botTimer;
  Timer? _hideTimer;

  // Memoria imperfecta del Bot para sentirse divertido y justo
  final Map<int, String> _botMemory = {};

  int get _myId => _room.isHost ? 1 : 2;
  int get _activePlayerId => _room.isLocalMode ? _turn : _myId;
  bool get _isMyTurn => !_finished && !_locked && (_room.isLocalMode || _turn == _myId);

  @override
  void initState() {
    super.initState();
    _fruits = decodePetFruits(widget.pet);
    _setupLocalDeck();
    _room = P2PRoomController(
      ref: ref,
      couple: widget.couple,
      pet: widget.pet,
      gameKey: 'p2p_memorama_duelo',
      onChanged: () {
        if (mounted) setState(() {});
      },
      onMessage: _onP2PMessage,
      onLiveConnected: _onConnected,
      onStartBot: _resetAndSync,
    );
    _room.connect();
  }

  @override
  void dispose() {
    _botTimer?.cancel();
    _hideTimer?.cancel();
    _room.dispose();
    super.dispose();
  }

  void _setupLocalDeck() {
    final keys = [...kRequiredFruitGameKeys, 'agua', 'pet'];
    _deck = [...keys, ...keys]..shuffle(_rng);
    _matched = List.filled(16, false);
    _flipped = [];
  }

  void _onConnected() {
    if (_room.isHost) {
      _resetAndSync();
    }
  }

  void _resetAndSync() {
    _botTimer?.cancel();
    _hideTimer?.cancel();
    _room.resetRewardFlag();
    _botMemory.clear();
    setState(() {
      _setupLocalDeck();
      _locked = false;
      _turn = 1;
      _hostPairs = 0;
      _guestPairs = 0;
      _finished = false;
    });
    if (_room.isHost && _room.isLiveP2P) {
      _room.send({'t': 'deck', 'd': _deck});
    }
  }

  void _onP2PMessage(Map<String, dynamic> msg) {
    final t = msg['t'];
    if (t == 'deck' && !_room.isHost) {
      _hideTimer?.cancel();
      _room.resetRewardFlag();
      final list = ((msg['d'] as List?) ?? []).map((e) => e.toString()).toList();
      if (list.length == 16) {
        setState(() {
          _deck = list;
          _matched = List.filled(16, false);
          _flipped = [];
          _locked = false;
          _turn = 1;
          _hostPairs = 0;
          _guestPairs = 0;
          _finished = false;
        });
      }
    } else if (t == 'flip') {
      final idx = (msg['i'] as num?)?.toInt() ?? -1;
      final p = (msg['p'] as num?)?.toInt() ?? 0;
      _applyFlip(idx, p);
    } else if (t == 'rematch') {
      if (_room.isHost) {
        _resetAndSync();
      }
    }
  }

  void _onTapCard(int idx) {
    if (!_room.isReadyToPlay || !_isMyTurn) return;
    if (_matched[idx] || _flipped.contains(idx)) return;
    final p = _activePlayerId;
    _room.send({'t': 'flip', 'i': idx, 'p': p});
    _applyFlip(idx, p);
  }

  void _applyFlip(int idx, int player) {
    if (_finished || _locked || _turn != player) return;
    if (idx < 0 || idx >= _deck.length || _matched[idx] || _flipped.contains(idx)) return;

    ref.read(audioServiceProvider).playPop();
    if (_room.isBotMode && _rng.nextDouble() < 0.72) {
      _botMemory[idx] = _deck[idx];
    }

    setState(() => _flipped.add(idx));

    if (_flipped.length == 2) {
      _locked = true;
      final a = _flipped[0];
      final b = _flipped[1];
      final isMatch = _deck[a] == _deck[b];

      _hideTimer?.cancel();
      _hideTimer = Timer(Duration(milliseconds: isMatch ? 420 : 720), () {
        if (!mounted) return;
        setState(() {
          if (isMatch) {
            _matched[a] = true;
            _matched[b] = true;
            if (player == 1) {
              _hostPairs++;
            } else {
              _guestPairs++;
            }
            ref.read(audioServiceProvider).playCombo();
          } else {
            _turn = player == 1 ? 2 : 1;
          }
          _flipped.clear();
          _locked = false;

          if (_matched.every((e) => e)) {
            _finished = true;
            final myP = _room.isHost ? _hostPairs : _guestPairs;
            final rivalP = _room.isHost ? _guestPairs : _hostPairs;
            final iWon = myP > rivalP;
            if (iWon) ref.read(audioServiceProvider).playWin();
            _room.claimMatchReward(iWon: iWon, isDraw: myP == rivalP);
          }
        });

        if (_room.isBotMode && !_finished && _turn == 2) {
          _scheduleBotFlip();
        }
      });
    }
  }

  void _scheduleBotFlip() {
    _botTimer?.cancel();
    _botTimer = Timer(const Duration(milliseconds: 520), () {
      if (!mounted || !_room.isBotMode || _finished || _locked || _turn != 2) return;
      final available = [
        for (int i = 0; i < 16; i++)
          if (!_matched[i] && !_flipped.contains(i)) i,
      ];
      if (available.isEmpty) return;

      int? pick;
      if (_flipped.length == 1) {
        final firstKey = _deck[_flipped.first];
        for (final idx in available) {
          if (_botMemory[idx] == firstKey) {
            pick = idx;
            break;
          }
        }
      } else {
        // Buscar si el bot recuerda algún par completo
        final seen = <String, int>{};
        for (final idx in available) {
          final k = _botMemory[idx];
          if (k != null) {
            if (seen.containsKey(k)) {
              pick = seen[k];
              break;
            }
            seen[k] = idx;
          }
        }
      }
      pick ??= available[_rng.nextInt(available.length)];
      _applyFlip(pick, 2);
      if (_flipped.length == 1 && !_finished) {
        _scheduleBotFlip();
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final myPairs = _room.isHost ? _hostPairs : _guestPairs;
    final rivalPairs = _room.isHost ? _guestPairs : _hostPairs;
    final iWon = myPairs > rivalPairs;
    final isDraw = myPairs == rivalPairs;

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
                    myScore: myPairs,
                    rivalScore: rivalPairs,
                  ),
                  const SizedBox(height: 4),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 5),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.94),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(
                        color: _isMyTurn ? GarabuTheme.primaryBrown : const Color(0xFFD81B60),
                        width: 1.5,
                      ),
                    ),
                    child: Text(
                      _room.isLocalMode
                          ? 'Turno de ${_turn == 1 ? _room.myName : _room.rivalName}'
                          : (_isMyTurn ? 'Tu turno' : 'Turno de ${_room.rivalName}'),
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
                        padding: const EdgeInsets.all(16),
                        child: AspectRatio(
                          aspectRatio: 1,
                          child: GridView.builder(
                            physics: const NeverScrollableScrollPhysics(),
                            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                              crossAxisCount: 4,
                              crossAxisSpacing: 8,
                              mainAxisSpacing: 8,
                            ),
                            itemCount: _deck.length,
                            itemBuilder: (context, i) {
                              final revealed = _matched[i] || _flipped.contains(i);
                              final key = _deck[i];
                              return GestureDetector(
                                onTap: () => _onTapCard(i),
                                child: AnimatedContainer(
                                  duration: const Duration(milliseconds: 180),
                                  decoration: BoxDecoration(
                                    color: _matched[i]
                                        ? const Color(0xFFE8F5E9)
                                        : (revealed ? Colors.white : GarabuTheme.primaryBrown),
                                    borderRadius: BorderRadius.circular(16),
                                    border: Border.all(
                                      color: _matched[i]
                                          ? const Color(0xFF43A047)
                                          : (revealed ? GarabuTheme.warmSand : GarabuTheme.deepEspresso),
                                      width: 2,
                                    ),
                                  ),
                                  child: Center(
                                    child: revealed
                                        ? (key == 'pet'
                                            ? GarabuPetAvatar(
                                                pet: widget.pet,
                                                size: 48,
                                                emotion: PetEmotion.happy,
                                              )
                                            : GarabuFruitSprite(
                                                fruitKey: key,
                                                decodedFruits: _fruits,
                                                pet: widget.pet,
                                                size: 42,
                                              ))
                                        : const Icon(
                                            Icons.question_mark_rounded,
                                            color: Colors.white70,
                                            size: 26,
                                          ),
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
                  title: isDraw
                      ? '¡Empate!'
                      : (iWon ? '¡Mejor Memoria!' : '¡Ganó ${_room.rivalName}!'),
                  scoreLine: '$myPairs — $rivalPairs',
                  iWon: iWon,
                  isDraw: isDraw,
                  onRematch: () {
                    if (_room.isHost) {
                      _resetAndSync();
                    } else {
                      _room.send({'t': 'rematch'});
                    }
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
