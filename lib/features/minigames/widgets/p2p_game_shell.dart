import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/services/audio_service.dart';
import '../../../core/services/p2p_game_service.dart';
import '../../../core/theme/garabu_theme.dart';
import '../../auth/data/auth_repository.dart';
import '../../lobby/data/lobby_repository.dart';
import '../../lobby/domain/couple_model.dart';
import '../../park/data/park_duel_session.dart';
import '../../pet/data/pet_repository.dart';
import '../../pet/domain/pet_model.dart';

/// Mapea gameKey -> título bonito para invitaciones y cabecera P2P.
String p2pGameDisplayTitle(String gameKey) {
  switch (gameKey) {
    case 'garabu_hockey':
      return 'Garabu Hockey';
    case 'p2p_uno_frutal':
      return 'UNO Frutal';
    case 'p2p_conecta4':
      return 'Conecta 4';
    case 'p2p_batalla_naval':
      return 'Batalla Naval';
    case 'p2p_othello':
      return 'Othello Frutal';
    case 'p2p_memorama_duelo':
      return 'Memorama Duelo';
    case 'p2p_pong':
      return 'Ping-Pong Garabu';
    case 'p2p_penales':
      return 'Penales Garabu';
    case 'p2p_tiro_blanco':
      return 'Tiro al Blanco';
    case 'p2p_duelo_reflejos':
      return 'Duelo de Reflejos';
    case 'p2p_futbol_chapas':
      return 'Fútbol Chapas';
    default:
      return 'Juego P2P';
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

  P2PGameSession? _session;
  final ParkDuelSession? _parkDuel;
  StreamSubscription<Map<String, dynamic>>? _parkDuelMsgSub;
  StreamSubscription<void>? _parkDuelEndSub;
  P2PConnectionState state = P2PConnectionState.idle;
  String? errorMessage;
  int? pingMs;
  bool isBotMode = false;
  bool _rewardClaimed = false;
  bool _disposed = false;

  P2PRoomController({
    required this.ref,
    required this.couple,
    required this.pet,
    required this.gameKey,
    required this.onChanged,
    required this.onMessage,
    required this.onLiveConnected,
    required this.onStartBot,
  }) : _parkDuel = ParkDuelBridge.consumeForGame(gameKey);

  bool get isParkDuel => _parkDuel != null;

  String get myUid =>
      ref.read(currentUserProvider)?.id ??
      ref.read(authRepositoryProvider).currentUser?.id ??
      couple.user1Id;
  bool get amUser1 => myUid == couple.user1Id;
  String get myName => isParkDuel
      ? _parkDuel!.myPetName
      : (amUser1
          ? couple.user1Name
          : (couple.isGuestVisitor(myUid)
              ? (couple.guestVisitUserName ?? 'Visita')
              : (couple.user2Name ?? 'Tú')));
  String get partnerName => isParkDuel
      ? _parkDuel!.opponentName
      : (amUser1
          ? (couple.isSoloMode
              ? (couple.hasActiveGuestVisit() ? (couple.guestVisitUserName ?? 'Visita') : 'Bot')
              : (couple.user2Name ?? 'Pareja'))
          : couple.user1Name);
  String get rivalName => isBotMode ? 'Bot' : partnerName;

  bool get isHost => isParkDuel
      ? _parkDuel!.isHost
      : (isBotMode || (_session?.isHost ?? true));
  bool get isLiveP2P => !isBotMode && state == P2PConnectionState.connected;
  bool get isReadyToPlay => isLiveP2P || isBotMode;

  Future<void> connect() async {
    if (_disposed) return;

    // Si venimos de un Reto en el Parquecito, usamos el canal WebSocket en vivo (0 Firebase, <50ms)
    if (_parkDuel != null) {
      await _parkDuelMsgSub?.cancel();
      await _parkDuelEndSub?.cancel();
      _parkDuelMsgSub = _parkDuel!.incomingMessages.listen((msg) {
        if (!_disposed) onMessage(msg);
      });
      _parkDuelEndSub = _parkDuel!.onEnded.listen((_) {
        if (_disposed) return;
        state = P2PConnectionState.disconnected;
        onChanged();
      });
      isBotMode = false;
      _rewardClaimed = false;
      state = P2PConnectionState.connected;
      ref.read(audioServiceProvider).playWin();
      onLiveConnected();
      onChanged();
      return;
    }

    // En Modo Solitario sin visita de 24h activa, iniciar directamente contra el Bot
    if (couple.isSoloMode && !couple.hasActiveGuestVisit()) {
      startBotPractice();
      return;
    }
    await _session?.dispose();
    _session = P2PGameSession(
      lobbyRepo: ref.read(lobbyRepositoryProvider),
      coupleId: couple.id,
      gameKey: gameKey,
      myUserId: myUid,
      myName: myName,
      onStateChanged: (next, {errorMessage}) {
        if (_disposed) return;
        state = next;
        this.errorMessage = errorMessage;
        if (next == P2PConnectionState.connected) {
          isBotMode = false;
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
        if (_disposed) return;
        onMessage(m);
      },
    );
    await _session!.connect();
  }

  void startBotPractice() {
    ref.read(audioServiceProvider).playTap();
    isBotMode = true;
    _rewardClaimed = false;
    onStartBot();
    onChanged();
  }

  void send(Map<String, dynamic> payload) {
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
    if (_rewardClaimed) return;
    _rewardClaimed = true;

    final coins = iWon ? 30 : (isDraw ? 18 : 12);
    await ref.read(petRepositoryProvider).applyMinigameOutcome(
          petId: pet.id,
          coinsDelta: coins,
          expDelta: 40,
        );

    if (_parkDuel != null) {
      await _parkDuel!.recordResult(iWon: iWon, isDraw: isDraw);
    } else if (isLiveP2P && iWon) {
      final currentWins = couple.gameRecords['${gameKey}_$myUid'] ?? 0;
      await ref.read(lobbyRepositoryProvider).recordGameScore(
            coupleId: couple.id,
            gameKey: gameKey,
            userId: myUid,
            score: currentWins + 1,
          );
    }
  }

  String statusHeadline() {
    switch (state) {
      case P2PConnectionState.gatheringOffer:
        return 'Preparando sala P2P...';
      case P2PConnectionState.waitingForPartner:
        return 'Esperando a $partnerName...';
      case P2PConnectionState.connecting:
        return 'Conectando con $partnerName...';
      case P2PConnectionState.disconnected:
        return '$partnerName salió de la sala';
      case P2PConnectionState.error:
        return 'Sin conexión P2P';
      default:
        return p2pGameDisplayTitle(gameKey);
    }
  }

  void dispose() {
    _disposed = true;
    _parkDuelMsgSub?.cancel();
    _parkDuelEndSub?.cancel();
    _parkDuel?.leave();
    _session?.dispose();
  }
}

/// Barra superior minimalista común para todos los juegos P2P en vivo.
class P2PTopBar extends StatelessWidget {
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
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      child: Row(
        children: [
          IconButton(
            icon: const Icon(Icons.close_rounded, color: GarabuTheme.deepEspresso),
            style: IconButton.styleFrom(
              backgroundColor: Colors.white.withValues(alpha: 0.92),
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
            child: centerLabel != null
                ? Text(
                    centerLabel!,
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
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
            decoration: BoxDecoration(
              color: room.isLiveP2P
                  ? const Color(0xFFE8F5E9)
                  : Colors.white.withValues(alpha: 0.92),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                color: room.isLiveP2P ? const Color(0xFF43A047) : GarabuTheme.warmSand,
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
                    color: room.isLiveP2P
                        ? const Color(0xFF2E7D32)
                        : (room.isBotMode ? const Color(0xFFFF8F00) : GarabuTheme.warmSand),
                  ),
                ),
                const SizedBox(width: 5),
                Text(
                  room.isLiveP2P
                      ? 'P2P${room.pingMs != null ? ' ${room.pingMs}ms' : ''}'
                      : (room.isBotMode ? 'Bot' : 'P2P'),
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.bold,
                    color: room.isLiveP2P ? const Color(0xFF2E7D32) : GarabuTheme.deepEspresso,
                  ),
                ),
              ],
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
                const SizedBox(height: 6),
                Text(
                  room.errorMessage ?? 'P2P directo · 0 Firebase en partida',
                  textAlign: TextAlign.center,
                  style: const TextStyle(fontSize: 11.5, color: GarabuTheme.textSecondary),
                ),
                const SizedBox(height: 16),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  alignment: WrapAlignment.center,
                  children: [
                    if (isErr || room.state == P2PConnectionState.waitingForPartner)
                      OutlinedButton.icon(
                        onPressed: room.connect,
                        icon: const Icon(Icons.refresh_rounded, size: 16),
                        label: const Text('Reintentar'),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: GarabuTheme.primaryBrown,
                          side: const BorderSide(color: GarabuTheme.primaryBrown),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                        ),
                      ),
                    ElevatedButton(
                      onPressed: room.startBotPractice,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: GarabuTheme.primaryBrown,
                        foregroundColor: Colors.white,
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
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
    );
  }
}

/// Overlay minimalista de fin de partida con revancha P2P (0 Firebase).
class P2PResultOverlay extends StatelessWidget {
  final String title;
  final String scoreLine;
  final bool iWon;
  final bool isDraw;
  final VoidCallback onRematch;
  final VoidCallback onExit;

  const P2PResultOverlay({
    super.key,
    required this.title,
    required this.scoreLine,
    required this.iWon,
    this.isDraw = false,
    required this.onRematch,
    required this.onExit,
  });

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
                  isDraw
                      ? Icons.handshake_rounded
                      : (iWon ? Icons.emoji_events_rounded : Icons.favorite_rounded),
                  size: 40,
                  color: isDraw
                      ? GarabuTheme.primaryBrown
                      : (iWon ? const Color(0xFFFFA000) : const Color(0xFFE91E63)),
                ),
                const SizedBox(height: 8),
                Text(
                  title,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.bold,
                    color: GarabuTheme.deepEspresso,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  scoreLine,
                  style: const TextStyle(
                    fontSize: 24,
                    fontWeight: FontWeight.w900,
                    color: GarabuTheme.primaryBrown,
                  ),
                ),
                const SizedBox(height: 16),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    TextButton(
                      onPressed: onExit,
                      child: const Text(
                        'Salir',
                        style: TextStyle(color: GarabuTheme.textSecondary),
                      ),
                    ),
                    const SizedBox(width: 8),
                    ElevatedButton.icon(
                      onPressed: onRematch,
                      icon: const Icon(Icons.replay_rounded, size: 18),
                      label: const Text('Revancha'),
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
    );
  }
}
