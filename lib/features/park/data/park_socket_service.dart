import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:http/http.dart' as http;
import 'package:web_socket_channel/web_socket_channel.dart';

/// URL pública del servidor WebSocket del Parquecito Comunal en Render.
/// Se puede sobreescribir con `--dart-define=PARK_SERVER_URL=https://...`
const String kDefaultParkServerHttpUrl = String.fromEnvironment(
  'PARK_SERVER_URL',
  defaultValue: 'https://garabu-park.onrender.com',
);

enum ParkConnectionState {
  wakingServer,
  connecting,
  connected,
  offline,
  afkDisconnected,
}

/// Convierte una URL HTTP/HTTPS del servidor del parque en su equivalente WS/WSS.
Uri parkWebSocketUriFromHttp(String httpBaseUrl) {
  final parsed = Uri.parse(httpBaseUrl.trim());
  final wsScheme = parsed.scheme == 'https' ? 'wss' : 'ws';
  return parsed.replace(scheme: wsScheme, path: parsed.path.isEmpty ? '/' : parsed.path);
}

/// Cliente WebSocket ligero con secuencia amigable de "despertar servidor" (Render Free)
/// y respaldo directo por `wss://` en Web para evitar bloqueos CORS de navegadores.
class ParkSocketService {
  final String serverHttpUrl;
  final void Function(ParkConnectionState state, {int? wakeupSecondsLeft, String? errorHint})
      onStateChanged;
  final void Function(Map<String, dynamic> msg) onMessage;
  final void Function(int pingMs)? onPingUpdated;

  WebSocketChannel? _channel;
  StreamSubscription? _sub;
  Timer? _pingTimer;
  Timer? _wakeupCountdownTimer;
  Timer? _healthRetryTimer;
  bool _disposed = false;
  bool _isConnected = false;
  int _wakeupSecondsLeft = 45;
  int _retryAttempts = 0;

  Map<String, dynamic>? _joinPayload;

  ParkSocketService({
    this.serverHttpUrl = kDefaultParkServerHttpUrl,
    required this.onStateChanged,
    required this.onMessage,
    this.onPingUpdated,
  });

  Future<void> connect(Map<String, dynamic> joinPayload) async {
    if (_disposed) return;
    _joinPayload = joinPayload;
    _cancelTimers();
    await _closeChannel();

    _isConnected = false;
    _wakeupSecondsLeft = 45;
    _retryAttempts = 0;

    // 1. Comprobación rápida: si el servidor ya está despierto entra en <1s.
    // En Web intentamos primero WebSocket directo (no sufre bloqueos CORS de navegadores)
    // y en paralelo /health para despertar Render si estaba dormido.
    onStateChanged(ParkConnectionState.connecting);

    if (kIsWeb) {
      unawaited(_pingHealth(timeout: const Duration(seconds: 4)));
      final connectedFast = await _tryOpenWebSocket(timeout: const Duration(seconds: 5));
      if (_disposed || connectedFast) return;
    } else {
      final awakeFast = await _pingHealth(timeout: const Duration(seconds: 4));
      if (_disposed) return;
      if (awakeFast) {
        final ok = await _tryOpenWebSocket(timeout: const Duration(seconds: 8));
        if (_disposed || ok) return;
      }
    }

    // 2. El servidor gratuito probablemente está despertando: iniciamos temporizador amigable
    onStateChanged(ParkConnectionState.wakingServer, wakeupSecondsLeft: _wakeupSecondsLeft);

    _wakeupCountdownTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (_disposed || _isConnected) return;
      if (_wakeupSecondsLeft > 0) {
        _wakeupSecondsLeft -= 1;
      }
      onStateChanged(ParkConnectionState.wakingServer, wakeupSecondsLeft: _wakeupSecondsLeft);
    });

    _scheduleNextWakeupAttempt();
  }

  void _scheduleNextWakeupAttempt() {
    if (_disposed || _isConnected) return;
    _healthRetryTimer?.cancel();
    _healthRetryTimer = Timer(const Duration(seconds: 3), () async {
      if (_disposed || _isConnected) return;
      _retryAttempts += 1;

      final awake = await _pingHealth(timeout: const Duration(seconds: 5));
      if (_disposed || _isConnected) return;

      // En Web también intentamos conectar WS directo cada 2 intentos por si algún escudo bloquea fetch()
      if (awake || (kIsWeb && _retryAttempts.isEven)) {
        final connected = await _tryOpenWebSocket(timeout: const Duration(seconds: 7));
        if (_disposed || connected) return;
      }

      if (_retryAttempts >= 18) {
        _wakeupCountdownTimer?.cancel();
        onStateChanged(
          ParkConnectionState.offline,
          errorHint: 'No pudimos abrir el parquecito en este momento.',
        );
        return;
      }

      _scheduleNextWakeupAttempt();
    });
  }

  Future<bool> _pingHealth({required Duration timeout}) async {
    try {
      final base = Uri.parse(serverHttpUrl.trim());
      final healthUri = base.replace(path: '/health');
      final res = await http.get(healthUri).timeout(timeout);
      return res.statusCode >= 200 && res.statusCode < 300;
    } catch (_) {
      return false;
    }
  }

  Future<bool> _tryOpenWebSocket({required Duration timeout}) async {
    if (_disposed) return false;
    await _closeChannel();

    final welcomeCompleter = Completer<bool>();

    try {
      final wsUri = parkWebSocketUriFromHttp(serverHttpUrl);
      final channel = WebSocketChannel.connect(wsUri);
      await channel.ready.timeout(timeout);
      if (_disposed) {
        await channel.sink.close();
        return false;
      }

      _channel = channel;
      _sub = channel.stream.listen(
        (raw) {
          if (_disposed) return;
          try {
            final parsed = jsonDecode(raw.toString());
            if (parsed is Map<String, dynamic>) {
              if (parsed['t'] == 'afk_disconnect') {
                _isConnected = false;
                _cancelTimers();
                onStateChanged(ParkConnectionState.afkDisconnected);
                unawaited(_closeChannel());
                return;
              }
              if (parsed['t'] == 'pong') {
                final ts = (parsed['ts'] as num?)?.toInt();
                if (ts != null) {
                  final rtt = (DateTime.now().millisecondsSinceEpoch - ts).clamp(1, 999);
                  onPingUpdated?.call(rtt);
                }
                return;
              }
              if (parsed['t'] == 'welcome') {
                _isConnected = true;
                _wakeupCountdownTimer?.cancel();
                _healthRetryTimer?.cancel();
                onStateChanged(ParkConnectionState.connected);
                if (!welcomeCompleter.isCompleted) {
                  welcomeCompleter.complete(true);
                }
              }
              onMessage(parsed);
            }
          } catch (_) {}
        },
        onError: (_) {
          if (!welcomeCompleter.isCompleted) {
            welcomeCompleter.complete(false);
          } else {
            _handleLiveSocketClosed();
          }
        },
        onDone: () {
          if (!welcomeCompleter.isCompleted) {
            welcomeCompleter.complete(false);
          } else {
            _handleLiveSocketClosed();
          }
        },
      );

      if (_joinPayload != null) {
        send(_joinPayload!);
      }

      final gotWelcome = await welcomeCompleter.future.timeout(
        const Duration(seconds: 6),
        onTimeout: () => false,
      );

      if (!gotWelcome || _disposed) {
        await _closeChannel();
        return false;
      }

      _pingTimer?.cancel();
      send({'t': 'ping', 'ts': DateTime.now().millisecondsSinceEpoch});
      _pingTimer = Timer.periodic(const Duration(seconds: 6), (_) {
        send({'t': 'ping', 'ts': DateTime.now().millisecondsSinceEpoch});
      });

      return true;
    } catch (_) {
      await _closeChannel();
      return false;
    }
  }

  void _handleLiveSocketClosed() {
    if (_disposed || !_isConnected) return;
    _isConnected = false;
    _pingTimer?.cancel();
    onStateChanged(
      ParkConnectionState.offline,
      errorHint: 'Se perdió la conexión con el parquecito.',
    );
  }

  void send(Map<String, dynamic> payload) {
    if (_disposed || _channel == null) return;
    try {
      _channel!.sink.add(jsonEncode(payload));
    } catch (_) {}
  }

  void sendMove(double x, double y) {
    send({'t': 'move', 'x': x, 'y': y});
  }

  void sendChat(String text, {int? bubbleColor}) {
    final clean = text.trim();
    if (clean.isEmpty) return;
    send({
      't': 'chat',
      'text': clean,
      if (bubbleColor != null) 'bubbleColor': bubbleColor,
    });
  }

  void sendDuelInvite({required String targetPetId, required String gameKey}) {
    send({
      't': 'duel_invite',
      'targetPetId': targetPetId,
      'gameKey': gameKey,
    });
  }

  void sendDuelCancel(String inviteId) {
    send({'t': 'duel_cancel', 'inviteId': inviteId});
  }

  void sendDuelResponse({required String inviteId, required bool accept}) {
    send({
      't': 'duel_response',
      'inviteId': inviteId,
      'accept': accept,
    });
  }

  void sendDuelMessage(String duelId, Map<String, dynamic> payload) {
    send({
      't': 'duel_msg',
      'duelId': duelId,
      'payload': payload,
    });
  }

  void sendDuelLeave(String duelId) {
    send({'t': 'duel_leave', 'duelId': duelId});
  }

  void sendLobby2v2Create({required String gameKey, String? targetPetId}) {
    send({
      't': 'lobby2v2_create',
      'gameKey': gameKey,
      if (targetPetId != null && targetPetId.isNotEmpty) 'targetPetId': targetPetId,
    });
  }

  void sendLobby2v2Invite({
    required String lobbyId,
    required String targetPetId,
    required int slotIndex,
  }) {
    send({
      't': 'lobby2v2_invite',
      'lobbyId': lobbyId,
      'targetPetId': targetPetId,
      'slotIndex': slotIndex,
    });
  }

  void sendLobby2v2CancelInvite({
    required String lobbyId,
    required String inviteId,
  }) {
    send({
      't': 'lobby2v2_cancel_invite',
      'lobbyId': lobbyId,
      'inviteId': inviteId,
    });
  }

  void sendLobby2v2Respond({
    required String lobbyId,
    required String inviteId,
    required bool accept,
  }) {
    send({
      't': 'lobby2v2_respond',
      'lobbyId': lobbyId,
      'inviteId': inviteId,
      'accept': accept,
    });
  }

  void sendLobby2v2Start(String lobbyId) {
    send({'t': 'lobby2v2_start', 'lobbyId': lobbyId});
  }

  void sendLobby2v2Leave() {
    send({'t': 'lobby2v2_leave'});
  }

  void sendFriendsStatus(List<String> petIds) {
    if (petIds.isEmpty) return;
    send({'t': 'friends_status', 'petIds': petIds});
  }

  void _cancelTimers() {
    _pingTimer?.cancel();
    _wakeupCountdownTimer?.cancel();
    _healthRetryTimer?.cancel();
  }

  Future<void> _closeChannel() async {
    await _sub?.cancel();
    _sub = null;
    try {
      await _channel?.sink.close();
    } catch (_) {}
    _channel = null;
  }

  Future<void> dispose() async {
    _disposed = true;
    _isConnected = false;
    _cancelTimers();
    await _closeChannel();
  }
}
