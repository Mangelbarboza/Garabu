import 'dart:async';
import 'dart:math';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/services/audio_service.dart';
import '../../core/services/offline_sync_service.dart';
import '../../core/services/p2p_game_service.dart';
import '../../core/theme/garabu_theme.dart';
import '../auth/data/auth_repository.dart';
import '../canvas/presentation/widgets/eye_widget.dart';
import '../lobby/data/lobby_repository.dart';
import '../lobby/domain/couple_model.dart';
import '../park/data/park_duel_session.dart';
import '../pet/data/pet_repository.dart';
import '../pet/domain/pet_model.dart';
import 'widgets/garabu_minigame_widgets.dart';

/// Estado físico normalizado de Garabu Hockey (coordenadas 0..1 en la cancha del Host).
class AirHockeyState {
  static const double puckRadius = 0.052;
  static const double malletRadius = 0.088;
  static const double goalHalfWidth = 0.21; // Portería de x=0.29 a x=0.71
  static const int winScore = 7;

  double puckX = 0.5;
  double puckY = 0.5;
  double puckVx = 0.0;
  double puckVy = 0.0;
  double puckAngle = 0.0;

  // Mazo Host (abajo: y 0.54..0.93)
  double hostX = 0.5;
  double hostY = 0.82;
  double hostVx = 0.0;
  double hostVy = 0.0;

  // Mazo Invitado / Bot (arriba: y 0.07..0.46)
  double guestX = 0.5;
  double guestY = 0.18;
  double guestVx = 0.0;
  double guestVy = 0.0;

  int hostScore = 0;
  int guestScore = 0;
  String fruitKey = 'manzana';

  void resetPuck({required bool serveTowardHost, required String nextFruitKey}) {
    puckX = 0.5;
    puckY = serveTowardHost ? 0.58 : 0.42;
    puckVx = 0.0;
    puckVy = 0.0;
    puckAngle = 0.0;
    fruitKey = nextFruitKey;
  }

  void resetMatch(String firstFruitKey) {
    hostScore = 0;
    guestScore = 0;
    hostX = 0.5;
    hostY = 0.82;
    hostVx = 0;
    hostVy = 0;
    guestX = 0.5;
    guestY = 0.18;
    guestVx = 0;
    guestVy = 0;
    resetPuck(serveTowardHost: true, nextFruitKey: firstFruitKey);
  }
}

class AirHockeyStepEvents {
  final bool wallBounce;
  final bool malletHit;
  final int goalScoredBy; // 0 = ninguno, 1 = host, 2 = guest
  final Offset? hitPoint;

  const AirHockeyStepEvents({
    this.wallBounce = false,
    this.malletHit = false,
    this.goalScoredBy = 0,
    this.hitPoint,
  });
}

/// Resuelve 1 frame de física 2D de Air Hockey (testeable unitariamente).
AirHockeyStepEvents stepAirHockeyPhysics(AirHockeyState s) {
  bool wallBounce = false;
  bool malletHit = false;
  int goalScoredBy = 0;
  Offset? hitPoint;

  // 1. Mover disco con fricción suave tipo mesa de aire
  s.puckX += s.puckVx;
  s.puckY += s.puckVy;
  s.puckVx *= 0.992;
  s.puckVy *= 0.992;
  s.puckAngle += (s.puckVx * 10 + s.puckVy * 6);

  // Limitar velocidad máxima para mantener jugabilidad nítida en móvil
  final speed = sqrt(s.puckVx * s.puckVx + s.puckVy * s.puckVy);
  const maxSpeed = 0.036;
  if (speed > maxSpeed) {
    final k = maxSpeed / speed;
    s.puckVx *= k;
    s.puckVy *= k;
  }

  // 2. Paredes laterales
  if (s.puckX - AirHockeyState.puckRadius < 0) {
    s.puckX = AirHockeyState.puckRadius;
    s.puckVx = s.puckVx.abs() * 0.94;
    wallBounce = true;
    hitPoint = Offset(s.puckX, s.puckY);
  } else if (s.puckX + AirHockeyState.puckRadius > 1.0) {
    s.puckX = 1.0 - AirHockeyState.puckRadius;
    s.puckVx = -s.puckVx.abs() * 0.94;
    wallBounce = true;
    hitPoint = Offset(s.puckX, s.puckY);
  }

  final inGoalX = (s.puckX - 0.5).abs() < (AirHockeyState.goalHalfWidth - AirHockeyState.puckRadius * 0.35);

  // 3. Paredes superior/inferior o GOL
  if (s.puckY - AirHockeyState.puckRadius < 0) {
    if (inGoalX) {
      if (s.puckY < -0.02) {
        s.hostScore++;
        goalScoredBy = 1;
      }
    } else {
      s.puckY = AirHockeyState.puckRadius;
      s.puckVy = s.puckVy.abs() * 0.94;
      wallBounce = true;
      hitPoint = Offset(s.puckX, s.puckY);
    }
  } else if (s.puckY + AirHockeyState.puckRadius > 1.0) {
    if (inGoalX) {
      if (s.puckY > 1.02) {
        s.guestScore++;
        goalScoredBy = 2;
      }
    } else {
      s.puckY = 1.0 - AirHockeyState.puckRadius;
      s.puckVy = -s.puckVy.abs() * 0.94;
      wallBounce = true;
      hitPoint = Offset(s.puckX, s.puckY);
    }
  }

  // 4. Colisiones disco vs mazos (Host y Guest)
  void resolveMallet(double mx, double my, double mvx, double mvy) {
    final dx = s.puckX - mx;
    final dy = s.puckY - my;
    final distSq = dx * dx + dy * dy;
    const minDist = AirHockeyState.puckRadius + AirHockeyState.malletRadius;
    if (distSq < minDist * minDist) {
      final dist = max(sqrt(distSq), 0.0001);
      final nx = dx / dist;
      final ny = dy / dist;

      // Empujar fuera de solapamiento
      s.puckX = (mx + nx * (minDist + 0.002)).clamp(AirHockeyState.puckRadius, 1.0 - AirHockeyState.puckRadius);
      s.puckY = (my + ny * (minDist + 0.002)).clamp(AirHockeyState.puckRadius, 1.0 - AirHockeyState.puckRadius);

      // Transferir impulso del mazo + rebote elástico
      final rvx = s.puckVx - mvx;
      final rvy = s.puckVy - mvy;
      final velAlongNormal = rvx * nx + rvy * ny;
      if (velAlongNormal < 0) {
        const restitution = 0.88;
        final impulse = -(1 + restitution) * velAlongNormal;
        s.puckVx += impulse * nx + mvx * 0.55;
        s.puckVy += impulse * ny + mvy * 0.55;
      } else {
        s.puckVx += nx * 0.012 + mvx * 0.45;
        s.puckVy += ny * 0.012 + mvy * 0.45;
      }

      // Impulso mínimo para que nunca se quede pegado
      final postSp = sqrt(s.puckVx * s.puckVx + s.puckVy * s.puckVy);
      if (postSp < 0.012) {
        s.puckVx = nx * 0.014;
        s.puckVy = ny * 0.014;
      }

      malletHit = true;
      hitPoint = Offset(mx + nx * AirHockeyState.malletRadius, my + ny * AirHockeyState.malletRadius);
    }
  }

  resolveMallet(s.hostX, s.hostY, s.hostVx, s.hostVy);
  resolveMallet(s.guestX, s.guestY, s.guestVx, s.guestVy);

  // Atenuar velocidad instantánea del mazo
  s.hostVx *= 0.65;
  s.hostVy *= 0.65;
  s.guestVx *= 0.65;
  s.guestVy *= 0.65;

  return AirHockeyStepEvents(
    wallBounce: wallBounce,
    malletHit: malletHit,
    goalScoredBy: goalScoredBy,
    hitPoint: hitPoint,
  );
}

class _HitSpark {
  double x;
  double y;
  double r = 6;
  double life = 1.0;
  final Color color;

  _HitSpark({required this.x, required this.y, required this.color});
}

class GarabuHockeyScreen extends ConsumerStatefulWidget {
  final PetModel pet;
  final CoupleModel couple;

  const GarabuHockeyScreen({
    super.key,
    required this.pet,
    required this.couple,
  });

  @override
  ConsumerState<GarabuHockeyScreen> createState() => _GarabuHockeyScreenState();
}

class _GarabuHockeyScreenState extends ConsumerState<GarabuHockeyScreen> {
  final Random _random = Random();
  late final Map<String, Uint8List> _fruits;

  final AirHockeyState _state = AirHockeyState();
  final List<_HitSpark> _sparks = [];

  P2PGameSession? _p2p;
  ParkDuelSession? _parkDuel;
  StreamSubscription<Map<String, dynamic>>? _parkDuelMsgSub;
  StreamSubscription<void>? _parkDuelEndSub;
  P2PConnectionState _p2pState = P2PConnectionState.idle;
  String? _p2pError;
  int? _pingMs;
  bool _isBotPractice = false;
  bool _matchFinished = false;
  bool _rewardClaimedForMatch = false;

  Timer? _loop;
  int _frameCount = 0;

  // Posición objetivo suavizada para el invitado (siempre se controla desde abajo)
  double _myLocalX = 0.5;
  double _myLocalY = 0.82;

  String get _myUid =>
      ref.read(currentUserProvider)?.id ??
      ref.read(authRepositoryProvider).currentUser?.id ??
      widget.couple.user1Id;
  bool get _amUser1 => _myUid == widget.couple.user1Id;
  String get _myName => _amUser1 ? widget.couple.user1Name : (widget.couple.user2Name ?? 'Tú');
  String get _partnerName => _parkDuel != null
      ? _parkDuel!.opponentName
      : (_amUser1
          ? (widget.couple.isSoloMode
              ? (widget.couple.hasActiveGuestVisit()
                  ? (widget.couple.guestVisitUserName ?? 'Visita')
                  : 'Bot')
              : (widget.couple.user2Name ?? 'Pareja'))
          : widget.couple.user1Name);

  bool get _isHostRole => _parkDuel != null
      ? _parkDuel!.isHost
      : (_isBotPractice || (_p2p?.isHost ?? true));
  bool get _isLiveP2P => !_isBotPractice && _p2pState == P2PConnectionState.connected;

  void _sendLivePayload(Map<String, dynamic> payload) {
    if (_parkDuel != null) {
      _parkDuel!.send(payload);
    } else {
      _p2p?.send(payload);
    }
  }

  @override
  void initState() {
    super.initState();
    _parkDuel = ParkDuelBridge.consumeForGame('garabu_hockey');
    _fruits = decodePetFruits(widget.pet);
    _state.resetMatch(_randomFruitKey());
    _startP2PConnection();
    _loop = Timer.periodic(const Duration(milliseconds: 16), (_) => _onTick());
  }

  @override
  void dispose() {
    _loop?.cancel();
    _parkDuelMsgSub?.cancel();
    _parkDuelEndSub?.cancel();
    _parkDuel?.leave();
    _p2p?.dispose();
    super.dispose();
  }

  String _randomFruitKey() =>
      kRequiredFruitGameKeys[_random.nextInt(kRequiredFruitGameKeys.length)];

  Future<void> _startP2PConnection() async {
    if (_parkDuel != null) {
      await _parkDuelMsgSub?.cancel();
      await _parkDuelEndSub?.cancel();
      _parkDuelMsgSub = _parkDuel!.incomingMessages.listen(_handleP2PMessage);
      _parkDuelEndSub = _parkDuel!.onEnded.listen((_) {
        if (mounted) {
          setState(() => _p2pState = P2PConnectionState.disconnected);
        }
      });
      setState(() {
        _isBotPractice = false;
        _matchFinished = false;
        _rewardClaimedForMatch = false;
        _p2pState = P2PConnectionState.connected;
      });
      ref.read(audioServiceProvider).playWin();
      return;
    }

    if (widget.couple.isSoloMode && !widget.couple.hasActiveGuestVisit()) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          setState(() {
            _isBotPractice = true;
            _matchFinished = false;
            _rewardClaimedForMatch = false;
          });
        }
      });
      return;
    }
    await _p2p?.dispose();
    _p2p = P2PGameSession(
      lobbyRepo: ref.read(lobbyRepositoryProvider),
      coupleId: widget.couple.id,
      gameKey: 'garabu_hockey',
      myUserId: _myUid,
      myName: _myName,
      onStateChanged: (nextState, {errorMessage}) {
        if (!mounted) return;
        setState(() {
          _p2pState = nextState;
          _p2pError = errorMessage;
          if (nextState == P2PConnectionState.connected) {
            // Si estaba practicando con el Bot y llegó la pareja, pasa en vivo a P2P al instante
            _isBotPractice = false;
            _matchFinished = false;
            _rewardClaimedForMatch = false;
            _myLocalX = 0.5;
            _myLocalY = 0.82;
            _state.resetMatch(_randomFruitKey());
          }
        });
        if (nextState == P2PConnectionState.connected) {
          ref.read(audioServiceProvider).playWin();
        }
      },
      onPingUpdated: (ms) {
        if (mounted) setState(() => _pingMs = ms);
      },
      onMessage: _handleP2PMessage,
    );
    await _p2p!.connect();
  }

  void _handleP2PMessage(Map<String, dynamic> msg) {
    if (!mounted) return;
    final type = msg['t'];

    if (type == 'p' && _isHostRole) {
      // Posición del invitado recibida directamente por P2P (ya espejada al lado superior)
      final nx = ((msg['x'] as num?)?.toDouble() ?? 0.5).clamp(0.09, 0.91);
      final ny = ((msg['y'] as num?)?.toDouble() ?? 0.18).clamp(0.07, 0.45);
      _state.guestVx = (nx - _state.guestX).clamp(-0.045, 0.045);
      _state.guestVy = (ny - _state.guestY).clamp(-0.045, 0.045);
      _state.guestX = nx;
      _state.guestY = ny;
    } else if (type == 's' && !_isHostRole) {
      // Estado autoritativo del Host recibido por P2P (0 Firebase!)
      final prevS1 = _state.hostScore;
      final prevS2 = _state.guestScore;
      _state.puckX = (msg['px'] as num?)?.toDouble() ?? _state.puckX;
      _state.puckY = (msg['py'] as num?)?.toDouble() ?? _state.puckY;
      _state.puckVx = (msg['vx'] as num?)?.toDouble() ?? _state.puckVx;
      _state.puckVy = (msg['vy'] as num?)?.toDouble() ?? _state.puckVy;
      _state.puckAngle = (msg['pa'] as num?)?.toDouble() ?? _state.puckAngle;
      _state.hostX = (msg['hx'] as num?)?.toDouble() ?? _state.hostX;
      _state.hostY = (msg['hy'] as num?)?.toDouble() ?? _state.hostY;
      _state.hostScore = (msg['s1'] as num?)?.toInt() ?? _state.hostScore;
      _state.guestScore = (msg['s2'] as num?)?.toInt() ?? _state.guestScore;
      _state.fruitKey = (msg['f'] as String?) ?? _state.fruitKey;

      if (msg['hit'] == 1) {
        ref.read(audioServiceProvider).playTap();
      }
      if (_state.hostScore != prevS1 || _state.guestScore != prevS2) {
        if (_state.guestScore > prevS2) {
          ref.read(audioServiceProvider).playCoin();
        } else {
          ref.read(audioServiceProvider).playBomb();
        }
        _checkMatchEnd();
      }
      setState(() {});
    } else if (type == 'r') {
      // Revancha directa por P2P (0 escrituras en Firebase)
      setState(() {
        _matchFinished = false;
        _rewardClaimedForMatch = false;
        _myLocalX = 0.5;
        _myLocalY = 0.82;
        _state.resetMatch((msg['f'] as String?) ?? _randomFruitKey());
      });
      ref.read(audioServiceProvider).playTap();
    }
  }

  void _onTick() {
    if (!mounted) return;
    _frameCount++;

    // Animar chispas
    for (final sp in _sparks) {
      sp.r += 1.6;
      sp.life -= 0.08;
    }
    _sparks.removeWhere((sp) => sp.life <= 0);

    if (!_isLiveP2P && !_isBotPractice) {
      return;
    }
    if (_matchFinished) {
      if (_sparks.isNotEmpty) setState(() {});
      return;
    }

    if (_isHostRole) {
      // Si es práctica contra Bot, IA fluida defiende arriba y ataca el disco
      if (_isBotPractice) {
        _stepBotAI();
      }

      final events = stepAirHockeyPhysics(_state);
      if (events.malletHit) {
        ref.read(audioServiceProvider).playTap();
        if (events.hitPoint != null) {
          _sparks.add(_HitSpark(
            x: events.hitPoint!.dx,
            y: events.hitPoint!.dy,
            color: const Color(0xFFFFB300),
          ));
        }
      } else if (events.wallBounce) {
        ref.read(audioServiceProvider).hapticLight();
      }

      if (events.goalScoredBy != 0) {
        if (events.goalScoredBy == 1) {
          ref.read(audioServiceProvider).playCoin();
        } else {
          ref.read(audioServiceProvider).playBomb();
        }
        _state.resetPuck(
          serveTowardHost: events.goalScoredBy == 2,
          nextFruitKey: _randomFruitKey(),
        );
        _checkMatchEnd();
      }

      // Enviar estado por DataChannel P2P (~30 Hz, 0 Firebase!)
      if (_isLiveP2P && (_frameCount % 2 == 0 || events.malletHit || events.goalScoredBy != 0)) {
        _sendLivePayload({
          't': 's',
          'px': double.parse(_state.puckX.toStringAsFixed(4)),
          'py': double.parse(_state.puckY.toStringAsFixed(4)),
          'vx': double.parse(_state.puckVx.toStringAsFixed(4)),
          'vy': double.parse(_state.puckVy.toStringAsFixed(4)),
          'pa': double.parse(_state.puckAngle.toStringAsFixed(2)),
          'hx': double.parse(_state.hostX.toStringAsFixed(4)),
          'hy': double.parse(_state.hostY.toStringAsFixed(4)),
          's1': _state.hostScore,
          's2': _state.guestScore,
          'f': _state.fruitKey,
          if (events.malletHit) 'hit': 1,
        });
      }
    } else {
      // Guest: predicción ligera entre paquetes P2P para 60 FPS mantequilla
      _state.puckX = (_state.puckX + _state.puckVx * 0.45).clamp(0.05, 0.95);
      _state.puckY = (_state.puckY + _state.puckVy * 0.45).clamp(0.0, 1.0);
      _state.puckAngle += (_state.puckVx * 6 + _state.puckVy * 4);
      if (_frameCount % 2 == 0) {
        _sendLivePayload({
          't': 'p',
          'x': double.parse((1.0 - _myLocalX).toStringAsFixed(4)),
          'y': double.parse((1.0 - _myLocalY).toStringAsFixed(4)),
        });
      }
    }

    setState(() {});
  }

  void _stepBotAI() {
    double targetX = _state.puckY < 0.55 ? _state.puckX : 0.5;
    double targetY = _state.puckY < 0.45 ? (_state.puckY - 0.04).clamp(0.09, 0.42) : 0.16;
    if (_state.puckY < 0.12 && (_state.puckX - _state.guestX).abs() < 0.12) {
      targetY = 0.08;
    }
    const maxBotStep = 0.0145;
    final dx = (targetX - _state.guestX).clamp(-maxBotStep, maxBotStep);
    final dy = (targetY - _state.guestY).clamp(-maxBotStep, maxBotStep);
    _state.guestVx = dx;
    _state.guestVy = dy;
    _state.guestX = (_state.guestX + dx).clamp(0.09, 0.91);
    _state.guestY = (_state.guestY + dy).clamp(0.08, 0.44);
  }

  void _checkMatchEnd() {
    if (_state.hostScore >= AirHockeyState.winScore ||
        _state.guestScore >= AirHockeyState.winScore) {
      _matchFinished = true;
      final myScore = _isHostRole ? _state.hostScore : _state.guestScore;
      final rivalScore = _isHostRole ? _state.guestScore : _state.hostScore;
      final iWon = myScore > rivalScore;
      if (iWon) {
        ref.read(audioServiceProvider).playWin();
      }
      if (!_rewardClaimedForMatch) {
        _rewardClaimedForMatch = true;
        _claimEndOfMatchRewards(iWon: iWon);
      }
    }
  }

  Future<void> _claimEndOfMatchRewards({required bool iWon}) async {
    final coins = iWon ? 30 : 12;
    await ref.read(petRepositoryProvider).applyMinigameOutcome(
          petId: widget.pet.id,
          coinsDelta: coins,
          expDelta: 40,
        );
    if (_parkDuel != null) {
      await _parkDuel!.recordResult(iWon: iWon);
    } else if (_isLiveP2P && iWon) {
      final currentWins =
          widget.couple.gameRecords['garabu_hockey_$_myUid'] ?? 0;
      await ref.read(lobbyRepositoryProvider).recordGameScore(
            coupleId: widget.couple.id,
            gameKey: 'garabu_hockey',
            userId: _myUid,
            score: currentWins + 1,
          );
    }
  }

  void _requestRematch() {
    final nextFruit = _randomFruitKey();
    setState(() {
      _matchFinished = false;
      _rewardClaimedForMatch = false;
      _myLocalX = 0.5;
      _myLocalY = 0.82;
      _state.resetMatch(nextFruit);
    });
    if (_isLiveP2P) {
      _sendLivePayload({'t': 'r', 'f': nextFruit});
    }
    ref.read(audioServiceProvider).playTap();
  }

  void _onPointerUpdate(Offset localPos, double w, double h) {
    if (_matchFinished || (!_isLiveP2P && !_isBotPractice)) return;
    final nx = (localPos.dx / w).clamp(0.09, 0.91);
    final ny = (localPos.dy / h).clamp(0.55, 0.93);

    _myLocalX = nx;
    _myLocalY = ny;

    if (_isHostRole) {
      _state.hostVx = (nx - _state.hostX).clamp(-0.048, 0.048);
      _state.hostVy = (ny - _state.hostY).clamp(-0.048, 0.048);
      _state.hostX = nx;
      _state.hostY = ny;
    } else {
      _state.guestX = 1.0 - nx;
      _state.guestY = 1.0 - ny;
    }
  }

  @override
  Widget build(BuildContext context) {
    // Coordenadas vistas desde MI perspectiva (siempre abajo)
    final bool mirror = !_isHostRole;
    final myScore = mirror ? _state.guestScore : _state.hostScore;
    final rivalScore = mirror ? _state.hostScore : _state.guestScore;
    final puckDispX = mirror ? 1.0 - _state.puckX : _state.puckX;
    final puckDispY = mirror ? 1.0 - _state.puckY : _state.puckY;
    final myDispX = mirror ? 1.0 - _state.guestX : _state.hostX;
    final myDispY = mirror ? 1.0 - _state.guestY : _state.hostY;
    final rivalDispX = mirror ? 1.0 - _state.hostX : _state.guestX;
    final rivalDispY = mirror ? 1.0 - _state.hostY : _state.guestY;

    final rivalLabel = _isBotPractice ? 'Bot' : _partnerName;

    return Scaffold(
      backgroundColor: GarabuTheme.background,
      body: SafeArea(
        child: Column(
          children: [
            // Barra superior minimalista con marcador y estado P2P en vivo
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              child: Row(
                children: [
                  IconButton(
                    icon: const Icon(Icons.close_rounded, color: GarabuTheme.deepEspresso),
                    style: IconButton.styleFrom(
                      backgroundColor: Colors.white.withValues(alpha: 0.92),
                    ),
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                  const Spacer(),
                  // Marcador central compacto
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
                          '$rivalLabel ',
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: Color(0xFFD81B60),
                          ),
                        ),
                        Text(
                          '$rivalScore',
                          style: const TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w900,
                            color: Color(0xFFD81B60),
                          ),
                        ),
                        const Padding(
                          padding: EdgeInsets.symmetric(horizontal: 8),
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
                        const Text(
                          ' Tú',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: GarabuTheme.primaryBrown,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const Spacer(),
                  // Pill de estado P2P / 0 Firebase
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
                    decoration: BoxDecoration(
                      color: _isLiveP2P
                          ? const Color(0xFFE8F5E9)
                          : Colors.white.withValues(alpha: 0.92),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(
                        color: _isLiveP2P ? const Color(0xFF43A047) : GarabuTheme.warmSand,
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          width: 7,
                          height: 7,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: _isLiveP2P
                                ? const Color(0xFF2E7D32)
                                : (_isBotPractice
                                    ? const Color(0xFFFF8F00)
                                    : GarabuTheme.warmSand),
                          ),
                        ),
                        const SizedBox(width: 5),
                        Text(
                          _isLiveP2P
                              ? 'P2P${_pingMs != null ? ' ${_pingMs}ms' : ''}'
                              : (_isBotPractice ? 'Bot' : 'P2P'),
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.bold,
                            color: _isLiveP2P
                                ? const Color(0xFF2E7D32)
                                : GarabuTheme.deepEspresso,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),

            // Cancha vertical de Garabu Hockey
            Expanded(
              child: Center(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(14, 4, 14, 14),
                  child: AspectRatio(
                    aspectRatio: 0.64,
                    child: LayoutBuilder(
                      builder: (context, c) {
                        final w = c.maxWidth;
                        final h = c.maxHeight;
                        final malletPx = AirHockeyState.malletRadius * 2 * w;
                        final puckPx = AirHockeyState.puckRadius * 2 * w;

                        return Listener(
                          behavior: HitTestBehavior.opaque,
                          onPointerDown: (e) => _onPointerUpdate(e.localPosition, w, h),
                          onPointerMove: (e) => _onPointerUpdate(e.localPosition, w, h),
                          child: Container(
                            decoration: BoxDecoration(
                              color: GarabuTheme.paperWhite,
                              borderRadius: BorderRadius.circular(28),
                              border: Border.all(color: GarabuTheme.deepEspresso, width: 3),
                              boxShadow: [
                                BoxShadow(
                                  color: Colors.black.withValues(alpha: 0.08),
                                  blurRadius: 14,
                                  offset: const Offset(0, 5),
                                ),
                              ],
                            ),
                            clipBehavior: Clip.antiAlias,
                            child: Stack(
                              children: [
                                // Líneas de cancha de boceto
                                Positioned.fill(
                                  child: CustomPaint(painter: _HockeyRinkPainter()),
                                ),

                                // Chispas al golpear
                                for (final sp in _sparks)
                                  Positioned(
                                    left: (mirror ? 1.0 - sp.x : sp.x) * w - sp.r,
                                    top: (mirror ? 1.0 - sp.y : sp.y) * h - sp.r,
                                    child: Opacity(
                                      opacity: sp.life.clamp(0.0, 1.0),
                                      child: Container(
                                        width: sp.r * 2,
                                        height: sp.r * 2,
                                        decoration: BoxDecoration(
                                          shape: BoxShape.circle,
                                          border: Border.all(color: sp.color, width: 2.2),
                                        ),
                                      ),
                                    ),
                                  ),

                                // Mazo rival (arriba) con tu Garabu
                                Positioned(
                                  left: rivalDispX * w - malletPx / 2,
                                  top: rivalDispY * h - malletPx / 2,
                                  child: _HockeyMallet(
                                    pet: widget.pet,
                                    size: malletPx,
                                    ringColor: const Color(0xFFD81B60),
                                  ),
                                ),

                                // Mazo propio (abajo) con tu Garabu
                                Positioned(
                                  left: myDispX * w - malletPx / 2,
                                  top: myDispY * h - malletPx / 2,
                                  child: _HockeyMallet(
                                    pet: widget.pet,
                                    size: malletPx,
                                    ringColor: GarabuTheme.primaryBrown,
                                  ),
                                ),

                                // Disco (fruta dibujada girando)
                                Positioned(
                                  left: puckDispX * w - puckPx / 2,
                                  top: puckDispY * h - puckPx / 2,
                                  child: Transform.rotate(
                                    angle: _state.puckAngle,
                                    child: Container(
                                      width: puckPx,
                                      height: puckPx,
                                      padding: const EdgeInsets.all(3),
                                      decoration: BoxDecoration(
                                        color: Colors.white,
                                        shape: BoxShape.circle,
                                        border: Border.all(
                                          color: GarabuTheme.deepEspresso,
                                          width: 2.0,
                                        ),
                                        boxShadow: [
                                          BoxShadow(
                                            color: Colors.black.withValues(alpha: 0.14),
                                            blurRadius: 6,
                                            offset: const Offset(0, 2),
                                          ),
                                        ],
                                      ),
                                      child: GarabuFruitSprite(
                                        fruitKey: _state.fruitKey,
                                        decodedFruits: _fruits,
                                        pet: widget.pet,
                                        size: puckPx - 6,
                                      ),
                                    ),
                                  ),
                                ),

                                // Overlay de espera P2P (con opción instantánea de practicar vs Bot)
                                if (!_isLiveP2P && !_isBotPractice)
                                  Positioned.fill(
                                    child: Container(
                                      color: GarabuTheme.paperWhite.withValues(alpha: 0.88),
                                      padding: const EdgeInsets.all(22),
                                      child: Center(
                                        child: Container(
                                          padding: const EdgeInsets.all(20),
                                          decoration: BoxDecoration(
                                            color: Colors.white,
                                            borderRadius: BorderRadius.circular(24),
                                            border: Border.all(color: GarabuTheme.warmSand, width: 1.5),
                                          ),
                                          child: Column(
                                            mainAxisSize: MainAxisSize.min,
                                            children: [
                                              if (_p2pState == P2PConnectionState.error ||
                                                  _p2pState == P2PConnectionState.disconnected)
                                                const Icon(
                                                  Icons.wifi_off_rounded,
                                                  size: 36,
                                                  color: Color(0xFFE53935),
                                                )
                                              else
                                                const SizedBox(
                                                  width: 32,
                                                  height: 32,
                                                  child: CircularProgressIndicator(
                                                    strokeWidth: 3,
                                                    color: GarabuTheme.primaryBrown,
                                                  ),
                                                ),
                                              const SizedBox(height: 12),
                                              Text(
                                                _statusHeadline(),
                                                textAlign: TextAlign.center,
                                                style: const TextStyle(
                                                  fontSize: 15,
                                                  fontWeight: FontWeight.bold,
                                                  color: GarabuTheme.deepEspresso,
                                                ),
                                              ),
                                              const SizedBox(height: 6),
                                              Text(
                                                _p2pError ??
                                                    'Conexión directa P2P (0 gasto de Firebase en partida)',
                                                textAlign: TextAlign.center,
                                                style: const TextStyle(
                                                  fontSize: 11.5,
                                                  color: GarabuTheme.textSecondary,
                                                ),
                                              ),
                                              const SizedBox(height: 16),
                                              Row(
                                                mainAxisSize: MainAxisSize.min,
                                                children: [
                                                  if (_p2pState == P2PConnectionState.error ||
                                                      _p2pState == P2PConnectionState.disconnected) ...[
                                                    OutlinedButton(
                                                      onPressed: _startP2PConnection,
                                                      style: OutlinedButton.styleFrom(
                                                        foregroundColor: GarabuTheme.primaryBrown,
                                                        side: const BorderSide(color: GarabuTheme.primaryBrown),
                                                        shape: RoundedRectangleBorder(
                                                          borderRadius: BorderRadius.circular(14),
                                                        ),
                                                      ),
                                                      child: const Text('Reintentar'),
                                                    ),
                                                    const SizedBox(width: 8),
                                                  ],
                                                  ElevatedButton(
                                                    onPressed: () {
                                                      ref.read(audioServiceProvider).playTap();
                                                      setState(() {
                                                        _isBotPractice = true;
                                                        _matchFinished = false;
                                                        _state.resetMatch(_randomFruitKey());
                                                      });
                                                    },
                                                    style: ElevatedButton.styleFrom(
                                                      backgroundColor: GarabuTheme.primaryBrown,
                                                      foregroundColor: Colors.white,
                                                      shape: RoundedRectangleBorder(
                                                        borderRadius: BorderRadius.circular(14),
                                                      ),
                                                    ),
                                                    child: const Text('Practicar vs Bot'),
                                                  ),
                                                ],
                                              ),
                                            ],
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),

                                // Overlay de fin de partido (primero en 7 goles)
                                if (_matchFinished)
                                  Positioned.fill(
                                    child: Container(
                                      color: Colors.black.withValues(alpha: 0.32),
                                      padding: const EdgeInsets.all(24),
                                      child: Center(
                                        child: Container(
                                          padding: const EdgeInsets.all(22),
                                          decoration: BoxDecoration(
                                            color: GarabuTheme.paperWhite,
                                            borderRadius: BorderRadius.circular(26),
                                            border: Border.all(color: GarabuTheme.warmSand, width: 2),
                                          ),
                                          child: Column(
                                            mainAxisSize: MainAxisSize.min,
                                            children: [
                                              Icon(
                                                myScore > rivalScore
                                                    ? Icons.emoji_events_rounded
                                                    : Icons.favorite_rounded,
                                                size: 40,
                                                color: myScore > rivalScore
                                                    ? const Color(0xFFFFA000)
                                                    : const Color(0xFFE91E63),
                                              ),
                                              const SizedBox(height: 8),
                                              Text(
                                                myScore > rivalScore ? '¡Ganaste!' : '¡Ganó $rivalLabel!',
                                                style: const TextStyle(
                                                  fontSize: 20,
                                                  fontWeight: FontWeight.bold,
                                                  color: GarabuTheme.deepEspresso,
                                                ),
                                              ),
                                              const SizedBox(height: 4),
                                              Text(
                                                '$myScore — $rivalScore',
                                                style: const TextStyle(
                                                  fontSize: 28,
                                                  fontWeight: FontWeight.w900,
                                                  color: GarabuTheme.primaryBrown,
                                                ),
                                              ),
                                              const SizedBox(height: 16),
                                              Row(
                                                mainAxisSize: MainAxisSize.min,
                                                children: [
                                                  TextButton(
                                                    onPressed: () => Navigator.of(context).pop(),
                                                    child: const Text(
                                                      'Salir',
                                                      style: TextStyle(color: GarabuTheme.textSecondary),
                                                    ),
                                                  ),
                                                  const SizedBox(width: 8),
                                                  ElevatedButton.icon(
                                                    onPressed: _requestRematch,
                                                    icon: const Icon(Icons.replay_rounded, size: 18),
                                                    label: const Text('Revancha'),
                                                    style: ElevatedButton.styleFrom(
                                                      backgroundColor: GarabuTheme.primaryBrown,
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
      ),
    );
  }

  String _statusHeadline() {
    switch (_p2pState) {
      case P2PConnectionState.gatheringOffer:
        return 'Preparando sala P2P...';
      case P2PConnectionState.waitingForPartner:
        return 'Esperando a $_partnerName...';
      case P2PConnectionState.connecting:
        return 'Conectando directo con $_partnerName...';
      case P2PConnectionState.disconnected:
        return '$_partnerName se desconectó';
      case P2PConnectionState.error:
        return 'No se pudo conectar P2P';
      default:
        return 'Garabu Hockey';
    }
  }
}

class _HockeyMallet extends StatelessWidget {
  final PetModel pet;
  final double size;
  final Color ringColor;

  const _HockeyMallet({
    required this.pet,
    required this.size,
    required this.ringColor,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: Colors.white,
        shape: BoxShape.circle,
        border: Border.all(color: ringColor, width: 3.2),
        boxShadow: [
          BoxShadow(
            color: ringColor.withValues(alpha: 0.28),
            blurRadius: 8,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      padding: const EdgeInsets.all(4),
      child: ClipOval(
        child: GarabuPetAvatar(
          pet: pet,
          size: size - 8,
          emotion: PetEmotion.happy,
          eyesOpen: true,
        ),
      ),
    );
  }
}

class _HockeyRinkPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;

    // Líneas tenues de libreta
    final grid = Paint()
      ..color = GarabuTheme.warmSand.withValues(alpha: 0.22)
      ..strokeWidth = 1;
    for (double y = 24; y < h; y += 24) {
      canvas.drawLine(Offset(0, y), Offset(w, y), grid);
    }

    // Línea central y círculo central estilo garabato
    final centerLine = Paint()
      ..color = GarabuTheme.primaryBrown.withValues(alpha: 0.35)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.2;
    canvas.drawLine(Offset(0, h / 2), Offset(w, h / 2), centerLine);
    canvas.drawCircle(Offset(w / 2, h / 2), w * 0.17, centerLine);
    canvas.drawCircle(
      Offset(w / 2, h / 2),
      4.5,
      Paint()..color = GarabuTheme.primaryBrown.withValues(alpha: 0.5),
    );

    // Porterías superior (rival) e inferior (tú)
    final goalW = AirHockeyState.goalHalfWidth * 2 * w;
    final goalLeft = (w - goalW) / 2;

    // Área semicircular superior
    canvas.drawArc(
      Rect.fromCenter(center: Offset(w / 2, 0), width: goalW, height: goalW * 0.65),
      0,
      pi,
      false,
      Paint()
        ..color = const Color(0xFFD81B60).withValues(alpha: 0.45)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.2,
    );
    canvas.drawRect(
      Rect.fromLTWH(goalLeft, 0, goalW, 6),
      Paint()..color = const Color(0xFFD81B60),
    );

    // Área semicircular inferior
    canvas.drawArc(
      Rect.fromCenter(center: Offset(w / 2, h), width: goalW, height: goalW * 0.65),
      pi,
      pi,
      false,
      Paint()
        ..color = GarabuTheme.primaryBrown.withValues(alpha: 0.45)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.2,
    );
    canvas.drawRect(
      Rect.fromLTWH(goalLeft, h - 6, goalW, 6),
      Paint()..color = GarabuTheme.primaryBrown,
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
