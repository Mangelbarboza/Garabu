import 'dart:async';
import 'dart:math';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/l10n/app_strings.dart';
import '../../core/services/audio_service.dart';
import '../../core/services/offline_sync_service.dart';
import '../../core/theme/garabu_theme.dart';
import '../../core/widgets/notebook_background.dart';
import '../lobby/domain/couple_model.dart';
import '../pet/domain/pet_model.dart';
import 'widgets/garabu_minigame_widgets.dart';
import 'widgets/p2p_game_shell.dart';

class _CheckerPiece {
  final int owner; // 1 = Host/J1 (abajo), 2 = Guest/J2 (arriba)
  bool isKing = false;
  bool shielded = false;
  bool frozen = false;

  _CheckerPiece({required this.owner});
}

enum _CheckerPower { shield, leap, freeze }

class _CheckerMove {
  final int from;
  final int to;
  final int? captured;

  const _CheckerMove({required this.from, required this.to, this.captured});
}

class P2PDamasScreen extends ConsumerStatefulWidget {
  final PetModel pet;
  final CoupleModel couple;

  const P2PDamasScreen({super.key, required this.pet, required this.couple});

  @override
  ConsumerState<P2PDamasScreen> createState() => _P2PDamasScreenState();
}

class _P2PDamasScreenState extends ConsumerState<P2PDamasScreen> {
  static const int _n = 8;

  final Random _rng = Random();
  late final Map<String, Uint8List> _fruits;
  late final P2PRoomController _room;

  bool _inSetup = true;
  String _p1Fruit = 'manzana';
  String _p2Fruit = 'pera';

  List<_CheckerPiece?> _board = List.filled(_n * _n, null);
  int _turn = 1;
  int _winner = 0;
  int? _selectedIdx;
  _CheckerPower? _activePower;

  // 3 power-ups (1 uso cada uno por jugador)
  final Map<int, Set<_CheckerPower>> _usedPowers = {1: {}, 2: {}};
  String? _effectBanner;
  Timer? _bannerTimer;
  Timer? _botTimer;

  int get _myId => _room.isHost ? 1 : 2;
  int get _activePlayer => _room.isLocalMode ? _turn : _myId;
  bool get _isMyTurn =>
      _room.isReadyToPlay && !_inSetup && _winner == 0 && (_room.isLocalMode || _turn == _myId);

  int _countPieces(int owner) => _board.where((p) => p?.owner == owner).length;

  @override
  void initState() {
    super.initState();
    _fruits = decodePetFruits(widget.pet);
    _initBoard();
    _room = P2PRoomController(
      ref: ref,
      couple: widget.couple,
      pet: widget.pet,
      gameKey: 'p2p_damas',
      onChanged: () {
        if (mounted) setState(() {});
      },
      onMessage: _onP2PMessage,
      onLiveConnected: _resetToSetup,
      onStartBot: _resetToSetup,
      onStartLocal: _resetToSetup,
    );
    _room.connect();
  }

  @override
  void dispose() {
    _botTimer?.cancel();
    _bannerTimer?.cancel();
    _room.dispose();
    super.dispose();
  }

  void _initBoard() {
    _board = List.filled(_n * _n, null);
    for (int r = 0; r < _n; r++) {
      for (int c = 0; c < _n; c++) {
        if ((r + c).isOdd) {
          if (r < 3) {
            _board[r * _n + c] = _CheckerPiece(owner: 2);
          } else if (r >= 5) {
            _board[r * _n + c] = _CheckerPiece(owner: 1);
          }
        }
      }
    }
    _turn = 1;
    _winner = 0;
    _selectedIdx = null;
    _activePower = null;
    _usedPowers[1] = {};
    _usedPowers[2] = {};
  }

  void _resetToSetup() {
    _botTimer?.cancel();
    _room.resetRewardFlag();
    _room.resetMusic();
    setState(() {
      _inSetup = true;
      _initBoard();
      _effectBanner = null;
    });
  }

  void _showBanner(String text) {
    _bannerTimer?.cancel();
    setState(() => _effectBanner = text);
    _bannerTimer = Timer(const Duration(milliseconds: 1400), () {
      if (mounted) setState(() => _effectBanner = null);
    });
  }

  void _startMatch({bool broadcast = true}) {
    ref.read(audioServiceProvider).playWin();
    if (broadcast && _room.isLiveP2P) {
      _room.send({'t': 'start', 'f1': _p1Fruit, 'f2': _p2Fruit});
    }
    setState(() {
      _inSetup = false;
      _initBoard();
    });
  }

  void _onP2PMessage(Map<String, dynamic> msg) {
    final t = msg['t'];
    if (t == 'fruit') {
      final f = msg['f'] as String?;
      if (f != null && kRequiredFruitGameKeys.contains(f)) {
        setState(() {
          if (_room.isHost) {
            _p2Fruit = f;
          } else {
            _p1Fruit = f;
          }
        });
      }
    } else if (t == 'start') {
      setState(() {
        _p1Fruit = (msg['f1'] as String?) ?? _p1Fruit;
        _p2Fruit = (msg['f2'] as String?) ?? _p2Fruit;
      });
      _startMatch(broadcast: false);
    } else if (t == 'mv') {
      final from = (msg['from'] as num?)?.toInt() ?? -1;
      final to = (msg['to'] as num?)?.toInt() ?? -1;
      final cap = (msg['cap'] as num?)?.toInt();
      final p = (msg['p'] as num?)?.toInt() ?? 1;
      final usedLeap = msg['leap'] == 1;
      _applyMove(_CheckerMove(from: from, to: to, captured: cap), p, usedLeap: usedLeap);
    } else if (t == 'pw') {
      final kindIdx = (msg['k'] as num?)?.toInt() ?? 0;
      final target = (msg['idx'] as num?)?.toInt() ?? -1;
      final p = (msg['p'] as num?)?.toInt() ?? 1;
      if (kindIdx >= 0 && kindIdx < _CheckerPower.values.length) {
        _applyTargetedPower(_CheckerPower.values[kindIdx], target, p);
      }
    }
  }

  List<_CheckerMove> _movesForPiece(int idx, {bool phantomLeap = false}) {
    final piece = _board[idx];
    if (piece == null || piece.frozen) return const [];
    final r = idx ~/ _n;
    final c = idx % _n;
    final dirs = piece.isKing
        ? const [(-1, -1), (-1, 1), (1, -1), (1, 1)]
        : (piece.owner == 1 ? const [(-1, -1), (-1, 1)] : const [(1, -1), (1, 1)]);

    final out = <_CheckerMove>[];
    for (final (dr, dc) in dirs) {
      final nr = r + dr;
      final nc = c + dc;
      if (nr < 0 || nr >= _n || nc < 0 || nc >= _n) continue;
      final nIdx = nr * _n + nc;
      final adj = _board[nIdx];
      if (adj == null) {
        out.add(_CheckerMove(from: idx, to: nIdx));
      } else {
        final jr = r + dr * 2;
        final jc = c + dc * 2;
        if (jr >= 0 && jr < _n && jc >= 0 && jc < _n) {
          final jIdx = jr * _n + jc;
          if (_board[jIdx] == null) {
            if (adj.owner != piece.owner && !adj.shielded) {
              out.add(_CheckerMove(from: idx, to: jIdx, captured: nIdx));
            } else if (phantomLeap) {
              // Salto Fantasma: salta sobre cualquier ficha sin capturarla
              out.add(_CheckerMove(from: idx, to: jIdx));
            }
          }
        }
      }
    }
    return out;
  }

  List<_CheckerMove> _allValidMoves(int player) {
    final all = <_CheckerMove>[];
    for (int i = 0; i < _board.length; i++) {
      if (_board[i]?.owner == player) {
        all.addAll(_movesForPiece(i));
      }
    }
    return all;
  }

  void _applyTargetedPower(_CheckerPower power, int idx, int player) {
    if (idx < 0 || idx >= _board.length) return;
    final target = _board[idx];
    if (target == null) return;
    final s = ref.read(appStringsProvider);

    setState(() {
      _usedPowers[player]!.add(power);
      if (power == _CheckerPower.shield && target.owner == player) {
        target.shielded = true;
        ref.read(audioServiceProvider).playPowerUp();
        _showBanner(s.tr('¡Escudo activado!', 'Shield active!'));
      } else if (power == _CheckerPower.freeze && target.owner != player) {
        target.frozen = true;
        ref.read(audioServiceProvider).playPowerUp();
        _showBanner(s.tr('¡Ficha congelada!', 'Piece frozen!'));
      }
      _activePower = null;
    });
  }

  void _onTapCell(int idx) {
    if (!_isMyTurn) return;
    final p = _activePlayer;
    final cellPiece = _board[idx];

    // 1. Si está aplicando Escudo o Congelar
    if (_activePower == _CheckerPower.shield) {
      if (cellPiece != null && cellPiece.owner == p) {
        if (_room.isLiveP2P) {
          _room.send({'t': 'pw', 'k': _CheckerPower.shield.index, 'idx': idx, 'p': p});
        }
        _applyTargetedPower(_CheckerPower.shield, idx, p);
      }
      return;
    }
    if (_activePower == _CheckerPower.freeze) {
      if (cellPiece != null && cellPiece.owner != p) {
        if (_room.isLiveP2P) {
          _room.send({'t': 'pw', 'k': _CheckerPower.freeze.index, 'idx': idx, 'p': p});
        }
        _applyTargetedPower(_CheckerPower.freeze, idx, p);
      }
      return;
    }

    // 2. Seleccionar pieza propia
    if (cellPiece != null && cellPiece.owner == p && !cellPiece.frozen) {
      ref.read(audioServiceProvider).hapticSelection();
      setState(() => _selectedIdx = idx);
      return;
    }

    // 3. Mover pieza seleccionada
    if (_selectedIdx != null) {
      final useLeap = _activePower == _CheckerPower.leap;
      final valid = _movesForPiece(_selectedIdx!, phantomLeap: useLeap);
      _CheckerMove? chosen;
      for (final m in valid) {
        if (m.to == idx) {
          chosen = m;
          break;
        }
      }
      if (chosen != null) {
        final didLeap = useLeap && chosen.captured == null && ((chosen.to ~/ _n) - (chosen.from ~/ _n)).abs() == 2;
        if (_room.isLiveP2P) {
          _room.send({
            't': 'mv',
            'from': chosen.from,
            'to': chosen.to,
            if (chosen.captured != null) 'cap': chosen.captured,
            'p': p,
            if (didLeap) 'leap': 1,
          });
        }
        _applyMove(chosen, p, usedLeap: didLeap);
      }
    }
  }

  void _applyMove(_CheckerMove move, int player, {bool usedLeap = false}) {
    if (_winner != 0 || _turn != player) return;
    final piece = _board[move.from];
    if (piece == null) return;

    final s = ref.read(appStringsProvider);
    setState(() {
      _board[move.to] = piece;
      _board[move.from] = null;
      if (usedLeap) {
        _usedPowers[player]!.add(_CheckerPower.leap);
        _showBanner(s.tr('¡Salto Fantasma!', 'Phantom Leap!'));
      }
      if (move.captured != null) {
        _board[move.captured!] = null;
        ref.read(audioServiceProvider).playCombo();
      } else {
        ref.read(audioServiceProvider).playClack();
      }

      // Coronación a Dama
      final destRow = move.to ~/ _n;
      if (!piece.isKing && ((player == 1 && destRow == 0) || (player == 2 && destRow == _n - 1))) {
        piece.isKing = true;
        ref.read(audioServiceProvider).playPowerUp();
        _showBanner(s.tr('¡Corona de Dama!', 'King Crowned!'));
      }

      // Limpiar congelado de las piezas del jugador que acaba de mover y escudos expirados del rival
      for (final cell in _board) {
        if (cell == null) continue;
        if (cell.owner == player) cell.frozen = false;
        if (cell.owner != player) cell.shielded = false;
      }

      _selectedIdx = null;
      _activePower = null;

      final next = player == 1 ? 2 : 1;
      final p1Count = _countPieces(1);
      final p2Count = _countPieces(2);
      final minLeft = min(p1Count, p2Count);
      if (minLeft <= 2 && minLeft > 0) {
        _room.setChaosLevel(2, label: s.tr('¡Duelo Final!', 'Final Duel!'));
      } else if (minLeft <= 4 && minLeft > 0) {
        _room.setChaosLevel(1, label: s.tr('¡Pocas Fichas!', 'Low Pieces!'));
      }

      if (p1Count == 0 || p2Count == 0 || _allValidMoves(next).isEmpty) {
        _winner = player;
        final iWon = _winner == _myId;
        if (iWon) ref.read(audioServiceProvider).playWin();
        _room.claimMatchReward(iWon: iWon);
      } else {
        _turn = next;
      }
    });

    if (_room.isBotMode && _winner == 0 && _turn == 2) {
      _scheduleBotMove();
    }
  }

  void _scheduleBotMove() {
    _botTimer?.cancel();
    _botTimer = Timer(const Duration(milliseconds: 520), () {
      if (!mounted || !_room.isBotMode || _winner != 0 || _turn != 2) return;
      final moves = _allValidMoves(2);
      if (moves.isEmpty) {
        setState(() => _winner = 1);
        _room.claimMatchReward(iWon: true);
        return;
      }
      final captures = moves.where((m) => m.captured != null).toList();
      final pick = captures.isNotEmpty
          ? captures[_rng.nextInt(captures.length)]
          : moves[_rng.nextInt(moves.length)];
      _applyMove(pick, 2);
    });
  }

  @override
  Widget build(BuildContext context) {
    final s = ref.watch(appStringsProvider);
    final myLeft = _countPieces(_myId);
    final rivLeft = _countPieces(_myId == 1 ? 2 : 1);
    final iWon = _winner == _myId;
    final mirror = !_room.isHost && !_room.isLocalMode;

    final validDest = (_selectedIdx != null && _isMyTurn)
        ? _movesForPiece(_selectedIdx!, phantomLeap: _activePower == _CheckerPower.leap)
            .map((m) => m.to)
            .toSet()
        : const <int>{};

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
                    myScore: myLeft,
                    rivalScore: rivLeft,
                  ),
                  if (!_inSetup)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 4),
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.94),
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(
                            color: _isMyTurn ? GarabuTheme.primaryBrown : GarabuTheme.warmSand,
                            width: 1.5,
                          ),
                        ),
                        child: Text(
                          _effectBanner ??
                              (_activePower != null
                                  ? (_activePower == _CheckerPower.shield
                                      ? s.tr('Toca una ficha tuya para proteger', 'Tap your piece to shield')
                                      : (_activePower == _CheckerPower.freeze
                                          ? s.tr('Toca una ficha rival para congelar', 'Tap a rival piece to freeze')
                                          : s.tr('Salto Fantasma listo · mueve tu ficha', 'Phantom Leap ready · move')))
                                  : (_room.isLocalMode
                                      ? s.tr(
                                          'Turno de ${_turn == 1 ? _room.myName : _room.rivalName}',
                                          '${_turn == 1 ? _room.myName : _room.rivalName}\'s turn',
                                        )
                                      : (_isMyTurn
                                          ? s.tr('Tu turno', 'Your turn')
                                          : s.tr('Turno de ${_room.rivalName}', '${_room.rivalName}\'s turn')))),
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.bold,
                            color: GarabuTheme.deepEspresso,
                          ),
                        ),
                      ),
                    ),
                  Expanded(
                    child: _inSetup
                        ? _buildFruitPicker(s)
                        : Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Padding(
                                padding: const EdgeInsets.symmetric(horizontal: 14),
                                child: AspectRatio(
                                  aspectRatio: 1.0,
                                  child: Container(
                                    padding: const EdgeInsets.all(5),
                                    decoration: BoxDecoration(
                                      color: GarabuTheme.deepEspresso,
                                      borderRadius: BorderRadius.circular(18),
                                    ),
                                    child: GridView.builder(
                                      physics: const NeverScrollableScrollPhysics(),
                                      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                                        crossAxisCount: _n,
                                      ),
                                      itemCount: _n * _n,
                                      itemBuilder: (_, dispIdx) {
                                        final boardIdx = mirror ? (_n * _n - 1 - dispIdx) : dispIdx;
                                        final r = boardIdx ~/ _n;
                                        final c = boardIdx % _n;
                                        final isDark = (r + c).isOdd;
                                        final piece = _board[boardIdx];
                                        final isSel = _selectedIdx == boardIdx;
                                        final isDest = validDest.contains(boardIdx);

                                        return GestureDetector(
                                          onTap: () => _onTapCell(boardIdx),
                                          child: Container(
                                            decoration: BoxDecoration(
                                              color: isSel
                                                  ? const Color(0xFFFFE082)
                                                  : (isDest
                                                      ? const Color(0xFFA5D6A7)
                                                      : (isDark
                                                          ? const Color(0xFF8D6E63)
                                                          : const Color(0xFFFDF8EE))),
                                            ),
                                            child: Center(
                                              child: piece != null
                                                  ? _buildPieceWidget(piece)
                                                  : (isDest
                                                      ? Container(
                                                          width: 12,
                                                          height: 12,
                                                          decoration: const BoxDecoration(
                                                            color: Color(0xFF2E7D32),
                                                            shape: BoxShape.circle,
                                                          ),
                                                        )
                                                      : null),
                                            ),
                                          ),
                                        );
                                      },
                                    ),
                                  ),
                                ),
                              ),
                              const SizedBox(height: 10),
                              _buildPowerUpBar(s),
                            ],
                          ),
                  ),
                ],
              ),
              if (!_room.isReadyToPlay) P2PWaitingOverlay(room: _room),
              if (_winner != 0)
                P2PResultOverlay(
                  title: iWon
                      ? s.tr('¡Ganaste Damas!', 'You Won Checkers!')
                      : s.tr('¡Ganó ${_room.rivalName}!', '${_room.rivalName} Won!'),
                  scoreLine: '$myLeft — $rivLeft',
                  iWon: iWon,
                  onExit: () => Navigator.of(context).pop(),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildPieceWidget(_CheckerPiece piece) {
    final fruitKey = piece.owner == 1 ? _p1Fruit : _p2Fruit;
    final borderCol = piece.frozen
        ? const Color(0xFF29B6F6)
        : (piece.shielded
            ? const Color(0xFFFFB300)
            : (piece.owner == 1 ? GarabuTheme.deepEspresso : const Color(0xFFD81B60)));

    return Stack(
      alignment: Alignment.center,
      clipBehavior: Clip.none,
      children: [
        Container(
          width: 34,
          height: 34,
          padding: const EdgeInsets.all(3),
          decoration: BoxDecoration(
            color: piece.frozen
                ? const Color(0xFFE1F5FE)
                : (piece.owner == 1 ? const Color(0xFFFFF8E1) : const Color(0xFFFCE4EC)),
            shape: BoxShape.circle,
            border: Border.all(
              color: borderCol,
              width: (piece.shielded || piece.frozen) ? 2.6 : 1.8,
            ),
          ),
          child: GarabuFruitSprite(
            fruitKey: fruitKey,
            decodedFruits: _fruits,
            pet: widget.pet,
            size: 24,
          ),
        ),
        if (piece.isKing)
          const Positioned(
            top: -5,
            right: -3,
            child: Icon(Icons.workspace_premium_rounded, size: 15, color: Color(0xFFFFA000)),
          ),
        if (piece.shielded)
          const Positioned(
            bottom: -4,
            right: -3,
            child: Icon(Icons.shield_rounded, size: 13, color: Color(0xFFFF8F00)),
          ),
        if (piece.frozen)
          const Positioned(
            bottom: -4,
            left: -3,
            child: Icon(Icons.ac_unit_rounded, size: 13, color: Color(0xFF0288D1)),
          ),
      ],
    );
  }

  Widget _buildPowerUpBar(AppStrings s) {
    final used = _usedPowers[_activePlayer] ?? const {};
    final items = <({_CheckerPower p, IconData icon, String label, Color color})>[
      (p: _CheckerPower.shield, icon: Icons.shield_rounded, label: s.tr('Escudo', 'Shield'), color: const Color(0xFFFF8F00)),
      (p: _CheckerPower.leap, icon: Icons.bolt_rounded, label: s.tr('Salto', 'Leap'), color: const Color(0xFF8E24AA)),
      (p: _CheckerPower.freeze, icon: Icons.ac_unit_rounded, label: s.tr('Congelar', 'Freeze'), color: const Color(0xFF0288D1)),
    ];

    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: items.map((item) {
        final isUsed = used.contains(item.p);
        final isActive = _activePower == item.p;
        final enabled = _isMyTurn && !isUsed;
        return Padding(
          padding: const EdgeInsets.symmetric(horizontal: 5),
          child: InkWell(
            borderRadius: BorderRadius.circular(14),
            onTap: enabled
                ? () {
                    ref.read(audioServiceProvider).playTap();
                    setState(() => _activePower = isActive ? null : item.p);
                  }
                : null,
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 140),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
              decoration: BoxDecoration(
                color: isActive
                    ? item.color
                    : (isUsed ? Colors.white.withValues(alpha: 0.45) : Colors.white),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(
                  color: isUsed ? GarabuTheme.warmSand : item.color,
                  width: isActive ? 2.2 : 1.4,
                ),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    item.icon,
                    size: 16,
                    color: isActive ? Colors.white : (isUsed ? GarabuTheme.textSecondary : item.color),
                  ),
                  const SizedBox(width: 5),
                  Text(
                    item.label,
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w800,
                      color: isActive
                          ? Colors.white
                          : (isUsed ? GarabuTheme.textSecondary : GarabuTheme.deepEspresso),
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      }).toList(),
    );
  }

  Widget _buildFruitPicker(AppStrings s) {
    final canStart = _room.isHost || _room.isBotMode || _room.isLocalMode;
    final myChosen = _room.isHost ? _p1Fruit : _p2Fruit;

    return Center(
      child: Container(
        margin: const EdgeInsets.all(20),
        padding: const EdgeInsets.all(20),
        constraints: const BoxConstraints(maxWidth: 350),
        decoration: BoxDecoration(
          color: GarabuTheme.paperWhite,
          borderRadius: BorderRadius.circular(26),
          border: Border.all(color: GarabuTheme.warmSand, width: 1.8),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.grid_on_rounded, size: 34, color: GarabuTheme.primaryBrown),
            const SizedBox(height: 6),
            Text(
              s.tr('Damas Frutales', 'Fruit Checkers'),
              style: const TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w900,
                color: GarabuTheme.deepEspresso,
              ),
            ),
            const SizedBox(height: 12),
            Text(
              s.tr('Elige tu fruta para las fichas', 'Pick your fruit pieces'),
              style: const TextStyle(fontSize: 13, color: GarabuTheme.textSecondary),
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 10,
              runSpacing: 10,
              alignment: WrapAlignment.center,
              children: kRequiredFruitGameKeys.map((fk) {
                final sel = myChosen == fk;
                return GestureDetector(
                  onTap: () {
                    ref.read(audioServiceProvider).playTap();
                    setState(() {
                      if (_room.isHost) {
                        _p1Fruit = fk;
                        if (_p2Fruit == fk) {
                          _p2Fruit = kRequiredFruitGameKeys
                              .firstWhere((k) => k != fk, orElse: () => 'pera');
                        }
                      } else {
                        _p2Fruit = fk;
                      }
                    });
                    if (_room.isLiveP2P) {
                      _room.send({'t': 'fruit', 'f': fk});
                    }
                  },
                  child: Container(
                    width: 52,
                    height: 52,
                    padding: const EdgeInsets.all(6),
                    decoration: BoxDecoration(
                      color: sel ? const Color(0xFFFFF8E1) : Colors.white,
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: sel ? GarabuTheme.primaryBrown : GarabuTheme.warmSand,
                        width: sel ? 2.5 : 1.3,
                      ),
                    ),
                    child: GarabuFruitSprite(
                      fruitKey: fk,
                      decodedFruits: _fruits,
                      pet: widget.pet,
                      size: 36,
                    ),
                  ),
                );
              }).toList(),
            ),
            const SizedBox(height: 18),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton.icon(
                onPressed: canStart ? () => _startMatch() : null,
                icon: const Icon(Icons.play_arrow_rounded),
                label: Text(
                  canStart
                      ? s.tr('Empezar partida', 'Start match')
                      : s.tr('Esperando al anfitrión...', 'Waiting for host...'),
                  style: const TextStyle(fontWeight: FontWeight.bold),
                ),
                style: ElevatedButton.styleFrom(
                  backgroundColor: GarabuTheme.primaryBrown,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 13),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
