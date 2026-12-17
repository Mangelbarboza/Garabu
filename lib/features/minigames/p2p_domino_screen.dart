import 'dart:async';
import 'dart:math';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/l10n/app_strings.dart';
import '../../core/services/audio_service.dart';
import '../../core/theme/garabu_theme.dart';
import '../../core/widgets/notebook_background.dart';
import '../lobby/domain/couple_model.dart';
import '../pet/domain/pet_model.dart';
import 'widgets/p2p_game_shell.dart';

class DominoTile {
  final int a;
  final int b;

  const DominoTile(this.a, this.b);

  int get sum => a + b;
  bool get isDouble => a == b;
  DominoTile flipped() => DominoTile(b, a);
  bool matches(int val) => a == val || b == val;

  List<int> toList() => [a, b];
  static DominoTile fromList(List<dynamic> raw) =>
      DominoTile((raw[0] as num).toInt(), (raw[1] as num).toInt());

  @override
  bool operator ==(Object other) =>
      other is DominoTile &&
      ((a == other.a && b == other.b) || (a == other.b && b == other.a));

  @override
  int get hashCode => min(a, b) * 10 + max(a, b);
}

class P2PDominoScreen extends ConsumerStatefulWidget {
  final PetModel pet;
  final CoupleModel couple;

  const P2PDominoScreen({super.key, required this.pet, required this.couple});

  @override
  ConsumerState<P2PDominoScreen> createState() => _P2PDominoScreenState();
}

class _P2PDominoScreenState extends ConsumerState<P2PDominoScreen> {
  final Random _rng = Random();
  final ScrollController _chainScroll = ScrollController();
  late final P2PRoomController _room;

  List<DominoTile> _hostHand = [];
  List<DominoTile> _guestHand = [];
  List<DominoTile> _boneyard = [];
  final List<DominoTile> _chain = [];

  int _turn = 1; // 1 = Host, 2 = Guest
  int _consecutivePasses = 0;
  int _winner = 0; // 0 playing, 1 Host, 2 Guest, 3 Draw
  bool _snapFlash = false;
  String? _toastText;
  Timer? _toastTimer;
  Timer? _botTimer;

  int get _myId => _room.isHost ? 1 : 2;
  List<DominoTile> get _myHand => _myId == 1 ? _hostHand : _guestHand;
  List<DominoTile> get _rivalHand => _myId == 1 ? _guestHand : _hostHand;
  bool get _isMyTurn => _room.isReadyToPlay && _winner == 0 && _turn == _myId;

  int? get _leftEnd => _chain.isEmpty ? null : _chain.first.a;
  int? get _rightEnd => _chain.isEmpty ? null : _chain.last.b;

  bool _canPlayOnLeft(DominoTile t) => _chain.isEmpty || t.matches(_leftEnd!);
  bool _canPlayOnRight(DominoTile t) => _chain.isEmpty || t.matches(_rightEnd!);
  bool _canPlayTile(DominoTile t) => _canPlayOnLeft(t) || _canPlayOnRight(t);

  @override
  void initState() {
    super.initState();
    _room = P2PRoomController(
      ref: ref,
      couple: widget.couple,
      pet: widget.pet,
      gameKey: 'p2p_domino',
      onChanged: () {
        if (mounted) setState(() {});
      },
      onMessage: _onP2PMessage,
      onLiveConnected: _onConnected,
      onStartBot: _dealAndSync,
    );
    _room.connect();
  }

  @override
  void dispose() {
    _botTimer?.cancel();
    _toastTimer?.cancel();
    _chainScroll.dispose();
    _room.dispose();
    super.dispose();
  }

  void _onConnected() {
    if (_room.isHost) {
      _dealAndSync();
    }
  }

  void _dealAndSync() {
    _botTimer?.cancel();
    _room.resetRewardFlag();
    _room.resetMusic();
    final deck = <DominoTile>[
      for (int i = 0; i <= 6; i++)
        for (int j = i; j <= 6; j++) DominoTile(i, j),
    ]..shuffle(_rng);

    setState(() {
      _hostHand = deck.sublist(0, 7);
      _guestHand = deck.sublist(7, 14);
      _boneyard = deck.sublist(14);
      _chain.clear();
      _turn = 1;
      _consecutivePasses = 0;
      _winner = 0;
    });

    if (_room.isHost && _room.isLiveP2P) {
      _room.send({
        't': 'deal',
        'h1': _hostHand.map((e) => e.toList()).toList(),
        'h2': _guestHand.map((e) => e.toList()).toList(),
        'pool': _boneyard.map((e) => e.toList()).toList(),
      });
    }
  }

  void _showToast(String text) {
    _toastTimer?.cancel();
    setState(() => _toastText = text);
    _toastTimer = Timer(const Duration(milliseconds: 1400), () {
      if (mounted) setState(() => _toastText = null);
    });
  }

  void _onP2PMessage(Map<String, dynamic> msg) {
    final t = msg['t'];
    if (t == 'deal' && !_room.isHost) {
      _room.resetRewardFlag();
      _room.resetMusic();
      setState(() {
        _hostHand = ((msg['h1'] as List?) ?? []).map((e) => DominoTile.fromList(e as List)).toList();
        _guestHand = ((msg['h2'] as List?) ?? []).map((e) => DominoTile.fromList(e as List)).toList();
        _boneyard = ((msg['pool'] as List?) ?? []).map((e) => DominoTile.fromList(e as List)).toList();
        _chain.clear();
        _turn = 1;
        _consecutivePasses = 0;
        _winner = 0;
      });
    } else if (t == 'play') {
      final tile = DominoTile((msg['a'] as num).toInt(), (msg['b'] as num).toInt());
      final onLeft = msg['l'] == 1;
      final player = (msg['p'] as num).toInt();
      _applyPlay(tile: tile, onLeft: onLeft, player: player);
    } else if (t == 'draw') {
      final player = (msg['p'] as num).toInt();
      _applyDraw(player: player);
    } else if (t == 'pass') {
      final player = (msg['p'] as num).toInt();
      _applyPass(player: player);
    }
  }

  void _commitPlay(DominoTile tile, {required bool onLeft}) {
    if (!_isMyTurn) return;
    if (onLeft && !_canPlayOnLeft(tile)) return;
    if (!onLeft && !_canPlayOnRight(tile)) return;
    if (_room.isLiveP2P) {
      _room.send({'t': 'play', 'a': tile.a, 'b': tile.b, 'l': onLeft ? 1 : 0, 'p': _myId});
    }
    _applyPlay(tile: tile, onLeft: onLeft, player: _myId);
  }

  void _commitDrawOrPass() {
    if (!_isMyTurn) return;
    if (_boneyard.isNotEmpty) {
      if (_room.isLiveP2P) _room.send({'t': 'draw', 'p': _myId});
      _applyDraw(player: _myId);
    } else {
      if (_room.isLiveP2P) _room.send({'t': 'pass', 'p': _myId});
      _applyPass(player: _myId);
    }
  }

  void _applyPlay({required DominoTile tile, required bool onLeft, required int player}) {
    if (_winner != 0 || _turn != player) return;
    final hand = player == 1 ? _hostHand : _guestHand;
    final idx = hand.indexOf(tile);
    if (idx == -1) return;

    DominoTile oriented = tile;
    if (_chain.isNotEmpty) {
      if (onLeft) {
        final target = _leftEnd!;
        if (tile.b == target) {
          oriented = tile;
        } else if (tile.a == target) {
          oriented = tile.flipped();
        } else {
          return;
        }
      } else {
        final target = _rightEnd!;
        if (tile.a == target) {
          oriented = tile;
        } else if (tile.b == target) {
          oriented = tile.flipped();
        } else {
          return;
        }
      }
    }

    ref.read(audioServiceProvider).playClack();
    setState(() {
      hand.removeAt(idx);
      if (_chain.isEmpty || !onLeft) {
        _chain.add(oriented);
      } else {
        _chain.insert(0, oriented);
      }
      _consecutivePasses = 0;
      _snapFlash = true;

      if (hand.isEmpty) {
        _winner = player;
        final iWon = _winner == _myId;
        if (iWon) ref.read(audioServiceProvider).playWin();
        _room.claimMatchReward(iWon: iWon);
      } else {
        _turn = player == 1 ? 2 : 1;
      }
    });

    Future.delayed(const Duration(milliseconds: 220), () {
      if (mounted) setState(() => _snapFlash = false);
    });

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_chainScroll.hasClients) {
        _chainScroll.animateTo(
          onLeft ? 0 : _chainScroll.position.maxScrollExtent,
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOut,
        );
      }
    });

    _updateDominoTension();
    if (_room.isBotMode && _winner == 0 && _turn == 2) {
      _scheduleBotTurn();
    }
  }

  void _applyDraw({required int player}) {
    if (_winner != 0 || _turn != player || _boneyard.isEmpty) return;
    ref.read(audioServiceProvider).playPop();
    setState(() {
      final tile = _boneyard.removeLast();
      if (player == 1) {
        _hostHand.add(tile);
      } else {
        _guestHand.add(tile);
      }
    });
    if (_room.isBotMode && _winner == 0 && _turn == 2) {
      _scheduleBotTurn();
    }
  }

  void _applyPass({required int player}) {
    if (_winner != 0 || _turn != player) return;
    final s = ref.read(appStringsProvider);
    ref.read(audioServiceProvider).playTap();
    setState(() {
      _consecutivePasses++;
      if (_consecutivePasses >= 2) {
        // Juego trancado -> gana quien tenga menos puntos en la mano
        final sum1 = _hostHand.fold(0, (a, t) => a + t.sum);
        final sum2 = _guestHand.fold(0, (a, t) => a + t.sum);
        if (sum1 == sum2) {
          _winner = 3;
        } else {
          _winner = sum1 < sum2 ? 1 : 2;
        }
        final iWon = _winner == _myId;
        if (iWon) ref.read(audioServiceProvider).playWin();
        _room.claimMatchReward(iWon: iWon, isDraw: _winner == 3);
      } else {
        _turn = player == 1 ? 2 : 1;
      }
    });
    _showToast(s.tr('Paso de turno', 'Passed turn'));
    if (_room.isBotMode && _winner == 0 && _turn == 2) {
      _scheduleBotTurn();
    }
  }

  void _updateDominoTension() {
    final s = ref.read(appStringsProvider);
    final minLeft = min(_hostHand.length, _guestHand.length);
    if (minLeft == 1) {
      _room.setChaosLevel(2, label: s.tr('¡Última Ficha!', 'Last Tile!'));
    } else if (minLeft <= 2) {
      _room.setChaosLevel(1, label: s.tr('¡Cierre de Dominó!', 'Closing In!'));
    }
  }

  void _scheduleBotTurn() {
    _botTimer?.cancel();
    _botTimer = Timer(const Duration(milliseconds: 620), () {
      if (!mounted || !_room.isBotMode || _winner != 0 || _turn != 2) return;
      final playable = _guestHand.where(_canPlayTile).toList();
      if (playable.isNotEmpty) {
        playable.sort((a, b) => b.sum.compareTo(a.sum));
        final pick = playable.first;
        final canL = _canPlayOnLeft(pick);
        _applyPlay(tile: pick, onLeft: canL, player: 2);
      } else if (_boneyard.isNotEmpty) {
        _applyDraw(player: 2);
      } else {
        _applyPass(player: 2);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final s = ref.watch(appStringsProvider);
    final iWon = _winner == _myId;
    final isDraw = _winner == 3;
    final hasAnyPlayable = _myHand.any(_canPlayTile);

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
                    rivalScore: _rivalHand.length,
                  ),
                  // Estado compacto + Pozo
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 2),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: 0.94),
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(
                              color: _isMyTurn ? const Color(0xFF2E7D32) : GarabuTheme.warmSand,
                              width: 1.5,
                            ),
                          ),
                          child: Text(
                            _toastText ??
                                (_isMyTurn
                                    ? s.tr('Arrastra o toca una ficha', 'Drag or tap a tile')
                                    : s.tr('Turno de ${_room.rivalName}', '${_room.rivalName}\'s turn')),
                            style: const TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w800,
                              color: GarabuTheme.deepEspresso,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                          decoration: BoxDecoration(
                            color: const Color(0xFFFFF8E1),
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(color: GarabuTheme.warmSand),
                          ),
                          child: Text(
                            s.tr('Pozo: ${_boneyard.length}', 'Pool: ${_boneyard.length}'),
                            style: const TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.bold,
                              color: GarabuTheme.primaryBrown,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),

                  // Fichas ocultas del rival arriba
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    child: Wrap(
                      spacing: 4,
                      alignment: WrapAlignment.center,
                      children: List.generate(
                        min(_rivalHand.length, 10),
                        (_) => Container(
                          width: 18,
                          height: 30,
                          decoration: BoxDecoration(
                            color: const Color(0xFF5D4037),
                            borderRadius: BorderRadius.circular(5),
                            border: Border.all(color: GarabuTheme.deepEspresso, width: 1.2),
                          ),
                        ),
                      ),
                    ),
                  ),

                  // Mesa central de Dominó con extremos DragTarget izquierdo y derecho
                  Expanded(
                    child: Container(
                      margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                      decoration: BoxDecoration(
                        color: const Color(0xFF2E6B4F),
                        borderRadius: BorderRadius.circular(24),
                        border: Border.all(
                          color: _snapFlash ? const Color(0xFFFFD54F) : const Color(0xFF5D4037),
                          width: _snapFlash ? 4.0 : 3.0,
                        ),
                      ),
                      child: _chain.isEmpty
                          ? DragTarget<DominoTile>(
                              onWillAcceptWithDetails: (_) => _isMyTurn,
                              onAcceptWithDetails: (d) => _commitPlay(d.data, onLeft: false),
                              builder: (ctx, cand, _) => Center(
                                child: Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
                                  decoration: BoxDecoration(
                                    color: cand.isNotEmpty
                                        ? const Color(0xFFFFF59D).withValues(alpha: 0.9)
                                        : Colors.white.withValues(alpha: 0.16),
                                    borderRadius: BorderRadius.circular(18),
                                    border: Border.all(color: Colors.white54, width: 1.8),
                                  ),
                                  child: Text(
                                    s.tr('Suelta la primera ficha aquí', 'Drop first tile here'),
                                    style: TextStyle(
                                      fontSize: 13.5,
                                      fontWeight: FontWeight.bold,
                                      color: cand.isNotEmpty ? GarabuTheme.deepEspresso : Colors.white,
                                    ),
                                  ),
                                ),
                              ),
                            )
                          : Center(
                              child: SingleChildScrollView(
                                controller: _chainScroll,
                                scrollDirection: Axis.horizontal,
                                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    _buildEndDropZone(
                                      isLeft: true,
                                      neededVal: _leftEnd!,
                                    ),
                                    const SizedBox(width: 6),
                                    for (final t in _chain)
                                      Padding(
                                        padding: const EdgeInsets.symmetric(horizontal: 2),
                                        child: _DominoTileWidget(
                                          tile: t,
                                          horizontal: !t.isDouble,
                                          scale: 0.86,
                                        ),
                                      ),
                                    const SizedBox(width: 6),
                                    _buildEndDropZone(
                                      isLeft: false,
                                      neededVal: _rightEnd!,
                                    ),
                                  ],
                                ),
                              ),
                            ),
                    ),
                  ),

                  // Botón de Robar / Pasar cuando no hay jugada posible
                  if (_isMyTurn && !hasAnyPlayable)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 6),
                      child: ElevatedButton.icon(
                        onPressed: _commitDrawOrPass,
                        icon: Icon(_boneyard.isNotEmpty ? Icons.add_circle_outline : Icons.skip_next_rounded, size: 18),
                        label: Text(
                          _boneyard.isNotEmpty
                              ? s.tr('Robar del pozo', 'Draw from pool')
                              : s.tr('Pasar turno', 'Pass turn'),
                          style: const TextStyle(fontWeight: FontWeight.bold),
                        ),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: const Color(0xFFFF8F00),
                          foregroundColor: Colors.white,
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                        ),
                      ),
                    ),

                  // Mano del jugador con fichas arrastrables
                  Container(
                    height: 112,
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.94),
                      borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
                      border: Border.all(color: GarabuTheme.warmSand),
                    ),
                    child: ListView.separated(
                      scrollDirection: Axis.horizontal,
                      itemCount: _myHand.length,
                      separatorBuilder: (_, __) => const SizedBox(width: 8),
                      itemBuilder: (_, i) {
                        final tile = _myHand[i];
                        final playable = _isMyTurn && _canPlayTile(tile);
                        final tileWidget = GestureDetector(
                          onTap: playable
                              ? () {
                                  final canL = _canPlayOnLeft(tile);
                                  final canR = _canPlayOnRight(tile);
                                  _commitPlay(tile, onLeft: canL && !canR);
                                }
                              : null,
                          child: Opacity(
                            opacity: playable ? 1.0 : 0.62,
                            child: _DominoTileWidget(
                              tile: tile,
                              horizontal: false,
                              highlighted: playable,
                            ),
                          ),
                        );

                        if (!playable) return Center(child: tileWidget);
                        return Center(
                          child: Draggable<DominoTile>(
                            data: tile,
                            feedback: Material(
                              color: Colors.transparent,
                              child: Transform.scale(
                                scale: 1.12,
                                child: _DominoTileWidget(
                                  tile: tile,
                                  horizontal: false,
                                  highlighted: true,
                                ),
                              ),
                            ),
                            childWhenDragging: Opacity(
                              opacity: 0.25,
                              child: _DominoTileWidget(tile: tile, horizontal: false),
                            ),
                            child: tileWidget,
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
                  title: isDraw
                      ? s.tr('¡Empate en Dominó!', 'Dominoes Draw!')
                      : (iWon
                          ? s.tr('¡Ganaste Dominó!', 'You Won Dominoes!')
                          : s.tr('¡Ganó ${_room.rivalName}!', '${_room.rivalName} Won!')),
                  scoreLine: s.tr(
                    '${_myHand.length} — ${_rivalHand.length} fichas',
                    '${_myHand.length} — ${_rivalHand.length} tiles',
                  ),
                  iWon: iWon,
                  isDraw: isDraw,
                  onExit: () => Navigator.of(context).pop(),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildEndDropZone({required bool isLeft, required int neededVal}) {
    return DragTarget<DominoTile>(
      onWillAcceptWithDetails: (d) =>
          _isMyTurn && (isLeft ? _canPlayOnLeft(d.data) : _canPlayOnRight(d.data)),
      onAcceptWithDetails: (d) => _commitPlay(d.data, onLeft: isLeft),
      builder: (context, cand, _) {
        final active = cand.isNotEmpty;
        return AnimatedContainer(
          duration: const Duration(milliseconds: 140),
          width: 44,
          height: 44,
          decoration: BoxDecoration(
            color: active
                ? const Color(0xFFFFD54F)
                : Colors.white.withValues(alpha: 0.16),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: active ? Colors.white : Colors.white54,
              width: active ? 2.4 : 1.5,
            ),
          ),
          child: Center(
            child: Text(
              '$neededVal',
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w900,
                color: active ? GarabuTheme.deepEspresso : Colors.white,
              ),
            ),
          ),
        );
      },
    );
  }
}

class _DominoTileWidget extends StatelessWidget {
  final DominoTile tile;
  final bool horizontal;
  final bool highlighted;
  final double scale;

  const _DominoTileWidget({
    required this.tile,
    required this.horizontal,
    this.highlighted = false,
    this.scale = 1.0,
  });

  @override
  Widget build(BuildContext context) {
    final w = (horizontal ? 72.0 : 42.0) * scale;
    final h = (horizontal ? 42.0 : 82.0) * scale;
    return Container(
      width: w,
      height: h,
      decoration: BoxDecoration(
        color: const Color(0xFFFFFDF7),
        borderRadius: BorderRadius.circular(8 * scale),
        border: Border.all(
          color: highlighted ? const Color(0xFF2E7D32) : GarabuTheme.deepEspresso,
          width: highlighted ? 2.4 : 1.6,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.14),
            blurRadius: 4,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: horizontal
          ? Row(
              children: [
                Expanded(child: _PipFace(value: tile.a)),
                Container(width: 1.5, height: h * 0.72, color: GarabuTheme.warmSand),
                Expanded(child: _PipFace(value: tile.b)),
              ],
            )
          : Column(
              children: [
                Expanded(child: _PipFace(value: tile.a)),
                Container(height: 1.5, width: w * 0.72, color: GarabuTheme.warmSand),
                Expanded(child: _PipFace(value: tile.b)),
              ],
            ),
    );
  }
}

class _PipFace extends StatelessWidget {
  final int value;
  const _PipFace({required this.value});

  @override
  Widget build(BuildContext context) {
    return CustomPaint(painter: _PipPainter(value));
  }
}

class _PipPainter extends CustomPainter {
  final int value;
  const _PipPainter(this.value);

  static const Map<int, List<Offset>> _pipCoords = {
    0: [],
    1: [Offset(0.5, 0.5)],
    2: [Offset(0.28, 0.28), Offset(0.72, 0.72)],
    3: [Offset(0.26, 0.26), Offset(0.5, 0.5), Offset(0.74, 0.74)],
    4: [Offset(0.28, 0.28), Offset(0.72, 0.28), Offset(0.28, 0.72), Offset(0.72, 0.72)],
    5: [Offset(0.26, 0.26), Offset(0.74, 0.26), Offset(0.5, 0.5), Offset(0.26, 0.74), Offset(0.74, 0.74)],
    6: [
      Offset(0.28, 0.22),
      Offset(0.72, 0.22),
      Offset(0.28, 0.50),
      Offset(0.72, 0.50),
      Offset(0.28, 0.78),
      Offset(0.72, 0.78),
    ],
  };

  @override
  void paint(Canvas canvas, Size size) {
    final pts = _pipCoords[value] ?? const [];
    final paint = Paint()..color = GarabuTheme.deepEspresso;
    final r = (min(size.width, size.height) * 0.11).clamp(2.2, 3.8);
    for (final p in pts) {
      canvas.drawCircle(Offset(p.dx * size.width, p.dy * size.height), r, paint);
    }
  }

  @override
  bool shouldRepaint(covariant _PipPainter oldDelegate) => oldDelegate.value != value;
}
