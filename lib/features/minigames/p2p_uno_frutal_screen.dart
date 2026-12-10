import 'dart:async';
import 'dart:math';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/services/audio_service.dart';
import '../../core/theme/garabu_theme.dart';
import '../../core/widgets/notebook_background.dart';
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
      return GarabuTheme.deepEspresso;
  }
}

class UnoFruitCard {
  final String suit; // 'manzana' | 'banano' | 'pera' | 'uva' | 'wild'
  final String value; // '1'..'7' | 'skip' | '+2' | 'wild' | '+4'

  const UnoFruitCard({required this.suit, required this.value});

  bool get isWild => suit == 'wild';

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
    for (int n = 1; n <= 7; n++) {
      deck.add(UnoFruitCard(suit: suit, value: '$n'));
      deck.add(UnoFruitCard(suit: suit, value: '$n'));
    }
    deck.add(UnoFruitCard(suit: suit, value: 'skip'));
    deck.add(UnoFruitCard(suit: suit, value: 'skip'));
    deck.add(UnoFruitCard(suit: suit, value: '+2'));
    deck.add(UnoFruitCard(suit: suit, value: '+2'));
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

  // Estado autoritativo (en Host / Bot) y sincronizado por P2P
  List<UnoFruitCard> _deck = [];
  List<UnoFruitCard> _hostHand = [];
  List<UnoFruitCard> _guestHand = [];
  UnoFruitCard _topCard = const UnoFruitCard(suit: 'manzana', value: '1');
  String _activeSuit = 'manzana';
  int _turn = 1; // 1 = Host, 2 = Guest
  int _winner = 0; // 0 = jugando, 1 = Host, 2 = Guest
  String? _banner;
  UnoFruitCard? _pendingWildCard;
  int? _pendingWildIndex;
  Timer? _botTimer;

  List<UnoFruitCard> get _myHand => _room.isHost ? _hostHand : _guestHand;
  int get _rivalCardCount => _room.isHost ? _guestHand.length : _hostHand.length;
  bool get _isMyTurn => _winner == 0 && ((_room.isHost && _turn == 1) || (!_room.isHost && _turn == 2));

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
    _room.dispose();
    super.dispose();
  }

  void _onConnected() {
    _botTimer?.cancel();
    if (_room.isHost) {
      _dealNewMatch();
    }
  }

  void _dealNewMatch() {
    _botTimer?.cancel();
    _room.resetRewardFlag();
    _deck = buildUnoFruitDeck(_rng);
    _hostHand = List.generate(7, (_) => _deck.removeLast());
    _guestHand = List.generate(7, (_) => _deck.removeLast());
    // Carta inicial numérica (evita arrancar con +4)
    UnoFruitCard first = _deck.removeLast();
    while (first.isWild || first.value == '+2' || first.value == 'skip') {
      _deck.insert(0, first);
      first = _deck.removeLast();
    }
    _topCard = first;
    _activeSuit = first.suit;
    _turn = 1;
    _winner = 0;
    _banner = null;
    _pendingWildCard = null;
    _pendingWildIndex = null;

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
        _topCard = UnoFruitCard.fromMap(msg['top'] as Map<String, dynamic>);
      }
      _activeSuit = (msg['suit'] as String?) ?? _activeSuit;
      _turn = (msg['turn'] as num?)?.toInt() ?? _turn;
      _winner = (msg['win'] as num?)?.toInt() ?? 0;
      _banner = msg['msg'] as String?;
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
    } else if (t == 'rematch') {
      if (_room.isHost) {
        _dealNewMatch();
      }
    }
  }

  void _onTapCard(int index) {
    if (!_isMyTurn || _pendingWildCard != null) return;
    final card = _myHand[index];
    if (!card.canPlayOn(_topCard, _activeSuit)) return;

    if (card.isWild) {
      setState(() {
        _pendingWildCard = card;
        _pendingWildIndex = index;
      });
      return;
    }

    _submitPlay(index, card.suit);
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
    ref.read(audioServiceProvider).playMerge();
    if (_room.isHost) {
      _applyPlayAsHost(player: 1, cardIndex: index, chosenSuit: suit);
    } else {
      _room.send({'t': 'play', 'i': index, 's': suit});
    }
  }

  void _onTapDraw() {
    if (!_isMyTurn || _pendingWildCard != null) return;
    ref.read(audioServiceProvider).playTap();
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
    _activeSuit = card.isWild ? (chosenSuit ?? 'manzana') : card.suit;
    _banner = null;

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
      _banner = '¡UNO!';
      ref.read(audioServiceProvider).playCoin();
    }

    if (card.value == '+2') {
      rivalHand.add(_drawFromDeck());
      rivalHand.add(_drawFromDeck());
      _banner = '+2';
      // En 2 jugadores, +2 salta al rival y vuelves a tirar
      _turn = player;
    } else if (card.value == '+4') {
      for (int k = 0; k < 4; k++) {
        rivalHand.add(_drawFromDeck());
      }
      _banner = '+4';
      _turn = player;
    } else if (card.value == 'skip') {
      _banner = '¡Salta!';
      _turn = player;
    } else {
      _turn = player == 1 ? 2 : 1;
    }

    _broadcastState();
    if (mounted) setState(() {});
    _maybeRunBotTurn();
  }

  void _applyDrawAsHost({required int player}) {
    if (_winner != 0 || _turn != player) return;
    final hand = player == 1 ? _hostHand : _guestHand;
    final drawn = _drawFromDeck();
    hand.add(drawn);
    _banner = null;
    // Si la carta robada no se puede jugar, pasa turno
    if (!drawn.canPlayOn(_topCard, _activeSuit)) {
      _turn = player == 1 ? 2 : 1;
    }
    _broadcastState();
    if (mounted) setState(() {});
    _maybeRunBotTurn();
  }

  void _maybeRunBotTurn() {
    if (!_room.isBotMode || _winner != 0 || _turn != 2) return;
    _botTimer?.cancel();
    _botTimer = Timer(const Duration(milliseconds: 780), () {
      if (!mounted || !_room.isBotMode || _winner != 0 || _turn != 2) return;
      final playable = <int>[];
      for (int i = 0; i < _guestHand.length; i++) {
        if (_guestHand[i].canPlayOn(_topCard, _activeSuit)) {
          playable.add(i);
        }
      }
      if (playable.isNotEmpty) {
        final chosenIdx = playable[_rng.nextInt(playable.length)];
        final card = _guestHand[chosenIdx];
        String suit = card.suit;
        if (card.isWild) {
          // El bot elige el palo del que más cartas tiene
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
                    myScore: _myHand.length,
                    rivalScore: _rivalCardCount,
                    centerLabel: _isMyTurn ? 'Tu turno' : 'Turno de ${_room.rivalName}',
                  ),

                  // Mano oculta del rival arriba
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 6),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        for (int i = 0; i < min(_rivalCardCount, 9); i++)
                          Transform.translate(
                            offset: Offset((i - min(_rivalCardCount, 9) / 2) * -8.0, 0),
                            child: Container(
                              width: 34,
                              height: 48,
                              decoration: BoxDecoration(
                                color: GarabuTheme.primaryBrown,
                                borderRadius: BorderRadius.circular(8),
                                border: Border.all(color: Colors.white, width: 1.8),
                              ),
                              child: const Center(
                                child: Icon(Icons.favorite_rounded, size: 14, color: Colors.white70),
                              ),
                            ),
                          ),
                        const SizedBox(width: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                          decoration: BoxDecoration(
                            color: _rivalCardCount == 1 ? const Color(0xFFE53935) : Colors.white,
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(color: GarabuTheme.warmSand),
                          ),
                          child: Text(
                            _rivalCardCount == 1 ? '¡UNO!' : '$_rivalCardCount',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.bold,
                              color: _rivalCardCount == 1 ? Colors.white : GarabuTheme.deepEspresso,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),

                  // Mesa central: Mazo para robar + Carta superior + Indicador de fruta activa
                  Expanded(
                    child: Center(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (_banner != null)
                            Padding(
                              padding: const EdgeInsets.only(bottom: 10),
                              child: Container(
                                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 5),
                                decoration: BoxDecoration(
                                  color: activeColor,
                                  borderRadius: BorderRadius.circular(14),
                                ),
                                child: Text(
                                  _banner!,
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontWeight: FontWeight.w900,
                                    fontSize: 14,
                                  ),
                                ),
                              ),
                            ),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              // Mazo para robar carta
                              GestureDetector(
                                onTap: _onTapDraw,
                                child: AnimatedContainer(
                                  duration: const Duration(milliseconds: 180),
                                  width: 86,
                                  height: 124,
                                  decoration: BoxDecoration(
                                    color: GarabuTheme.deepEspresso,
                                    borderRadius: BorderRadius.circular(16),
                                    border: Border.all(
                                      color: _isMyTurn ? const Color(0xFFFFD54F) : Colors.white,
                                      width: _isMyTurn ? 3 : 2,
                                    ),
                                    boxShadow: [
                                      BoxShadow(
                                        color: Colors.black.withValues(alpha: 0.14),
                                        blurRadius: 10,
                                        offset: const Offset(0, 4),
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
                                      const Icon(Icons.add_circle_outline_rounded, color: Colors.white, size: 22),
                                    ],
                                  ),
                                ),
                              ),
                              const SizedBox(width: 24),
                              // Carta superior activa
                              _buildUnoCardWidget(_topCard, overrideColor: activeColor, width: 96, height: 136),
                            ],
                          ),
                          const SizedBox(height: 14),
                          // Chip de color/fruta activa
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                            decoration: BoxDecoration(
                              color: activeColor.withValues(alpha: 0.14),
                              borderRadius: BorderRadius.circular(18),
                              border: Border.all(color: activeColor, width: 1.8),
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
                                  width: 12,
                                  height: 12,
                                  decoration: BoxDecoration(color: activeColor, shape: BoxShape.circle),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),

                  // Selector de color al lanzar Comodín / +4
                  if (_pendingWildCard != null)
                    Container(
                      margin: const EdgeInsets.symmetric(horizontal: 20, vertical: 6),
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(color: GarabuTheme.primaryBrown, width: 2),
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                        children: [
                          for (final suit in kUnoFruitSuits)
                            GestureDetector(
                              onTap: () => _chooseWildSuit(suit),
                              child: Container(
                                width: 52,
                                height: 52,
                                decoration: BoxDecoration(
                                  color: unoSuitColor(suit).withValues(alpha: 0.18),
                                  shape: BoxShape.circle,
                                  border: Border.all(color: unoSuitColor(suit), width: 2.5),
                                ),
                                padding: const EdgeInsets.all(8),
                                child: GarabuFruitSprite(
                                  fruitKey: suit,
                                  decodedFruits: _fruits,
                                  pet: widget.pet,
                                  size: 34,
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),

                  // Mano del jugador abajo (desplazable horizontalmente)
                  SizedBox(
                    height: 148,
                    child: ListView.separated(
                      padding: const EdgeInsets.fromLTRB(16, 10, 16, 16),
                      scrollDirection: Axis.horizontal,
                      itemCount: _myHand.length,
                      separatorBuilder: (_, __) => const SizedBox(width: 8),
                      itemBuilder: (context, i) {
                        final card = _myHand[i];
                        final canPlay = _isMyTurn && card.canPlayOn(_topCard, _activeSuit);
                        return GestureDetector(
                          onTap: () => _onTapCard(i),
                          child: AnimatedContainer(
                            duration: const Duration(milliseconds: 160),
                            transform: Matrix4.translationValues(0, canPlay ? -10 : 0, 0),
                            child: Opacity(
                              opacity: (!_isMyTurn || canPlay) ? 1.0 : 0.52,
                              child: _buildUnoCardWidget(card, width: 78, height: 112),
                            ),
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
      ),
    );
  }

  Widget _buildUnoCardWidget(
    UnoFruitCard card, {
    Color? overrideColor,
    required double width,
    required double height,
  }) {
    final bg = card.isWild ? (overrideColor ?? const Color(0xFF37474F)) : unoSuitColor(card.suit);
    final label = card.value == 'skip'
        ? '⊘'
        : (card.value == 'wild' ? '★' : card.value);

    return Container(
      width: width,
      height: height,
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: Colors.white, width: 2.5),
        boxShadow: [
          BoxShadow(
            color: bg.withValues(alpha: 0.3),
            blurRadius: 7,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      padding: const EdgeInsets.all(6),
      child: Column(
        children: [
          Align(
            alignment: Alignment.topLeft,
            child: Text(
              label,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 13,
                fontWeight: FontWeight.w900,
              ),
            ),
          ),
          Expanded(
            child: Center(
              child: Container(
                width: width * 0.66,
                height: width * 0.66,
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.92),
                  shape: BoxShape.circle,
                ),
                padding: const EdgeInsets.all(5),
                child: card.value == '+4'
                    ? GarabuPetAvatar(pet: widget.pet, size: width * 0.5)
                    : GarabuFruitSprite(
                        fruitKey: card.isWild ? 'agua' : card.suit,
                        decodedFruits: _fruits,
                        pet: widget.pet,
                        size: width * 0.5,
                      ),
              ),
            ),
          ),
          Align(
            alignment: Alignment.bottomRight,
            child: Text(
              label,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 13,
                fontWeight: FontWeight.w900,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
