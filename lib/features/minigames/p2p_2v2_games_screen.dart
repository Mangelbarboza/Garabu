import 'dart:async';
import 'dart:math';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/l10n/app_strings.dart';
import '../../core/services/audio_service.dart';
import '../../core/theme/garabu_theme.dart';
import '../../core/widgets/notebook_background.dart';
import '../canvas/presentation/widgets/eye_widget.dart';
import '../lobby/domain/couple_model.dart';
import '../park/data/park_duel_session.dart';
import '../pet/data/pet_repository.dart';
import '../pet/domain/pet_model.dart';
import 'widgets/garabu_minigame_widgets.dart';
import 'widgets/p2p_game_shell.dart';

const List<String> _k2v2Fruits = ['manzana', 'naranja', 'pera', 'pina', 'banano', 'uva'];

/// Envoltura de Modo Espectador para duelos 1v1 cuando una pareja está paseando junta.
/// Bloquea cualquier interacción del espectador en el tablero, muestra banner discreto
/// y vuelve automáticamente al Parquecito cuando el duelo termina.
class ParkSpectatorGameScreen extends ConsumerStatefulWidget {
  final Widget child;
  final ParkDuelSession session;
  final String hostName;
  final String guestName;

  const ParkSpectatorGameScreen({
    super.key,
    required this.child,
    required this.session,
    required this.hostName,
    required this.guestName,
  });

  @override
  ConsumerState<ParkSpectatorGameScreen> createState() => _ParkSpectatorGameScreenState();
}

class _ParkSpectatorGameScreenState extends ConsumerState<ParkSpectatorGameScreen> {
  StreamSubscription<void>? _endSub;
  bool _popped = false;

  @override
  void initState() {
    super.initState();
    _endSub = widget.session.onEnded.listen((_) {
      if (!mounted || _popped) return;
      _popped = true;
      Navigator.of(context).pop();
    });
  }

  @override
  void dispose() {
    _endSub?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = ref.watch(appStringsProvider);
    return Scaffold(
      body: Stack(
        children: [
          AbsorbPointer(child: widget.child),
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            child: SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
                child: Row(
                  children: [
                    IconButton(
                      icon: const Icon(Icons.close_rounded, color: GarabuTheme.deepEspresso),
                      style: IconButton.styleFrom(
                        backgroundColor: Colors.white.withValues(alpha: 0.94),
                        side: const BorderSide(color: GarabuTheme.warmSand),
                      ),
                      onPressed: () {
                        if (_popped) return;
                        _popped = true;
                        Navigator.of(context).pop();
                      },
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Center(
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                          decoration: BoxDecoration(
                            color: const Color(0xFF2C2420).withValues(alpha: 0.88),
                            borderRadius: BorderRadius.circular(18),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(Icons.visibility_rounded,
                                  size: 15, color: Color(0xFFFFD54F)),
                              const SizedBox(width: 6),
                              Flexible(
                                child: Text(
                                  '${s.spectatorMode} · ${widget.hostName} vs ${widget.guestName}',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.bold,
                                    color: Colors.white,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// =============================================================================
// BARRA SUPERIOR COMPARTIDA PARA LOS 3 JUEGOS 2v2 EN VIVO (CON 5 REACCIONES)
// =============================================================================
class _Park2v2TopBar extends StatelessWidget {
  final String myTeamName;
  final String oppTeamName;
  final int myScore;
  final int oppScore;
  final String badgeText;
  final VoidCallback onClose;
  final VoidCallback onToggleReactions;

  const _Park2v2TopBar({
    required this.myTeamName,
    required this.oppTeamName,
    required this.myScore,
    required this.oppScore,
    required this.badgeText,
    required this.onClose,
    required this.onToggleReactions,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      child: Row(
        children: [
          IconButton(
            icon: const Icon(Icons.close_rounded, color: GarabuTheme.deepEspresso),
            style: IconButton.styleFrom(
              backgroundColor: Colors.white.withValues(alpha: 0.94),
            ),
            onPressed: onClose,
          ),
          const Spacer(),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.95),
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: GarabuTheme.warmSand, width: 1.5),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  '$oppTeamName ',
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: Color(0xFFD81B60),
                  ),
                ),
                Text(
                  '$oppScore',
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w900,
                    color: Color(0xFFD81B60),
                  ),
                ),
                const Padding(
                  padding: EdgeInsets.symmetric(horizontal: 7),
                  child: Text('—', style: TextStyle(color: GarabuTheme.warmSand)),
                ),
                Text(
                  '$myScore',
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w900,
                    color: GarabuTheme.primaryBrown,
                  ),
                ),
                Text(
                  ' $myTeamName',
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: GarabuTheme.primaryBrown,
                  ),
                ),
              ],
            ),
          ),
          const Spacer(),
          P2PReactionTriggerButton(onTap: onToggleReactions),
          const SizedBox(width: 6),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
            decoration: BoxDecoration(
              color: const Color(0xFFE8F5E9),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: const Color(0xFF43A047)),
            ),
            child: Text(
              badgeText,
              style: const TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w800,
                color: Color(0xFF2E7D32),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// =============================================================================
// JUEGO 2v2 #1: TIRA Y AFLOJA 2v2 (PAREJA VS PAREJA CON COMBO SINCRONIZADO!)
// =============================================================================
class P2P2v2TiraCuerdaScreen extends ConsumerStatefulWidget {
  final PetModel pet;
  final CoupleModel couple;

  const P2P2v2TiraCuerdaScreen({
    super.key,
    required this.pet,
    required this.couple,
  });

  @override
  ConsumerState<P2P2v2TiraCuerdaScreen> createState() => _P2P2v2TiraCuerdaScreenState();
}

class _P2P2v2TiraCuerdaScreenState extends ConsumerState<P2P2v2TiraCuerdaScreen> {
  ParkDuelSession? _session;
  StreamSubscription<Map<String, dynamic>>? _msgSub;
  StreamSubscription<void>? _endSub;
  Timer? _tick;

  double _ropePos = 0.0; // -1.0 = gana Equipo B, +1.0 = gana Equipo A
  int _roundsA = 0;
  int _roundsB = 0;
  bool _finished = false;
  bool _disconnected = false;
  bool _rewardClaimed = false;
  bool _comboFlash = false;
  DateTime _lastSlot0Tap = DateTime.fromMillisecondsSinceEpoch(0);
  DateTime _lastSlot1Tap = DateTime.fromMillisecondsSinceEpoch(0);
  DateTime _lastSlot2Tap = DateTime.fromMillisecondsSinceEpoch(0);
  DateTime _lastSlot3Tap = DateTime.fromMillisecondsSinceEpoch(0);
  int _frame = 0;

  bool _pickerOpen = false;
  P2PReactionType? _myReaction;
  P2PReactionType? _rivalReaction;
  Timer? _myReactTimer;
  Timer? _rivalReactTimer;

  bool get _isHost => _session?.isHost ?? true;
  bool get _isTeamA => _session?.isTeamA ?? true;
  int get _slot => _session?.slot ?? 0;

  @override
  void initState() {
    super.initState();
    _music = GameMusicHandle.start(ref, GameMusicMode.chaos);
    _session = ParkDuelBridge.consumeForGame('p2p_2v2_tira_cuerda');
    _msgSub = _session?.incomingMessages.listen(_onMsg);
    _endSub = _session?.onEnded.listen((_) {
      if (mounted) setState(() => _disconnected = true);
    });
    _tick = Timer.periodic(const Duration(milliseconds: 33), (_) => _onTick());
  }

  late final GameMusicHandle _music;

  @override
  void dispose() {
    _tick?.cancel();
    _myReactTimer?.cancel();
    _rivalReactTimer?.cancel();
    _msgSub?.cancel();
    _endSub?.cancel();
    _session?.leave();
    _music.dispose();
    super.dispose();
  }

  void _onMsg(Map<String, dynamic> msg) {
    if (!mounted) return;
    final t = msg['t'];
    if (t == 'react') {
      final r = parseP2PReaction(msg['r']);
      if (r != null) {
        _rivalReactTimer?.cancel();
        ref.read(audioServiceProvider).playTap();
        setState(() => _rivalReaction = r);
        _rivalReactTimer = Timer(const Duration(milliseconds: 2400), () {
          if (mounted) setState(() => _rivalReaction = null);
        });
      }
      return;
    }
    if (t == 'pull' && _isHost && !_finished) {
      final fromSlot = (msg['_slot'] as num?)?.toInt() ?? 2;
      _applyPull(fromSlot);
    } else if (t == 'state' && !_isHost) {
      setState(() {
        _ropePos = (msg['p'] as num?)?.toDouble() ?? _ropePos;
        _roundsA = (msg['a'] as num?)?.toInt() ?? _roundsA;
        _roundsB = (msg['b'] as num?)?.toInt() ?? _roundsB;
        _comboFlash = msg['c'] == 1;
        if (_roundsA >= 2 || _roundsB >= 2) {
          _finishMatch();
        }
      });
    }
  }

  void _applyPull(int slot) {
    final now = DateTime.now();
    double power = 0.055;
    bool synced = false;
    if (slot == 0) {
      if (now.difference(_lastSlot1Tap).inMilliseconds < 380) {
        power = 0.095;
        synced = true;
      }
      _lastSlot0Tap = now;
      _ropePos += power;
    } else if (slot == 1) {
      if (now.difference(_lastSlot0Tap).inMilliseconds < 380) {
        power = 0.095;
        synced = true;
      }
      _lastSlot1Tap = now;
      _ropePos += power;
    } else if (slot == 2) {
      if (now.difference(_lastSlot3Tap).inMilliseconds < 380) {
        power = 0.095;
        synced = true;
      }
      _lastSlot2Tap = now;
      _ropePos -= power;
    } else {
      if (now.difference(_lastSlot2Tap).inMilliseconds < 380) {
        power = 0.095;
        synced = true;
      }
      _lastSlot3Tap = now;
      _ropePos -= power;
    }

    _comboFlash = synced;
    if (_ropePos >= 1.0) {
      _roundsA++;
      _ropePos = 0.0;
      ref.read(audioServiceProvider).playCoin();
    } else if (_ropePos <= -1.0) {
      _roundsB++;
      _ropePos = 0.0;
      ref.read(audioServiceProvider).playCoin();
    }

    if (_roundsA >= 2 || _roundsB >= 2) {
      _finishMatch();
    }
    _broadcastState();
  }

  void _onTick() {
    if (!mounted || !_isHost || _finished || _disconnected) return;
    _frame++;
    // Solo 4 jugadores reales (sin compañeros Bot)
    if (_frame % 2 == 0) {
      _broadcastState();
      setState(() {});
    }
  }

  void _broadcastState() {
    _session?.send({
      't': 'state',
      'p': double.parse(_ropePos.toStringAsFixed(3)),
      'a': _roundsA,
      'b': _roundsB,
      'c': _comboFlash ? 1 : 0,
    });
  }

  void _onTapPull() {
    if (_finished || _disconnected) return;
    ref.read(audioServiceProvider).hapticSelection();
    if (_isHost) {
      _applyPull(_slot);
      setState(() {});
    } else {
      _session?.send({'t': 'pull'});
    }
  }

  void _finishMatch() {
    if (_finished) return;
    _finished = true;
    final myWins = _isTeamA ? _roundsA : _roundsB;
    final oppWins = _isTeamA ? _roundsB : _roundsA;
    final iWon = myWins > oppWins;
    if (iWon) {
      ref.read(audioServiceProvider).playWin();
    } else {
      ref.read(audioServiceProvider).playBomb();
    }
    if (!_rewardClaimed) {
      _rewardClaimed = true;
      ref.read(petRepositoryProvider).applyMinigameOutcome(
            petId: widget.pet.id,
            coinsDelta: iWon ? 35 : 15,
            expDelta: 45,
          );
      _session?.recordResult(iWon: iWon);
    }
  }

  void _sendReaction(P2PReactionType r) {
    _myReactTimer?.cancel();
    ref.read(audioServiceProvider).playTap();
    setState(() {
      _pickerOpen = false;
      _myReaction = r;
    });
    _session?.send({'t': 'react', 'r': r.name});
    _myReactTimer = Timer(const Duration(milliseconds: 2400), () {
      if (mounted) setState(() => _myReaction = null);
    });
  }

  @override
  Widget build(BuildContext context) {
    final s = ref.watch(appStringsProvider);
    final myRounds = _isTeamA ? _roundsA : _roundsB;
    final oppRounds = _isTeamA ? _roundsB : _roundsA;
    final oppName = _session?.opponentName ?? 'Rival';
    // Perspectiva: abajo siempre es TU equipo (jalas hacia abajo = +1 visual)
    final visualPos = _isTeamA ? _ropePos : -_ropePos;

    return Scaffold(
      backgroundColor: GarabuTheme.background,
      body: NotebookBackground(
        child: SafeArea(
          child: Stack(
            children: [
              Column(
                children: [
                  _Park2v2TopBar(
                    myTeamName: _session?.resolvedMyTeamName ?? widget.pet.name,
                    oppTeamName: oppName,
                    myScore: myRounds,
                    oppScore: oppRounds,
                    badgeText: '2v2',
                    onClose: () => Navigator.of(context).pop(),
                    onToggleReactions: () => setState(() => _pickerOpen = !_pickerOpen),
                  ),
                  Expanded(
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTapDown: (_) => _onTapPull(),
                      child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: Container(
                          width: double.infinity,
                          decoration: BoxDecoration(
                            color: GarabuTheme.paperWhite.withValues(alpha: 0.94),
                            borderRadius: BorderRadius.circular(28),
                            border: Border.all(color: GarabuTheme.deepEspresso, width: 2.5),
                          ),
                          child: Stack(
                            alignment: Alignment.center,
                            children: [
                              // Línea central y zonas de meta
                              Positioned(
                                top: 56,
                                left: 24,
                                right: 24,
                                child: Divider(
                                    color: const Color(0xFFD81B60).withValues(alpha: 0.45),
                                    thickness: 3),
                              ),
                              Positioned(
                                bottom: 56,
                                left: 24,
                                right: 24,
                                child: Divider(
                                    color: GarabuTheme.primaryBrown.withValues(alpha: 0.55),
                                    thickness: 3),
                              ),
                              // Cuerda vertical de garabato
                              Container(
                                width: 10,
                                height: double.infinity,
                                margin: const EdgeInsets.symmetric(vertical: 42),
                                decoration: BoxDecoration(
                                  color: const Color(0xFFC8A165),
                                  borderRadius: BorderRadius.circular(8),
                                  border: Border.all(color: GarabuTheme.deepEspresso, width: 2),
                                ),
                              ),
                              // Banderín central que se desliza según la fuerza
                              Align(
                                alignment: Alignment(0, visualPos.clamp(-0.78, 0.78)),
                                child: Column(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                          horizontal: 14, vertical: 8),
                                      decoration: BoxDecoration(
                                        color: _comboFlash
                                            ? const Color(0xFFFFF59D)
                                            : Colors.white,
                                        borderRadius: BorderRadius.circular(20),
                                        border: Border.all(
                                          color: _comboFlash
                                              ? const Color(0xFFF57C00)
                                              : GarabuTheme.deepEspresso,
                                          width: 2.2,
                                        ),
                                      ),
                                      child: Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          GarabuPetAvatar(
                                            pet: widget.pet,
                                            size: 42,
                                            emotion: visualPos >= 0
                                                ? PetEmotion.happy
                                                : PetEmotion.sad,
                                          ),
                                          if (_comboFlash) ...[
                                            const SizedBox(width: 6),
                                            const Text(
                                              'x2!',
                                              style: TextStyle(
                                                fontSize: 15,
                                                fontWeight: FontWeight.w900,
                                                color: Color(0xFFE65100),
                                              ),
                                            ),
                                          ],
                                        ],
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              // Indicador táctil inferior
                              Positioned(
                                bottom: 16,
                                child: Container(
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 18, vertical: 8),
                                  decoration: BoxDecoration(
                                    color: GarabuTheme.primaryBrown,
                                    borderRadius: BorderRadius.circular(20),
                                  ),
                                  child: Text(
                                    s.tr('¡TOCA RÁPIDO PARA JALAR!', 'TAP FAST TO PULL!'),
                                    style: const TextStyle(
                                      fontSize: 12.5,
                                      fontWeight: FontWeight.w900,
                                      color: Colors.white,
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              if (_myReaction != null || _rivalReaction != null)
                Positioned(
                  top: 58,
                  left: 0,
                  right: 0,
                  child: IgnorePointer(
                    child: Center(
                      child: P2PReactionFloatingRow(
                        rivalName: oppName,
                        rivalReaction: _rivalReaction,
                        myReaction: _myReaction,
                      ),
                    ),
                  ),
                ),
              if (_pickerOpen)
                Positioned(
                  top: 58,
                  right: 12,
                  child: P2PReactionPickerPill(onSelect: _sendReaction),
                ),
              if (_disconnected && !_finished)
                P2PResultOverlay(
                  title: s.tr('$oppName salió del duelo', '$oppName left the duel'),
                  scoreLine: '$myRounds — $oppRounds',
                  iWon: false,
                  isDraw: true,
                  onExit: () => Navigator.of(context).pop(),
                ),
              if (_finished)
                P2PResultOverlay(
                  title: myRounds > oppRounds
                      ? s.tr('¡Ganó tu equipo!', 'Your team won!')
                      : s.tr('¡Ganó $oppName!', '$oppName won!'),
                  scoreLine: '$myRounds — $oppRounds',
                  iWon: myRounds > oppRounds,
                  onExit: () => Navigator.of(context).pop(),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

// =============================================================================
// JUEGO 2v2 #2: GUERRA FRUTAL 2v2 (2vs2 LANZANDO FRUTAS DIBUJADAS EN ARENA)
// =============================================================================
class _FruitShot {
  double x;
  double y;
  final double vy;
  final bool fromTeamA;
  final String fruitKey;
  _FruitShot({
    required this.x,
    required this.y,
    required this.vy,
    required this.fromTeamA,
    required this.fruitKey,
  });
}

class P2P2v2GuerraFrutasScreen extends ConsumerStatefulWidget {
  final PetModel pet;
  final CoupleModel couple;

  const P2P2v2GuerraFrutasScreen({
    super.key,
    required this.pet,
    required this.couple,
  });

  @override
  ConsumerState<P2P2v2GuerraFrutasScreen> createState() => _P2P2v2GuerraFrutasScreenState();
}

class _P2P2v2GuerraFrutasScreenState extends ConsumerState<P2P2v2GuerraFrutasScreen> {
  final Random _rng = Random();
  late final Map<String, Uint8List> _fruits;
  ParkDuelSession? _session;
  StreamSubscription<Map<String, dynamic>>? _msgSub;
  StreamSubscription<void>? _endSub;
  Timer? _loop;

  // Posiciones X de los 4 jugadores (slots 0,1 = Equipo A abajo · slots 2,3 = Equipo B arriba)
  final List<double> _px = [0.32, 0.68, 0.32, 0.68];
  final List<_FruitShot> _shots = [];
  int _scoreA = 0;
  int _scoreB = 0;
  int _frame = 0;
  DateTime _lastShotAt = DateTime.fromMillisecondsSinceEpoch(0);
  bool _finished = false;
  bool _disconnected = false;
  bool _rewardClaimed = false;
  bool _serverAuth = false;
  int _lastMoveSendMs = 0;

  bool _pickerOpen = false;
  P2PReactionType? _myReaction;
  P2PReactionType? _rivalReaction;
  Timer? _myReactTimer;
  Timer? _rivalReactTimer;

  bool get _isHost => _session?.isHost ?? true;
  bool get _isTeamA => _session?.isTeamA ?? true;
  int get _slot => _session?.slot ?? 0;

  @override
  void initState() {
    super.initState();
    _music = GameMusicHandle.start(ref, GameMusicMode.chaos);
    _fruits = decodePetFruits(widget.pet);
    _session = ParkDuelBridge.consumeForGame('p2p_2v2_guerra_frutas');
    _msgSub = _session?.incomingMessages.listen(_onMsg);
    _endSub = _session?.onEnded.listen((_) {
      if (mounted) setState(() => _disconnected = true);
    });
    _loop = Timer.periodic(const Duration(milliseconds: 20), (_) => _onTick());
  }

  late final GameMusicHandle _music;

  @override
  void dispose() {
    _loop?.cancel();
    _myReactTimer?.cancel();
    _rivalReactTimer?.cancel();
    _msgSub?.cancel();
    _endSub?.cancel();
    _session?.leave();
    _music.dispose();
    super.dispose();
  }

  void _onMsg(Map<String, dynamic> msg) {
    if (!mounted) return;
    final t = msg['t'];
    if (t == 'react') {
      final r = parseP2PReaction(msg['r']);
      if (r != null) {
        _rivalReactTimer?.cancel();
        ref.read(audioServiceProvider).playTap();
        setState(() => _rivalReaction = r);
        _rivalReactTimer = Timer(const Duration(milliseconds: 2400), () {
          if (mounted) setState(() => _rivalReaction = null);
        });
      }
      return;
    }
    if (t == 'st' && (msg['srv'] == 1 || !_isHost)) {
      if (msg['srv'] == 1) _serverAuth = true;
      final rawPx = msg['px'] as List<dynamic>?;
      if (rawPx != null && rawPx.length == 4) {
        for (int i = 0; i < 4; i++) {
          if (i != _slot) {
            _px[i] = (rawPx[i] as num).toDouble();
          }
        }
      }
      final rawShots = msg['sh'] as List<dynamic>? ?? const [];
      _shots
        ..clear()
        ..addAll(rawShots.whereType<List<dynamic>>().where((e) => e.length >= 4).map((e) {
          final fromA = e[2] == 1;
          return _FruitShot(
            x: (e[0] as num).toDouble(),
            y: (e[1] as num).toDouble(),
            vy: fromA ? -0.022 : 0.022,
            fromTeamA: fromA,
            fruitKey: e[3].toString(),
          );
        }));
      final nextA = (msg['a'] as num?)?.toInt() ?? _scoreA;
      final nextB = (msg['b'] as num?)?.toInt() ?? _scoreB;
      final hitEvent = (msg['hit'] as num?)?.toInt() ?? 0;
      if (hitEvent == 1) {
        if (_isTeamA) {
          ref.read(audioServiceProvider).playCoin();
        } else {
          ref.read(audioServiceProvider).playBomb();
        }
      } else if (hitEvent == 2) {
        if (!_isTeamA) {
          ref.read(audioServiceProvider).playCoin();
        } else {
          ref.read(audioServiceProvider).playBomb();
        }
      }
      _scoreA = nextA;
      _scoreB = nextB;
      if (_scoreA >= 12 || _scoreB >= 12) _finishMatch();
      setState(() {});
      return;
    }
    if (_isHost && !_serverAuth && !_finished) {
      final fromSlot = (msg['_slot'] as num?)?.toInt() ?? 2;
      if (t == 'mv' && fromSlot >= 0 && fromSlot < 4) {
        _px[fromSlot] = ((msg['x'] as num?)?.toDouble() ?? _px[fromSlot]).clamp(0.10, 0.90);
      } else if (t == 'sh' && fromSlot >= 0 && fromSlot < 4) {
        _spawnShot(fromSlot);
      }
    }
  }

  void _spawnShot(int slot) {
    final fromA = slot < 2;
    final key = _k2v2Fruits[_rng.nextInt(_k2v2Fruits.length)];
    _shots.add(_FruitShot(
      x: _px[slot],
      y: fromA ? 0.80 : 0.20,
      vy: fromA ? -0.022 : 0.022,
      fromTeamA: fromA,
      fruitKey: key,
    ));
  }

  void _onTick() {
    if (!mounted || _finished || _disconnected) return;
    if (_serverAuth) {
      for (final s in _shots) {
        s.y = (s.y + s.vy * 0.9).clamp(0.02, 0.98);
      }
      setState(() {});
      return;
    }
    if (!_isHost) return;
    _frame++;

    for (final s in _shots) {
      s.y += s.vy;
    }

    _shots.removeWhere((s) {
      if (s.y < 0.04 || s.y > 0.96) return true;
      if (s.fromTeamA && s.y <= 0.22 && s.y >= 0.10) {
        if ((s.x - _px[2]).abs() < 0.11 || (s.x - _px[3]).abs() < 0.11) {
          _scoreA++;
          ref.read(audioServiceProvider).playCoin();
          return true;
        }
      } else if (!s.fromTeamA && s.y >= 0.78 && s.y <= 0.90) {
        if ((s.x - _px[0]).abs() < 0.11 || (s.x - _px[1]).abs() < 0.11) {
          _scoreB++;
          ref.read(audioServiceProvider).playBomb();
          return true;
        }
      }
      return false;
    });

    if (_scoreA >= 12 || _scoreB >= 12) {
      _finishMatch();
    }

    if (_frame % 2 == 0) {
      _session?.send({
        't': 'st',
        'px': _px.map((v) => double.parse(v.toStringAsFixed(3))).toList(),
        'sh': _shots
            .take(18)
            .map((s) => [
                  double.parse(s.x.toStringAsFixed(3)),
                  double.parse(s.y.toStringAsFixed(3)),
                  s.fromTeamA ? 1 : 0,
                  s.fruitKey,
                ])
            .toList(),
        'a': _scoreA,
        'b': _scoreB,
      });
      setState(() {});
    }
  }

  void _finishMatch() {
    if (_finished) return;
    _finished = true;
    final myScore = _isTeamA ? _scoreA : _scoreB;
    final oppScore = _isTeamA ? _scoreB : _scoreA;
    final iWon = myScore > oppScore;
    if (iWon) {
      ref.read(audioServiceProvider).playWin();
    } else {
      ref.read(audioServiceProvider).playBomb();
    }
    if (!_rewardClaimed) {
      _rewardClaimed = true;
      ref.read(petRepositoryProvider).applyMinigameOutcome(
            petId: widget.pet.id,
            coinsDelta: iWon ? 35 : 15,
            expDelta: 45,
          );
      _session?.recordResult(iWon: iWon);
    }
  }

  void _onDrag(double localX, double width) {
    if (_finished || _disconnected) return;
    final nx = (localX / width).clamp(0.10, 0.90);
    final worldX = _isTeamA ? nx : (1.0 - nx);
    _px[_slot] = worldX;
    final nowMs = DateTime.now().millisecondsSinceEpoch;
    if (nowMs - _lastMoveSendMs >= 24) {
      _lastMoveSendMs = nowMs;
      _session?.send({'t': 'mv', 'x': double.parse(worldX.toStringAsFixed(3))});
    }
  }

  void _onFire() {
    if (_finished || _disconnected) return;
    final now = DateTime.now();
    if (now.difference(_lastShotAt).inMilliseconds < 320) return;
    _lastShotAt = now;
    ref.read(audioServiceProvider).playTap();
    if (_serverAuth || !_isHost) {
      _session?.send({'t': 'sh'});
    } else {
      _spawnShot(_slot);
    }
  }

  void _sendReaction(P2PReactionType r) {
    _myReactTimer?.cancel();
    ref.read(audioServiceProvider).playTap();
    setState(() {
      _pickerOpen = false;
      _myReaction = r;
    });
    _session?.send({'t': 'react', 'r': r.name});
    _myReactTimer = Timer(const Duration(milliseconds: 2400), () {
      if (mounted) setState(() => _myReaction = null);
    });
  }

  @override
  Widget build(BuildContext context) {
    final s = ref.watch(appStringsProvider);
    final myScore = _isTeamA ? _scoreA : _scoreB;
    final oppScore = _isTeamA ? _scoreB : _scoreA;
    final oppName = _session?.opponentName ?? 'Rival';

    double dispX(double wx) => _isTeamA ? wx : (1.0 - wx);
    double dispY(double wy) => _isTeamA ? wy : (1.0 - wy);

    return Scaffold(
      backgroundColor: GarabuTheme.background,
      body: NotebookBackground(
        child: SafeArea(
          child: Stack(
            children: [
              Column(
                children: [
                  _Park2v2TopBar(
                    myTeamName: _session?.resolvedMyTeamName ?? widget.pet.name,
                    oppTeamName: oppName,
                    myScore: myScore,
                    oppScore: oppScore,
                    badgeText: '2v2',
                    onClose: () => Navigator.of(context).pop(),
                    onToggleReactions: () => setState(() => _pickerOpen = !_pickerOpen),
                  ),
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(14, 4, 14, 14),
                      child: LayoutBuilder(
                        builder: (ctx, c) {
                          final w = c.maxWidth;
                          final h = c.maxHeight;
                          return GestureDetector(
                            behavior: HitTestBehavior.opaque,
                            onTapDown: (_) => _onFire(),
                            onHorizontalDragUpdate: (d) => _onDrag(d.localPosition.dx, w),
                            child: Container(
                              decoration: BoxDecoration(
                                color: GarabuTheme.paperWhite,
                                borderRadius: BorderRadius.circular(26),
                                border: Border.all(color: GarabuTheme.deepEspresso, width: 2.5),
                              ),
                              child: Stack(
                                children: [
                                  Positioned(
                                    top: h * 0.5,
                                    left: 16,
                                    right: 16,
                                    child: const Divider(
                                      color: GarabuTheme.warmSand,
                                      thickness: 2,
                                    ),
                                  ),
                                  for (final shot in _shots)
                                    Positioned(
                                      left: dispX(shot.x) * w - 15,
                                      top: dispY(shot.y) * h - 15,
                                      child: GarabuFruitSprite(
                                        fruitKey: shot.fruitKey,
                                        decodedFruits: _fruits,
                                        pet: widget.pet,
                                        size: 30,
                                      ),
                                    ),
                                  for (int i = 0; i < 4; i++)
                                    Positioned(
                                      left: dispX(_px[i]) * w - 26,
                                      top: dispY(i < 2 ? 0.84 : 0.16) * h - 26,
                                      child: Container(
                                        width: 52,
                                        height: 52,
                                        padding: const EdgeInsets.all(3),
                                        decoration: BoxDecoration(
                                          color: Colors.white,
                                          shape: BoxShape.circle,
                                          border: Border.all(
                                            color: i == _slot
                                                ? GarabuTheme.primaryBrown
                                                : ((i < 2) == _isTeamA
                                                    ? const Color(0xFF43A047)
                                                    : const Color(0xFFD81B60)),
                                            width: i == _slot ? 3.0 : 2.0,
                                          ),
                                        ),
                                        child: GarabuPetAvatar(
                                          pet: widget.pet,
                                          size: 42,
                                          emotion: PetEmotion.happy,
                                        ),
                                      ),
                                    ),
                                ],
                              ),
                            ),
                          );
                        },
                      ),
                    ),
                  ),
                ],
              ),
              if (_myReaction != null || _rivalReaction != null)
                Positioned(
                  top: 58,
                  left: 0,
                  right: 0,
                  child: IgnorePointer(
                    child: Center(
                      child: P2PReactionFloatingRow(
                        rivalName: oppName,
                        rivalReaction: _rivalReaction,
                        myReaction: _myReaction,
                      ),
                    ),
                  ),
                ),
              if (_pickerOpen)
                Positioned(
                  top: 58,
                  right: 12,
                  child: P2PReactionPickerPill(onSelect: _sendReaction),
                ),
              if (_disconnected && !_finished)
                P2PResultOverlay(
                  title: s.tr('$oppName salió del duelo', '$oppName left the duel'),
                  scoreLine: '$myScore — $oppScore',
                  iWon: false,
                  isDraw: true,
                  onExit: () => Navigator.of(context).pop(),
                ),
              if (_finished)
                P2PResultOverlay(
                  title: myScore > oppScore
                      ? s.tr('¡Ganó tu equipo!', 'Your team won!')
                      : s.tr('¡Ganó $oppName!', '$oppName won!'),
                  scoreLine: '$myScore — $oppScore',
                  iWon: myScore > oppScore,
                  onExit: () => Navigator.of(context).pop(),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

// =============================================================================
// JUEGO 2v2 #3: HOCKEY DOBLES 2v2 (4 MAZOS SIMULTÁNEOS EN CANCHA GARABU)
// =============================================================================
class P2P2v2HockeyDoblesScreen extends ConsumerStatefulWidget {
  final PetModel pet;
  final CoupleModel couple;

  const P2P2v2HockeyDoblesScreen({
    super.key,
    required this.pet,
    required this.couple,
  });

  @override
  ConsumerState<P2P2v2HockeyDoblesScreen> createState() => _P2P2v2HockeyDoblesScreenState();
}

class _P2P2v2HockeyDoblesScreenState extends ConsumerState<P2P2v2HockeyDoblesScreen> {
  final Random _rng = Random();
  late final Map<String, Uint8List> _fruits;
  ParkDuelSession? _session;
  StreamSubscription<Map<String, dynamic>>? _msgSub;
  StreamSubscription<void>? _endSub;
  Timer? _loop;

  // 4 mazos (slots 0,1 = Equipo A abajo · slots 2,3 = Equipo B arriba)
  final List<double> _mx = [0.30, 0.70, 0.30, 0.70];
  final List<double> _my = [0.80, 0.80, 0.20, 0.20];
  final List<double> _mvx = [0, 0, 0, 0];
  final List<double> _mvy = [0, 0, 0, 0];

  double _puckX = 0.5;
  double _puckY = 0.5;
  double _puckVx = 0.0;
  double _puckVy = 0.0;
  double _netPuckX = 0.5;
  double _netPuckY = 0.5;
  bool _serverAuth = false;
  int _lastPtrSendMs = 0;
  String _fruitKey = 'manzana';
  int _scoreA = 0;
  int _scoreB = 0;
  int _frame = 0;
  bool _finished = false;
  bool _disconnected = false;
  bool _rewardClaimed = false;

  bool _pickerOpen = false;
  P2PReactionType? _myReaction;
  P2PReactionType? _rivalReaction;
  Timer? _myReactTimer;
  Timer? _rivalReactTimer;

  bool get _isHost => _session?.isHost ?? true;
  bool get _isTeamA => _session?.isTeamA ?? true;
  int get _slot => _session?.slot ?? 0;

  @override
  void initState() {
    super.initState();
    _music = GameMusicHandle.start(ref, GameMusicMode.chaos);
    _fruits = decodePetFruits(widget.pet);
    _fruitKey = _k2v2Fruits[_rng.nextInt(_k2v2Fruits.length)];
    _session = ParkDuelBridge.consumeForGame('p2p_2v2_hockey');
    _msgSub = _session?.incomingMessages.listen(_onMsg);
    _endSub = _session?.onEnded.listen((_) {
      if (mounted) setState(() => _disconnected = true);
    });
    _loop = Timer.periodic(const Duration(milliseconds: 16), (_) => _onTick());
  }

  late final GameMusicHandle _music;

  @override
  void dispose() {
    _loop?.cancel();
    _myReactTimer?.cancel();
    _rivalReactTimer?.cancel();
    _msgSub?.cancel();
    _endSub?.cancel();
    _session?.leave();
    _music.dispose();
    super.dispose();
  }

  void _onMsg(Map<String, dynamic> msg) {
    if (!mounted) return;
    final t = msg['t'];
    if (t == 'react') {
      final r = parseP2PReaction(msg['r']);
      if (r != null) {
        _rivalReactTimer?.cancel();
        ref.read(audioServiceProvider).playTap();
        setState(() => _rivalReaction = r);
        _rivalReactTimer = Timer(const Duration(milliseconds: 2400), () {
          if (mounted) setState(() => _rivalReaction = null);
        });
      }
      return;
    }
    if (t == 's' && (msg['srv'] == 1 || !_isHost)) {
      if (msg['srv'] == 1) _serverAuth = true;
      final prevA = _scoreA;
      final prevB = _scoreB;
      final nx = (msg['px'] as num?)?.toDouble() ?? _puckX;
      final ny = (msg['py'] as num?)?.toDouble() ?? _puckY;
      _puckVx = (msg['vx'] as num?)?.toDouble() ?? _puckVx;
      _puckVy = (msg['vy'] as num?)?.toDouble() ?? _puckVy;
      _netPuckX = nx;
      _netPuckY = ny;
      _scoreA = (msg['a'] as num?)?.toInt() ?? _scoreA;
      _scoreB = (msg['b'] as num?)?.toInt() ?? _scoreB;
      _fruitKey = (msg['f'] as String?) ?? _fruitKey;
      final scoreChanged = _scoreA != prevA || _scoreB != prevB;
      if (scoreChanged || (nx - _puckX).abs() > 0.25 || (ny - _puckY).abs() > 0.25) {
        _puckX = nx;
        _puckY = ny;
      }
      if (msg['hit'] == 1) {
        ref.read(audioServiceProvider).playTap();
      }
      if (scoreChanged) {
        final myTeamScored = (_isTeamA && _scoreA > prevA) || (!_isTeamA && _scoreB > prevB);
        if (myTeamScored) {
          ref.read(audioServiceProvider).playCoin();
        } else {
          ref.read(audioServiceProvider).playBomb();
        }
      }
      final rx = msg['mx'] as List<dynamic>?;
      final ry = msg['my'] as List<dynamic>?;
      if (rx != null && ry != null && rx.length == 4 && ry.length == 4) {
        for (int i = 0; i < 4; i++) {
          if (i != _slot) {
            _mx[i] = (rx[i] as num).toDouble();
            _my[i] = (ry[i] as num).toDouble();
          }
        }
      }
      if (_scoreA >= 7 || _scoreB >= 7) _finishMatch();
      setState(() {});
      return;
    }
    if (_isHost && !_serverAuth && t == 'p' && !_finished) {
      final fromSlot = (msg['_slot'] as num?)?.toInt() ?? 2;
      if (fromSlot >= 0 && fromSlot < 4) {
        final nx = ((msg['x'] as num?)?.toDouble() ?? _mx[fromSlot]).clamp(0.09, 0.91);
        final ny = ((msg['y'] as num?)?.toDouble() ?? _my[fromSlot]).clamp(
          fromSlot < 2 ? 0.54 : 0.08,
          fromSlot < 2 ? 0.92 : 0.46,
        );
        _mvx[fromSlot] = (nx - _mx[fromSlot]).clamp(-0.04, 0.04);
        _mvy[fromSlot] = (ny - _my[fromSlot]).clamp(-0.04, 0.04);
        _mx[fromSlot] = nx;
        _my[fromSlot] = ny;
      }
    }
  }

  void _onTick() {
    if (!mounted || _finished || _disconnected) return;
    if (_serverAuth) {
      _puckX = (_puckX + _puckVx).clamp(0.06, 0.94);
      _puckY = (_puckY + _puckVy).clamp(0.04, 0.96);
      _netPuckX = (_netPuckX + _puckVx).clamp(0.06, 0.94);
      _netPuckY = (_netPuckY + _puckVy).clamp(0.04, 0.96);
      _puckX += (_netPuckX - _puckX) * 0.38;
      _puckY += (_netPuckY - _puckY) * 0.38;
      setState(() {});
      return;
    }
    if (!_isHost) return;
    _frame++;

    _puckX += _puckVx;
    _puckY += _puckVy;
    _puckVx *= 0.992;
    _puckVy *= 0.992;

    if (_puckX < 0.06) {
      _puckX = 0.06;
      _puckVx = _puckVx.abs() * 0.92;
    } else if (_puckX > 0.94) {
      _puckX = 0.94;
      _puckVx = -_puckVx.abs() * 0.92;
    }

    final inGoal = _puckX >= 0.28 && _puckX <= 0.72;
    if (_puckY < 0.05) {
      if (inGoal) {
        _scoreA++;
        ref.read(audioServiceProvider).playCoin();
        _resetPuck(toBottom: false);
      } else {
        _puckY = 0.05;
        _puckVy = _puckVy.abs() * 0.92;
      }
    } else if (_puckY > 0.95) {
      if (inGoal) {
        _scoreB++;
        ref.read(audioServiceProvider).playBomb();
        _resetPuck(toBottom: true);
      } else {
        _puckY = 0.95;
        _puckVy = -_puckVy.abs() * 0.92;
      }
    }

    // Colisión con los 4 mazos
    const hitDist = 0.115;
    for (int i = 0; i < 4; i++) {
      final dx = _puckX - _mx[i];
      final dy = _puckY - _my[i];
      final dist = sqrt(dx * dx + dy * dy);
      if (dist > 0.0001 && dist < hitDist) {
        final nx = dx / dist;
        final ny = dy / dist;
        _puckX = _mx[i] + nx * (hitDist + 0.005);
        _puckY = _my[i] + ny * (hitDist + 0.005);
        _puckVx = (nx * 0.018 + _mvx[i] * 0.9).clamp(-0.042, 0.042);
        _puckVy = (ny * 0.018 + _mvy[i] * 0.9).clamp(-0.042, 0.042);
        ref.read(audioServiceProvider).playTap();
      }
      _mvx[i] *= 0.7;
      _mvy[i] *= 0.7;
    }

    if (_scoreA >= 7 || _scoreB >= 7) _finishMatch();

    if (_frame % 2 == 0) {
      _session?.send({
        't': 's',
        'px': double.parse(_puckX.toStringAsFixed(3)),
        'py': double.parse(_puckY.toStringAsFixed(3)),
        'mx': _mx.map((v) => double.parse(v.toStringAsFixed(3))).toList(),
        'my': _my.map((v) => double.parse(v.toStringAsFixed(3))).toList(),
        'a': _scoreA,
        'b': _scoreB,
        'f': _fruitKey,
      });
      setState(() {});
    }
  }

  void _resetPuck({required bool toBottom}) {
    _puckX = 0.5;
    _puckY = toBottom ? 0.60 : 0.40;
    _puckVx = 0;
    _puckVy = 0;
    _fruitKey = _k2v2Fruits[_rng.nextInt(_k2v2Fruits.length)];
  }

  void _onPointer(Offset local, double w, double h) {
    if (_finished || _disconnected) return;
    final nx = (local.dx / w).clamp(0.09, 0.91);
    final ny = (local.dy / h).clamp(0.54, 0.92);
    final wx = _isTeamA ? nx : (1.0 - nx);
    final wy = _isTeamA ? ny : (1.0 - ny);
    _mvx[_slot] = (wx - _mx[_slot]).clamp(-0.04, 0.04);
    _mvy[_slot] = (wy - _my[_slot]).clamp(-0.04, 0.04);
    _mx[_slot] = wx;
    _my[_slot] = wy;
    final nowMs = DateTime.now().millisecondsSinceEpoch;
    if (nowMs - _lastPtrSendMs >= 24) {
      _lastPtrSendMs = nowMs;
      _session?.send({
        't': 'p',
        'x': double.parse(wx.toStringAsFixed(3)),
        'y': double.parse(wy.toStringAsFixed(3)),
      });
    }
  }

  void _finishMatch() {
    if (_finished) return;
    _finished = true;
    final myScore = _isTeamA ? _scoreA : _scoreB;
    final oppScore = _isTeamA ? _scoreB : _scoreA;
    final iWon = myScore > oppScore;
    if (iWon) {
      ref.read(audioServiceProvider).playWin();
    } else {
      ref.read(audioServiceProvider).playBomb();
    }
    if (!_rewardClaimed) {
      _rewardClaimed = true;
      ref.read(petRepositoryProvider).applyMinigameOutcome(
            petId: widget.pet.id,
            coinsDelta: iWon ? 35 : 15,
            expDelta: 45,
          );
      _session?.recordResult(iWon: iWon);
    }
  }

  void _sendReaction(P2PReactionType r) {
    _myReactTimer?.cancel();
    ref.read(audioServiceProvider).playTap();
    setState(() {
      _pickerOpen = false;
      _myReaction = r;
    });
    _session?.send({'t': 'react', 'r': r.name});
    _myReactTimer = Timer(const Duration(milliseconds: 2400), () {
      if (mounted) setState(() => _myReaction = null);
    });
  }

  @override
  Widget build(BuildContext context) {
    final s = ref.watch(appStringsProvider);
    final myScore = _isTeamA ? _scoreA : _scoreB;
    final oppScore = _isTeamA ? _scoreB : _scoreA;
    final oppName = _session?.opponentName ?? 'Rival';

    double dispX(double wx) => _isTeamA ? wx : (1.0 - wx);
    double dispY(double wy) => _isTeamA ? wy : (1.0 - wy);

    return Scaffold(
      backgroundColor: GarabuTheme.background,
      body: NotebookBackground(
        child: SafeArea(
          child: Stack(
            children: [
              Column(
                children: [
                  _Park2v2TopBar(
                    myTeamName: _session?.resolvedMyTeamName ?? widget.pet.name,
                    oppTeamName: oppName,
                    myScore: myScore,
                    oppScore: oppScore,
                    badgeText: '2v2',
                    onClose: () => Navigator.of(context).pop(),
                    onToggleReactions: () => setState(() => _pickerOpen = !_pickerOpen),
                  ),
                  Expanded(
                    child: Center(
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(14, 4, 14, 14),
                        child: AspectRatio(
                          aspectRatio: 0.64,
                          child: LayoutBuilder(
                            builder: (ctx, c) {
                              final w = c.maxWidth;
                              final h = c.maxHeight;
                              return Listener(
                                behavior: HitTestBehavior.opaque,
                                onPointerDown: (e) => _onPointer(e.localPosition, w, h),
                                onPointerMove: (e) => _onPointer(e.localPosition, w, h),
                                child: Container(
                                  decoration: BoxDecoration(
                                    color: GarabuTheme.paperWhite,
                                    borderRadius: BorderRadius.circular(28),
                                    border:
                                        Border.all(color: GarabuTheme.deepEspresso, width: 3),
                                  ),
                                  clipBehavior: Clip.antiAlias,
                                  child: Stack(
                                    children: [
                                      // Línea central + círculo + arcos
                                      Positioned(
                                        top: h * 0.5,
                                        left: 0,
                                        right: 0,
                                        child: Container(height: 2, color: GarabuTheme.warmSand),
                                      ),
                                      Positioned(
                                        top: 0,
                                        left: w * 0.28,
                                        width: w * 0.44,
                                        height: 8,
                                        child: Container(color: const Color(0xFFD81B60)),
                                      ),
                                      Positioned(
                                        bottom: 0,
                                        left: w * 0.28,
                                        width: w * 0.44,
                                        height: 8,
                                        child: Container(color: GarabuTheme.primaryBrown),
                                      ),
                                      // 4 Mazos
                                      for (int i = 0; i < 4; i++)
                                        Positioned(
                                          left: dispX(_mx[i]) * w - 24,
                                          top: dispY(_my[i]) * h - 24,
                                          child: Container(
                                            width: 48,
                                            height: 48,
                                            padding: const EdgeInsets.all(3),
                                            decoration: BoxDecoration(
                                              color: Colors.white,
                                              shape: BoxShape.circle,
                                              border: Border.all(
                                                color: i == _slot
                                                    ? GarabuTheme.primaryBrown
                                                    : ((i < 2) == _isTeamA
                                                        ? const Color(0xFF43A047)
                                                        : const Color(0xFFD81B60)),
                                                width: i == _slot ? 3.2 : 2.2,
                                              ),
                                            ),
                                            child: GarabuPetAvatar(
                                              pet: widget.pet,
                                              size: 38,
                                              emotion: PetEmotion.happy,
                                            ),
                                          ),
                                        ),
                                      // Disco frutal
                                      Positioned(
                                        left: dispX(_puckX) * w - 18,
                                        top: dispY(_puckY) * h - 18,
                                        child: Container(
                                          width: 36,
                                          height: 36,
                                          padding: const EdgeInsets.all(3),
                                          decoration: BoxDecoration(
                                            color: Colors.white,
                                            shape: BoxShape.circle,
                                            border: Border.all(
                                                color: GarabuTheme.deepEspresso, width: 2),
                                          ),
                                          child: GarabuFruitSprite(
                                            fruitKey: _fruitKey,
                                            decodedFruits: _fruits,
                                            pet: widget.pet,
                                            size: 28,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              );
                            },
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              if (_myReaction != null || _rivalReaction != null)
                Positioned(
                  top: 58,
                  left: 0,
                  right: 0,
                  child: IgnorePointer(
                    child: Center(
                      child: P2PReactionFloatingRow(
                        rivalName: oppName,
                        rivalReaction: _rivalReaction,
                        myReaction: _myReaction,
                      ),
                    ),
                  ),
                ),
              if (_pickerOpen)
                Positioned(
                  top: 58,
                  right: 12,
                  child: P2PReactionPickerPill(onSelect: _sendReaction),
                ),
              if (_disconnected && !_finished)
                P2PResultOverlay(
                  title: s.tr('$oppName salió del duelo', '$oppName left the duel'),
                  scoreLine: '$myScore — $oppScore',
                  iWon: false,
                  isDraw: true,
                  onExit: () => Navigator.of(context).pop(),
                ),
              if (_finished)
                P2PResultOverlay(
                  title: myScore > oppScore
                      ? s.tr('¡Ganó tu equipo!', 'Your team won!')
                      : s.tr('¡Ganó $oppName!', '$oppName won!'),
                  scoreLine: '$myScore — $oppScore',
                  iWon: myScore > oppScore,
                  onExit: () => Navigator.of(context).pop(),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
