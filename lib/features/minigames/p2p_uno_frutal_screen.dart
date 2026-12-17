import 'dart:async';
import 'dart:math';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/services/audio_service.dart';
import '../../core/theme/garabu_theme.dart';
import '../canvas/presentation/widgets/eye_widget.dart';
import '../lobby/domain/couple_model.dart';
import '../pet/domain/pet_model.dart';
import 'widgets/garabu_minigame_widgets.dart';
import 'widgets/p2p_game_shell.dart';

/// 4 palos frutales del UNO Frutal: manzana (rojo), banano (amarillo), pera (verde), uva (morado).
const List<String> kUnoFruitSuits = ['manzana', 'banano', 'pera', 'uva'];

Color unoSuitColor(String suit) {
  switch (suit) {
    case 'manzana':
      return const Color(0xFFE53935);
    case 'banano':
      return const Color(0xFFF9A825);
    case 'pera':
      return const Color(0xFF43A047);
    case 'uva':
      return const Color(0xFF8E24AA);
    default:
      return const Color(0xFF263238);
  }
}

String unoSuitName(String suit) {
  switch (suit) {
    case 'manzana':
      return 'Rojo';
    case 'banano':
      return 'Amarillo';
    case 'pera':
      return 'Verde';
    case 'uva':
      return 'Morado';
    default:
      return 'Comodín';
  }
}

class UnoFruitCard {
  final String suit; // 'manzana' | 'banano' | 'pera' | 'uva' | 'wild'
  final String value; // '0'..'9' | 'skip' | 'rev' | '+2' | 'wild' | '+4'

  const UnoFruitCard({required this.suit, required this.value});

  bool get isWild => suit == 'wild';
  bool get isAction => value == 'skip' || value == 'rev' || value == '+2' || isWild;

  bool canPlayOn(UnoFruitCard top, String activeSuit) {
    if (isWild) return true;
    return suit == activeSuit || value == top.value;
  }

  Map<String, dynamic> toMap() => {'s': suit, 'v': value};

  factory UnoFruitCard.fromMap(Map<String, dynamic> m) =>
      UnoFruitCard(suit: m['s'] as String? ?? 'manzana', value: m['v'] as String? ?? '1');
}

List<UnoFruitCard> buildUnoFruitDeck(Random rng) {
  final deck = <UnoFruitCard>[];
  for (final suit in kUnoFruitSuits) {
    deck.add(UnoFruitCard(suit: suit, value: '0'));
    for (int n = 1; n <= 9; n++) {
      deck.add(UnoFruitCard(suit: suit, value: '$n'));
      deck.add(UnoFruitCard(suit: suit, value: '$n'));
    }
    for (int i = 0; i < 2; i++) {
      deck.add(UnoFruitCard(suit: suit, value: 'skip'));
      deck.add(UnoFruitCard(suit: suit, value: 'rev'));
      deck.add(UnoFruitCard(suit: suit, value: '+2'));
    }
  }
  for (int i = 0; i < 4; i++) {
    deck.add(const UnoFruitCard(suit: 'wild', value: 'wild'));
    deck.add(const UnoFruitCard(suit: 'wild', value: '+4'));
  }
  deck.shuffle(rng);
  return deck;
}

class P2PUnoFrutalScreen extends ConsumerStatefulWidget {
  final PetModel pet;
  final CoupleModel couple;

  const P2PUnoFrutalScreen({super.key, required this.pet, required this.couple});

  @override
  ConsumerState<P2PUnoFrutalScreen> createState() => _P2PUnoFrutalScreenState();
}

class _P2PUnoFrutalScreenState extends ConsumerState<P2PUnoFrutalScreen> {
  final Random _rng = Random();
  late final Map<String, Uint8List> _fruits;
  late final P2PRoomController _room;

  List<UnoFruitCard> _deck = [];
  List<UnoFruitCard> _hostHand = [];
  List<UnoFruitCard> _guestHand = [];
  final List<UnoFruitCard> _discardPile = [];
  UnoFruitCard _topCard = const UnoFruitCard(suit: 'manzana', value: '1');
  String _activeSuit = 'manzana';
  int _turn = 1; // 1 = Host, 2 = Guest
  int _winner = 0; // 0 = jugando, 1 = Host, 2 = Guest
  String? _banner;
  UnoFruitCard? _pendingWildCard;
  int? _pendingWildIndex;
  bool _isDraggingPlayable = false;
  bool _directionClockwise = true;
  bool _hostSaidUno = false;
  bool _guestSaidUno = false;
  int? _wrongCardIndex;
  Timer? _wrongCardTimer;
  Timer? _botTimer;
  Timer? _bannerTimer;

  List<UnoFruitCard> get _myHand => _room.isHost ? _hostHand : _guestHand;
  int get _rivalCardCount => _room.isHost ? _guestHand.length : _hostHand.length;
  bool get _isMyTurn => _winner == 0 && ((_room.isHost && _turn == 1) || (!_room.isHost && _turn == 2));
  bool get _myUnoPending => _myHand.length == 1 && !(_room.isHost ? _hostSaidUno : _guestSaidUno);
  bool get _rivalUnoCatchable =>
      _rivalCardCount == 1 && !(_room.isHost ? _guestSaidUno : _hostSaidUno);

  @override
  void initState() {
    super.initState();
    _fruits = decodePetFruits(widget.pet);
    _room = P2PRoomController(
      ref: ref,
      couple: widget.couple,
      pet: widget.pet,
      gameKey: 'p2p_uno_frutal',
      onChanged: () {
        if (mounted) setState(() {});
      },
      onMessage: _onP2PMessage,
      onLiveConnected: _onConnected,
      onStartBot: _dealNewMatch,
    );
    _room.connect();
  }

  @override
  void dispose() {
    _botTimer?.cancel();
    _bannerTimer?.cancel();
    _wrongCardTimer?.cancel();
    _room.dispose();
    super.dispose();
  }

  void _onConnected() {
    _botTimer?.cancel();
    if (_room.isHost) {
      _dealNewMatch();
    }
  }

  void _showBanner(String? text) {
    _bannerTimer?.cancel();
    _banner = text;
    if (text != null) {
      _bannerTimer = Timer(const Duration(milliseconds: 1900), () {
        if (mounted) setState(() => _banner = null);
      });
    }
  }

  void _dealNewMatch() {
    _botTimer?.cancel();
    _room.resetRewardFlag();
    _deck = buildUnoFruitDeck(_rng);
    _hostHand = List.generate(7, (_) => _deck.removeLast());
    _guestHand = List.generate(7, (_) => _deck.removeLast());

    UnoFruitCard first = _deck.removeLast();
    while (first.isAction) {
      _deck.insert(0, first);
      first = _deck.removeLast();
    }
    _topCard = first;
    _discardPile
      ..clear()
      ..add(first);
    _activeSuit = first.suit;
    _turn = 1;
    _winner = 0;
    _directionClockwise = true;
    _hostSaidUno = false;
    _guestSaidUno = false;
    _wrongCardIndex = null;
    _showBanner(null);
    _pendingWildCard = null;
    _pendingWildIndex = null;
    _isDraggingPlayable = false;
    _room.resetMusic();

    _broadcastState();
    if (mounted) setState(() {});
  }

  UnoFruitCard _drawFromDeck() {
    if (_deck.isEmpty) {
      _deck = buildUnoFruitDeck(_rng);
    }
    return _deck.removeLast();
  }

  void _broadcastState() {
    if (!_room.isLiveP2P || !_room.isHost) return;
    _room.send({
      't': 'state',
      'h1': _hostHand.map((c) => c.toMap()).toList(),
      'h2': _guestHand.map((c) => c.toMap()).toList(),
      'top': _topCard.toMap(),
      'suit': _activeSuit,
      'turn': _turn,
      'win': _winner,
      'msg': _banner,
      'dir': _directionClockwise ? 1 : 0,
      'u1': _hostSaidUno ? 1 : 0,
      'u2': _guestSaidUno ? 1 : 0,
      'dk': _deck.length,
    });
  }

  void _onP2PMessage(Map<String, dynamic> msg) {
    final t = msg['t'];
    if (t == 'state' && !_room.isHost) {
      final prevWin = _winner;
      _hostHand = ((msg['h1'] as List?) ?? [])
          .whereType<Map<String, dynamic>>()
          .map(UnoFruitCard.fromMap)
          .toList();
      _guestHand = ((msg['h2'] as List?) ?? [])
          .whereType<Map<String, dynamic>>()
          .map(UnoFruitCard.fromMap)
          .toList();
      if (msg['top'] is Map<String, dynamic>) {
        final nextTop = UnoFruitCard.fromMap(msg['top'] as Map<String, dynamic>);
        if (nextTop.suit != _topCard.suit || nextTop.value != _topCard.value) {
          _discardPile.add(nextTop);
          if (_discardPile.length > 5) _discardPile.removeAt(0);
        }
        _topCard = nextTop;
      }
      _activeSuit = (msg['suit'] as String?) ?? _activeSuit;
      _turn = (msg['turn'] as num?)?.toInt() ?? _turn;
      _winner = (msg['win'] as num?)?.toInt() ?? 0;
      _directionClockwise = (msg['dir'] as num?)?.toInt() != 0;
      _hostSaidUno = (msg['u1'] as num?)?.toInt() == 1;
      _guestSaidUno = (msg['u2'] as num?)?.toInt() == 1;
      _showBanner(msg['msg'] as String?);
      _updateUnoTension();
      if (_winner != 0 && prevWin == 0) {
        final iWon = _winner == 2;
        if (iWon) ref.read(audioServiceProvider).playWin();
        _room.claimMatchReward(iWon: iWon);
      } else {
        ref.read(audioServiceProvider).playTap();
      }
      if (mounted) setState(() {});
    } else if (t == 'play' && _room.isHost) {
      final idx = (msg['i'] as num?)?.toInt() ?? -1;
      final chosenSuit = msg['s'] as String?;
      _applyPlayAsHost(player: 2, cardIndex: idx, chosenSuit: chosenSuit);
    } else if (t == 'draw' && _room.isHost) {
      _applyDrawAsHost(player: 2);
    } else if (t == 'uno' && _room.isHost) {
      _applyUnoShoutAsHost(player: 2);
    } else if (t == 'catch' && _room.isHost) {
      _applyCatchUnoAsHost(catcher: 2);
    } else if (t == 'rematch') {
      if (_room.isHost) {
        _dealNewMatch();
      }
    }
  }

  void _triggerPlayCard(int index) {
    if (!_isMyTurn || _pendingWildCard != null) return;
    if (index < 0 || index >= _myHand.length) return;
    final card = _myHand[index];
    if (!card.canPlayOn(_topCard, _activeSuit)) {
      ref.read(audioServiceProvider).playBounce();
      ref.read(audioServiceProvider).hapticMedium();
      _wrongCardTimer?.cancel();
      setState(() => _wrongCardIndex = index);
      _showBanner('No coincide con ${unoSuitName(_activeSuit)} ni ${_topCard.value}');
      _wrongCardTimer = Timer(const Duration(milliseconds: 550), () {
        if (mounted) setState(() => _wrongCardIndex = null);
      });
      return;
    }

    if (card.isWild) {
      ref.read(audioServiceProvider).playTap();
      setState(() {
        _pendingWildCard = card;
        _pendingWildIndex = index;
      });
      return;
    }

    _submitPlay(index, card.suit);
  }

  void _shoutUno() {
    if (!_myUnoPending || _winner != 0) return;
    ref.read(audioServiceProvider).playCombo();
    if (_room.isHost) {
      _applyUnoShoutAsHost(player: 1);
    } else {
      _room.send({'t': 'uno'});
    }
  }

  void _catchRivalUno() {
    if (!_rivalUnoCatchable || _winner != 0) return;
    ref.read(audioServiceProvider).playPowerUp();
    if (_room.isHost) {
      _applyCatchUnoAsHost(catcher: 1);
    } else {
      _room.send({'t': 'catch'});
    }
  }

  void _applyUnoShoutAsHost({required int player}) {
    if (player == 1 && _hostHand.length == 1) {
      _hostSaidUno = true;
      _showBanner('¡UNO!');
    } else if (player == 2 && _guestHand.length == 1) {
      _guestSaidUno = true;
      _showBanner('${_room.rivalName}: ¡UNO!');
    }
    _broadcastState();
    if (mounted) setState(() {});
  }

  void _applyCatchUnoAsHost({required int catcher}) {
    final targetHand = catcher == 1 ? _guestHand : _hostHand;
    final alreadySafe = catcher == 1 ? _guestSaidUno : _hostSaidUno;
    if (targetHand.length != 1 || alreadySafe) return;
    targetHand.add(_drawFromDeck());
    targetHand.add(_drawFromDeck());
    if (catcher == 1) {
      _guestSaidUno = false;
      _showBanner('¡Atrapado! ${_room.rivalName} +2');
    } else {
      _hostSaidUno = false;
      _showBanner('¡Te atraparon sin decir UNO! +2');
    }
    ref.read(audioServiceProvider).playBomb();
    _broadcastState();
    if (mounted) setState(() {});
  }

  void _updateUnoTension() {
    final minCards = min(_hostHand.length, _guestHand.length);
    if (minCards <= 1) {
      _room.setChaosLevel(2);
    } else if (minCards <= 2) {
      _room.setChaosLevel(1);
    }
  }

  void _chooseWildSuit(String suit) {
    final idx = _pendingWildIndex;
    setState(() {
      _pendingWildCard = null;
      _pendingWildIndex = null;
    });
    if (idx != null) {
      _submitPlay(idx, suit);
    }
  }

  void _submitPlay(int index, String suit) {
    ref.read(audioServiceProvider).playWhoosh();
    if (_room.isHost) {
      _applyPlayAsHost(player: 1, cardIndex: index, chosenSuit: suit);
    } else {
      _room.send({'t': 'play', 'i': index, 's': suit});
    }
  }

  void _onTapDraw() {
    if (!_isMyTurn || _pendingWildCard != null) return;
    ref.read(audioServiceProvider).playPop();
    if (_room.isHost) {
      _applyDrawAsHost(player: 1);
    } else {
      _room.send({'t': 'draw'});
    }
  }

  void _applyPlayAsHost({required int player, required int cardIndex, String? chosenSuit}) {
    if (_winner != 0 || _turn != player) return;
    final hand = player == 1 ? _hostHand : _guestHand;
    final rivalHand = player == 1 ? _guestHand : _hostHand;
    if (cardIndex < 0 || cardIndex >= hand.length) return;

    final card = hand[cardIndex];
    if (!card.canPlayOn(_topCard, _activeSuit)) return;

    hand.removeAt(cardIndex);
    _topCard = card;
    _discardPile.add(card);
    if (_discardPile.length > 5) _discardPile.removeAt(0);
    _activeSuit = card.isWild ? (chosenSuit ?? 'manzana') : card.suit;
    String? nextBanner;

    if (hand.isEmpty) {
      _winner = player;
      final iWon = player == 1;
      if (iWon) ref.read(audioServiceProvider).playWin();
      _room.claimMatchReward(iWon: iWon);
      _broadcastState();
      if (mounted) setState(() {});
      return;
    }

    if (hand.length == 1) {
      if (player == 1) {
        _hostSaidUno = false;
      } else {
        _guestSaidUno = false;
        // El Bot grita UNO el 65% de las veces (el 35% se le olvida y puedes atraparlo con +2)
        if (_room.isBotMode && _rng.nextDouble() < 0.65) {
          Timer(const Duration(milliseconds: 950), () {
            if (mounted && _guestHand.length == 1 && !_guestSaidUno && _winner == 0) {
              _applyUnoShoutAsHost(player: 2);
            }
          });
        }
      }
      ref.read(audioServiceProvider).playCombo();
    } else {
      if (player == 1) _hostSaidUno = false;
      if (player == 2) _guestSaidUno = false;
    }

    if (card.value == '+2') {
      rivalHand.add(_drawFromDeck());
      rivalHand.add(_drawFromDeck());
      nextBanner = '+2 · ¡Repites turno!';
      _turn = player;
    } else if (card.value == '+4') {
      for (int k = 0; k < 4; k++) {
        rivalHand.add(_drawFromDeck());
      }
      nextBanner = '+4 · Color ${unoSuitName(_activeSuit)}';
      _turn = player;
    } else if (card.value == 'wild') {
      nextBanner = 'Comodín · ${unoSuitName(_activeSuit)}';
      _turn = player == 1 ? 2 : 1;
    } else if (card.value == 'skip') {
      nextBanner = '¡Salta turno!';
      _turn = player;
    } else if (card.value == 'rev') {
      _directionClockwise = !_directionClockwise;
      nextBanner = '¡Reversa · Repites!';
      _turn = player;
    } else {
      _turn = player == 1 ? 2 : 1;
    }

    _showBanner(nextBanner);
    _updateUnoTension();
    _broadcastState();
    if (mounted) setState(() {});
    _maybeRunBotTurn();
  }

  void _applyDrawAsHost({required int player}) {
    if (_winner != 0 || _turn != player) return;
    final hand = player == 1 ? _hostHand : _guestHand;
    final drawn = _drawFromDeck();
    hand.add(drawn);
    if (!drawn.canPlayOn(_topCard, _activeSuit)) {
      _showBanner(player == 1 ? 'Robaste carta' : '${_room.rivalName} robó carta');
      _turn = player == 1 ? 2 : 1;
    } else {
      _showBanner(player == 1 ? '¡Carta jugable!' : '${_room.rivalName} robó y juega');
    }
    _broadcastState();
    if (mounted) setState(() {});
    _maybeRunBotTurn();
  }

  void _maybeRunBotTurn() {
    if (!_room.isBotMode || _winner != 0 || _turn != 2) return;
    _botTimer?.cancel();
    _botTimer = Timer(const Duration(milliseconds: 820), () {
      if (!mounted || !_room.isBotMode || _winner != 0 || _turn != 2) return;
      final playable = <int>[];
      for (int i = 0; i < _guestHand.length; i++) {
        if (_guestHand[i].canPlayOn(_topCard, _activeSuit)) {
          playable.add(i);
        }
      }
      if (playable.isNotEmpty) {
        // Priorizar cartas no-comodín y guardar comodines para cuando hagan falta
        final nonWild = playable.where((i) => !_guestHand[i].isWild).toList();
        final pool = nonWild.isNotEmpty ? nonWild : playable;
        final chosenIdx = pool[_rng.nextInt(pool.length)];
        final card = _guestHand[chosenIdx];
        String suit = card.suit;
        if (card.isWild) {
          final counts = <String, int>{};
          for (final c in _guestHand) {
            if (!c.isWild) counts[c.suit] = (counts[c.suit] ?? 0) + 1;
          }
          suit = counts.isEmpty
              ? kUnoFruitSuits[_rng.nextInt(4)]
              : (counts.entries.toList()..sort((a, b) => b.value.compareTo(a.value))).first.key;
        }
        _applyPlayAsHost(player: 2, cardIndex: chosenIdx, chosenSuit: suit);
      } else {
        _applyDrawAsHost(player: 2);
      }
    });
  }

  void _requestRematch() {
    if (_room.isHost) {
      _dealNewMatch();
    } else {
      _room.send({'t': 'rematch'});
    }
  }

  @override
  Widget build(BuildContext context) {
    final iWon = (_room.isHost && _winner == 1) || (!_room.isHost && _winner == 2);
    final activeColor = unoSuitColor(_activeSuit);

    return Scaffold(
      backgroundColor: const Color(0xFF2E5339),
      body: SafeArea(
        child: Stack(
          children: [
            // Tablero dibujado estilo mesa de cartas artesanal
            Positioned.fill(
              child: CustomPaint(
                painter: _UnoDoodleTablePainter(
                  activeColor: activeColor,
                  clockwise: _directionClockwise,
                  isMyTurn: _isMyTurn,
                ),
              ),
            ),

            Column(
              children: [
                P2PTopBar(
                  room: _room,
                  onClose: () => Navigator.of(context).pop(),
                  myScore: _myHand.length,
                  rivalScore: _rivalCardCount,
                  centerLabel: _isMyTurn ? 'Tu turno' : 'Turno de ${_room.rivalName}',
                ),

                // Mano en abanico del rival arriba
                Padding(
                  padding: const EdgeInsets.only(top: 4, bottom: 2),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      SizedBox(
                        width: min(_rivalCardCount, 8) * 18.0 + 36,
                        height: 54,
                        child: Stack(
                          alignment: Alignment.center,
                          children: [
                            for (int i = 0; i < min(_rivalCardCount, 8); i++)
                              Transform.translate(
                                offset: Offset((i - (min(_rivalCardCount, 8) - 1) / 2) * 17.0, 0),
                                child: Transform.rotate(
                                  angle: (i - (min(_rivalCardCount, 8) - 1) / 2) * 0.08,
                                  child: Container(
                                    width: 34,
                                    height: 48,
                                    decoration: BoxDecoration(
                                      color: GarabuTheme.deepEspresso,
                                      borderRadius: BorderRadius.circular(8),
                                      border: Border.all(color: const Color(0xFFFFF8E1), width: 1.8),
                                      boxShadow: [
                                        BoxShadow(
                                          color: Colors.black.withValues(alpha: 0.25),
                                          blurRadius: 4,
                                          offset: const Offset(0, 2),
                                        ),
                                      ],
                                    ),
                                    child: Center(
                                      child: Container(
                                        width: 18,
                                        height: 26,
                                        decoration: BoxDecoration(
                                          color: const Color(0xFFFF8F00).withValues(alpha: 0.85),
                                          borderRadius: BorderRadius.circular(6),
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                        decoration: BoxDecoration(
                          color: _rivalCardCount == 1
                              ? const Color(0xFFE53935)
                              : const Color(0xFFFFF8E1),
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(color: GarabuTheme.deepEspresso, width: 1.6),
                        ),
                        child: Text(
                          _rivalCardCount == 1 ? '¡UNO!' : '$_rivalCardCount cartas',
                          style: TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w900,
                            color: _rivalCardCount == 1 ? Colors.white : GarabuTheme.deepEspresso,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),

                // Mesa central con DragTarget para soltar cualquier carta arrastrada
                Expanded(
                  child: DragTarget<int>(
                    onWillAcceptWithDetails: (details) {
                      final idx = details.data;
                      return _isMyTurn && idx >= 0 && idx < _myHand.length;
                    },
                    onAcceptWithDetails: (details) {
                      setState(() => _isDraggingPlayable = false);
                      _triggerPlayCard(details.data);
                    },
                    builder: (context, candidateData, rejectedData) {
                      final isHovering = candidateData.isNotEmpty;
                      return Center(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            // Banner temporal de acción (+2, +4, Salta, Reversa, UNO)
                            SizedBox(
                              height: 34,
                              child: _banner != null
                                  ? Center(
                                      child: Container(
                                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 5),
                                        decoration: BoxDecoration(
                                          color: activeColor,
                                          borderRadius: BorderRadius.circular(16),
                                          border: Border.all(color: Colors.white, width: 2),
                                          boxShadow: [
                                            BoxShadow(
                                              color: Colors.black.withValues(alpha: 0.25),
                                              blurRadius: 8,
                                            ),
                                          ],
                                        ),
                                        child: Text(
                                          _banner!,
                                          style: const TextStyle(
                                            color: Colors.white,
                                            fontWeight: FontWeight.w900,
                                            fontSize: 13.5,
                                          ),
                                        ),
                                      ),
                                    )
                                  : const SizedBox.shrink(),
                            ),
                            const SizedBox(height: 6),
                            Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                // Mazo para robar (sin brillar ni sugerir cuándo robar)
                                GestureDetector(
                                  onTap: _onTapDraw,
                                  child: Container(
                                    width: 88,
                                    height: 128,
                                    decoration: BoxDecoration(
                                      color: GarabuTheme.deepEspresso,
                                      borderRadius: BorderRadius.circular(16),
                                      border: Border.all(
                                        color: const Color(0xFFFFF8E1),
                                        width: 2.2,
                                      ),
                                      boxShadow: [
                                        BoxShadow(
                                          color: Colors.black.withValues(alpha: 0.30),
                                          blurRadius: 10,
                                          offset: const Offset(0, 5),
                                        ),
                                      ],
                                    ),
                                    child: Column(
                                      mainAxisAlignment: MainAxisAlignment.center,
                                      children: [
                                        GarabuPetAvatar(
                                          pet: widget.pet,
                                          size: 46,
                                          emotion: PetEmotion.happy,
                                        ),
                                        const SizedBox(height: 6),
                                        Container(
                                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                                          decoration: BoxDecoration(
                                            color: Colors.white.withValues(alpha: 0.16),
                                            borderRadius: BorderRadius.circular(10),
                                          ),
                                          child: const Text(
                                            'ROBAR',
                                            style: TextStyle(
                                              fontSize: 10.5,
                                              fontWeight: FontWeight.w900,
                                              color: Colors.white,
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 24),

                                // Pila de descarte con cartas previas inclinadas + halo de soltar
                                AnimatedContainer(
                                  duration: const Duration(milliseconds: 160),
                                  padding: const EdgeInsets.all(8),
                                  decoration: BoxDecoration(
                                    borderRadius: BorderRadius.circular(22),
                                    color: isHovering
                                        ? Colors.white.withValues(alpha: 0.25)
                                        : (_isDraggingPlayable
                                            ? Colors.white.withValues(alpha: 0.12)
                                            : Colors.transparent),
                                    border: Border.all(
                                      color: isHovering
                                          ? const Color(0xFFFFEE58)
                                          : (_isDraggingPlayable
                                              ? Colors.white.withValues(alpha: 0.55)
                                              : Colors.transparent),
                                      width: 2.5,
                                    ),
                                  ),
                                  child: SizedBox(
                                    width: 108,
                                    height: 146,
                                    child: Stack(
                                      alignment: Alignment.center,
                                      children: [
                                        for (int i = 0; i < _discardPile.length; i++)
                                          Transform.rotate(
                                            angle: i == _discardPile.length - 1
                                                ? 0.0
                                                : ((i.isEven ? -1 : 1) * (0.12 + (i % 2) * 0.05)),
                                            child: _buildUnoCardWidget(
                                              _discardPile[i],
                                              overrideColor: i == _discardPile.length - 1
                                                  ? activeColor
                                                  : null,
                                              width: 98,
                                              height: 138,
                                            ),
                                          ),
                                      ],
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 12),

                            // Indicador de color/fruta activa + instrucción minimalista
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                              decoration: BoxDecoration(
                                color: const Color(0xFFFFF8E1),
                                borderRadius: BorderRadius.circular(18),
                                border: Border.all(color: activeColor, width: 2.2),
                                boxShadow: [
                                  BoxShadow(
                                    color: Colors.black.withValues(alpha: 0.18),
                                    blurRadius: 6,
                                  ),
                                ],
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  GarabuFruitSprite(
                                    fruitKey: _activeSuit,
                                    decodedFruits: _fruits,
                                    pet: widget.pet,
                                    size: 22,
                                  ),
                                  const SizedBox(width: 6),
                                  Container(
                                    width: 11,
                                    height: 11,
                                    decoration: BoxDecoration(
                                      color: activeColor,
                                      shape: BoxShape.circle,
                                      border: Border.all(color: GarabuTheme.deepEspresso, width: 1),
                                    ),
                                  ),
                                  const SizedBox(width: 6),
                                  Text(
                                    unoSuitName(_activeSuit),
                                    style: const TextStyle(
                                      fontSize: 12.5,
                                      fontWeight: FontWeight.w900,
                                      color: GarabuTheme.deepEspresso,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      );
                    },
                  ),
                ),

                // Selector de color/fruta al jugar Comodín o +4
                if (_pendingWildCard != null)
                  Container(
                    margin: const EdgeInsets.symmetric(horizontal: 18, vertical: 6),
                    padding: const EdgeInsets.fromLTRB(14, 10, 14, 12),
                    decoration: BoxDecoration(
                      color: const Color(0xFFFFF8E1),
                      borderRadius: BorderRadius.circular(22),
                      border: Border.all(color: GarabuTheme.deepEspresso, width: 2.4),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withValues(alpha: 0.28),
                          blurRadius: 12,
                        ),
                      ],
                    ),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Text(
                          'Elige el siguiente color',
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w900,
                            color: GarabuTheme.deepEspresso,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                          children: [
                            for (final suit in kUnoFruitSuits)
                              GestureDetector(
                                onTap: () => _chooseWildSuit(suit),
                                child: Column(
                                  children: [
                                    Container(
                                      width: 52,
                                      height: 52,
                                      decoration: BoxDecoration(
                                        color: unoSuitColor(suit).withValues(alpha: 0.22),
                                        shape: BoxShape.circle,
                                        border: Border.all(color: unoSuitColor(suit), width: 3),
                                      ),
                                      padding: const EdgeInsets.all(7),
                                      child: GarabuFruitSprite(
                                        fruitKey: suit,
                                        decodedFruits: _fruits,
                                        pet: widget.pet,
                                        size: 34,
                                      ),
                                    ),
                                    const SizedBox(height: 3),
                                    Text(
                                      unoSuitName(suit),
                                      style: TextStyle(
                                        fontSize: 10.5,
                                        fontWeight: FontWeight.w800,
                                        color: unoSuitColor(suit),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                          ],
                        ),
                      ],
                    ),
                  ),

                // Botones tácticos de ¡UNO! / ¡Atrapar +2!
                if (_myUnoPending || _rivalUnoCatchable)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 4),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        if (_myUnoPending)
                          ElevatedButton.icon(
                            onPressed: _shoutUno,
                            icon: const Icon(Icons.campaign_rounded, size: 18),
                            label: const Text('¡UNO!', style: TextStyle(fontWeight: FontWeight.w900)),
                            style: ElevatedButton.styleFrom(
                              backgroundColor: const Color(0xFFE53935),
                              foregroundColor: Colors.white,
                              elevation: 4,
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                            ),
                          ),
                        if (_rivalUnoCatchable) ...[
                          if (_myUnoPending) const SizedBox(width: 10),
                          ElevatedButton.icon(
                            onPressed: _catchRivalUno,
                            icon: const Icon(Icons.gavel_rounded, size: 18),
                            label: const Text('¡Atrapar +2!',
                                style: TextStyle(fontWeight: FontWeight.w900)),
                            style: ElevatedButton.styleFrom(
                              backgroundColor: const Color(0xFFFFA000),
                              foregroundColor: GarabuTheme.deepEspresso,
                              elevation: 4,
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),

                // Mano del jugador: SIN ayudas ni cartas atenuadas; todas arrastrables para que tú leas tu mano
                SizedBox(
                  height: 152,
                  child: ListView.separated(
                    padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
                    scrollDirection: Axis.horizontal,
                    itemCount: _myHand.length,
                    separatorBuilder: (_, __) => const SizedBox(width: 8),
                    itemBuilder: (context, i) {
                      final card = _myHand[i];
                      final isWrong = _wrongCardIndex == i;
                      final cardWidget = AnimatedContainer(
                        duration: const Duration(milliseconds: 140),
                        transform: Matrix4.translationValues(isWrong ? 6 : 0, isWrong ? -4 : 0, 0),
                        child: _buildUnoCardWidget(
                          card,
                          width: 82,
                          height: 118,
                          highlightPlayable: false,
                        ),
                      );

                      if (!_isMyTurn) {
                        return cardWidget;
                      }

                      return Draggable<int>(
                        data: i,
                        affinity: Axis.vertical,
                        onDragStarted: () {
                          ref.read(audioServiceProvider).hapticSelection();
                          setState(() => _isDraggingPlayable = true);
                        },
                        onDraggableCanceled: (_, __) {
                          if (mounted) setState(() => _isDraggingPlayable = false);
                        },
                        onDragCompleted: () {
                          if (mounted) setState(() => _isDraggingPlayable = false);
                        },
                        feedback: Material(
                          color: Colors.transparent,
                          child: Transform.scale(
                            scale: 1.10,
                            child: _buildUnoCardWidget(
                              card,
                              width: 86,
                              height: 124,
                              highlightPlayable: false,
                            ),
                          ),
                        ),
                        childWhenDragging: Opacity(
                          opacity: 0.22,
                          child: _buildUnoCardWidget(card, width: 82, height: 118),
                        ),
                        child: GestureDetector(
                          onTap: () => _triggerPlayCard(i),
                          child: cardWidget,
                        ),
                      );
                    },
                  ),
                ),
              ],
            ),

            if (!_room.isReadyToPlay) P2PWaitingOverlay(room: _room),
            if (_winner != 0)
              P2PResultOverlay(
                title: iWon ? '¡Ganaste UNO Frutal!' : '¡Ganó ${_room.rivalName}!',
                scoreLine: iWon ? '0 cartas' : '${_myHand.length} cartas',
                iWon: iWon,
                onRematch: _requestRematch,
                onExit: () => Navigator.of(context).pop(),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildUnoCardWidget(
    UnoFruitCard card, {
    Color? overrideColor,
    required double width,
    required double height,
    bool highlightPlayable = false,
  }) {
    final bg = card.isWild ? (overrideColor ?? const Color(0xFF263238)) : unoSuitColor(card.suit);

    String cornerLabel;
    IconData? actionIcon;
    switch (card.value) {
      case 'skip':
        cornerLabel = '⊘';
        actionIcon = Icons.block_rounded;
        break;
      case 'rev':
        cornerLabel = '⇄';
        actionIcon = Icons.sync_rounded;
        break;
      case 'wild':
        cornerLabel = '★';
        break;
      case '+4':
        cornerLabel = '+4';
        break;
      case '+2':
        cornerLabel = '+2';
        break;
      default:
        cornerLabel = card.value;
    }

    return Container(
      width: width,
      height: height,
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(15),
        border: Border.all(
          color: highlightPlayable ? const Color(0xFFFFEE58) : const Color(0xFFFFF8E1),
          width: highlightPlayable ? 3.0 : 2.4,
        ),
        boxShadow: [
          BoxShadow(
            color: highlightPlayable
                ? const Color(0xFFFFEE58).withValues(alpha: 0.42)
                : Colors.black.withValues(alpha: 0.28),
            blurRadius: highlightPlayable ? 10 : 6,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      padding: const EdgeInsets.all(5),
      child: Stack(
        children: [
          // Óvalo diagonal clásico de carta UNO
          Center(
            child: Transform.rotate(
              angle: -0.32,
              child: Container(
                width: width * 0.74,
                height: height * 0.64,
                decoration: BoxDecoration(
                  color: const Color(0xFFFFFDF7),
                  borderRadius: BorderRadius.circular(width * 0.36),
                  border: Border.all(
                    color: GarabuTheme.deepEspresso.withValues(alpha: 0.22),
                    width: 1.4,
                  ),
                ),
              ),
            ),
          ),

          // Contenido central claro (rueda de 4 colores para Comodín/+4, fruta + número o icono de acción)
          Center(
            child: card.isWild
                ? SizedBox(
                    width: width * 0.58,
                    height: width * 0.58,
                    child: Stack(
                      alignment: Alignment.center,
                      children: [
                        CustomPaint(
                          size: Size(width * 0.56, width * 0.56),
                          painter: _WildWheelPainter(),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(color: GarabuTheme.deepEspresso, width: 1.5),
                          ),
                          child: Text(
                            card.value == '+4' ? '+4' : 'WILD',
                            style: TextStyle(
                              fontSize: card.value == '+4' ? 14 : 9.5,
                              fontWeight: FontWeight.w900,
                              color: GarabuTheme.deepEspresso,
                            ),
                          ),
                        ),
                      ],
                    ),
                  )
                : Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      GarabuFruitSprite(
                        fruitKey: card.suit,
                        decodedFruits: _fruits,
                        pet: widget.pet,
                        size: width * 0.36,
                      ),
                      const SizedBox(height: 1),
                      if (actionIcon != null)
                        Icon(actionIcon, size: width * 0.28, color: bg)
                      else
                        Text(
                          cornerLabel,
                          style: TextStyle(
                            fontSize: card.value == '+2' ? 19 : 22,
                            fontWeight: FontWeight.w900,
                            color: bg,
                            height: 1.0,
                          ),
                        ),
                    ],
                  ),
          ),

          // Índices de esquinas
          Positioned(
            top: 1,
            left: 3,
            child: Text(
              cornerLabel,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 13,
                fontWeight: FontWeight.w900,
                shadows: [Shadow(color: Colors.black38, blurRadius: 2)],
              ),
            ),
          ),
          Positioned(
            bottom: 1,
            right: 3,
            child: Text(
              cornerLabel,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 13,
                fontWeight: FontWeight.w900,
                shadows: [Shadow(color: Colors.black38, blurRadius: 2)],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _UnoDoodleTablePainter extends CustomPainter {
  final Color activeColor;
  final bool clockwise;
  final bool isMyTurn;

  const _UnoDoodleTablePainter({
    required this.activeColor,
    required this.clockwise,
    required this.isMyTurn,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;

    // Fondo de mesa de madera cálida alrededor del tapete
    canvas.drawRect(
      Rect.fromLTWH(0, 0, w, h),
      Paint()
        ..shader = const RadialGradient(
          colors: [Color(0xFF3E6B48), Color(0xFF23422D)],
          radius: 0.9,
        ).createShader(Rect.fromLTWH(0, 0, w, h)),
    );

    // Tapete ovalado dibujado a mano con borde cosido
    final feltRect = Rect.fromLTWH(16, 56, w - 32, h - 180);
    final feltRRect = RRect.fromRectAndRadius(feltRect, const Radius.circular(42));
    canvas.drawRRect(feltRRect, Paint()..color = const Color(0xFF356343));
    canvas.drawRRect(
      feltRRect,
      Paint()
        ..color = const Color(0xFFFFF8E1).withValues(alpha: 0.35)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.6,
    );

    // Anillo central del color activo
    final center = Offset(w * 0.5, h * 0.45);
    canvas.drawCircle(
      center,
      min(w, h) * 0.30,
      Paint()
        ..color = activeColor.withValues(alpha: isMyTurn ? 0.24 : 0.14)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 5.0,
    );

    // Arcos de dirección de turno
    final arcPaint = Paint()
      ..color = const Color(0xFFFFF8E1).withValues(alpha: 0.28)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.4
      ..strokeCap = StrokeCap.round;
    final r = min(w, h) * 0.34;
    canvas.drawArc(Rect.fromCircle(center: center, radius: r), -0.7, 1.4, false, arcPaint);
    canvas.drawArc(Rect.fromCircle(center: center, radius: r), pi - 0.7, 1.4, false, arcPaint);

    // Flechitas sutiles según dirección
    final arrowDir = clockwise ? 1.0 : -1.0;
    for (final baseAngle in [0.7 * arrowDir, pi + 0.7 * arrowDir]) {
      final tip = Offset(center.dx + cos(baseAngle) * r, center.dy + sin(baseAngle) * r);
      canvas.drawCircle(tip, 3.2, Paint()..color = const Color(0xFFFFF8E1).withValues(alpha: 0.45));
    }
  }

  @override
  bool shouldRepaint(covariant _UnoDoodleTablePainter oldDelegate) =>
      oldDelegate.activeColor != activeColor ||
      oldDelegate.clockwise != clockwise ||
      oldDelegate.isMyTurn != isMyTurn;
}

class _WildWheelPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    const colors = [
      Color(0xFFE53935),
      Color(0xFFF9A825),
      Color(0xFF43A047),
      Color(0xFF8E24AA),
    ];
    for (int i = 0; i < 4; i++) {
      canvas.drawArc(
        rect,
        i * (pi / 2),
        pi / 2,
        true,
        Paint()..color = colors[i],
      );
    }
    canvas.drawOval(
      rect,
      Paint()
        ..color = GarabuTheme.deepEspresso
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.0,
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
