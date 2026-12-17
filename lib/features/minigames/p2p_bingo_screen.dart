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

  // Cartón #2 (usado por el Bot o por Jugador 2 en modo Local 2P)
  List<int> _card2 = [];
  List<bool> _marked2 = List.filled(25, false);

  List<int> _drawOrder = [];
  int _drawCursor = 0;
  final Set<int> _calledNumbers = {};
  final List<int> _recentCalled = [];

  int _winner = 0; // 0 jugando, 1 J1/Host, 2 J2/Guest/Bot
  Timer? _callerTimer;
  Timer? _botStampTimer;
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
  }

  @override
  void dispose() {
    _callerTimer?.cancel();
    _botStampTimer?.cancel();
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
      _winner = 0;
      _statusHint = null;
    });
  }

  void _startCallerAsHost() {
    _resetLocalStateOnly();
    _drawOrder = [for (int i = 1; i <= 75; i++) i]..shuffle(_rng);
    _callNextBall();
    _callerTimer = Timer.periodic(const Duration(milliseconds: 3000), (_) => _callNextBall());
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
    setState(() {
      _calledNumbers.add(ball);
      _recentCalled.insert(0, ball);
      if (_recentCalled.length > 6) {
        _recentCalled.removeLast();
      }
    });

    if (_room.isBotMode && _winner == 0) {
      final idx = _card2.indexOf(ball);
      if (idx != -1) {
        _botStampTimer?.cancel();
        _botStampTimer = Timer(const Duration(milliseconds: 1100), () {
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
    } else if (t == 'bingo') {
      final w = (msg['w'] as num?)?.toInt() ?? 1;
      _declareWinner(w);
    }
  }

  void _showHint(String text) {
    _hintTimer?.cancel();
    setState(() => _statusHint = text);
    _hintTimer = Timer(const Duration(milliseconds: 1300), () {
      if (mounted) setState(() => _statusHint = null);
    });
  }

  void _tapCell({required int playerCard, required int idx}) {
    if (!_room.isReadyToPlay || _winner != 0) return;
    final card = playerCard == 1 ? _card1 : _card2;
    final marked = playerCard == 1 ? _marked1 : _marked2;
    if (idx == 12 || marked[idx]) return;
    final numVal = card[idx];
    if (_calledNumbers.contains(numVal)) {
      ref.read(audioServiceProvider).playCoin();
      setState(() => marked[idx] = true);
      _updateTension();
    } else {
      ref.read(audioServiceProvider).hapticLight();
      _showHint(
        ref.read(appStringsProvider).tr('Aún no sale el $numVal', '$numVal not called yet'),
      );
    }
  }

  void _pressBingo({required int playerCard}) {
    if (!_room.isReadyToPlay || _winner != 0) return;
    final marked = playerCard == 1 ? _marked1 : _marked2;
    if (hasCompletedBingoLine(marked)) {
      final winPlayer = _room.isLocalMode ? playerCard : _myId;
      if (_room.isLiveP2P) {
        _room.send({'t': 'bingo', 'w': winPlayer});
      }
      _declareWinner(winPlayer);
    } else {
      ref.read(audioServiceProvider).playBomb();
      _showHint(
        ref.read(appStringsProvider).tr('¡Aún falta completar una línea!', 'Complete a line first!'),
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
      _room.setChaosLevel(2, label: s.tr('¡Última Bola!', 'Final Calls!'));
    } else if (closest <= 1 || _calledNumbers.length >= 22) {
      _room.setChaosLevel(1, label: s.tr('¡A 1 de Bingo!', '1 Away from Bingo!'));
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = ref.watch(appStringsProvider);
    final iWon = _room.isLocalMode ? _winner == 1 : _winner == _myId;
    final p1Marks = _marked1.where((e) => e).length;
    final p2Marks = _marked2.where((e) => e).length;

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
                    centerLabel: _room.isLiveP2P
                        ? s.tr('Bolas: ${_calledNumbers.length}/75', 'Balls: ${_calledNumbers.length}/75')
                        : null,
                  ),

                  // Tómbola: bola actual en grande + últimas 5
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        AnimatedSwitcher(
                          duration: const Duration(milliseconds: 240),
                          child: Container(
                            key: ValueKey(_currentBall),
                            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                            decoration: BoxDecoration(
                              color: const Color(0xFFFFF8E1),
                              borderRadius: BorderRadius.circular(18),
                              border: Border.all(color: const Color(0xFFFFA000), width: 2.2),
                            ),
                            child: Text(
                              _currentBall != null ? bingoBallLabel(_currentBall!) : '...',
                              style: const TextStyle(
                                fontSize: 19,
                                fontWeight: FontWeight.w900,
                                color: GarabuTheme.deepEspresso,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: SingleChildScrollView(
                            scrollDirection: Axis.horizontal,
                            child: Row(
                              children: _recentCalled.skip(1).map((n) {
                                return Container(
                                  margin: const EdgeInsets.only(right: 5),
                                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                                  decoration: BoxDecoration(
                                    color: Colors.white.withValues(alpha: 0.9),
                                    borderRadius: BorderRadius.circular(10),
                                    border: Border.all(color: GarabuTheme.warmSand),
                                  ),
                                  child: Text(
                                    '$n',
                                    style: const TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w800,
                                      color: GarabuTheme.textSecondary,
                                    ),
                                  ),
                                );
                              }).toList(),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),

                  if (_statusHint != null)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 4),
                      child: Text(
                        _statusHint!,
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w800,
                          color: Color(0xFFD84315),
                        ),
                      ),
                    ),

                  // Cartón(es) de Bingo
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
    final canCallBingo = hasCompletedBingoLine(marked);
    const headers = ['B', 'I', 'N', 'G', 'O'];

    return Padding(
      padding: EdgeInsets.symmetric(horizontal: compact ? 18 : 16, vertical: compact ? 4 : 8),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          if (compact)
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  label,
                  style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w900, color: accent),
                ),
                ElevatedButton(
                  onPressed: () => _pressBingo(playerCard: playerCard),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: canCallBingo ? const Color(0xFFFFA000) : GarabuTheme.warmSand,
                    foregroundColor: Colors.white,
                    elevation: 0,
                    minimumSize: const Size(0, 28),
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 2),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  ),
                  child: const Text('¡BINGO!', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w900)),
                ),
              ],
            ),
          Flexible(
            child: AspectRatio(
              aspectRatio: 0.92,
              child: Container(
                padding: EdgeInsets.all(compact ? 6 : 10),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: accent, width: 2.2),
                ),
                child: Column(
                  children: [
                    Row(
                      children: headers
                          .map(
                            (h) => Expanded(
                              child: Center(
                                child: Text(
                                  h,
                                  style: TextStyle(
                                    fontSize: compact ? 12 : 16,
                                    fontWeight: FontWeight.w900,
                                    color: accent,
                                  ),
                                ),
                              ),
                            ),
                          )
                          .toList(),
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
                          final isFree = idx == 12;
                          final isMarked = marked[idx];
                          final isCalled = isFree || _calledNumbers.contains(val);

                          return GestureDetector(
                            onTap: () => _tapCell(playerCard: playerCard, idx: idx),
                            child: AnimatedContainer(
                              duration: const Duration(milliseconds: 140),
                              decoration: BoxDecoration(
                                color: isMarked
                                    ? accent.withValues(alpha: 0.16)
                                    : (isCalled
                                        ? const Color(0xFFFFFDE7)
                                        : GarabuTheme.paperWhite),
                                borderRadius: BorderRadius.circular(10),
                                border: Border.all(
                                  color: isMarked
                                      ? accent
                                      : (isCalled ? const Color(0xFFFFB300) : GarabuTheme.warmSand),
                                  width: isMarked ? 2.0 : 1.1,
                                ),
                              ),
                              child: Center(
                                child: isMarked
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
                                      ),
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
            const SizedBox(height: 12),
            SizedBox(
              width: 220,
              child: ElevatedButton.icon(
                onPressed: () => _pressBingo(playerCard: playerCard),
                icon: const Icon(Icons.celebration_rounded),
                label: const Text(
                  '¡BINGO!',
                  style: TextStyle(fontSize: 17, fontWeight: FontWeight.w900),
                ),
                style: ElevatedButton.styleFrom(
                  backgroundColor: canCallBingo ? const Color(0xFFFFA000) : GarabuTheme.primaryBrown,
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
