import 'dart:async';
import 'dart:math';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/l10n/app_strings.dart';
import '../../core/services/audio_service.dart';
import '../../core/theme/garabu_theme.dart';
import '../../core/widgets/notebook_background.dart';
import '../lobby/domain/couple_model.dart';
import '../pet/domain/pet_model.dart';
import 'widgets/garabu_minigame_widgets.dart';
import 'widgets/p2p_game_shell.dart';

/// Genera un cartón clásico de Bingo 5×5 (B:1-15, I:16-30, N:31-45 con centro 0 libre, G:46-60, O:61-75).
List<int> generateBingoCard(Random rng) {
  final cols = <List<int>>[];
  for (int c = 0; c < 5; c++) {
    final start = c * 15 + 1;
    final pool = [for (int n = start; n < start + 15; n++) n]..shuffle(rng);
    cols.add(pool.take(5).toList());
  }
  final grid = List<int>.filled(25, 0);
  for (int r = 0; r < 5; r++) {
    for (int c = 0; c < 5; c++) {
      grid[r * 5 + c] = (r == 2 && c == 2) ? 0 : cols[c][r];
    }
  }
  return grid;
}

/// Comprueba si un cartón marcado (25 casillas) tiene al menos una línea completa (fila, columna o diagonal).
bool hasCompletedBingoLine(List<bool> marked) {
  if (marked.length != 25) return false;
  for (int r = 0; r < 5; r++) {
    if ([for (int c = 0; c < 5; c++) marked[r * 5 + c]].every((e) => e)) return true;
  }
  for (int c = 0; c < 5; c++) {
    if ([for (int r = 0; r < 5; r++) marked[r * 5 + c]].every((e) => e)) return true;
  }
  if ([0, 6, 12, 18, 24].every((i) => marked[i])) return true;
  if ([4, 8, 12, 16, 20].every((i) => marked[i])) return true;
  return false;
}

/// Calcula cuántos números faltan para completar la línea más cercana en un cartón.
int minMissingForBingo(List<bool> marked) {
  int best = 5;
  for (int r = 0; r < 5; r++) {
    final miss = [for (int c = 0; c < 5; c++) if (!marked[r * 5 + c]) 1].length;
    if (miss < best) best = miss;
  }
  for (int c = 0; c < 5; c++) {
    final miss = [for (int r = 0; r < 5; r++) if (!marked[r * 5 + c]) 1].length;
    if (miss < best) best = miss;
  }
  final d1 = [for (final i in [0, 6, 12, 18, 24]) if (!marked[i]) 1].length;
  final d2 = [for (final i in [4, 8, 12, 16, 20]) if (!marked[i]) 1].length;
  return min(best, min(d1, d2));
}

String bingoBallLabel(int n) {
  if (n <= 15) return 'B-$n';
  if (n <= 30) return 'I-$n';
  if (n <= 45) return 'N-$n';
  if (n <= 60) return 'G-$n';
  return 'O-$n';
}

Color _bingoColumnColor(int n) {
  if (n <= 15) return const Color(0xFFE53935);
  if (n <= 30) return const Color(0xFFFB8C00);
  if (n <= 45) return const Color(0xFF43A047);
  if (n <= 60) return const Color(0xFF1E88E5);
  return const Color(0xFF8E24AA);
}

class P2PBingoScreen extends ConsumerStatefulWidget {
  final PetModel pet;
  final CoupleModel couple;

  const P2PBingoScreen({super.key, required this.pet, required this.couple});

  @override
  ConsumerState<P2PBingoScreen> createState() => _P2PBingoScreenState();
}

class _P2PBingoScreenState extends ConsumerState<P2PBingoScreen> {
  final Random _rng = Random();
  late final Map<String, Uint8List> _fruits;
  late final P2PRoomController _room;

  List<int> _card1 = [];
  List<bool> _marked1 = List.filled(25, false);

  // Cartón #2 (Bot o Jugador 2 en modo Local 2P)
  List<int> _card2 = [];
  List<bool> _marked2 = List.filled(25, false);

  List<int> _drawOrder = [];
  int _drawCursor = 0;
  final Set<int> _calledNumbers = {};
  final List<int> _recentCalled = [];
  DateTime _lastBallAt = DateTime.now();

  // Dificultad y poderes (sin ayudas visuales en el cartón)
  int _p1Streak = 0; // 3 sellos rápidos (<2.4s) cargan un poder
  int _p2Streak = 0;
  bool _p1PowerReady = false;
  bool _p2PowerReady = false;
  bool _p1WildMode = false; // El siguiente toque sella cualquier casilla libre
  bool _p2WildMode = false;

  // Penalizaciones por error (bloqueo breve de cartón al fallar)
  DateTime? _p1LockedUntil;
  DateTime? _p2LockedUntil;
  int? _p1WrongIdx;
  int? _p2WrongIdx;

  // Sabotaje de tinta (oculta 5 casillas aleatorias por 3.5 s)
  Set<int> _p1InkBlots = {};
  Set<int> _p2InkBlots = {};
  DateTime? _botSlowUntil;

  int _winner = 0;
  int _chaosPhase = 0;
  Timer? _callerTimer;
  Timer? _botStampTimer;
  Timer? _uiTickTimer;
  String? _statusHint;
  Timer? _hintTimer;

  int get _myId => _room.isHost ? 1 : 2;
  int? get _currentBall => _recentCalled.isEmpty ? null : _recentCalled.first;

  @override
  void initState() {
    super.initState();
    _fruits = decodePetFruits(widget.pet);
    _initCards();
    _room = P2PRoomController(
      ref: ref,
      couple: widget.couple,
      pet: widget.pet,
      gameKey: 'p2p_bingo',
      onChanged: () {
        if (mounted) setState(() {});
      },
      onMessage: _onP2PMessage,
      onLiveConnected: _onConnected,
      onStartBot: _startCallerAsHost,
      onStartLocal: _startCallerAsHost,
    );
    _room.connect();
    _uiTickTimer = Timer.periodic(const Duration(milliseconds: 250), (_) {
      if (!mounted) return;
      final now = DateTime.now();
      bool changed = false;
      if (_p1LockedUntil != null && now.isAfter(_p1LockedUntil!)) {
        _p1LockedUntil = null;
        _p1WrongIdx = null;
        changed = true;
      }
      if (_p2LockedUntil != null && now.isAfter(_p2LockedUntil!)) {
        _p2LockedUntil = null;
        _p2WrongIdx = null;
        changed = true;
      }
      if (changed) setState(() {});
    });
  }

  @override
  void dispose() {
    _callerTimer?.cancel();
    _botStampTimer?.cancel();
    _uiTickTimer?.cancel();
    _hintTimer?.cancel();
    _room.dispose();
    super.dispose();
  }

  void _initCards() {
    _card1 = generateBingoCard(_rng);
    _marked1 = List.filled(25, false)..[12] = true;
    _card2 = generateBingoCard(_rng);
    _marked2 = List.filled(25, false)..[12] = true;
  }

  void _onConnected() {
    if (_room.isHost) {
      _startCallerAsHost();
    } else {
      _resetLocalStateOnly();
    }
  }

  void _resetLocalStateOnly() {
    _callerTimer?.cancel();
    _botStampTimer?.cancel();
    _room.resetRewardFlag();
    _room.resetMusic();
    setState(() {
      _initCards();
      _drawOrder = [];
      _drawCursor = 0;
      _calledNumbers.clear();
      _recentCalled.clear();
      _p1Streak = 0;
      _p2Streak = 0;
      _p1PowerReady = false;
      _p2PowerReady = false;
      _p1WildMode = false;
      _p2WildMode = false;
      _p1LockedUntil = null;
      _p2LockedUntil = null;
      _p1WrongIdx = null;
      _p2WrongIdx = null;
      _p1InkBlots = {};
      _p2InkBlots = {};
      _botSlowUntil = null;
      _winner = 0;
      _chaosPhase = 0;
      _statusHint = null;
    });
  }

  void _startCallerAsHost() {
    _resetLocalStateOnly();
    _drawOrder = [for (int i = 1; i <= 75; i++) i]..shuffle(_rng);
    _callNextBall();
    _scheduleNextCaller(2600);
  }

  void _scheduleNextCaller(int intervalMs) {
    _callerTimer?.cancel();
    _callerTimer = Timer.periodic(Duration(milliseconds: intervalMs), (_) => _callNextBall());
  }

  void _callNextBall() {
    if (!mounted || _winner != 0) return;
    if (_drawCursor >= _drawOrder.length) {
      _callerTimer?.cancel();
      return;
    }
    final ball = _drawOrder[_drawCursor++];
    if (_room.isLiveP2P) {
      _room.send({'t': 'ball', 'n': ball});
    }
    _onBallDrawn(ball);
  }

  void _onBallDrawn(int ball) {
    ref.read(audioServiceProvider).playPop();
    _lastBallAt = DateTime.now();
    setState(() {
      _calledNumbers.add(ball);
      _recentCalled.insert(0, ball);
      if (_recentCalled.length > 4) {
        _recentCalled.removeLast();
      }
    });

    if (_room.isBotMode && _winner == 0) {
      final idx = _card2.indexOf(ball);
      if (idx != -1 && !_marked2[idx]) {
        final slowed = _botSlowUntil != null && DateTime.now().isBefore(_botSlowUntil!);
        final delayMs = (slowed ? 2200 : 1200) + _rng.nextInt(950);
        _botStampTimer?.cancel();
        _botStampTimer = Timer(Duration(milliseconds: delayMs), () {
          if (!mounted || _winner != 0) return;
          setState(() => _marked2[idx] = true);
          _updateTension();
          if (hasCompletedBingoLine(_marked2)) {
            _declareWinner(2);
          }
        });
      }
    }
    _updateTension();
  }

  void _onP2PMessage(Map<String, dynamic> msg) {
    final t = msg['t'];
    if (t == 'ball' && !_room.isHost) {
      final n = (msg['n'] as num?)?.toInt();
      if (n != null) _onBallDrawn(n);
    } else if (t == 'ink') {
      _applyInkSplash(targetCard: 1);
    } else if (t == 'bingo') {
      final w = (msg['w'] as num?)?.toInt() ?? 1;
      _declareWinner(w);
    }
  }

  void _applyInkSplash({required int targetCard}) {
    final pool = [for (int i = 0; i < 25; i++) if (i != 12) i]..shuffle(_rng);
    final chosen = pool.take(6).toSet();
    ref.read(audioServiceProvider).playSplash();
    setState(() {
      if (targetCard == 1) {
        _p1InkBlots = chosen;
      } else {
        _p2InkBlots = chosen;
      }
    });
    Timer(const Duration(milliseconds: 3600), () {
      if (!mounted) return;
      setState(() {
        if (targetCard == 1) {
          _p1InkBlots = {};
        } else {
          _p2InkBlots = {};
        }
      });
    });
  }

  void _showHint(String text) {
    _hintTimer?.cancel();
    setState(() => _statusHint = text);
    _hintTimer = Timer(const Duration(milliseconds: 1400), () {
      if (mounted) setState(() => _statusHint = null);
    });
  }

  bool _isCardLocked(int playerCard) {
    final until = playerCard == 1 ? _p1LockedUntil : _p2LockedUntil;
    return until != null && DateTime.now().isBefore(until);
  }

  void _activateWildPower(int playerCard) {
    if (_winner != 0) return;
    ref.read(audioServiceProvider).playPowerUp();
    setState(() {
      if (playerCard == 1 && _p1PowerReady) {
        _p1WildMode = !_p1WildMode;
      } else if (playerCard == 2 && _p2PowerReady) {
        _p2WildMode = !_p2WildMode;
      }
    });
  }

  void _sendInkPower(int fromCard) {
    if (_winner != 0) return;
    final s = ref.read(appStringsProvider);
    ref.read(audioServiceProvider).playSplash();
    setState(() {
      if (fromCard == 1) {
        _p1PowerReady = false;
        _p1WildMode = false;
        _p1Streak = 0;
      } else {
        _p2PowerReady = false;
        _p2WildMode = false;
        _p2Streak = 0;
      }
    });

    if (_room.isLocalMode) {
      _applyInkSplash(targetCard: fromCard == 1 ? 2 : 1);
    } else if (_room.isLiveP2P) {
      _room.send({'t': 'ink'});
      _showHint(s.tr('¡Mancha de tinta enviada!', 'Ink splash sent!'));
    } else if (_room.isBotMode) {
      _botSlowUntil = DateTime.now().add(const Duration(seconds: 6));
      _showHint(s.tr('¡Bot distraído por tinta!', 'Bot distracted by ink!'));
    }
  }

  void _tapCell({required int playerCard, required int idx}) {
    if (!_room.isReadyToPlay || _winner != 0) return;
    if (_isCardLocked(playerCard)) {
      ref.read(audioServiceProvider).hapticLight();
      return;
    }

    final card = playerCard == 1 ? _card1 : _card2;
    final marked = playerCard == 1 ? _marked1 : _marked2;
    final ink = playerCard == 1 ? _p1InkBlots : _p2InkBlots;
    if (idx == 12 || marked[idx]) return;

    // Si tiene mancha de tinta encima, primero hay que limpiarla tocándola
    if (ink.contains(idx)) {
      ref.read(audioServiceProvider).playPop();
      setState(() => ink.remove(idx));
      return;
    }

    final isWild = playerCard == 1 ? _p1WildMode : _p2WildMode;
    if (isWild) {
      ref.read(audioServiceProvider).playCombo();
      setState(() {
        marked[idx] = true;
        if (playerCard == 1) {
          _p1WildMode = false;
          _p1PowerReady = false;
          _p1Streak = 0;
        } else {
          _p2WildMode = false;
          _p2PowerReady = false;
          _p2Streak = 0;
        }
      });
      _updateTension();
      return;
    }

    final numVal = card[idx];
    if (_calledNumbers.contains(numVal)) {
      final isFastDaub = _currentBall == numVal &&
          DateTime.now().difference(_lastBallAt).inMilliseconds <= 2400;
      ref.read(audioServiceProvider).playCoin();
      setState(() {
        marked[idx] = true;
        if (isFastDaub) {
          if (playerCard == 1 && !_p1PowerReady) {
            _p1Streak = min(3, _p1Streak + 1);
            if (_p1Streak >= 3) {
              _p1PowerReady = true;
              ref.read(audioServiceProvider).playPowerUp();
            }
          } else if (playerCard == 2 && !_p2PowerReady) {
            _p2Streak = min(3, _p2Streak + 1);
            if (_p2Streak >= 3) {
              _p2PowerReady = true;
              ref.read(audioServiceProvider).playPowerUp();
            }
          }
        }
      });
      _updateTension();
    } else {
      // Penalización por error: bloquea el cartón 2.0s y rompe racha
      ref.read(audioServiceProvider).playBomb();
      ref.read(audioServiceProvider).hapticMedium();
      final lockUntil = DateTime.now().add(const Duration(milliseconds: 2000));
      setState(() {
        if (playerCard == 1) {
          _p1Streak = 0;
          _p1LockedUntil = lockUntil;
          _p1WrongIdx = idx;
        } else {
          _p2Streak = 0;
          _p2LockedUntil = lockUntil;
          _p2WrongIdx = idx;
        }
      });
      _showHint(
        ref.read(appStringsProvider).tr('¡Falta! $numVal no ha salido (2s)', 'Miss! $numVal not called (2s)'),
      );
    }
  }

  void _pressBingo({required int playerCard}) {
    if (!_room.isReadyToPlay || _winner != 0 || _isCardLocked(playerCard)) return;
    final marked = playerCard == 1 ? _marked1 : _marked2;
    if (hasCompletedBingoLine(marked)) {
      final winPlayer = _room.isLocalMode ? playerCard : _myId;
      if (_room.isLiveP2P) {
        _room.send({'t': 'bingo', 'w': winPlayer});
      }
      _declareWinner(winPlayer);
    } else {
      ref.read(audioServiceProvider).playBomb();
      ref.read(audioServiceProvider).hapticMedium();
      final lockUntil = DateTime.now().add(const Duration(milliseconds: 2500));
      setState(() {
        if (playerCard == 1) {
          _p1LockedUntil = lockUntil;
        } else {
          _p2LockedUntil = lockUntil;
        }
      });
      _showHint(
        ref.read(appStringsProvider).tr('¡Bingo falso! Espera 2.5s', 'False Bingo! Wait 2.5s'),
      );
    }
  }

  void _declareWinner(int winPlayer) {
    if (_winner != 0) return;
    _callerTimer?.cancel();
    _botStampTimer?.cancel();
    final iWon = _room.isLocalMode ? winPlayer == 1 : winPlayer == _myId;
    if (iWon) {
      ref.read(audioServiceProvider).playWin();
    } else {
      ref.read(audioServiceProvider).playBomb();
    }
    setState(() => _winner = winPlayer);
    _room.claimMatchReward(iWon: iWon);
  }

  void _updateTension() {
    final s = ref.read(appStringsProvider);
    final m1 = minMissingForBingo(_marked1);
    final m2 = (_room.isBotMode || _room.isLocalMode) ? minMissingForBingo(_marked2) : 5;
    final closest = min(m1, m2);
    if ((m1 <= 1 && m2 <= 1) || _calledNumbers.length >= 34) {
      if (_chaosPhase < 2) {
        _chaosPhase = 2;
        _room.setChaosLevel(2, label: s.tr('¡Bombo turbo!', 'Turbo Drum!'));
        if (_room.isHost || _room.isBotMode || _room.isLocalMode) {
          _scheduleNextCaller(1850);
        }
      }
    } else if (closest <= 1 || _calledNumbers.length >= 20) {
      if (_chaosPhase < 1) {
        _chaosPhase = 1;
        _room.setChaosLevel(1, label: s.tr('¡Tensión en la sala!', 'Heating up!'));
        if (_room.isHost || _room.isBotMode || _room.isLocalMode) {
          _scheduleNextCaller(2200);
        }
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = ref.watch(appStringsProvider);
    final iWon = _room.isLocalMode ? _winner == 1 : _winner == _myId;
    final p1Marks = _marked1.where((e) => e).length;
    final p2Marks = _marked2.where((e) => e).length;
    final curBall = _currentBall;
    final curColor = curBall != null ? _bingoColumnColor(curBall) : GarabuTheme.primaryBrown;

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
                    myScore: p1Marks,
                    rivalScore: _room.isLiveP2P ? _calledNumbers.length : p2Marks,
                    centerLabel: s.tr('Bola ${_calledNumbers.length}/75', 'Ball ${_calledNumbers.length}/75'),
                  ),

                  // Tómbola: bola actual grande con color por letra + 3 anteriores
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        AnimatedSwitcher(
                          duration: const Duration(milliseconds: 220),
                          transitionBuilder: (child, anim) =>
                              ScaleTransition(scale: anim, child: child),
                          child: Container(
                            key: ValueKey(curBall),
                            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                            decoration: BoxDecoration(
                              color: curColor,
                              borderRadius: BorderRadius.circular(20),
                              border: Border.all(color: GarabuTheme.deepEspresso, width: 2.2),
                              boxShadow: [
                                BoxShadow(
                                  color: curColor.withValues(alpha: 0.32),
                                  blurRadius: 8,
                                  offset: const Offset(0, 3),
                                ),
                              ],
                            ),
                            child: Text(
                              curBall != null ? bingoBallLabel(curBall) : '...',
                              style: const TextStyle(
                                fontSize: 20,
                                fontWeight: FontWeight.w900,
                                color: Colors.white,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Row(
                            children: _recentCalled.skip(1).map((n) {
                              final col = _bingoColumnColor(n);
                              return Container(
                                margin: const EdgeInsets.only(right: 6),
                                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
                                decoration: BoxDecoration(
                                  color: Colors.white,
                                  borderRadius: BorderRadius.circular(11),
                                  border: Border.all(color: col.withValues(alpha: 0.55), width: 1.4),
                                ),
                                child: Text(
                                  bingoBallLabel(n),
                                  style: TextStyle(
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w900,
                                    color: col,
                                  ),
                                ),
                              );
                            }).toList(),
                          ),
                        ),
                      ],
                    ),
                  ),

                  if (_statusHint != null)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 3),
                      child: Text(
                        _statusHint!,
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w900,
                          color: Color(0xFFC62828),
                        ),
                      ),
                    ),

                  // Cartón(es) sin pistas visuales
                  Expanded(
                    child: _room.isLocalMode
                        ? Column(
                            children: [
                              Expanded(
                                child: _buildCardBlock(
                                  playerCard: 2,
                                  card: _card2,
                                  marked: _marked2,
                                  accent: const Color(0xFFD81B60),
                                  fruitKey: 'uva',
                                  label: _room.rivalName,
                                  compact: true,
                                  s: s,
                                ),
                              ),
                              const Divider(height: 6, color: GarabuTheme.warmSand),
                              Expanded(
                                child: _buildCardBlock(
                                  playerCard: 1,
                                  card: _card1,
                                  marked: _marked1,
                                  accent: GarabuTheme.primaryBrown,
                                  fruitKey: 'manzana',
                                  label: _room.myName,
                                  compact: true,
                                  s: s,
                                ),
                              ),
                            ],
                          )
                        : _buildCardBlock(
                            playerCard: 1,
                            card: _card1,
                            marked: _marked1,
                            accent: GarabuTheme.primaryBrown,
                            fruitKey: 'manzana',
                            label: _room.myName,
                            compact: false,
                            s: s,
                          ),
                  ),
                ],
              ),
              if (!_room.isReadyToPlay) P2PWaitingOverlay(room: _room),
              if (_winner != 0)
                P2PResultOverlay(
                  title: iWon
                      ? s.tr('¡BINGO! ¡Ganaste!', 'BINGO! You Won!')
                      : s.tr('¡BINGO de ${_room.rivalName}!', '${_room.rivalName} got BINGO!'),
                  scoreLine: s.tr(
                    '${_calledNumbers.length} bolas',
                    '${_calledNumbers.length} balls',
                  ),
                  iWon: iWon,
                  onExit: () => Navigator.of(context).pop(),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildCardBlock({
    required int playerCard,
    required List<int> card,
    required List<bool> marked,
    required Color accent,
    required String fruitKey,
    required String label,
    required bool compact,
    required AppStrings s,
  }) {
    const headers = ['B', 'I', 'N', 'G', 'O'];
    const headerColors = [
      Color(0xFFE53935),
      Color(0xFFFB8C00),
      Color(0xFF43A047),
      Color(0xFF1E88E5),
      Color(0xFF8E24AA),
    ];
    final locked = _isCardLocked(playerCard);
    final wrongIdx = playerCard == 1 ? _p1WrongIdx : _p2WrongIdx;
    final ink = playerCard == 1 ? _p1InkBlots : _p2InkBlots;
    final streak = playerCard == 1 ? _p1Streak : _p2Streak;
    final powerReady = playerCard == 1 ? _p1PowerReady : _p2PowerReady;
    final wildMode = playerCard == 1 ? _p1WildMode : _p2WildMode;

    return Padding(
      padding: EdgeInsets.symmetric(horizontal: compact ? 16 : 16, vertical: compact ? 3 : 6),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          // Barra de racha rápida + poderes (Comodín / Tinta)
          Padding(
            padding: const EdgeInsets.only(bottom: 5),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                if (compact)
                  Text(
                    label,
                    style: TextStyle(fontSize: 12, fontWeight: FontWeight.w900, color: accent),
                  )
                else
                  Row(
                    children: [
                      const Icon(Icons.bolt_rounded, size: 16, color: Color(0xFFFF8F00)),
                      const SizedBox(width: 3),
                      for (int i = 0; i < 3; i++)
                        Container(
                          width: 14,
                          height: 8,
                          margin: const EdgeInsets.only(right: 3),
                          decoration: BoxDecoration(
                            color: i < streak ? const Color(0xFFFFA000) : GarabuTheme.warmSand,
                            borderRadius: BorderRadius.circular(4),
                          ),
                        ),
                      const SizedBox(width: 4),
                      Text(
                        powerReady
                            ? s.tr('¡Poder listo!', 'Power ready!')
                            : s.tr('Racha rápida', 'Speed streak'),
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w800,
                          color: powerReady ? const Color(0xFFE65100) : GarabuTheme.textSecondary,
                        ),
                      ),
                    ],
                  ),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (powerReady) ...[
                      GestureDetector(
                        onTap: () => _activateWildPower(playerCard),
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                          decoration: BoxDecoration(
                            color: wildMode ? const Color(0xFF43A047) : const Color(0xFFFFA000),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Text(
                            wildMode ? s.tr('Toca 1 casilla', 'Tap 1 cell') : s.tr('Comodín', 'Wild'),
                            style: const TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w900,
                              color: Colors.white,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 6),
                      GestureDetector(
                        onTap: () => _sendInkPower(playerCard),
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                          decoration: BoxDecoration(
                            color: const Color(0xFF4A148C),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Text(
                            s.tr('Tinta', 'Ink'),
                            style: const TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w900,
                              color: Colors.white,
                            ),
                          ),
                        ),
                      ),
                    ],
                    if (compact) ...[
                      const SizedBox(width: 6),
                      ElevatedButton(
                        onPressed: locked ? null : () => _pressBingo(playerCard: playerCard),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: accent,
                          foregroundColor: Colors.white,
                          elevation: 0,
                          minimumSize: const Size(0, 28),
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 2),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                        ),
                        child: const Text('¡BINGO!',
                            style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w900)),
                      ),
                    ],
                  ],
                ),
              ],
            ),
          ),

          Flexible(
            child: AspectRatio(
              aspectRatio: 0.92,
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 160),
                padding: EdgeInsets.all(compact ? 6 : 10),
                decoration: BoxDecoration(
                  color: locked ? const Color(0xFFFFEBEE) : Colors.white,
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(
                    color: locked
                        ? const Color(0xFFE53935)
                        : (wildMode ? const Color(0xFF43A047) : accent),
                    width: locked || wildMode ? 2.8 : 2.2,
                  ),
                ),
                child: Column(
                  children: [
                    Row(
                      children: [
                        for (int c = 0; c < 5; c++)
                          Expanded(
                            child: Center(
                              child: Text(
                                headers[c],
                                style: TextStyle(
                                  fontSize: compact ? 12 : 16,
                                  fontWeight: FontWeight.w900,
                                  color: headerColors[c],
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                    SizedBox(height: compact ? 3 : 6),
                    Expanded(
                      child: GridView.builder(
                        physics: const NeverScrollableScrollPhysics(),
                        gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                          crossAxisCount: 5,
                          crossAxisSpacing: compact ? 3 : 5,
                          mainAxisSpacing: compact ? 3 : 5,
                        ),
                        itemCount: 25,
                        itemBuilder: (_, idx) {
                          final val = card[idx];
                          final isMarked = marked[idx];
                          final isWrong = wrongIdx == idx;
                          final isInked = ink.contains(idx);

                          // SIN AYUDA: las casillas sin marcar lucen todas iguales
                          return GestureDetector(
                            onTap: () => _tapCell(playerCard: playerCard, idx: idx),
                            child: AnimatedContainer(
                              duration: const Duration(milliseconds: 140),
                              decoration: BoxDecoration(
                                color: isWrong
                                    ? const Color(0xFFFFCDD2)
                                    : (isInked
                                        ? const Color(0xFF311B92)
                                        : (isMarked
                                            ? accent.withValues(alpha: 0.16)
                                            : GarabuTheme.paperWhite)),
                                borderRadius: BorderRadius.circular(10),
                                border: Border.all(
                                  color: isWrong
                                      ? const Color(0xFFE53935)
                                      : (isMarked ? accent : GarabuTheme.warmSand),
                                  width: isMarked || isWrong ? 2.0 : 1.1,
                                ),
                              ),
                              child: Center(
                                child: isInked
                                    ? const Icon(Icons.water_drop_rounded,
                                        color: Color(0xFFB388FF), size: 18)
                                    : (isMarked
                                        ? GarabuFruitSprite(
                                            fruitKey: fruitKey,
                                            decodedFruits: _fruits,
                                            pet: widget.pet,
                                            size: compact ? 20 : 30,
                                          )
                                        : Text(
                                            '$val',
                                            style: TextStyle(
                                              fontSize: compact ? 11.5 : 15,
                                              fontWeight: FontWeight.w900,
                                              color: GarabuTheme.deepEspresso,
                                            ),
                                          )),
                              ),
                            ),
                          );
                        },
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),

          if (!compact) ...[
            const SizedBox(height: 10),
            SizedBox(
              width: 220,
              child: ElevatedButton.icon(
                onPressed: locked ? null : () => _pressBingo(playerCard: playerCard),
                icon: const Icon(Icons.celebration_rounded),
                label: Text(
                  locked ? s.tr('Bloqueado…', 'Locked…') : '¡BINGO!',
                  style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w900),
                ),
                style: ElevatedButton.styleFrom(
                  backgroundColor: GarabuTheme.primaryBrown,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
