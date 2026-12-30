import 'dart:async';
import 'dart:math';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/l10n/app_strings.dart';
import '../../../core/services/audio_service.dart';
import '../../../core/services/offline_sync_service.dart';
import '../../../core/services/p2p_game_service.dart';
import '../../../core/theme/garabu_theme.dart';
import '../../auth/data/auth_repository.dart';
import '../../lobby/data/lobby_repository.dart';
import '../../lobby/domain/couple_model.dart';
import '../../park/data/park_duel_session.dart';
import '../../pet/data/pet_repository.dart';
import '../../pet/domain/pet_model.dart';

/// 5 reacciones sencillas estilo garabato para los juegos multijugador en vivo.
enum P2PReactionType {
  happy, // Divertido
  angry, // Enojado
  sad,   // Triste
  wow,   // Sorprendido
  love,  // Encantado
}

P2PReactionType? parseP2PReaction(dynamic raw) {
  if (raw is! String) return null;
  for (final r in P2PReactionType.values) {
    if (r.name == raw) return r;
  }
  return null;
}

/// Carita estilo garabato dibujada a mano (sin emojis genéricos).
class GarabuReactionFace extends StatelessWidget {
  final P2PReactionType type;
  final double size;

  const GarabuReactionFace({
    super.key,
    required this.type,
    this.size = 30,
  });

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: size,
      height: size,
      child: CustomPaint(
        painter: _GarabuReactionFacePainter(type: type),
      ),
    );
  }
}

class _GarabuReactionFacePainter extends CustomPainter {
  final P2PReactionType type;
  const _GarabuReactionFacePainter({required this.type});

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final c = Offset(w / 2, h / 2);
    final r = min(w, h) * 0.44;

    Color fillColor;
    Color accentColor;
    switch (type) {
      case P2PReactionType.happy:
        fillColor = const Color(0xFFFFF5CC);
        accentColor = const Color(0xFFFFA000);
        break;
      case P2PReactionType.angry:
        fillColor = const Color(0xFFFFD9D6);
        accentColor = const Color(0xFFE53935);
        break;
      case P2PReactionType.sad:
        fillColor = const Color(0xFFDCF0FF);
        accentColor = const Color(0xFF29B6F6);
        break;
      case P2PReactionType.wow:
        fillColor = const Color(0xFFF3E2FF);
        accentColor = const Color(0xFF8E24AA);
        break;
      case P2PReactionType.love:
        fillColor = const Color(0xFFFFE0EC);
        accentColor = const Color(0xFFE91E63);
        break;
    }

    final ink = Paint()
      ..color = GarabuTheme.deepEspresso
      ..style = PaintingStyle.stroke
      ..strokeWidth = (w * 0.065).clamp(1.3, 2.6)
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    final inkFill = Paint()..color = GarabuTheme.deepEspresso;

    // Cara circular con trazo de cuaderno
    canvas.drawCircle(c, r, Paint()..color = fillColor);
    canvas.drawCircle(c, r, ink);

    final eyeY = c.dy - r * 0.14;
    final eyeDx = r * 0.34;

    switch (type) {
      case P2PReactionType.happy:
        // Ojitos arqueados felices ^ ^
        for (final sign in [-1.0, 1.0]) {
          final ex = c.dx + sign * eyeDx;
          final arc = Path()
            ..moveTo(ex - r * 0.16, eyeY + r * 0.04)
            ..quadraticBezierTo(ex, eyeY - r * 0.18, ex + r * 0.16, eyeY + r * 0.04);
          canvas.drawPath(arc, ink);
        }
        // Chapitas cálidas
        final blush = Paint()..color = accentColor.withValues(alpha: 0.32);
        canvas.drawCircle(Offset(c.dx - r * 0.50, c.dy + r * 0.12), r * 0.14, blush);
        canvas.drawCircle(Offset(c.dx + r * 0.50, c.dy + r * 0.12), r * 0.14, blush);
        // Boca riendo (semicírculo)
        final mouth = Path()
          ..moveTo(c.dx - r * 0.34, c.dy + r * 0.16)
          ..quadraticBezierTo(c.dx, c.dy + r * 0.62, c.dx + r * 0.34, c.dy + r * 0.16)
          ..close();
        canvas.drawPath(mouth, Paint()..color = const Color(0xFFE57373));
        canvas.drawPath(mouth, ink);
        break;

      case P2PReactionType.angry:
        // Cejas fruncidas en V
        canvas.drawLine(
          Offset(c.dx - eyeDx - r * 0.16, eyeY - r * 0.22),
          Offset(c.dx - eyeDx + r * 0.18, eyeY - r * 0.04),
          ink,
        );
        canvas.drawLine(
          Offset(c.dx + eyeDx + r * 0.16, eyeY - r * 0.22),
          Offset(c.dx + eyeDx - r * 0.18, eyeY - r * 0.04),
          ink,
        );
        // Ojos puntito intenso
        canvas.drawCircle(Offset(c.dx - eyeDx, eyeY + r * 0.08), r * 0.10, inkFill);
        canvas.drawCircle(Offset(c.dx + eyeDx, eyeY + r * 0.08), r * 0.10, inkFill);
        // Boca gruñona hacia abajo
        final frown = Path()
          ..moveTo(c.dx - r * 0.28, c.dy + r * 0.42)
          ..quadraticBezierTo(c.dx, c.dy + r * 0.18, c.dx + r * 0.28, c.dy + r * 0.42);
        canvas.drawPath(frown, ink);
        break;

      case P2PReactionType.sad:
        // Ojos caídos
        canvas.drawCircle(Offset(c.dx - eyeDx, eyeY + r * 0.04), r * 0.10, inkFill);
        canvas.drawCircle(Offset(c.dx + eyeDx, eyeY + r * 0.04), r * 0.10, inkFill);
        // Lagrimita celeste
        final tear = Path()
          ..moveTo(c.dx + eyeDx + r * 0.14, eyeY + r * 0.18)
          ..quadraticBezierTo(
            c.dx + eyeDx + r * 0.28,
            eyeY + r * 0.44,
            c.dx + eyeDx + r * 0.14,
            eyeY + r * 0.48,
          )
          ..quadraticBezierTo(
            c.dx + eyeDx,
            eyeY + r * 0.44,
            c.dx + eyeDx + r * 0.14,
            eyeY + r * 0.18,
          );
        canvas.drawPath(tear, Paint()..color = accentColor);
        // Boquita triste
        final sadMouth = Path()
          ..moveTo(c.dx - r * 0.24, c.dy + r * 0.42)
          ..quadraticBezierTo(c.dx, c.dy + r * 0.24, c.dx + r * 0.24, c.dy + r * 0.42);
        canvas.drawPath(sadMouth, ink);
        break;

      case P2PReactionType.wow:
        // Ojos bien abiertos con brillo
        for (final sign in [-1.0, 1.0]) {
          final ex = c.dx + sign * eyeDx;
          canvas.drawCircle(Offset(ex, eyeY), r * 0.15, Paint()..color = Colors.white);
          canvas.drawCircle(Offset(ex, eyeY), r * 0.15, ink);
          canvas.drawCircle(Offset(ex, eyeY), r * 0.06, inkFill);
        }
        // Boca en O sorprendida
        canvas.drawOval(
          Rect.fromCenter(
            center: Offset(c.dx, c.dy + r * 0.34),
            width: r * 0.28,
            height: r * 0.36,
          ),
          Paint()..color = accentColor.withValues(alpha: 0.22),
        );
        canvas.drawOval(
          Rect.fromCenter(
            center: Offset(c.dx, c.dy + r * 0.34),
            width: r * 0.28,
            height: r * 0.36,
          ),
          ink,
        );
        break;

      case P2PReactionType.love:
        // Ojitos de corazón
        final heartPaint = Paint()..color = accentColor;
        for (final sign in [-1.0, 1.0]) {
          final hx = c.dx + sign * eyeDx;
          final hy = eyeY;
          final hs = r * 0.19;
          final hp = Path()
            ..moveTo(hx, hy + hs * 0.85)
            ..cubicTo(hx - hs * 1.3, hy + hs * 0.05, hx - hs * 0.75, hy - hs * 0.95, hx, hy - hs * 0.22)
            ..cubicTo(hx + hs * 0.75, hy - hs * 0.95, hx + hs * 1.3, hy + hs * 0.05, hx, hy + hs * 0.85);
          canvas.drawPath(hp, heartPaint);
        }
        // Sonrisa dulce
        final smile = Path()
          ..moveTo(c.dx - r * 0.26, c.dy + r * 0.24)
          ..quadraticBezierTo(c.dx, c.dy + r * 0.48, c.dx + r * 0.26, c.dy + r * 0.24);
        canvas.drawPath(smile, ink);
        break;
    }
  }

  @override
  bool shouldRepaint(covariant _GarabuReactionFacePainter oldDelegate) =>
      oldDelegate.type != type;
}

/// Modos de juego disponibles para los minijuegos de 2 jugadores.
enum P2PPlayMode { online, bot, local }

/// Juegos que admiten 2 jugadores locales en el mismo dispositivo (sin información oculta).
bool p2pSupportsLocalTwoPlayer(String gameKey) {
  switch (gameKey) {
    case 'garabu_hockey':
    case 'p2p_pong':
    case 'p2p_duelo_reflejos':
    case 'p2p_conecta4':
    case 'p2p_futbol_chapas':
    case 'p2p_othello':
    case 'p2p_memorama_duelo':
    case 'p2p_tiro_blanco':
    case 'p2p_penales':
    case 'p2p_mini_golf':
    case 'p2p_billar':
    case 'p2p_puntos_cajas':
    case 'p2p_damas':
    case 'p2p_bingo':
    case 'p2p_disco_garabu':
    case 'tic_tac_toe':
      return true;
    default:
      return false;
  }
}

/// Puente ligero para indicar el modo elegido (`online`, `local`, `bot`) antes de abrir
/// una pantalla de minijuego sin alterar firmas de constructores existentes.
class P2PLaunchBridge {
  static String? _pendingGameKey;
  static P2PPlayMode? _pendingMode;

  static void setNextMode(String gameKey, P2PPlayMode mode) {
    _pendingGameKey = gameKey;
    _pendingMode = mode;
  }

  static P2PPlayMode? consumeMode(String gameKey) {
    if (_pendingGameKey == gameKey && _pendingMode != null) {
      final mode = _pendingMode;
      _pendingGameKey = null;
      _pendingMode = null;
      return mode;
    }
    return null;
  }

  static void clear() {
    _pendingGameKey = null;
    _pendingMode = null;
  }
}

/// Mapea gameKey -> título bonito (ES / EN) para invitaciones y cabecera P2P.
String p2pGameDisplayTitle(String gameKey, {bool isEn = false}) {
  switch (gameKey) {
    case 'garabu_hockey':
      return 'Garabu Hockey';
    case 'p2p_uno_frutal':
      return isEn ? 'Fruit UNO' : 'UNO Frutal';
    case 'p2p_conecta4':
      return isEn ? 'Connect 4' : 'Conecta 4';
    case 'p2p_batalla_naval':
      return isEn ? 'Battleship' : 'Batalla Naval';
    case 'p2p_othello':
      return isEn ? 'Fruit Othello' : 'Othello Frutal';
    case 'p2p_memorama_duelo':
      return isEn ? 'Memory Duel' : 'Memorama Duelo';
    case 'p2p_pong':
      return 'Garabu Pong';
    case 'p2p_penales':
      return isEn ? 'Penalty Kicks' : 'Penales Garabu';
    case 'p2p_tiro_blanco':
      return isEn ? 'Bullseye Darts' : 'Tiro al Blanco';
    case 'p2p_duelo_reflejos':
      return isEn ? 'Reflex Duel' : 'Duelo de Reflejos';
    case 'p2p_futbol_chapas':
      return isEn ? 'Flick Soccer' : 'Fútbol Chapas';
    case 'p2p_mini_golf':
      return isEn ? 'Mini Golf' : 'Mini Golf Garabu';
    case 'p2p_billar':
      return isEn ? '8-Ball Pool' : 'Billar 8-Ball';
    case 'p2p_puntos_cajas':
      return isEn ? 'Dots & Boxes' : 'Puntos y Cajas';
    case 'p2p_damas':
      return isEn ? 'Fruit Checkers' : 'Damas Frutales';
    case 'p2p_domino':
      return isEn ? 'Garabu Dominoes' : 'Dominó Garabu';
    case 'p2p_bingo':
      return isEn ? 'Fruit Bingo' : 'Bingo Frutal';
    case 'p2p_disco_garabu':
      return isEn ? 'Garabu Disc-O' : 'Disco Garabu';
    case 'p2p_2v2_hockey':
      return isEn ? '2v2 Air Hockey' : 'Hockey Dobles 2v2';
    case 'p2p_2v2_guerra_frutas':
      return isEn ? '2v2 Fruit War' : 'Guerra Frutal 2v2';
    case 'p2p_2v2_tira_cuerda':
      return isEn ? '2v2 Tug of War' : 'Tira y Afloja 2v2';
    default:
      return isEn ? 'Live Match' : 'Juego P2P';
  }
}

/// Controlador ligero que encapsula la sesión WebRTC P2P + modo práctica vs Bot + recompensas al finalizar.
class P2PRoomController {
  final WidgetRef ref;
  final CoupleModel couple;
  final PetModel pet;
  final String gameKey;
  final VoidCallback onChanged;
  final void Function(Map<String, dynamic> msg) onMessage;
  final VoidCallback onLiveConnected;
  final VoidCallback onStartBot;
  final VoidCallback? onStartLocal;

  P2PGameSession? _session;
  final ParkDuelSession? _parkDuel;
  late final GameMusicHandle _music;
  StreamSubscription<Map<String, dynamic>>? _parkDuelMsgSub;
  StreamSubscription<void>? _parkDuelEndSub;
  P2PConnectionState state = P2PConnectionState.idle;
  String? errorMessage;
  int? pingMs;
  bool isBotMode = false;
  bool isLocalMode = false;
  bool _rewardClaimed = false;
  bool _disposed = false;

  P2PReactionType? myActiveReaction;
  P2PReactionType? rivalActiveReaction;
  Timer? _myReactionTimer;
  Timer? _rivalReactionTimer;
  Timer? _botReactionTimer;
  final _reactionStreamController = StreamController<void>.broadcast();

  Stream<void> get reactionUpdates => _reactionStreamController.stream;

  void sendReaction(P2PReactionType type) {
    if (_disposed) return;
    ref.read(audioServiceProvider).playTap();
    _showLocalReaction(type);
    if (isLiveP2P) {
      send({'t': 'react', 'r': type.name});
    } else if (isBotMode) {
      _botReactionTimer?.cancel();
      _botReactionTimer = Timer(const Duration(milliseconds: 700), () {
        if (_disposed) return;
        const replies = P2PReactionType.values;
        _showRivalReaction(replies[Random().nextInt(replies.length)]);
      });
    }
  }

  void _showLocalReaction(P2PReactionType type) {
    _myReactionTimer?.cancel();
    myActiveReaction = type;
    if (!_reactionStreamController.isClosed) _reactionStreamController.add(null);
    onChanged();
    _myReactionTimer = Timer(const Duration(milliseconds: 2400), () {
      if (_disposed) return;
      myActiveReaction = null;
      if (!_reactionStreamController.isClosed) _reactionStreamController.add(null);
      onChanged();
    });
  }

  void _showRivalReaction(P2PReactionType type) {
    _rivalReactionTimer?.cancel();
    rivalActiveReaction = type;
    ref.read(audioServiceProvider).playTap();
    if (!_reactionStreamController.isClosed) _reactionStreamController.add(null);
    onChanged();
    _rivalReactionTimer = Timer(const Duration(milliseconds: 2400), () {
      if (_disposed) return;
      rivalActiveReaction = null;
      if (!_reactionStreamController.isClosed) _reactionStreamController.add(null);
      onChanged();
    });
  }

  void _dispatchIncomingMessage(Map<String, dynamic> msg) {
    if (_disposed) return;
    if (msg['t'] == 'react') {
      final parsed = parseP2PReaction(msg['r']);
      if (parsed != null) _showRivalReaction(parsed);
      return;
    }
    onMessage(msg);
  }

  static GameMusicMode _musicModeForGame(String key) {
    if (key == 'p2p_duelo_reflejos' ||
        key == 'p2p_tiro_blanco' ||
        key.startsWith('p2p_2v2_')) {
      return GameMusicMode.chaos;
    }
    return GameMusicMode.chill;
  }

  P2PRoomController({
    required this.ref,
    required this.couple,
    required this.pet,
    required this.gameKey,
    required this.onChanged,
    required this.onMessage,
    required this.onLiveConnected,
    required this.onStartBot,
    this.onStartLocal,
  }) : _parkDuel = ParkDuelBridge.consumeForGame(gameKey) {
    _music = GameMusicHandle.start(ref, _musicModeForGame(gameKey));
  }

  bool get isParkDuel => _parkDuel != null;
  bool get isSpectator => _parkDuel?.isSpectator ?? false;
  int get chaosLevel => _music.chaosLevel;
  void setChaosLevel(int level, {String? label}) =>
      _music.setChaosLevel(level, label: label);
  void resetMusic() => _music.resetToInitial();

  String get myUid =>
      ref.read(currentUserProvider)?.id ??
      ref.read(authRepositoryProvider).currentUser?.id ??
      couple.user1Id;
  bool get amUser1 => myUid == couple.user1Id;
  String get myName => isLocalMode
      ? ref.read(appStringsProvider).tr('J1', 'P1')
      : (isParkDuel
          ? _parkDuel!.myPetName
          : (amUser1
              ? couple.user1Name
              : (couple.isGuestVisitor(myUid)
                  ? (couple.guestVisitUserName ?? 'Visita')
                  : (couple.user2Name ?? 'Tú'))));
  String get partnerName => isParkDuel
      ? _parkDuel!.opponentName
      : (amUser1
          ? (couple.isSoloMode
              ? (couple.hasActiveGuestVisit() ? (couple.guestVisitUserName ?? 'Visita') : 'Bot')
              : (couple.user2Name ?? 'Pareja'))
          : couple.user1Name);
  String get rivalName => isLocalMode
      ? ref.read(appStringsProvider).tr('J2', 'P2')
      : (isBotMode ? 'Bot' : partnerName);

  bool get isHost => isSpectator
      ? false
      : (isParkDuel
          ? _parkDuel!.isHost
          : (isBotMode || isLocalMode || (_session?.isHost ?? true)));
  bool get isLiveP2P => !isBotMode && !isLocalMode && state == P2PConnectionState.connected;
  bool get isReadyToPlay => isLiveP2P || isBotMode || isLocalMode;

  static bool _isFastRealtimeGame(String key) {
    return key == 'garabu_hockey' ||
        key == 'p2p_pong' ||
        key == 'p2p_penales' ||
        key == 'p2p_tiro_blanco' ||
        key == 'p2p_duelo_reflejos' ||
        key == 'p2p_futbol_chapas' ||
        key.startsWith('p2p_2v2_');
  }

  StreamSubscription<int>? _parkDuelPingSub;

  Future<void> connect() async {
    if (_disposed) return;

    // Si venimos de un Reto en el Parquecito, usamos el canal WebSocket en vivo (0 Firebase)
    if (_parkDuel != null) {
      await _parkDuelMsgSub?.cancel();
      await _parkDuelEndSub?.cancel();
      await _parkDuelPingSub?.cancel();
      _parkDuelMsgSub = _parkDuel!.incomingMessages.listen((msg) {
        _dispatchIncomingMessage(msg);
      });
      _parkDuelPingSub = _parkDuel!.pingUpdates.listen((ms) {
        if (_disposed) return;
        pingMs = ms;
        onChanged();
      });
      _parkDuelEndSub = _parkDuel!.onEnded.listen((_) {
        if (_disposed) return;
        state = P2PConnectionState.disconnected;
        onChanged();
      });
      pingMs = _parkDuel!.lastPingMs;
      isBotMode = false;
      isLocalMode = false;
      _rewardClaimed = false;
      state = P2PConnectionState.connected;
      ref.read(audioServiceProvider).playWin();
      onLiveConnected();
      onChanged();
      return;
    }

    // Revisar si el usuario eligió Bot o Local 2P desde el selector de modo
    final requestedMode = P2PLaunchBridge.consumeMode(gameKey);
    if (requestedMode == P2PPlayMode.bot) {
      startBotPractice();
      return;
    }
    if (requestedMode == P2PPlayMode.local && p2pSupportsLocalTwoPlayer(gameKey)) {
      startLocalTwoPlayer();
      return;
    }

    // Si está en solitario sin visita 24h activa, no puede abrir sala online de pareja
    // pero puede elegir jugar con Bot o en Local 2P directamente.
    if (couple.isSoloMode && !couple.hasActiveGuestVisit()) {
      isBotMode = false;
      isLocalMode = false;
      state = P2PConnectionState.error;
      errorMessage = ref.read(appStringsProvider).tr(
            'Aún no tienes pareja enlazada. Puedes jugar contra el Bot o en Local (2P).',
            'No partner linked yet. You can play vs Bot or Local (2P).',
          );
      onChanged();
      return;
    }
    isBotMode = false;
    isLocalMode = false;
    await _session?.dispose();
    _session = P2PGameSession(
      lobbyRepo: ref.read(lobbyRepositoryProvider),
      coupleId: couple.id,
      gameKey: gameKey,
      myUserId: myUid,
      myName: myName,
      reliable: !_isFastRealtimeGame(gameKey),
      onStateChanged: (next, {errorMessage}) {
        if (_disposed) return;
        state = next;
        this.errorMessage = errorMessage;
        if (next == P2PConnectionState.connected) {
          isBotMode = false;
          isLocalMode = false;
          _rewardClaimed = false;
          ref.read(audioServiceProvider).playWin();
          onLiveConnected();
        }
        onChanged();
      },
      onPingUpdated: (ms) {
        if (_disposed) return;
        pingMs = ms;
        onChanged();
      },
      onMessage: (m) {
        _dispatchIncomingMessage(m);
      },
    );
    await _session!.connect();
  }

  void startBotPractice() {
    ref.read(audioServiceProvider).playTap();
    final oldSession = _session;
    _session = null;
    if (oldSession != null) unawaited(oldSession.dispose());
    isBotMode = true;
    isLocalMode = false;
    _rewardClaimed = false;
    onStartBot();
    onChanged();
  }

  void startLocalTwoPlayer() {
    ref.read(audioServiceProvider).playTap();
    final oldSession = _session;
    _session = null;
    if (oldSession != null) unawaited(oldSession.dispose());
    isBotMode = false;
    isLocalMode = true;
    _rewardClaimed = false;
    (onStartLocal ?? onStartBot)();
    onChanged();
  }

  void send(Map<String, dynamic> payload) {
    if (isSpectator) return;
    if (isLiveP2P) {
      if (_parkDuel != null) {
        _parkDuel!.send(payload);
      } else {
        _session?.send(payload);
      }
    }
  }

  void resetRewardFlag() {
    _rewardClaimed = false;
  }

  Future<void> claimMatchReward({required bool iWon, bool isDraw = false}) async {
    if (_rewardClaimed || isSpectator) return;
    _rewardClaimed = true;

    final coins = iWon ? 30 : (isDraw ? 18 : 12);
    final petRepo = ref.read(petRepositoryProvider);
    final lobbyRepo = ref.read(lobbyRepositoryProvider);

    try {
      await petRepo
          .applyMinigameOutcome(
            petId: pet.id,
            coinsDelta: coins,
            expDelta: 40,
          )
          .timeout(const Duration(seconds: 6));
    } catch (_) {
      // En modo Bot/Local sin conexión: encolar de forma segura para sincronizar al volver la red
      await ref.read(offlineSyncServiceProvider).enqueueReward(
            PendingSoloReward(
              petId: pet.id,
              coupleId: couple.id,
              userId: myUid,
              gameKey: gameKey,
              score: iWon ? 1 : 0,
              coins: coins,
              exp: 40,
              createdAt: DateTime.now().toUtc(),
            ),
          );
      return;
    }

    try {
      if (_parkDuel != null) {
        await _parkDuel!.recordResult(iWon: iWon, isDraw: isDraw);
      } else if (isLiveP2P && iWon) {
        await lobbyRepo.recordGameScore(
          coupleId: couple.id,
          gameKey: gameKey,
          userId: myUid,
          score: 1,
          incrementBy: 1,
        );
      }
    } catch (_) {}
  }

  String statusHeadline() {
    final s = ref.read(appStringsProvider);
    switch (state) {
      case P2PConnectionState.gatheringOffer:
        return s.tr('Preparando sala P2P...', 'Preparing P2P room...');
      case P2PConnectionState.waitingForPartner:
        return s.tr('Esperando a $partnerName...', 'Waiting for $partnerName...');
      case P2PConnectionState.connecting:
        return s.tr('Conectando con $partnerName...', 'Connecting with $partnerName...');
      case P2PConnectionState.disconnected:
        return s.tr('$partnerName salió de la sala', '$partnerName left the room');
      case P2PConnectionState.error:
        return s.tr('Sin conexión P2P', 'No P2P connection');
      default:
        return p2pGameDisplayTitle(gameKey, isEn: s.isEn);
    }
  }

  void dispose() {
    _disposed = true;
    _myReactionTimer?.cancel();
    _rivalReactionTimer?.cancel();
    _botReactionTimer?.cancel();
    _reactionStreamController.close();
    _parkDuelMsgSub?.cancel();
    _parkDuelEndSub?.cancel();
    _parkDuelPingSub?.cancel();
    _parkDuel?.leave();
    _session?.dispose();
    _music.dispose();
  }
}

/// Barra superior minimalista común para todos los juegos P2P en vivo
/// con botón flotante de 5 reacciones garabato (0 desplazamiento del tablero).
class P2PTopBar extends StatefulWidget {
  final P2PRoomController room;
  final VoidCallback onClose;
  final int myScore;
  final int rivalScore;
  final String? centerLabel;

  const P2PTopBar({
    super.key,
    required this.room,
    required this.onClose,
    required this.myScore,
    required this.rivalScore,
    this.centerLabel,
  });

  @override
  State<P2PTopBar> createState() => _P2PTopBarState();
}

class _P2PTopBarState extends State<P2PTopBar> {
  final LayerLink _barLink = LayerLink();
  OverlayEntry? _pickerOverlay;
  OverlayEntry? _bubbleOverlay;
  StreamSubscription<void>? _reactSub;

  @override
  void initState() {
    super.initState();
    _reactSub = widget.room.reactionUpdates.listen((_) {
      if (!mounted) return;
      _syncReactionBubbleOverlay();
    });
  }

  @override
  void didUpdateWidget(covariant P2PTopBar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.room != widget.room) {
      _reactSub?.cancel();
      _reactSub = widget.room.reactionUpdates.listen((_) {
        if (!mounted) return;
        _syncReactionBubbleOverlay();
      });
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _syncReactionBubbleOverlay();
    });
  }

  void _toggleReactionPicker() {
    if (_pickerOverlay != null) {
      _closePicker();
      return;
    }
    final overlay = Overlay.maybeOf(context);
    if (overlay == null) return;

    _pickerOverlay = OverlayEntry(
      builder: (ctx) => Stack(
        children: [
          Positioned.fill(
            child: GestureDetector(
              behavior: HitTestBehavior.translucent,
              onTap: _closePicker,
            ),
          ),
          CompositedTransformFollower(
            link: _barLink,
            showWhenUnlinked: false,
            targetAnchor: Alignment.bottomRight,
            followerAnchor: Alignment.topRight,
            offset: const Offset(-12, 4),
            child: Material(
              color: Colors.transparent,
              child: P2PReactionPickerPill(
                onSelect: (reaction) {
                  _closePicker();
                  widget.room.sendReaction(reaction);
                },
              ),
            ),
          ),
        ],
      ),
    );
    overlay.insert(_pickerOverlay!);
  }

  void _closePicker() {
    _pickerOverlay?.remove();
    _pickerOverlay = null;
  }

  void _syncReactionBubbleOverlay() {
    final myR = widget.room.myActiveReaction;
    final rivalR = widget.room.rivalActiveReaction;
    if (myR == null && rivalR == null) {
      _bubbleOverlay?.remove();
      _bubbleOverlay = null;
      return;
    }
    if (_bubbleOverlay != null) {
      _bubbleOverlay!.markNeedsBuild();
      return;
    }
    final overlay = Overlay.maybeOf(context);
    if (overlay == null) return;

    _bubbleOverlay = OverlayEntry(
      builder: (_) => IgnorePointer(
        child: CompositedTransformFollower(
          link: _barLink,
          showWhenUnlinked: false,
          targetAnchor: Alignment.bottomCenter,
          followerAnchor: Alignment.topCenter,
          offset: const Offset(0, 6),
          child: Material(
            color: Colors.transparent,
            child: P2PReactionFloatingRow(
              rivalName: widget.room.rivalName,
              rivalReaction: widget.room.rivalActiveReaction,
              myReaction: widget.room.myActiveReaction,
            ),
          ),
        ),
      ),
    );
    overlay.insert(_bubbleOverlay!);
  }

  @override
  void dispose() {
    _reactSub?.cancel();
    _closePicker();
    _bubbleOverlay?.remove();
    _bubbleOverlay = null;
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final room = widget.room;
    return CompositedTransformTarget(
      link: _barLink,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        child: Row(
          children: [
            IconButton(
              icon: const Icon(Icons.close_rounded, color: GarabuTheme.deepEspresso),
              style: IconButton.styleFrom(
                backgroundColor: Colors.white.withValues(alpha: 0.92),
              ),
              onPressed: widget.onClose,
            ),
            const Spacer(),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.95),
                borderRadius: BorderRadius.circular(18),
                border: Border.all(color: GarabuTheme.warmSand, width: 1.5),
              ),
              child: widget.centerLabel != null
                  ? Text(
                      widget.centerLabel!,
                      style: const TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.bold,
                        color: GarabuTheme.deepEspresso,
                      ),
                    )
                  : Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          '${room.rivalName} ',
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: Color(0xFFD81B60),
                          ),
                        ),
                        Text(
                          '${widget.rivalScore}',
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
                          '${widget.myScore}',
                          style: const TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w900,
                            color: GarabuTheme.primaryBrown,
                          ),
                        ),
                        Text(
                          ' ${room.isLocalMode ? room.myName : room.ref.read(appStringsProvider).tr('Tú', 'You')}',
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: GarabuTheme.primaryBrown,
                          ),
                        ),
                      ],
                    ),
            ),
            const Spacer(),
            if (room.isReadyToPlay && !room.isLocalMode) ...[
              P2PReactionTriggerButton(onTap: _toggleReactionPicker),
              const SizedBox(width: 6),
            ],
            P2PPingBadge(
              isConnected: room.isLiveP2P,
              isBot: room.isBotMode,
              isLocal: room.isLocalMode,
              pingMs: room.pingMs,
            ),
          ],
        ),
      ),
    );
  }
}

/// Indicador chiquitito y discreto de ping en vivo (verde <90ms, ámbar <180ms, rojo >=180ms).
class P2PPingBadge extends StatelessWidget {
  final bool isConnected;
  final bool isBot;
  final bool isLocal;
  final int? pingMs;

  const P2PPingBadge({
    super.key,
    required this.isConnected,
    this.isBot = false,
    this.isLocal = false,
    this.pingMs,
  });

  static Color colorForPing(int? ms, {required bool connected, bool isBot = false, bool isLocal = false}) {
    if (!connected) {
      if (isLocal) return const Color(0xFF7B1FA2);
      return isBot ? const Color(0xFFFF8F00) : GarabuTheme.textSecondary;
    }
    if (ms == null) return const Color(0xFF2E7D32);
    if (ms < 90) return const Color(0xFF2E7D32);
    if (ms < 180) return const Color(0xFFEF6C00);
    return const Color(0xFFD32F2F);
  }

  @override
  Widget build(BuildContext context) {
    final c = colorForPing(pingMs, connected: isConnected, isBot: isBot, isLocal: isLocal);
    final label = isConnected
        ? (pingMs != null ? '${pingMs}ms' : '...')
        : (isLocal ? '2P' : (isBot ? 'Bot' : '...'));

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 4),
      decoration: BoxDecoration(
        color: isConnected
            ? c.withValues(alpha: 0.12)
            : Colors.white.withValues(alpha: 0.92),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: isConnected ? c.withValues(alpha: 0.55) : GarabuTheme.warmSand,
          width: 1.1,
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 6,
            height: 6,
            decoration: BoxDecoration(shape: BoxShape.circle, color: c),
          ),
          const SizedBox(width: 4),
          Text(
            label,
            style: TextStyle(
              fontSize: 10,
              fontWeight: FontWeight.w800,
              color: c,
            ),
          ),
        ],
      ),
    );
  }
}

/// Botón discreto con carita garabato para abrir el selector de 5 reacciones.
class P2PReactionTriggerButton extends StatelessWidget {
  final VoidCallback onTap;

  const P2PReactionTriggerButton({super.key, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.white.withValues(alpha: 0.94),
      shape: const CircleBorder(),
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: onTap,
        child: Container(
          width: 34,
          height: 34,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            border: Border.all(color: GarabuTheme.warmSand, width: 1.4),
          ),
          alignment: Alignment.center,
          child: const GarabuReactionFace(type: P2PReactionType.happy, size: 22),
        ),
      ),
    );
  }
}

/// Selector minimalista horizontal con las 5 reacciones estilo garabato.
class P2PReactionPickerPill extends StatelessWidget {
  final void Function(P2PReactionType reaction) onSelect;

  const P2PReactionPickerPill({super.key, required this.onSelect});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
      decoration: BoxDecoration(
        color: const Color(0xFFFDF8EE),
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: GarabuTheme.primaryBrown, width: 1.6),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.14),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final reaction in P2PReactionType.values)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 3),
              child: InkWell(
                borderRadius: BorderRadius.circular(20),
                onTap: () => onSelect(reaction),
                child: Padding(
                  padding: const EdgeInsets.all(3),
                  child: GarabuReactionFace(type: reaction, size: 32),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// Burbujas flotantes minimalistas que muestran la reacción activa del rival o tuya.
class P2PReactionFloatingRow extends StatelessWidget {
  final String rivalName;
  final P2PReactionType? rivalReaction;
  final P2PReactionType? myReaction;

  const P2PReactionFloatingRow({
    super.key,
    required this.rivalName,
    required this.rivalReaction,
    required this.myReaction,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (rivalReaction != null)
          _buildBubble(
            label: rivalName,
            reaction: rivalReaction!,
            borderColor: const Color(0xFFD81B60),
          ),
        if (rivalReaction != null && myReaction != null) const SizedBox(width: 10),
        if (myReaction != null)
          _buildBubble(
            label: 'Tú',
            reaction: myReaction!,
            borderColor: GarabuTheme.primaryBrown,
          ),
      ],
    );
  }

  Widget _buildBubble({
    required String label,
    required P2PReactionType reaction,
    required Color borderColor,
  }) {
    return Container(
      padding: const EdgeInsets.fromLTRB(8, 5, 11, 5),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.96),
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: borderColor, width: 1.7),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.12),
            blurRadius: 8,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          GarabuReactionFace(type: reaction, size: 30),
          const SizedBox(width: 6),
          Text(
            label,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w800,
              color: borderColor,
            ),
          ),
        ],
      ),
    );
  }
}

/// Overlay limpio de espera P2P con acceso inmediato a práctica vs Bot.
class P2PWaitingOverlay extends StatelessWidget {
  final P2PRoomController room;

  const P2PWaitingOverlay({super.key, required this.room});

  @override
  Widget build(BuildContext context) {
    final isErr = room.state == P2PConnectionState.error ||
        room.state == P2PConnectionState.disconnected;

    return Positioned.fill(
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
                if (isErr)
                  const Icon(Icons.wifi_off_rounded, size: 34, color: Color(0xFFE53935))
                else
                  const SizedBox(
                    width: 30,
                    height: 30,
                    child: CircularProgressIndicator(
                      strokeWidth: 3,
                      color: GarabuTheme.primaryBrown,
                    ),
                  ),
                const SizedBox(height: 12),
                Text(
                  room.statusHeadline(),
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.bold,
                    color: GarabuTheme.deepEspresso,
                  ),
                ),
                if (room.errorMessage != null) ...[
                  const SizedBox(height: 6),
                  Text(
                    room.errorMessage!,
                    textAlign: TextAlign.center,
                    style: const TextStyle(fontSize: 12, color: GarabuTheme.textSecondary),
                  ),
                ],
                const SizedBox(height: 16),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  alignment: WrapAlignment.center,
                  children: [
                    if (room.isParkDuel)
                      ElevatedButton(
                        onPressed: () => Navigator.of(context).pop(),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: GarabuTheme.primaryBrown,
                          foregroundColor: Colors.white,
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                        ),
                        child: Text(
                          room.ref.read(appStringsProvider).tr('Volver al parquecito', 'Back to park'),
                        ),
                      )
                    else ...[
                      ElevatedButton.icon(
                        onPressed: room.startBotPractice,
                        icon: const Icon(Icons.smart_toy_rounded, size: 16),
                        label: Text(
                          room.ref.read(appStringsProvider).tr('Jugar con Bot', 'Play vs Bot'),
                        ),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: GarabuTheme.primaryBrown,
                          foregroundColor: Colors.white,
                          elevation: 0,
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                        ),
                      ),
                      if (p2pSupportsLocalTwoPlayer(room.gameKey))
                        OutlinedButton.icon(
                          onPressed: room.startLocalTwoPlayer,
                          icon: const Icon(Icons.people_alt_rounded, size: 16),
                          label: Text(
                            room.ref.read(appStringsProvider).tr('En Local (2P)', 'Local (2P)'),
                          ),
                          style: OutlinedButton.styleFrom(
                            foregroundColor: const Color(0xFF7B1FA2),
                            side: const BorderSide(color: Color(0xFF7B1FA2)),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                          ),
                        ),
                      if ((isErr || room.state == P2PConnectionState.waitingForPartner) &&
                          (!room.couple.isSoloMode || room.couple.hasActiveGuestVisit()))
                        OutlinedButton.icon(
                          onPressed: room.connect,
                          icon: const Icon(Icons.refresh_rounded, size: 16),
                          label: Text(
                            room.ref.read(appStringsProvider).tr('Reintentar', 'Retry'),
                          ),
                          style: OutlinedButton.styleFrom(
                            foregroundColor: GarabuTheme.primaryBrown,
                            side: const BorderSide(color: GarabuTheme.primaryBrown),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                          ),
                        ),
                      OutlinedButton(
                        onPressed: () => Navigator.of(context).pop(),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: GarabuTheme.deepEspresso,
                          side: const BorderSide(color: GarabuTheme.warmSand),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                        ),
                        child: Text(
                          room.ref.read(appStringsProvider).tr('Volver', 'Back'),
                        ),
                      ),
                    ],
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Overlay minimalista de fin de partida (sin revancha; regresa directo al parquecito si viene del parque).
class P2PResultOverlay extends StatefulWidget {
  final String title;
  final String scoreLine;
  final bool iWon;
  final bool isDraw;
  final VoidCallback? onRematch;
  final VoidCallback onExit;

  const P2PResultOverlay({
    super.key,
    required this.title,
    required this.scoreLine,
    required this.iWon,
    this.isDraw = false,
    this.onRematch,
    required this.onExit,
  });

  @override
  State<P2PResultOverlay> createState() => _P2PResultOverlayState();
}

class _P2PResultOverlayState extends State<P2PResultOverlay> {
  Timer? _autoReturnTimer;
  bool _exited = false;

  bool get _fromPark => ParkDuelBridge.isInParkDuel;

  @override
  void initState() {
    super.initState();
    if (_fromPark) {
      _autoReturnTimer = Timer(const Duration(milliseconds: 3000), _triggerExit);
    }
  }

  void _triggerExit() {
    if (_exited || !mounted) return;
    _exited = true;
    _autoReturnTimer?.cancel();
    widget.onExit();
  }

  @override
  void dispose() {
    _autoReturnTimer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Positioned.fill(
      child: Container(
        color: Colors.black.withValues(alpha: 0.34),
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
                  widget.isDraw
                      ? Icons.handshake_rounded
                      : (widget.iWon ? Icons.emoji_events_rounded : Icons.favorite_rounded),
                  size: 40,
                  color: widget.isDraw
                      ? GarabuTheme.primaryBrown
                      : (widget.iWon ? const Color(0xFFFFA000) : const Color(0xFFE91E63)),
                ),
                const SizedBox(height: 8),
                Text(
                  widget.title,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.bold,
                    color: GarabuTheme.deepEspresso,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  widget.scoreLine,
                  style: const TextStyle(
                    fontSize: 24,
                    fontWeight: FontWeight.w900,
                    color: GarabuTheme.primaryBrown,
                  ),
                ),
                if (_fromPark) ...[
                  const SizedBox(height: 6),
                  const Text(
                    'Volviendo al parquecito...',
                    style: TextStyle(
                      fontSize: 12,
                      color: GarabuTheme.textSecondary,
                    ),
                  ),
                ],
                const SizedBox(height: 16),
                ElevatedButton(
                  onPressed: _triggerExit,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: GarabuTheme.primaryBrown,
                    foregroundColor: Colors.white,
                    elevation: 0,
                    padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 11),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                  ),
                  child: Text(
                    _fromPark ? 'Volver al parquecito' : 'Volver',
                    style: const TextStyle(fontWeight: FontWeight.bold),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
