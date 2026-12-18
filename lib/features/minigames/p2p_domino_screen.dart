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

/// Posición calculada de una ficha dentro de la cadena serpenteante en 2D.
class _PlacedDomino {
  final int chainIndex;
  final DominoTile displayTile; // Ya orientado visualmente (izq->der o arr->abajo)
  final bool horizontal;
  final Rect rect;

  const _PlacedDomino({
    required this.chainIndex,
    required this.displayTile,
    required this.horizontal,
    required this.rect,
  });
}

class _SnakeBoardLayout {
  final List<_PlacedDomino> placed;
  final Rect leftDropRect;
  final Rect rightDropRect;
  final Size contentSize;

  const _SnakeBoardLayout({
    required this.placed,
    required this.leftDropRect,
    required this.rightDropRect,
    required this.contentSize,
  });
}

/// Calcula el acomodo serpenteante en 2D de toda la cadena de dominó para ver la mesa completa sin scroll.
_SnakeBoardLayout _computeSnakeLayout(List<DominoTile> chain) {
  const double longSide = 68.0;
  const double shortSide = 36.0;
  const double gap = 3.0;
  const double dropSize = 44.0;
  const int maxPerRow = 5;

  if (chain.isEmpty) {
    return const _SnakeBoardLayout(
      placed: [],
      leftDropRect: Rect.fromLTWH(0, 0, dropSize, dropSize),
      rightDropRect: Rect.fromLTWH(0, 0, dropSize, dropSize),
      contentSize: Size(140, 90),
    );
  }

  final placed = <_PlacedDomino>[];
  double cursorX = 0;
  double cursorY = 0;
  int dir = 1; // 1 = izquierda -> derecha, -1 = derecha -> izquierda
  int inRow = 0;

  double minX = 0, minY = 0, maxX = 0, maxY = 0;
  void expandBounds(Rect r) {
    if (placed.isEmpty) {
      minX = r.left;
      minY = r.top;
      maxX = r.right;
      maxY = r.bottom;
    } else {
      minX = min(minX, r.left);
      minY = min(minY, r.top);
      maxX = max(maxX, r.right);
      maxY = max(maxY, r.bottom);
    }
  }

  for (int i = 0; i < chain.length; i++) {
    final t = chain[i];
    final isTurn = inRow == maxPerRow;

    if (isTurn) {
      // Ficha bisagra vertical bajando a la siguiente fila
      final prev = placed.last.rect;
      final turnX = dir == 1 ? prev.right - shortSide : prev.left;
      final turnY = prev.bottom + gap;
      final rect = Rect.fromLTWH(turnX, turnY, shortSide, longSide);
      expandBounds(rect);
      placed.add(_PlacedDomino(
        chainIndex: i,
        displayTile: t, // a arriba conecta con fila anterior, b abajo conecta con siguiente fila
        horizontal: false,
        rect: rect,
      ));
      dir = -dir;
      inRow = 0;
      cursorY = rect.bottom + gap;
      cursorX = dir == 1 ? rect.left : rect.right;
      continue;
    }

    final isHoriz = !t.isDouble;
    final w = isHoriz ? longSide : shortSide;
    final h = isHoriz ? shortSide : longSide;

    double left;
    double top;
    if (i == 0) {
      left = 0;
      top = -h / 2;
      cursorX = left + w + gap;
      cursorY = 0;
    } else if (inRow == 0) {
      // Primera ficha después de bajar la bisagra vertical
      final prev = placed.last.rect;
      if (dir == 1) {
        left = prev.left;
        top = prev.bottom + gap;
        cursorX = left + w + gap;
      } else {
        left = prev.right - w;
        top = prev.bottom + gap;
        cursorX = left - gap;
      }
      cursorY = top + h / 2;
    } else {
      if (dir == 1) {
        left = cursorX;
        cursorX = left + w + gap;
      } else {
        left = cursorX - w;
        cursorX = left - gap;
      }
      top = cursorY - h / 2;
    }

    final rect = Rect.fromLTWH(left, top, w, h);
    expandBounds(rect);
    // Si vamos de derecha a izquierda, invertimos visualmente a/b para que las mitades pegadas coincidan
    final display = (dir == -1 && isHoriz) ? t.flipped() : t;
    placed.add(_PlacedDomino(
      chainIndex: i,
      displayTile: display,
      horizontal: isHoriz,
      rect: rect,
    ));
    inRow++;
  }

  // Zonas de soltar pegadas visualmente a la cabeza izquierda (índice 0) y a la cola derecha (último)
  final first = placed.first.rect;
  final leftDrop = Rect.fromCenter(
    center: Offset(first.left - dropSize * 0.62, first.center.dy),
    width: dropSize,
    height: dropSize,
  );

  final last = placed.last;
  late Rect rightDrop;
  if (!last.horizontal && inRow == 0) {
    // Acabamos de bajar una bisagra -> el siguiente extremo va justo debajo
    rightDrop = Rect.fromCenter(
      center: Offset(last.rect.center.dx, last.rect.bottom + dropSize * 0.62),
      width: dropSize,
      height: dropSize,
    );
  } else if (dir == 1) {
    rightDrop = Rect.fromCenter(
      center: Offset(last.rect.right + dropSize * 0.62, last.rect.center.dy),
      width: dropSize,
      height: dropSize,
    );
  } else {
    rightDrop = Rect.fromCenter(
      center: Offset(last.rect.left - dropSize * 0.62, last.rect.center.dy),
      width: dropSize,
      height: dropSize,
    );
  }

  minX = min(minX, min(leftDrop.left, rightDrop.left)) - 14;
  minY = min(minY, min(leftDrop.top, rightDrop.top)) - 14;
  maxX = max(maxX, max(leftDrop.right, rightDrop.right)) + 14;
  maxY = max(maxY, max(leftDrop.bottom, rightDrop.bottom)) + 14;

  final shift = Offset(-minX, -minY);
  return _SnakeBoardLayout(
    placed: placed
        .map(
          (p) => _PlacedDomino(
            chainIndex: p.chainIndex,
            displayTile: p.displayTile,
            horizontal: p.horizontal,
            rect: p.rect.shift(shift),
          ),
        )
        .toList(),
    leftDropRect: leftDrop.shift(shift),
    rightDropRect: rightDrop.shift(shift),
    contentSize: Size(max(120, maxX - minX), max(100, maxY - minY)),
  );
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
  late final P2PRoomController _room;

  List<DominoTile> _hostHand = [];
  List<DominoTile> _guestHand = [];
  List<DominoTile> _boneyard = [];
  final List<DominoTile> _chain = [];

  int _turn = 1; // 1 = Host, 2 = Guest
  int _consecutivePasses = 0;
  int _winner = 0; // 0 playing, 1 Host, 2 Guest, 3 Draw
  int? _lastPlayedChainIdx;
  DominoTile? _pendingBothSidesTile; // Cuando una ficha tocada sirve en ambos extremos
  DominoTile? _draggingTile;
  int? _wrongHandIdx;
  String? _toastText;
  Timer? _toastTimer;
  Timer? _wrongTimer;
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
    _wrongTimer?.cancel();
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
      _lastPlayedChainIdx = null;
      _pendingBothSidesTile = null;
      _draggingTile = null;
      _wrongHandIdx = null;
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
        _lastPlayedChainIdx = null;
        _pendingBothSidesTile = null;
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

  void _onTapHandTile(int handIndex) {
    if (!_isMyTurn || handIndex < 0 || handIndex >= _myHand.length) return;
    final tile = _myHand[handIndex];
    if (_chain.isEmpty) {
      _commitPlay(tile, onLeft: false);
      return;
    }

    final canL = _canPlayOnLeft(tile);
    final canR = _canPlayOnRight(tile);
    if (!canL && !canR) {
      ref.read(audioServiceProvider).playBounce();
      ref.read(audioServiceProvider).hapticMedium();
      _wrongTimer?.cancel();
      setState(() {
        _wrongHandIdx = handIndex;
        _pendingBothSidesTile = null;
      });
      _showToast(
        ref.read(appStringsProvider).tr(
              'No encaja con $_leftEnd ni $_rightEnd',
              'Does not match $_leftEnd or $_rightEnd',
            ),
      );
      _wrongTimer = Timer(const Duration(milliseconds: 450), () {
        if (mounted) setState(() => _wrongHandIdx = null);
      });
      return;
    }

    if (canL && canR && _leftEnd != _rightEnd) {
      ref.read(audioServiceProvider).playTap();
      setState(() => _pendingBothSidesTile = tile);
      return;
    }

    _commitPlay(tile, onLeft: canL && !canR);
  }

  void _commitPlay(DominoTile tile, {required bool onLeft}) {
    if (!_isMyTurn) return;
    if (onLeft && !_canPlayOnLeft(tile)) return;
    if (!onLeft && !_canPlayOnRight(tile)) return;
    setState(() {
      _pendingBothSidesTile = null;
      _draggingTile = null;
    });
    if (_room.isLiveP2P) {
      _room.send({'t': 'play', 'a': tile.a, 'b': tile.b, 'l': onLeft ? 1 : 0, 'p': _myId});
    }
    _applyPlay(tile: tile, onLeft: onLeft, player: _myId);
  }

  void _commitDrawOrPass() {
    if (!_isMyTurn) return;
    setState(() => _pendingBothSidesTile = null);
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
    ref.read(audioServiceProvider).hapticLight();
    setState(() {
      hand.removeAt(idx);
      if (_chain.isEmpty || !onLeft) {
        _chain.add(oriented);
        _lastPlayedChainIdx = _chain.length - 1;
      } else {
        _chain.insert(0, oriented);
        _lastPlayedChainIdx = 0;
      }
      _consecutivePasses = 0;
      _pendingBothSidesTile = null;

      if (hand.isEmpty) {
        _winner = player;
        final iWon = _winner == _myId;
        if (iWon) ref.read(audioServiceProvider).playWin();
        _room.claimMatchReward(iWon: iWon);
      } else {
        _turn = player == 1 ? 2 : 1;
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
    _botTimer = Timer(const Duration(milliseconds: 780), () {
      if (!mounted || !_room.isBotMode || _winner != 0 || _turn != 2) return;
      final playable = _guestHand.where(_canPlayTile).toList();
      if (playable.isNotEmpty) {
        // El Bot prioriza soltar fichas con mayor puntaje (mulas altas primero)
        playable.sort((a, b) => b.sum.compareTo(a.sum));
        final chosen = playable.first;
        final canL = _canPlayOnLeft(chosen);
        final canR = _canPlayOnRight(chosen);
        _applyPlay(tile: chosen, onLeft: canL && (!canR || _rng.nextBool()), player: 2);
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
    final snake = _computeSnakeLayout(_chain);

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
                    centerLabel: _isMyTurn
                        ? s.tr('Tu turno · Pozo: ${_boneyard.length}', 'Your turn · Pool: ${_boneyard.length}')
                        : s.tr('Turno de ${_room.rivalName}', '${_room.rivalName}\'s turn'),
                  ),

                  // Fichas boca abajo del rival + botón de Pozo/Pasar discreto en la cabecera
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
                    child: Row(
                      children: [
                        Expanded(
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: List.generate(
                              min(_rivalHand.length, 9),
                              (_) => Container(
                                width: 17,
                                height: 28,
                                margin: const EdgeInsets.symmetric(horizontal: 2),
                                decoration: BoxDecoration(
                                  color: const Color(0xFF4E342E),
                                  borderRadius: BorderRadius.circular(5),
                                  border: Border.all(color: const Color(0xFFFFF8E1), width: 1.2),
                                ),
                                child: Center(
                                  child: Container(
                                    width: 5,
                                    height: 5,
                                    decoration: const BoxDecoration(
                                      color: Color(0xFFD7A86E),
                                      shape: BoxShape.circle,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                        // Botón de Pozo / Pasar (siempre accesible en tu turno sin sugerirte jugada)
                        GestureDetector(
                          onTap: _isMyTurn ? _commitDrawOrPass : null,
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
                            decoration: BoxDecoration(
                              color: _isMyTurn ? GarabuTheme.primaryBrown : GarabuTheme.warmSand,
                              borderRadius: BorderRadius.circular(14),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  _boneyard.isNotEmpty
                                      ? Icons.style_rounded
                                      : Icons.skip_next_rounded,
                                  size: 15,
                                  color: Colors.white,
                                ),
                                const SizedBox(width: 5),
                                Text(
                                  _boneyard.isNotEmpty
                                      ? s.tr('Robar (${_boneyard.length})', 'Draw (${_boneyard.length})')
                                      : s.tr('Pasar', 'Pass'),
                                  style: const TextStyle(
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w900,
                                    color: Colors.white,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),

                  // Mesa central de Dominó 2D serpenteante (todo el tablero visible sin scroll)
                  Expanded(
                    child: Container(
                      margin: const EdgeInsets.fromLTRB(12, 4, 12, 6),
                      decoration: BoxDecoration(
                        gradient: const RadialGradient(
                          colors: [Color(0xFF2F7A57), Color(0xFF1E523A)],
                          radius: 0.92,
                        ),
                        borderRadius: BorderRadius.circular(24),
                        border: Border.all(color: const Color(0xFF5D4037), width: 3.5),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withValues(alpha: 0.16),
                            blurRadius: 10,
                            offset: const Offset(0, 4),
                          ),
                        ],
                      ),
                      clipBehavior: Clip.antiAlias,
                      child: Stack(
                        children: [
                          if (_chain.isEmpty)
                            DragTarget<DominoTile>(
                              onWillAcceptWithDetails: (_) => _isMyTurn,
                              onAcceptWithDetails: (d) => _commitPlay(d.data, onLeft: false),
                              builder: (ctx, cand, _) => Center(
                                child: AnimatedContainer(
                                  duration: const Duration(milliseconds: 140),
                                  padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 14),
                                  decoration: BoxDecoration(
                                    color: cand.isNotEmpty
                                        ? const Color(0xFFFFF59D).withValues(alpha: 0.92)
                                        : Colors.white.withValues(alpha: 0.14),
                                    borderRadius: BorderRadius.circular(20),
                                    border: Border.all(
                                      color: cand.isNotEmpty ? Colors.white : Colors.white54,
                                      width: 2.0,
                                    ),
                                  ),
                                  child: Text(
                                    s.tr('Arrastra o toca tu primera ficha', 'Drag or tap your first tile'),
                                    style: TextStyle(
                                      fontSize: 14,
                                      fontWeight: FontWeight.w800,
                                      color: cand.isNotEmpty
                                          ? GarabuTheme.deepEspresso
                                          : Colors.white,
                                    ),
                                  ),
                                ),
                              ),
                            )
                          else
                            Positioned.fill(
                              child: Padding(
                                padding: const EdgeInsets.all(10),
                                child: FittedBox(
                                  fit: BoxFit.contain,
                                  child: SizedBox(
                                    width: snake.contentSize.width,
                                    height: snake.contentSize.height,
                                    child: Stack(
                                      clipBehavior: Clip.none,
                                      children: [
                                        // Todas las fichas colocadas en la serpiente 2D
                                        for (final p in snake.placed)
                                          Positioned.fromRect(
                                            rect: p.rect,
                                            child: _DominoTileWidget(
                                              tile: p.displayTile,
                                              horizontal: p.horizontal,
                                              isLatest: p.chainIndex == _lastPlayedChainIdx,
                                            ),
                                          ),

                                        // Extremo izquierdo interactivo (DragTarget + tap si eligiendo)
                                        Positioned.fromRect(
                                          rect: snake.leftDropRect,
                                          child: _buildEndDropZone(
                                            isLeft: true,
                                            neededVal: _leftEnd!,
                                          ),
                                        ),

                                        // Extremo derecho interactivo
                                        Positioned.fromRect(
                                          rect: snake.rightDropRect,
                                          child: _buildEndDropZone(
                                            isLeft: false,
                                            neededVal: _rightEnd!,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                            ),

                          // Al arrastrar una ficha, facilita soltarla en la mitad izquierda o derecha de la mesa
                          if (_draggingTile != null && _chain.isNotEmpty)
                            Positioned.fill(
                              child: Row(
                                children: [
                                  Expanded(
                                    child: DragTarget<DominoTile>(
                                      onWillAcceptWithDetails: (d) =>
                                          _isMyTurn && _canPlayOnLeft(d.data),
                                      onAcceptWithDetails: (d) =>
                                          _commitPlay(d.data, onLeft: true),
                                      builder: (_, cand, __) => AnimatedContainer(
                                        duration: const Duration(milliseconds: 120),
                                        color: cand.isNotEmpty
                                            ? const Color(0xFFFFD54F).withValues(alpha: 0.16)
                                            : Colors.transparent,
                                        alignment: Alignment.topLeft,
                                        padding: const EdgeInsets.all(12),
                                        child: cand.isNotEmpty
                                            ? _sideTag(s.tr('Extremo $_leftEnd', 'End $_leftEnd'))
                                            : const SizedBox.shrink(),
                                      ),
                                    ),
                                  ),
                                  Expanded(
                                    child: DragTarget<DominoTile>(
                                      onWillAcceptWithDetails: (d) =>
                                          _isMyTurn && _canPlayOnRight(d.data),
                                      onAcceptWithDetails: (d) =>
                                          _commitPlay(d.data, onLeft: false),
                                      builder: (_, cand, __) => AnimatedContainer(
                                        duration: const Duration(milliseconds: 120),
                                        color: cand.isNotEmpty
                                            ? const Color(0xFFFFD54F).withValues(alpha: 0.16)
                                            : Colors.transparent,
                                        alignment: Alignment.topRight,
                                        padding: const EdgeInsets.all(12),
                                        child: cand.isNotEmpty
                                            ? _sideTag(s.tr('Extremo $_rightEnd', 'End $_rightEnd'))
                                            : const SizedBox.shrink(),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),

                          // Aviso breve flotante
                          if (_toastText != null)
                            Positioned(
                              top: 10,
                              left: 16,
                              right: 16,
                              child: Center(
                                child: Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                                  decoration: BoxDecoration(
                                    color: GarabuTheme.deepEspresso.withValues(alpha: 0.92),
                                    borderRadius: BorderRadius.circular(14),
                                  ),
                                  child: Text(
                                    _toastText!,
                                    style: const TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w800,
                                      color: Colors.white,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),

                  // Selector rápido si la ficha tocada sirve en ambos extremos
                  if (_pendingBothSidesTile != null && _chain.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 6),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          ElevatedButton.icon(
                            onPressed: () =>
                                _commitPlay(_pendingBothSidesTile!, onLeft: true),
                            icon: const Icon(Icons.arrow_back_rounded, size: 16),
                            label: Text(
                              s.tr('Extremo $_leftEnd', 'End $_leftEnd'),
                              style: const TextStyle(fontWeight: FontWeight.w900),
                            ),
                            style: ElevatedButton.styleFrom(
                              backgroundColor: const Color(0xFF1E88E5),
                              foregroundColor: Colors.white,
                              elevation: 0,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(14),
                              ),
                            ),
                          ),
                          const SizedBox(width: 10),
                          ElevatedButton.icon(
                            onPressed: () =>
                                _commitPlay(_pendingBothSidesTile!, onLeft: false),
                            icon: const Icon(Icons.arrow_forward_rounded, size: 16),
                            label: Text(
                              s.tr('Extremo $_rightEnd', 'End $_rightEnd'),
                              style: const TextStyle(fontWeight: FontWeight.w900),
                            ),
                            style: ElevatedButton.styleFrom(
                              backgroundColor: const Color(0xFF43A047),
                              foregroundColor: Colors.white,
                              elevation: 0,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(14),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),

                  // Mano del jugador: SIN pistas visuales y con arrastre vertical fluido (affinity: Axis.vertical)
                  Container(
                    height: 114,
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.96),
                      borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
                      border: Border.all(color: GarabuTheme.warmSand),
                    ),
                    child: ListView.separated(
                      scrollDirection: Axis.horizontal,
                      physics: const BouncingScrollPhysics(),
                      itemCount: _myHand.length,
                      separatorBuilder: (_, __) => const SizedBox(width: 9),
                      itemBuilder: (_, i) {
                        final tile = _myHand[i];
                        final isWrong = _wrongHandIdx == i;
                        final isSelected = _pendingBothSidesTile == tile;
                        final tileWidget = AnimatedContainer(
                          duration: const Duration(milliseconds: 140),
                          transform: Matrix4.translationValues(
                            isWrong ? 5 : 0,
                            isSelected ? -8 : 0,
                            0,
                          ),
                          child: GestureDetector(
                            onTap: () => _onTapHandTile(i),
                            child: _DominoTileWidget(
                              tile: tile,
                              horizontal: false,
                              isLatest: isSelected,
                            ),
                          ),
                        );

                        if (!_isMyTurn) return Center(child: tileWidget);
                        return Center(
                          child: Draggable<DominoTile>(
                            data: tile,
                            affinity: Axis.vertical,
                            onDragStarted: () {
                              ref.read(audioServiceProvider).hapticSelection();
                              setState(() {
                                _draggingTile = tile;
                                _pendingBothSidesTile = null;
                              });
                            },
                            onDragEnd: (_) {
                              if (mounted) setState(() => _draggingTile = null);
                            },
                            feedback: Material(
                              color: Colors.transparent,
                              child: Transform.scale(
                                scale: 1.12,
                                child: _DominoTileWidget(
                                  tile: tile,
                                  horizontal: false,
                                  isLatest: true,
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

  Widget _sideTag(String text) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: const Color(0xFFFFD54F),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Text(
        text,
        style: const TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w900,
          color: GarabuTheme.deepEspresso,
        ),
      ),
    );
  }

  Widget _buildEndDropZone({required bool isLeft, required int neededVal}) {
    final pending = _pendingBothSidesTile;
    final canPending = pending != null &&
        (isLeft ? _canPlayOnLeft(pending) : _canPlayOnRight(pending));

    return DragTarget<DominoTile>(
      onWillAcceptWithDetails: (d) =>
          _isMyTurn && (isLeft ? _canPlayOnLeft(d.data) : _canPlayOnRight(d.data)),
      onAcceptWithDetails: (d) => _commitPlay(d.data, onLeft: isLeft),
      builder: (context, cand, _) {
        final active = cand.isNotEmpty || canPending;
        return GestureDetector(
          onTap: canPending ? () => _commitPlay(pending, onLeft: isLeft) : null,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 140),
            decoration: BoxDecoration(
              color: active
                  ? const Color(0xFFFFD54F)
                  : Colors.white.withValues(alpha: 0.16),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: active ? Colors.white : Colors.white54,
                width: active ? 2.6 : 1.5,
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
          ),
        );
      },
    );
  }
}

class _DominoTileWidget extends StatelessWidget {
  final DominoTile tile;
  final bool horizontal;
  final bool isLatest;

  const _DominoTileWidget({
    required this.tile,
    required this.horizontal,
    this.isLatest = false,
  });

  @override
  Widget build(BuildContext context) {
    final w = horizontal ? 68.0 : 38.0;
    final h = horizontal ? 38.0 : 72.0;
    return Container(
      width: w,
      height: h,
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFFFFFEFA), Color(0xFFF3EBDC)],
        ),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(
          color: isLatest ? const Color(0xFFFFB300) : GarabuTheme.deepEspresso,
          width: isLatest ? 2.4 : 1.6,
        ),
        boxShadow: [
          BoxShadow(
            color: (isLatest ? const Color(0xFFFFD54F) : Colors.black)
                .withValues(alpha: isLatest ? 0.45 : 0.22),
            blurRadius: isLatest ? 8 : 4,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Stack(
        alignment: Alignment.center,
        children: [
          horizontal
              ? Row(
                  children: [
                    Expanded(child: _PipFace(value: tile.a)),
                    Container(width: 1.4, height: h * 0.72, color: const Color(0xFFC8B8A2)),
                    Expanded(child: _PipFace(value: tile.b)),
                  ],
                )
              : Column(
                  children: [
                    Expanded(child: _PipFace(value: tile.a)),
                    Container(height: 1.4, width: w * 0.72, color: const Color(0xFFC8B8A2)),
                    Expanded(child: _PipFace(value: tile.b)),
                  ],
                ),
          // Remache metálico clásico en el centro de la ficha
          Container(
            width: 4.5,
            height: 4.5,
            decoration: const BoxDecoration(
              color: Color(0xFFD4A359),
              shape: BoxShape.circle,
            ),
          ),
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

  static Color _pipColor(int v) {
    switch (v) {
      case 1:
        return const Color(0xFFD32F2F); // Rojo clásico
      case 2:
        return const Color(0xFF1976D2); // Azul
      case 3:
        return const Color(0xFF2E7D32); // Verde
      case 4:
        return const Color(0xFFE65100); // Naranja
      case 5:
        return const Color(0xFF6A1B9A); // Morado
      default:
        return GarabuTheme.deepEspresso; // 6 oscuro clásico
    }
  }

  @override
  void paint(Canvas canvas, Size size) {
    final pts = _pipCoords[value] ?? const [];
    final paint = Paint()..color = _pipColor(value);
    final r = (min(size.width, size.height) * 0.125).clamp(2.3, 4.0);
    for (final p in pts) {
      canvas.drawCircle(Offset(p.dx * size.width, p.dy * size.height), r, paint);
    }
  }

  @override
  bool shouldRepaint(covariant _PipPainter oldDelegate) => oldDelegate.value != value;
}
