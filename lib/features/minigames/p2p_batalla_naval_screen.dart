import 'dart:async';
import 'dart:math';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/l10n/app_strings.dart';
import '../../core/services/audio_service.dart';
import '../../core/theme/garabu_theme.dart';
import '../lobby/domain/couple_model.dart';
import '../pet/domain/pet_model.dart';
import 'widgets/p2p_game_shell.dart';

/// Coloca aleatoriamente 4 barcos de tamaños [3, 2, 2, 1] en una cuadrícula 6×6 sin solaparse.
List<int> generateSeaBattleFleet(Random rng, {int size = 6}) {
  const shipSizes = [3, 2, 2, 1];
  final grid = List.filled(size * size, 0);
  for (int shipId = 1; shipId <= shipSizes.length; shipId++) {
    final len = shipSizes[shipId - 1];
    for (int attempt = 0; attempt < 200; attempt++) {
      final horiz = rng.nextBool();
      final r = rng.nextInt(horiz ? size : size - len + 1);
      final c = rng.nextInt(horiz ? size - len + 1 : size);
      bool free = true;
      for (int k = 0; k < len; k++) {
        final idx = (r + (horiz ? 0 : k)) * size + (c + (horiz ? k : 0));
        if (grid[idx] != 0) {
          free = false;
          break;
        }
      }
      if (free) {
        for (int k = 0; k < len; k++) {
          final idx = (r + (horiz ? 0 : k)) * size + (c + (horiz ? k : 0));
          grid[idx] = shipId;
        }
        break;
      }
    }
  }
  return grid;
}

class _NavalShip {
  final int id;
  final int length;
  int row;
  int col;
  bool horizontal;

  _NavalShip({
    required this.id,
    required this.length,
    required this.row,
    required this.col,
    required this.horizontal,
  });

  List<int> cells(int gridSize) => [
        for (int k = 0; k < length; k++)
          (row + (horizontal ? 0 : k)) * gridSize + (col + (horizontal ? k : 0)),
      ];
}

class _ShotAnim {
  final int cellIndex;
  final bool onEnemyGrid;
  final bool isHit;
  final DateTime startedAt;

  _ShotAnim({
    required this.cellIndex,
    required this.onEnemyGrid,
    required this.isHit,
    required this.startedAt,
  });
}

class P2PBatallaNavalScreen extends ConsumerStatefulWidget {
  final PetModel pet;
  final CoupleModel couple;

  const P2PBatallaNavalScreen({super.key, required this.pet, required this.couple});

  @override
  ConsumerState<P2PBatallaNavalScreen> createState() => _P2PBatallaNavalScreenState();
}

class _P2PBatallaNavalScreenState extends ConsumerState<P2PBatallaNavalScreen>
    with SingleTickerProviderStateMixin {
  static const int _grid = 6;
  static const int _totalShipCells = 8; // 3 + 2 + 2 + 1

  final Random _rng = Random();
  late final P2PRoomController _room;
  late final AnimationController _seaAnimCtrl;

  List<_NavalShip> _myShips = [];
  List<int> _myFleet = List.filled(_grid * _grid, 0);
  int? _selectedShipId;

  // 0 = sin disparar, 1 = agua, 2 = impacto
  List<int> _myShotsOnEnemy = List.filled(_grid * _grid, 0);
  List<int> _enemyShotsOnMe = List.filled(_grid * _grid, 0);
  List<int> _botFleet = [];

  // Animación de cohete + chapuzón/explosión
  _ShotAnim? _activeShot;
  Timer? _shotCleanupTimer;
  bool _pendingRemoteShot = false;

  bool _myReady = false;
  bool _rivalReady = false;
  int _turn = 1; // 1 = Host, 2 = Guest
  int _winner = 0; // 0 = jugando, 1 = Host, 2 = Guest
  int _myHits = 0;
  int _rivalHits = 0;
  int _enemyShipsRemaining = 4;

  int _countMyRemainingShips() {
    int alive = 0;
    for (final ship in _myShips) {
      final hasIntactCell = ship.cells(_grid).any((c) => _enemyShotsOnMe[c] != 2);
      if (hasIntactCell) alive++;
    }
    return alive;
  }

  int _countBotRemainingShips() {
    int alive = 0;
    for (int id = 1; id <= 4; id++) {
      bool intact = false;
      for (int i = 0; i < _botFleet.length; i++) {
        if (_botFleet[i] == id && _myShotsOnEnemy[i] != 2) {
          intact = true;
          break;
        }
      }
      if (intact) alive++;
    }
    return alive;
  }

  void _updateBattleshipTensionMusic() {
    final myAlive = _countMyRemainingShips();
    final enemyAlive = _room.isBotMode ? _countBotRemainingShips() : _enemyShipsRemaining;
    final minAlive = min(myAlive, enemyAlive);
    final s = ref.read(appStringsProvider);
    if (minAlive <= 1) {
      _room.setChaosLevel(2, label: s.tr('¡Último Barco!', 'Last Ship!'));
    } else if (minAlive <= 2) {
      _room.setChaosLevel(1, label: s.tr('¡2 Barcos!', '2 Ships Left!'));
    }
  }
  Timer? _botTimer;

  int get _myId => _room.isHost ? 1 : 2;
  bool get _inBattle => _myReady && _rivalReady;
  bool get _isMyTurn => _inBattle && _winner == 0 && _turn == _myId && !_pendingRemoteShot;

  @override
  void initState() {
    super.initState();
    _seaAnimCtrl = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 4),
    )..repeat();
    _randomizeMyShips();
    _room = P2PRoomController(
      ref: ref,
      couple: widget.couple,
      pet: widget.pet,
      gameKey: 'p2p_batalla_naval',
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
    _botTimer?.cancel();
    _shotCleanupTimer?.cancel();
    _seaAnimCtrl.dispose();
    _room.dispose();
    super.dispose();
  }

  void _randomizeMyShips() {
    final grid = generateSeaBattleFleet(_rng, size: _grid);
    final ships = <_NavalShip>[];
    for (int id = 1; id <= 4; id++) {
      final cells = <int>[];
      for (int i = 0; i < grid.length; i++) {
        if (grid[i] == id) cells.add(i);
      }
      if (cells.isEmpty) continue;
      cells.sort();
      final firstR = cells.first ~/ _grid;
      final firstC = cells.first % _grid;
      final horiz = cells.length == 1 || (cells[1] ~/ _grid == firstR);
      ships.add(_NavalShip(
        id: id,
        length: cells.length,
        row: firstR,
        col: firstC,
        horizontal: horiz,
      ));
    }
    _myShips = ships;
    _rebuildFleetGrid();
  }

  void _rebuildFleetGrid() {
    final next = List.filled(_grid * _grid, 0);
    for (final s in _myShips) {
      for (final idx in s.cells(_grid)) {
        next[idx] = s.id;
      }
    }
    _myFleet = next;
  }

  bool _canPlaceShip(_NavalShip ship, int row, int col, bool horizontal) {
    for (int k = 0; k < ship.length; k++) {
      final nr = row + (horizontal ? 0 : k);
      final nc = col + (horizontal ? k : 0);
      if (nr < 0 || nr >= _grid || nc < 0 || nc >= _grid) return false;
      final occ = _myFleet[nr * _grid + nc];
      if (occ != 0 && occ != ship.id) return false;
    }
    return true;
  }

  void _onTapPlacementCell(int idx) {
    if (_myReady) return;
    final r = idx ~/ _grid;
    final c = idx % _grid;
    final tappedShipId = _myFleet[idx];

    if (tappedShipId != 0) {
      ref.read(audioServiceProvider).playTap();
      if (_selectedShipId == tappedShipId) {
        // Tocar el mismo barco seleccionado lo rota si cabe
        _rotateSelectedShip();
      } else {
        setState(() => _selectedShipId = tappedShipId);
      }
      return;
    }

    // Mover barco seleccionado a esta casilla
    if (_selectedShipId != null) {
      final ship = _myShips.firstWhere((s) => s.id == _selectedShipId);
      // Ajustar si queda cerca del borde para facilitar la colocación
      int targetR = r;
      int targetC = c;
      if (ship.horizontal && targetC + ship.length > _grid) {
        targetC = _grid - ship.length;
      }
      if (!ship.horizontal && targetR + ship.length > _grid) {
        targetR = _grid - ship.length;
      }
      if (_canPlaceShip(ship, targetR, targetC, ship.horizontal)) {
        ref.read(audioServiceProvider).playTap();
        setState(() {
          ship.row = targetR;
          ship.col = targetC;
          _rebuildFleetGrid();
        });
      } else {
        ref.read(audioServiceProvider).hapticLight();
      }
    }
  }

  void _rotateSelectedShip() {
    if (_myReady || _selectedShipId == null) return;
    final ship = _myShips.firstWhere((s) => s.id == _selectedShipId);
    if (ship.length <= 1) return;
    final nextHoriz = !ship.horizontal;
    int r = ship.row;
    int c = ship.col;
    if (nextHoriz && c + ship.length > _grid) c = _grid - ship.length;
    if (!nextHoriz && r + ship.length > _grid) r = _grid - ship.length;

    if (_canPlaceShip(ship, r, c, nextHoriz)) {
      ref.read(audioServiceProvider).playTap();
      setState(() {
        ship.row = r;
        ship.col = c;
        ship.horizontal = nextHoriz;
        _rebuildFleetGrid();
      });
    } else {
      ref.read(audioServiceProvider).hapticLight();
    }
  }

  void _triggerShotAnim({
    required int cellIndex,
    required bool onEnemyGrid,
    required bool isHit,
  }) {
    _shotCleanupTimer?.cancel();
    _activeShot = _ShotAnim(
      cellIndex: cellIndex,
      onEnemyGrid: onEnemyGrid,
      isHit: isHit,
      startedAt: DateTime.now(),
    );
    _shotCleanupTimer = Timer(const Duration(milliseconds: 760), () {
      if (mounted) setState(() => _activeShot = null);
    });
  }

  void _resetMatch() {
    _botTimer?.cancel();
    _shotCleanupTimer?.cancel();
    _room.resetRewardFlag();
    setState(() {
      _randomizeMyShips();
      _selectedShipId = _myShips.isNotEmpty ? _myShips.first.id : null;
      _botFleet = generateSeaBattleFleet(_rng);
      _myShotsOnEnemy = List.filled(_grid * _grid, 0);
      _enemyShotsOnMe = List.filled(_grid * _grid, 0);
      _activeShot = null;
      _pendingRemoteShot = false;
      _myReady = false;
      _rivalReady = _room.isBotMode;
      _turn = 1;
      _winner = 0;
      _myHits = 0;
      _rivalHits = 0;
      _enemyShipsRemaining = 4;
    });
    _room.resetMusic();
  }

  void _onP2PMessage(Map<String, dynamic> msg) {
    final t = msg['t'];
    if (t == 'ready') {
      setState(() => _rivalReady = true);
    } else if (t == 'shot') {
      final idx = (msg['i'] as num?)?.toInt() ?? -1;
      if (idx < 0 || idx >= _grid * _grid || _enemyShotsOnMe[idx] != 0) return;
      final isHit = _myFleet[idx] != 0;
      _triggerShotAnim(cellIndex: idx, onEnemyGrid: false, isHit: isHit);
      setState(() {
        _enemyShotsOnMe[idx] = isHit ? 2 : 1;
        if (isHit) {
          _rivalHits++;
          ref.read(audioServiceProvider).playBomb();
        } else {
          ref.read(audioServiceProvider).playSplash();
        }
        if (_rivalHits >= _totalShipCells) {
          _winner = _myId == 1 ? 2 : 1;
          _room.claimMatchReward(iWon: false);
        } else if (!isHit) {
          _turn = _myId;
        }
      });
      _updateBattleshipTensionMusic();
      _room.send({'t': 'res', 'i': idx, 'hit': isHit ? 1 : 0, 'rem': _countMyRemainingShips()});
    } else if (t == 'res') {
      final idx = (msg['i'] as num?)?.toInt() ?? -1;
      final isHit = msg['hit'] == 1;
      final rem = (msg['rem'] as num?)?.toInt();
      if (idx < 0 || idx >= _grid * _grid) return;
      _pendingRemoteShot = false;
      _triggerShotAnim(cellIndex: idx, onEnemyGrid: true, isHit: isHit);
      setState(() {
        _myShotsOnEnemy[idx] = isHit ? 2 : 1;
        if (rem != null) _enemyShipsRemaining = rem;
        if (isHit) {
          _myHits++;
          ref.read(audioServiceProvider).playCoin();
        } else {
          ref.read(audioServiceProvider).playSplash();
        }
        if (_myHits >= _totalShipCells) {
          _winner = _myId;
          ref.read(audioServiceProvider).playWin();
          _room.claimMatchReward(iWon: true);
        } else if (!isHit) {
          _turn = _myId == 1 ? 2 : 1;
        }
      });
      _updateBattleshipTensionMusic();
    } else if (t == 'rematch') {
      _resetMatch();
    }
  }

  void _confirmFleet() {
    ref.read(audioServiceProvider).playTap();
    setState(() {
      _selectedShipId = null;
      _myReady = true;
    });
    _room.send({'t': 'ready'});
  }

  void _fireAt(int idx) {
    if (!_isMyTurn || _myShotsOnEnemy[idx] != 0) return;
    ref.read(audioServiceProvider).playWhoosh();

    if (_room.isBotMode) {
      final isHit = _botFleet[idx] != 0;
      _triggerShotAnim(cellIndex: idx, onEnemyGrid: true, isHit: isHit);
      setState(() {
        _myShotsOnEnemy[idx] = isHit ? 2 : 1;
        if (isHit) {
          _myHits++;
          ref.read(audioServiceProvider).playCoin();
        } else {
          ref.read(audioServiceProvider).playSplash();
        }
        if (_myHits >= _totalShipCells) {
          _winner = 1;
          ref.read(audioServiceProvider).playWin();
          _room.claimMatchReward(iWon: true);
        } else if (!isHit) {
          _turn = 2;
        }
      });
      _updateBattleshipTensionMusic();
      if (_winner == 0 && _turn == 2) _scheduleBotShot();
    } else {
      _pendingRemoteShot = true;
      _room.send({'t': 'shot', 'i': idx});
    }
  }

  void _scheduleBotShot() {
    _botTimer?.cancel();
    _botTimer = Timer(const Duration(milliseconds: 680), () {
      if (!mounted || !_room.isBotMode || _winner != 0 || _turn != 2) return;
      final untried = [for (int i = 0; i < _grid * _grid; i++) if (_enemyShotsOnMe[i] == 0) i];
      if (untried.isEmpty) return;

      int? target;
      for (int i = 0; i < _grid * _grid; i++) {
        if (_enemyShotsOnMe[i] == 2) {
          final r = i ~/ _grid;
          final c = i % _grid;
          for (final d in [[-1, 0], [1, 0], [0, -1], [0, 1]]) {
            final nr = r + d[0];
            final nc = c + d[1];
            if (nr >= 0 && nr < _grid && nc >= 0 && nc < _grid) {
              final ni = nr * _grid + nc;
              if (_enemyShotsOnMe[ni] == 0) {
                target = ni;
                break;
              }
            }
          }
          if (target != null) break;
        }
      }
      target ??= untried[_rng.nextInt(untried.length)];

      final isHit = _myFleet[target] != 0;
      _triggerShotAnim(cellIndex: target, onEnemyGrid: false, isHit: isHit);
      setState(() {
        _enemyShotsOnMe[target!] = isHit ? 2 : 1;
        if (isHit) {
          _rivalHits++;
          ref.read(audioServiceProvider).playBomb();
        } else {
          ref.read(audioServiceProvider).playSplash();
        }
        if (_rivalHits >= _totalShipCells) {
          _winner = 2;
          _room.claimMatchReward(iWon: false);
        } else if (!isHit) {
          _turn = 1;
        }
      });
      _updateBattleshipTensionMusic();
      if (_winner == 0 && _turn == 2) _scheduleBotShot();
    });
  }

  @override
  Widget build(BuildContext context) {
    final iWon = _winner == _myId;

    return Scaffold(
      backgroundColor: const Color(0xFF0D47A1),
      body: Stack(
        children: [
          // Fondo marino animado con olas suaves estilo garabato
          Positioned.fill(
            child: AnimatedBuilder(
              animation: _seaAnimCtrl,
              builder: (_, __) => CustomPaint(
                painter: _OceanBackdropPainter(phase: _seaAnimCtrl.value),
              ),
            ),
          ),

          SafeArea(
            child: Stack(
              children: [
                Column(
                  children: [
                    P2PTopBar(
                      room: _room,
                      onClose: () => Navigator.of(context).pop(),
                      myScore: _myHits,
                      rivalScore: _rivalHits,
                    ),

                    if (!_inBattle) ...[
                      // Fase de colocación interactiva: selecciona barco, mueve o rota
                      Padding(
                        padding: const EdgeInsets.only(top: 2, bottom: 8),
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: 0.92),
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(color: GarabuTheme.deepEspresso, width: 1.6),
                          ),
                          child: const Text(
                            'Toca un barco y toca el mar para moverlo',
                            style: TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w800,
                              color: GarabuTheme.deepEspresso,
                            ),
                          ),
                        ),
                      ),
                      Expanded(
                        child: Center(
                          child: Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 20),
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                AspectRatio(
                                  aspectRatio: 1,
                                  child: _buildSeaGrid(isEnemy: false, interactivePlacement: true),
                                ),
                                const SizedBox(height: 14),
                                Wrap(
                                  alignment: WrapAlignment.center,
                                  spacing: 8,
                                  runSpacing: 8,
                                  children: [
                                    ElevatedButton.icon(
                                      onPressed: (_myReady || _selectedShipId == null)
                                          ? null
                                          : _rotateSelectedShip,
                                      icon: const Icon(Icons.rotate_90_degrees_cw_rounded, size: 18),
                                      label: const Text('Rotar'),
                                      style: ElevatedButton.styleFrom(
                                        backgroundColor: const Color(0xFFFFF8E1),
                                        foregroundColor: GarabuTheme.deepEspresso,
                                        shape: RoundedRectangleBorder(
                                          borderRadius: BorderRadius.circular(14),
                                        ),
                                      ),
                                    ),
                                    ElevatedButton.icon(
                                      onPressed: _myReady
                                          ? null
                                          : () {
                                              ref.read(audioServiceProvider).playTap();
                                              setState(() => _randomizeMyShips());
                                            },
                                      icon: const Icon(Icons.shuffle_rounded, size: 18),
                                      label: const Text('Aleatorio'),
                                      style: ElevatedButton.styleFrom(
                                        backgroundColor: const Color(0xFFFFF8E1),
                                        foregroundColor: GarabuTheme.deepEspresso,
                                        shape: RoundedRectangleBorder(
                                          borderRadius: BorderRadius.circular(14),
                                        ),
                                      ),
                                    ),
                                    ElevatedButton.icon(
                                      onPressed: _myReady ? null : _confirmFleet,
                                      icon: const Icon(Icons.rocket_launch_rounded, size: 18),
                                      label: Text(_myReady ? 'Esperando...' : '¡A luchar!'),
                                      style: ElevatedButton.styleFrom(
                                        backgroundColor: const Color(0xFFFFA000),
                                        foregroundColor: Colors.white,
                                        shape: RoundedRectangleBorder(
                                          borderRadius: BorderRadius.circular(14),
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ] else ...[
                      // Indicador de turno
                      Padding(
                        padding: const EdgeInsets.only(bottom: 6),
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                          decoration: BoxDecoration(
                            color: _isMyTurn
                                ? const Color(0xFFFFF8E1)
                                : Colors.white.withValues(alpha: 0.88),
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(
                              color: _isMyTurn
                                  ? const Color(0xFFFFA000)
                                  : GarabuTheme.deepEspresso,
                              width: 1.8,
                            ),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                _isMyTurn ? Icons.rocket_launch_rounded : Icons.radar_rounded,
                                size: 16,
                                color: _isMyTurn
                                    ? const Color(0xFFE65100)
                                    : const Color(0xFF0277BD),
                              ),
                              const SizedBox(width: 6),
                              Text(
                                _isMyTurn
                                    ? 'Lanza un cohete al mar rival'
                                    : 'Turno de ${_room.rivalName}',
                                style: const TextStyle(
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w900,
                                  color: GarabuTheme.deepEspresso,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),

                      // Radar enemigo grande (para lanzar cohetes)
                      Expanded(
                        flex: 3,
                        child: Center(
                          child: Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 18),
                            child: AspectRatio(
                              aspectRatio: 1,
                              child: _buildSeaGrid(isEnemy: true),
                            ),
                          ),
                        ),
                      ),

                      // Mini mapa de tu propia flota abajo con siluetas reales de barcos
                      Padding(
                        padding: const EdgeInsets.fromLTRB(18, 6, 18, 12),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            SizedBox(
                              width: 124,
                              height: 124,
                              child: _buildSeaGrid(isEnemy: false, compact: true),
                            ),
                            const SizedBox(width: 14),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                              decoration: BoxDecoration(
                                color: Colors.white.withValues(alpha: 0.90),
                                borderRadius: BorderRadius.circular(16),
                                border: Border.all(color: GarabuTheme.deepEspresso, width: 1.6),
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    'Tu flota: ${_totalShipCells - _rivalHits}/$_totalShipCells',
                                    style: const TextStyle(
                                      fontSize: 12.5,
                                      fontWeight: FontWeight.w900,
                                      color: GarabuTheme.deepEspresso,
                                    ),
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    'Impactos: $_myHits/$_totalShipCells',
                                    style: const TextStyle(
                                      fontSize: 12.5,
                                      fontWeight: FontWeight.w900,
                                      color: Color(0xFFD84315),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ],
                ),

                if (!_room.isReadyToPlay) P2PWaitingOverlay(room: _room),
                if (_winner != 0)
                  P2PResultOverlay(
                    title: iWon ? '¡Flota Hundida!' : '¡Ganó ${_room.rivalName}!',
                    scoreLine: '$_myHits — $_rivalHits',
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
        ],
      ),
    );
  }

  Widget _buildSeaGrid({
    required bool isEnemy,
    bool compact = false,
    bool interactivePlacement = false,
  }) {
    final shots = isEnemy ? _myShotsOnEnemy : _enemyShotsOnMe;
    final pad = compact ? 4.0 : 8.0;

    return Container(
      padding: EdgeInsets.all(pad),
      decoration: BoxDecoration(
        color: isEnemy
            ? const Color(0xFF0277BD).withValues(alpha: 0.88)
            : const Color(0xFF0288D1).withValues(alpha: 0.88),
        borderRadius: BorderRadius.circular(compact ? 14 : 22),
        border: Border.all(
          color: const Color(0xFFFFF8E1),
          width: compact ? 2.0 : 3.0,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.28),
            blurRadius: 12,
            offset: const Offset(0, 5),
          ),
        ],
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final boardSize = constraints.maxWidth;
          final cellSize = boardSize / _grid;

          return AnimatedBuilder(
            animation: _seaAnimCtrl,
            builder: (_, __) {
              double? animProgress;
              if (_activeShot != null && _activeShot!.onEnemyGrid == isEnemy) {
                final elapsedMs =
                    DateTime.now().difference(_activeShot!.startedAt).inMilliseconds;
                animProgress = (elapsedMs / 700.0).clamp(0.0, 1.0);
              }

              return Stack(
                clipBehavior: Clip.none,
                children: [
                  // 1. Cuadrícula del mar + siluetas reales de barcos + olas
                  Positioned.fill(
                    child: CustomPaint(
                      painter: _SeaBoardPainter(
                        grid: _grid,
                        ships: isEnemy ? const [] : _myShips,
                        selectedShipId: interactivePlacement ? _selectedShipId : null,
                        shots: shots,
                        wavePhase: _seaAnimCtrl.value,
                        compact: compact,
                      ),
                    ),
                  ),

                  // 2. Zonas clicables por casilla + iconos de impacto/chapuzón
                  for (int i = 0; i < _grid * _grid; i++)
                    Positioned(
                      left: (i % _grid) * cellSize,
                      top: (i ~/ _grid) * cellSize,
                      width: cellSize,
                      height: cellSize,
                      child: GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: interactivePlacement
                            ? () => _onTapPlacementCell(i)
                            : (isEnemy ? () => _fireAt(i) : null),
                        child: Center(
                          child: shots[i] == 2
                              ? Icon(
                                  Icons.local_fire_department_rounded,
                                  size: compact ? 13 : 25,
                                  color: const Color(0xFFFFEB3B),
                                  shadows: const [
                                    Shadow(color: Color(0xFFD84315), blurRadius: 6),
                                  ],
                                )
                              : (shots[i] == 1
                                  ? Icon(
                                      Icons.water_drop_rounded,
                                      size: compact ? 9 : 16,
                                      color: Colors.white.withValues(alpha: 0.78),
                                    )
                                  : null),
                        ),
                      ),
                    ),

                  // 3. Animación de cohete cayendo + chapuzón de agua o explosión de fuego
                  if (_activeShot != null &&
                      _activeShot!.onEnemyGrid == isEnemy &&
                      animProgress != null)
                    Positioned.fill(
                      child: IgnorePointer(
                        child: CustomPaint(
                          painter: _RocketAndSplashPainter(
                            grid: _grid,
                            cellIndex: _activeShot!.cellIndex,
                            isHit: _activeShot!.isHit,
                            progress: animProgress,
                          ),
                        ),
                      ),
                    ),
                ],
              );
            },
          );
        },
      ),
    );
  }
}

class _OceanBackdropPainter extends CustomPainter {
  final double phase;

  const _OceanBackdropPainter({required this.phase});

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;

    canvas.drawRect(
      Rect.fromLTWH(0, 0, w, h),
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFF0288D1), Color(0xFF01579B), Color(0xFF0D47A1)],
        ).createShader(Rect.fromLTWH(0, 0, w, h)),
    );

    final wavePaint = Paint()
      ..color = Colors.white.withValues(alpha: 0.14)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.4
      ..strokeCap = StrokeCap.round;

    for (int row = 0; row < 9; row++) {
      final y = (row + 0.5) * (h / 9);
      final shift = sin(phase * 2 * pi + row) * 16.0;
      final p = Path();
      for (double x = -40; x <= w + 40; x += 48) {
        final sx = x + shift;
        if (x == -40) {
          p.moveTo(sx, y);
        } else {
          p.quadraticBezierTo(sx - 24, y - 7, sx, y);
        }
      }
      canvas.drawPath(p, wavePaint);
    }
  }

  @override
  bool shouldRepaint(covariant _OceanBackdropPainter oldDelegate) =>
      oldDelegate.phase != phase;
}

class _SeaBoardPainter extends CustomPainter {
  final int grid;
  final List<_NavalShip> ships;
  final int? selectedShipId;
  final List<int> shots;
  final double wavePhase;
  final bool compact;

  const _SeaBoardPainter({
    required this.grid,
    required this.ships,
    required this.selectedShipId,
    required this.shots,
    required this.wavePhase,
    required this.compact,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final cell = size.width / grid;

    // 1. Celdas de agua con olas sutiles y disparos previos
    final gridLine = Paint()
      ..color = Colors.white.withValues(alpha: 0.24)
      ..style = PaintingStyle.stroke
      ..strokeWidth = compact ? 0.9 : 1.3;

    for (int r = 0; r < grid; r++) {
      for (int c = 0; c < grid; c++) {
        final rect = Rect.fromLTWH(c * cell, r * cell, cell, cell);
        final shot = shots[r * grid + c];
        if (shot == 2) {
          canvas.drawRect(rect.deflate(1), Paint()..color = const Color(0xFFD84315).withValues(alpha: 0.45));
        } else if (shot == 1) {
          canvas.drawRect(rect.deflate(1), Paint()..color = Colors.white.withValues(alpha: 0.16));
        }
        canvas.drawRect(rect, gridLine);
      }
    }

    // Onditas sutiles en el tablero
    if (!compact) {
      final ripple = Paint()
        ..color = Colors.white.withValues(alpha: 0.18)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.4
        ..strokeCap = StrokeCap.round;
      for (int r = 0; r < grid; r++) {
        for (int c = 0; c < grid; c++) {
          if ((r + c).isEven) {
            final cx = c * cell + cell * 0.5 + sin(wavePhase * 2 * pi + r) * 3;
            final cy = r * cell + cell * 0.55;
            canvas.drawArc(
              Rect.fromCenter(center: Offset(cx, cy), width: cell * 0.36, height: cell * 0.14),
              0.2,
              pi - 0.4,
              false,
              ripple,
            );
          }
        }
      }
    }

    // 2. Siluetas reales de barcos dibujados a mano (casco, proa puntiaguda, cabina, ojos de buey)
    for (final s in ships) {
      final isSelected = selectedShipId == s.id;
      final left = s.col * cell;
      final top = s.row * cell;
      final shipW = (s.horizontal ? s.length : 1) * cell;
      final shipH = (s.horizontal ? 1 : s.length) * cell;
      final rect = Rect.fromLTWH(left, top, shipW, shipH).deflate(compact ? 2.0 : 4.5);

      canvas.save();
      canvas.translate(rect.center.dx, rect.center.dy);
      if (!s.horizontal) {
        canvas.rotate(pi / 2);
      }
      final bw = s.horizontal ? rect.width : rect.height;
      final bh = s.horizontal ? rect.height : rect.width;
      final halfW = bw * 0.5;
      final halfH = bh * 0.5;

      // Halo si el barco está seleccionado para mover/rotar
      if (isSelected) {
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromCenter(center: Offset.zero, width: bw + 6, height: bh + 6),
            Radius.circular(halfH),
          ),
          Paint()
            ..color = const Color(0xFFFFEE58).withValues(alpha: 0.45)
            ..style = PaintingStyle.stroke
            ..strokeWidth = 3.2,
        );
      }

      // Casco con proa puntiaguda hacia la derecha y popa redondeada
      final hull = Path()
        ..moveTo(-halfW + halfH * 0.4, -halfH * 0.85)
        ..lineTo(halfW - halfH * 0.9, -halfH * 0.85)
        ..quadraticBezierTo(halfW, -halfH * 0.45, halfW, 0)
        ..quadraticBezierTo(halfW, halfH * 0.45, halfW - halfH * 0.9, halfH * 0.85)
        ..lineTo(-halfW + halfH * 0.4, halfH * 0.85)
        ..quadraticBezierTo(-halfW, halfH * 0.65, -halfW, 0)
        ..quadraticBezierTo(-halfW, -halfH * 0.65, -halfW + halfH * 0.4, -halfH * 0.85)
        ..close();

      canvas.drawPath(hull, Paint()..color = const Color(0xFF5D4037));
      canvas.drawPath(
        hull,
        Paint()
          ..color = isSelected ? const Color(0xFFFFEE58) : const Color(0xFFFFF8E1)
          ..style = PaintingStyle.stroke
          ..strokeWidth = compact ? 1.4 : 2.2,
      );

      // Cubierta interior y cabina
      final deck = RRect.fromRectAndRadius(
        Rect.fromCenter(center: Offset(-halfW * 0.10, 0), width: bw * 0.56, height: bh * 0.52),
        Radius.circular(bh * 0.22),
      );
      canvas.drawRRect(deck, Paint()..color = const Color(0xFFBCAAA4));

      // Cabina / torreta del barco
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromCenter(center: Offset(-halfW * 0.14, 0), width: bh * 0.56, height: bh * 0.42),
          const Radius.circular(4),
        ),
        Paint()..color = const Color(0xFFFFF8E1),
      );
      // Banderita roja pequeña
      if (!compact) {
        canvas.drawCircle(
          Offset(halfW * 0.42, 0),
          bh * 0.11,
          Paint()..color = const Color(0xFFFF7043),
        );
      }

      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(covariant _SeaBoardPainter oldDelegate) => true;
}

class _RocketAndSplashPainter extends CustomPainter {
  final int grid;
  final int cellIndex;
  final bool isHit;
  final double progress; // 0..0.38 vuelo del cohete, 0.38..1.0 chapuzón o explosión

  const _RocketAndSplashPainter({
    required this.grid,
    required this.cellIndex,
    required this.isHit,
    required this.progress,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final cell = size.width / grid;
    final target = Offset(
      (cellIndex % grid + 0.5) * cell,
      (cellIndex ~/ grid + 0.5) * cell,
    );

    if (progress < 0.38) {
      // Fase 1: Cohete volando desde abajo hacia la casilla objetivo
      final t = (progress / 0.38).clamp(0.0, 1.0);
      final start = Offset(size.width * 0.5, size.height + 24);
      final cur = Offset.lerp(start, target, Curves.easeIn.transform(t))!;
      final angle = atan2(target.dy - start.dy, target.dx - start.dx) + pi / 2;

      // Estela de humo del cohete
      canvas.drawLine(
        Offset.lerp(start, cur, 0.65)!,
        cur,
        Paint()
          ..color = const Color(0xFFFFF59D).withValues(alpha: 0.75)
          ..strokeWidth = 4.0
          ..strokeCap = StrokeCap.round,
      );

      // Silueta de cohete garabato
      canvas.save();
      canvas.translate(cur.dx, cur.dy);
      canvas.rotate(angle);
      final rocket = Path()
        ..moveTo(0, -14)
        ..lineTo(6, 4)
        ..lineTo(-6, 4)
        ..close();
      canvas.drawPath(rocket, Paint()..color = const Color(0xFFFF5252));
      canvas.drawPath(
        rocket,
        Paint()
          ..color = Colors.white
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.6,
      );
      canvas.drawCircle(const Offset(0, 7), 4, Paint()..color = const Color(0xFFFFD54F));
      canvas.restore();
    } else {
      // Fase 2: Chapuzón de agua animado (miss) o Explosión de fuego (hit)
      final t = ((progress - 0.38) / 0.62).clamp(0.0, 1.0);
      final fade = (1.0 - t).clamp(0.0, 1.0);

      if (isHit) {
        // Explosión de fuego + ondas
        canvas.drawCircle(
          target,
          cell * (0.28 + t * 0.72),
          Paint()..color = const Color(0xFFFF7043).withValues(alpha: 0.65 * fade),
        );
        canvas.drawCircle(
          target,
          cell * (0.18 + t * 0.42),
          Paint()..color = const Color(0xFFFFEE58).withValues(alpha: 0.85 * fade),
        );
      } else {
        // Chapuzón de agua: 2 ondas concéntricas + 6 gotitas saltando hacia arriba
        for (int k = 0; k < 2; k++) {
          final r = cell * (0.18 + t * (0.55 + k * 0.25));
          canvas.drawCircle(
            target,
            r,
            Paint()
              ..color = Colors.white.withValues(alpha: 0.85 * fade)
              ..style = PaintingStyle.stroke
              ..strokeWidth = 2.6 * fade,
          );
        }
        final dropPaint = Paint()..color = const Color(0xFFE1F5FE).withValues(alpha: fade);
        for (int i = 0; i < 6; i++) {
          final a = -pi + (i / 5) * pi;
          final dx = cos(a) * cell * 0.55 * t;
          final dy = sin(a) * cell * 0.60 * t + (t * t) * cell * 0.35;
          canvas.drawCircle(Offset(target.dx + dx, target.dy + dy), 3.2 * fade + 1.0, dropPaint);
        }
      }
    }
  }

  @override
  bool shouldRepaint(covariant _RocketAndSplashPainter oldDelegate) =>
      oldDelegate.progress != progress || oldDelegate.cellIndex != cellIndex;
}
