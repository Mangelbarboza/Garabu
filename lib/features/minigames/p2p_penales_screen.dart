import 'dart:async';
import 'dart:math';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/services/audio_service.dart';
import '../../core/services/offline_sync_service.dart';
import '../../core/theme/garabu_theme.dart';
import '../canvas/presentation/widgets/eye_widget.dart';
import '../lobby/domain/couple_model.dart';
import '../pet/domain/pet_model.dart';
import 'widgets/garabu_minigame_widgets.dart';
import 'widgets/p2p_game_shell.dart';

class P2PPenalesScreen extends ConsumerStatefulWidget {
  final PetModel pet;
  final CoupleModel couple;

  const P2PPenalesScreen({super.key, required this.pet, required this.couple});

  @override
  ConsumerState<P2PPenalesScreen> createState() => _P2PPenalesScreenState();
}

class _P2PPenalesScreenState extends ConsumerState<P2PPenalesScreen> {
  // 5 zonas de la portería: 0=izq-arriba, 1=centro, 2=der-arriba, 3=izq-abajo, 4=der-abajo
  static const List<Offset> _zoneTargets = [
    Offset(0.20, 0.28),
    Offset(0.50, 0.36),
    Offset(0.80, 0.28),
    Offset(0.20, 0.72),
    Offset(0.80, 0.72),
  ];

  final Random _rng = Random();
  late final Map<String, Uint8List> _fruits;
  late final P2PRoomController _room;

  int _round = 1; // 1..6 (3 tiros cada uno, + muerte súbita si empatan)
  int _hostGoals = 0;
  int _guestGoals = 0;
  int? _myChoice;
  int? _rivalChoice;
  bool _revealing = false;
  bool? _lastWasGoal;
  String _ballFruit = 'manzana';
  bool _finished = false;
  Timer? _nextRoundTimer;

  // Rondas impares patea Host (1), pares patea Guest (2)
  int get _shooterId => _round.isOdd ? 1 : 2;
  int get _myId => _room.isHost ? 1 : 2;
  bool get _amShooter => _shooterId == _myId;

  @override
  void initState() {
    super.initState();
    _fruits = decodePetFruits(widget.pet);
    _room = P2PRoomController(
      ref: ref,
      couple: widget.couple,
      pet: widget.pet,
      gameKey: 'p2p_penales',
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
    _nextRoundTimer?.cancel();
    _room.dispose();
    super.dispose();
  }

  void _resetMatch() {
    _nextRoundTimer?.cancel();
    _room.resetRewardFlag();
    setState(() {
      _round = 1;
      _hostGoals = 0;
      _guestGoals = 0;
      _myChoice = null;
      _rivalChoice = null;
      _revealing = false;
      _lastWasGoal = null;
      _ballFruit = kRequiredFruitGameKeys[_rng.nextInt(kRequiredFruitGameKeys.length)];
      _finished = false;
    });
  }

  void _onP2PMessage(Map<String, dynamic> msg) {
    final t = msg['t'];
    if (t == 'pick') {
      final zone = (msg['z'] as num?)?.toInt();
      if (zone != null) {
        setState(() => _rivalChoice = zone);
        _tryResolveRound();
      }
    } else if (t == 'rematch') {
      _resetMatch();
    }
  }

  void _pickZone(int zone) {
    if (!_room.isReadyToPlay || _finished || _revealing || _myChoice != null) return;
    ref.read(audioServiceProvider).playTap();
    setState(() => _myChoice = zone);

    if (_room.isBotMode) {
      _rivalChoice = _rng.nextInt(_zoneTargets.length);
      _tryResolveRound();
    } else {
      _room.send({'t': 'pick', 'z': zone});
      _tryResolveRound();
    }
  }

  void _tryResolveRound() {
    if (_myChoice == null || _rivalChoice == null || _revealing) return;
    final shooterZone = _amShooter ? _myChoice! : _rivalChoice!;
    final keeperZone = _amShooter ? _rivalChoice! : _myChoice!;
    final isGoal = shooterZone != keeperZone;

    setState(() {
      _revealing = true;
      _lastWasGoal = isGoal;
      if (isGoal) {
        if (_shooterId == 1) {
          _hostGoals++;
        } else {
          _guestGoals++;
        }
      }
    });

    if ((isGoal && _amShooter) || (!isGoal && !_amShooter)) {
      ref.read(audioServiceProvider).playCoin();
    } else {
      ref.read(audioServiceProvider).playBomb();
    }

    _nextRoundTimer?.cancel();
    _nextRoundTimer = Timer(const Duration(milliseconds: 1450), () {
      if (!mounted) return;
      // Al completar pares de rondas >= 6, si no hay empate termina
      if (_round >= 6 && _round.isEven && _hostGoals != _guestGoals) {
        setState(() => _finished = true);
        final myG = _room.isHost ? _hostGoals : _guestGoals;
        final rivalG = _room.isHost ? _guestGoals : _hostGoals;
        final iWon = myG > rivalG;
        if (iWon) ref.read(audioServiceProvider).playWin();
        _room.claimMatchReward(iWon: iWon);
      } else {
        setState(() {
          _round++;
          _myChoice = null;
          _rivalChoice = null;
          _revealing = false;
          _lastWasGoal = null;
          _ballFruit = kRequiredFruitGameKeys[_rng.nextInt(kRequiredFruitGameKeys.length)];
        });
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final myGoals = _room.isHost ? _hostGoals : _guestGoals;
    final rivalGoals = _room.isHost ? _guestGoals : _hostGoals;
    final iWon = myGoals > rivalGoals;

    final shooterZone = _revealing ? (_amShooter ? _myChoice : _rivalChoice) : null;
    final keeperZone = _revealing ? (_amShooter ? _rivalChoice : _myChoice) : null;
    final keeperTarget = keeperZone != null ? _zoneTargets[keeperZone] : const Offset(0.5, 0.62);
    final ballTarget = shooterZone != null ? _zoneTargets[shooterZone] : const Offset(0.5, 1.18);

    return Scaffold(
      backgroundColor: const Color(0xFFE7F5D0),
      body: SafeArea(
        child: Stack(
          children: [
            Column(
              children: [
                P2PTopBar(
                  room: _room,
                  onClose: () => Navigator.of(context).pop(),
                  myScore: myGoals,
                  rivalScore: rivalGoals,
                ),
                // Rol actual compacto
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.94),
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(
                      color: _amShooter ? const Color(0xFF43A047) : const Color(0xFF0288D1),
                      width: 1.6,
                    ),
                  ),
                  child: Text(
                    _revealing
                        ? (_lastWasGoal == true ? '¡GOL!' : '¡ATAJADÓN!')
                        : (_myChoice != null
                            ? 'Esperando a ${_room.rivalName}...'
                            : (_amShooter ? 'Tira el penal (Ronda $_round)' : 'Ataja con tu Garabu (Ronda $_round)')),
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.bold,
                      color: GarabuTheme.deepEspresso,
                    ),
                  ),
                ),

                // Portería estilo garabato con 5 zonas clicables
                Expanded(
                  child: Center(
                    child: Padding(
                      padding: const EdgeInsets.all(18),
                      child: AspectRatio(
                        aspectRatio: 1.25,
                        child: LayoutBuilder(
                          builder: (context, c) {
                            final w = c.maxWidth;
                            final h = c.maxHeight;
                            return Stack(
                              clipBehavior: Clip.none,
                              children: [
                                // Red y marco de portería
                                Container(
                                  decoration: BoxDecoration(
                                    color: Colors.white.withValues(alpha: 0.78),
                                    borderRadius: const BorderRadius.vertical(top: Radius.circular(18)),
                                    border: const Border(
                                      top: BorderSide(color: GarabuTheme.deepEspresso, width: 5),
                                      left: BorderSide(color: GarabuTheme.deepEspresso, width: 5),
                                      right: BorderSide(color: GarabuTheme.deepEspresso, width: 5),
                                      bottom: BorderSide(color: Color(0xFF66BB6A), width: 3),
                                    ),
                                  ),
                                ),

                                // 5 dianas para elegir dónde tirar o lanzarse
                                for (int i = 0; i < _zoneTargets.length; i++)
                                  Positioned(
                                    left: _zoneTargets[i].dx * w - 28,
                                    top: _zoneTargets[i].dy * h - 28,
                                    child: GestureDetector(
                                      onTap: () => _pickZone(i),
                                      child: AnimatedContainer(
                                        duration: const Duration(milliseconds: 160),
                                        width: 56,
                                        height: 56,
                                        decoration: BoxDecoration(
                                          color: _myChoice == i
                                              ? (_amShooter
                                                  ? const Color(0xFF43A047).withValues(alpha: 0.25)
                                                  : const Color(0xFF0288D1).withValues(alpha: 0.25))
                                              : Colors.white.withValues(alpha: 0.85),
                                          shape: BoxShape.circle,
                                          border: Border.all(
                                            color: _myChoice == i
                                                ? (_amShooter ? const Color(0xFF2E7D32) : const Color(0xFF0277BD))
                                                : GarabuTheme.warmSand,
                                            width: _myChoice == i ? 3 : 1.8,
                                          ),
                                        ),
                                        child: Icon(
                                          _amShooter ? Icons.gps_fixed_rounded : Icons.pan_tool_rounded,
                                          size: 24,
                                          color: _myChoice == i
                                              ? GarabuTheme.deepEspresso
                                              : GarabuTheme.primaryBrown.withValues(alpha: 0.65),
                                        ),
                                      ),
                                    ),
                                  ),

                                // Portero Garabu lanzándose al punto elegido
                                AnimatedPositioned(
                                  duration: const Duration(milliseconds: 340),
                                  curve: Curves.easeOutBack,
                                  left: keeperTarget.dx * w - 42,
                                  top: keeperTarget.dy * h - 42,
                                  child: IgnorePointer(
                                    child: GarabuPetAvatar(
                                      pet: widget.pet,
                                      size: 84,
                                      emotion: _revealing && _lastWasGoal == false
                                          ? PetEmotion.happy
                                          : PetEmotion.neutral,
                                      mouthOpen: _revealing,
                                    ),
                                  ),
                                ),

                                // Balón (fruta dibujada) volando hacia la zona elegida
                                AnimatedPositioned(
                                  duration: const Duration(milliseconds: 360),
                                  curve: Curves.easeOutCubic,
                                  left: ballTarget.dx * w - 24,
                                  top: ballTarget.dy * h - 24,
                                  child: IgnorePointer(
                                    child: Container(
                                      width: 48,
                                      height: 48,
                                      padding: const EdgeInsets.all(4),
                                      decoration: BoxDecoration(
                                        color: Colors.white,
                                        shape: BoxShape.circle,
                                        border: Border.all(color: GarabuTheme.deepEspresso, width: 2),
                                        boxShadow: [
                                          BoxShadow(
                                            color: Colors.black.withValues(alpha: 0.14),
                                            blurRadius: 8,
                                          ),
                                        ],
                                      ),
                                      child: GarabuFruitSprite(
                                        fruitKey: _ballFruit,
                                        decodedFruits: _fruits,
                                        pet: widget.pet,
                                        size: 38,
                                      ),
                                    ),
                                  ),
                                ),
                              ],
                            );
                          },
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 28),
              ],
            ),

            if (!_room.isReadyToPlay) P2PWaitingOverlay(room: _room),
            if (_finished)
              P2PResultOverlay(
                title: iWon ? '¡Campeón de Penales!' : '¡Ganó ${_room.rivalName}!',
                scoreLine: '$myGoals — $rivalGoals',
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
    );
  }
}
