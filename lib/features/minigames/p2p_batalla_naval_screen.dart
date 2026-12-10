import 'dart:async';
import 'dart:math';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/services/audio_service.dart';
import '../../core/theme/garabu_theme.dart';
import '../../core/widgets/notebook_background.dart';
import '../lobby/domain/couple_model.dart';
import '../pet/domain/pet_model.dart';
import 'widgets/garabu_minigame_widgets.dart';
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

class P2PBatallaNavalScreen extends ConsumerStatefulWidget {
  final PetModel pet;
  final CoupleModel couple;

  const P2PBatallaNavalScreen({super.key, required this.pet, required this.couple});

  @override
  ConsumerState<P2PBatallaNavalScreen> createState() => _P2PBatallaNavalScreenState();
}

class _P2PBatallaNavalScreenState extends ConsumerState<P2PBatallaNavalScreen> {
  static const int _grid = 6;
  static const int _totalShipCells = 8; // 3 + 2 + 2 + 1

  final Random _rng = Random();
  late final Map<String, Uint8List> _fruits;
  late final P2PRoomController _room;

  // 0 = agua, 1..4 = barco
  List<int> _myFleet = [];
  // 0 = sin disparar, 1 = agua, 2 = impacto
  List<int> _myShotsOnEnemy = List.filled(_grid * _grid, 0);
  List<int> _enemyShotsOnMe = List.filled(_grid * _grid, 0);
  List<int> _botFleet = [];

  bool _myReady = false;
  bool _rivalReady = false;
  int _turn = 1; // 1 = Host, 2 = Guest
  int _winner = 0; // 0 = jugando, 1 = Host, 2 = Guest
  int _myHits = 0;
  int _rivalHits = 0;
  Timer? _botTimer;

  int get _myId => _room.isHost ? 1 : 2;
  bool get _inBattle => _myReady && _rivalReady;
  bool get _isMyTurn => _inBattle && _winner == 0 && _turn == _myId;

  @override
  void initState() {
    super.initState();
    _fruits = decodePetFruits(widget.pet);
    _myFleet = generateSeaBattleFleet(_rng);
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
    _room.dispose();
    super.dispose();
  }

  void _resetMatch() {
    _botTimer?.cancel();
    _room.resetRewardFlag();
    setState(() {
      _myFleet = generateSeaBattleFleet(_rng);
      _botFleet = generateSeaBattleFleet(_rng);
      _myShotsOnEnemy = List.filled(_grid * _grid, 0);
      _enemyShotsOnMe = List.filled(_grid * _grid, 0);
      _myReady = false;
      _rivalReady = _room.isBotMode;
      _turn = 1;
      _winner = 0;
      _myHits = 0;
      _rivalHits = 0;
    });
  }

  void _onP2PMessage(Map<String, dynamic> msg) {
    final t = msg['t'];
    if (t == 'ready') {
      setState(() => _rivalReady = true);
    } else if (t == 'shot') {
      // El rival me disparó en idx -> evalúo mi flota local (sin revelar el resto!) y respondo
      final idx = (msg['i'] as num?)?.toInt() ?? -1;
      if (idx < 0 || idx >= _grid * _grid || _enemyShotsOnMe[idx] != 0) return;
      final isHit = _myFleet[idx] != 0;
      setState(() {
        _enemyShotsOnMe[idx] = isHit ? 2 : 1;
        if (isHit) {
          _rivalHits++;
          ref.read(audioServiceProvider).playBomb();
        } else {
          ref.read(audioServiceProvider).playTap();
        }
        if (_rivalHits >= _totalShipCells) {
          _winner = _myId == 1 ? 2 : 1;
          _room.claimMatchReward(iWon: false);
        } else if (!isHit) {
          _turn = _myId;
        }
      });
      _room.send({'t': 'res', 'i': idx, 'hit': isHit ? 1 : 0});
    } else if (t == 'res') {
      final idx = (msg['i'] as num?)?.toInt() ?? -1;
      final isHit = msg['hit'] == 1;
      if (idx < 0 || idx >= _grid * _grid) return;
      setState(() {
        _myShotsOnEnemy[idx] = isHit ? 2 : 1;
        if (isHit) {
          _myHits++;
          ref.read(audioServiceProvider).playCoin();
        } else {
          ref.read(audioServiceProvider).playTap();
        }
        if (_myHits >= _totalShipCells) {
          _winner = _myId;
          ref.read(audioServiceProvider).playWin();
          _room.claimMatchReward(iWon: true);
        } else if (!isHit) {
          _turn = _myId == 1 ? 2 : 1;
        }
      });
    } else if (t == 'rematch') {
      _resetMatch();
    }
  }

  void _confirmFleet() {
    ref.read(audioServiceProvider).playTap();
    setState(() => _myReady = true);
    _room.send({'t': 'ready'});
  }

  void _fireAt(int idx) {
    if (!_isMyTurn || _myShotsOnEnemy[idx] != 0) return;

    if (_room.isBotMode) {
      final isHit = _botFleet[idx] != 0;
      setState(() {
        _myShotsOnEnemy[idx] = isHit ? 2 : 1;
        if (isHit) {
          _myHits++;
          ref.read(audioServiceProvider).playCoin();
        } else {
          ref.read(audioServiceProvider).playTap();
        }
        if (_myHits >= _totalShipCells) {
          _winner = 1;
          ref.read(audioServiceProvider).playWin();
          _room.claimMatchReward(iWon: true);
        } else if (!isHit) {
          _turn = 2;
        }
      });
      if (_winner == 0 && _turn == 2) _scheduleBotShot();
    } else {
      // Marca temporal hasta confirmación P2P instantánea (~20ms)
      _room.send({'t': 'shot', 'i': idx});
    }
  }

  void _scheduleBotShot() {
    _botTimer?.cancel();
    _botTimer = Timer(const Duration(milliseconds: 560), () {
      if (!mounted || !_room.isBotMode || _winner != 0 || _turn != 2) return;
      final untried = [for (int i = 0; i < _grid * _grid; i++) if (_enemyShotsOnMe[i] == 0) i];
      if (untried.isEmpty) return;

      // Bot busca celdas vecinas a impactos previos si hay alguno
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
      setState(() {
        _enemyShotsOnMe[target!] = isHit ? 2 : 1;
        if (isHit) {
          _rivalHits++;
          ref.read(audioServiceProvider).playBomb();
        } else {
          ref.read(audioServiceProvider).playTap();
        }
        if (_rivalHits >= _totalShipCells) {
          _winner = 2;
          _room.claimMatchReward(iWon: false);
        } else if (!isHit) {
          _turn = 1;
        }
      });
      if (_winner == 0 && _turn == 2) _scheduleBotShot();
    });
  }

  @override
  Widget build(BuildContext context) {
    final iWon = _winner == _myId;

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
                    myScore: _myHits,
                    rivalScore: _rivalHits,
                  ),

                  if (!_inBattle) ...[
                    // Fase de preparación rápida: ver tu flota y reordenar
                    Expanded(
                      child: Center(
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 22),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              AspectRatio(
                                aspectRatio: 1,
                                child: _buildSeaGrid(isEnemy: false),
                              ),
                              const SizedBox(height: 16),
                              Row(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  OutlinedButton.icon(
                                    onPressed: _myReady
                                        ? null
                                        : () {
                                            ref.read(audioServiceProvider).playTap();
                                            setState(() => _myFleet = generateSeaBattleFleet(_rng));
                                          },
                                    icon: const Icon(Icons.shuffle_rounded, size: 18),
                                    label: const Text('Reordenar'),
                                    style: OutlinedButton.styleFrom(
                                      foregroundColor: GarabuTheme.primaryBrown,
                                      side: const BorderSide(color: GarabuTheme.primaryBrown),
                                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                                    ),
                                  ),
                                  const SizedBox(width: 12),
                                  ElevatedButton.icon(
                                    onPressed: _myReady ? null : _confirmFleet,
                                    icon: const Icon(Icons.check_rounded, size: 18),
                                    label: Text(_myReady ? 'Esperando...' : '¡Listo!'),
                                    style: ElevatedButton.styleFrom(
                                      backgroundColor: GarabuTheme.primaryBrown,
                                      foregroundColor: Colors.white,
                                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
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
                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 5),
                        decoration: BoxDecoration(
                          color: _isMyTurn ? const Color(0xFFE1F5FE) : Colors.white,
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(
                            color: _isMyTurn ? const Color(0xFF0288D1) : GarabuTheme.warmSand,
                          ),
                        ),
                        child: Text(
                          _isMyTurn ? 'Dispara al mar de ${_room.rivalName}' : 'Turno de ${_room.rivalName}',
                          style: const TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.bold,
                            color: GarabuTheme.deepEspresso,
                          ),
                        ),
                      ),
                    ),

                    // Radar enemigo grande (para disparar)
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

                    // Mini mapa de tu propia flota abajo
                    Padding(
                      padding: const EdgeInsets.fromLTRB(18, 6, 18, 12),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          SizedBox(
                            width: 120,
                            height: 120,
                            child: _buildSeaGrid(isEnemy: false, compact: true),
                          ),
                          const SizedBox(width: 16),
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Tus barcos: ${_totalShipCells - _rivalHits}/$_totalShipCells',
                                style: const TextStyle(
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.bold,
                                  color: GarabuTheme.deepEspresso,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                'Hundidos: $_myHits/$_totalShipCells',
                                style: const TextStyle(
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.bold,
                                  color: Color(0xFF0288D1),
                                ),
                              ),
                            ],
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
      ),
    );
  }

  Widget _buildSeaGrid({required bool isEnemy, bool compact = false}) {
    final shots = isEnemy ? _myShotsOnEnemy : _enemyShotsOnMe;
    return Container(
      padding: EdgeInsets.all(compact ? 4 : 8),
      decoration: BoxDecoration(
        color: isEnemy ? const Color(0xFFE1F5FE) : const Color(0xFFE8F5E9),
        borderRadius: BorderRadius.circular(compact ? 14 : 20),
        border: Border.all(
          color: isEnemy ? const Color(0xFF0288D1) : GarabuTheme.primaryBrown,
          width: compact ? 1.8 : 2.5,
        ),
      ),
      child: GridView.builder(
        physics: const NeverScrollableScrollPhysics(),
        gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: _grid,
          crossAxisSpacing: compact ? 2 : 4,
          mainAxisSpacing: compact ? 2 : 4,
        ),
        itemCount: _grid * _grid,
        itemBuilder: (context, i) {
          final shot = shots[i];
          final hasMyShip = !isEnemy && _myFleet[i] != 0;
          Color cellBg = Colors.white.withValues(alpha: 0.78);
          if (shot == 2) {
            cellBg = const Color(0xFFFFCDD2);
          } else if (shot == 1) {
            cellBg = const Color(0xFFB3E5FC);
          } else if (hasMyShip) {
            cellBg = GarabuTheme.primaryBrown.withValues(alpha: 0.75);
          }

          return GestureDetector(
            onTap: isEnemy ? () => _fireAt(i) : null,
            child: Container(
              decoration: BoxDecoration(
                color: cellBg,
                borderRadius: BorderRadius.circular(compact ? 4 : 8),
                border: Border.all(
                  color: shot == 2
                      ? const Color(0xFFE53935)
                      : GarabuTheme.deepEspresso.withValues(alpha: 0.2),
                  width: 1.2,
                ),
              ),
              child: Center(
                child: shot == 2
                    ? GarabuFruitSprite(
                        fruitKey: 'naranja',
                        decodedFruits: _fruits,
                        pet: widget.pet,
                        size: compact ? 12 : 24,
                      )
                    : (shot == 1
                        ? Icon(
                            Icons.water_rounded,
                            size: compact ? 10 : 18,
                            color: const Color(0xFF0277BD),
                          )
                        : null),
              ),
            ),
          );
        },
      ),
    );
  }
}
