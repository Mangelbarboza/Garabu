import 'dart:async';
import 'dart:convert';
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
}

/// Convierte una URL HTTP/HTTPS del servidor del parque en su equivalente WS/WSS.
Uri parkWebSocketUriFromHttp(String httpBaseUrl) {
  final parsed = Uri.parse(httpBaseUrl.trim());
  final wsScheme = parsed.scheme == 'https' ? 'wss' : 'ws';
  return parsed.replace(scheme: wsScheme, path: parsed.path.isEmpty ? '/' : parsed.path);
}

/// Cliente WebSocket ligero con secuencia amigable de "despertar servidor" (Render Free).
class ParkSocketService {
  final String serverHttpUrl;
  final void Function(ParkConnectionState state, {int? wakeupSecondsLeft, String? errorHint})
      onStateChanged;
  final void Function(Map<String, dynamic> msg) onMessage;

  WebSocketChannel? _channel;
  StreamSubscription? _sub;
  Timer? _pingTimer;
  Timer? _wakeupCountdownTimer;
  Timer? _healthRetryTimer;
  bool _disposed = false;
  bool _isAttemptingConnect = false;
  int _wakeupSecondsLeft = 45;
  int _healthAttempts = 0;

  Map<String, dynamic>? _joinPayload;

  ParkSocketService({
    this.serverHttpUrl = kDefaultParkServerHttpUrl,
    required this.onStateChanged,
    required this.onMessage,
  });

  Future<void> connect(Map<String, dynamic> joinPayload) async {
    if (_disposed) return;
    _joinPayload = joinPayload;
    _cancelTimers();
    await _closeChannel();

    _isAttemptingConnect = true;
    _wakeupSecondsLeft = 45;
    _healthAttempts = 0;

    // 1. Comprobación rápida /health: si ya está despierto entra en <1s sin temporizador largo
    onStateChanged(ParkConnectionState.connecting);
    final awakeFast = await _pingHealth(timeout: const Duration(seconds: 4));
    if (_disposed) return;

    if (awakeFast) {
      await _openWebSocket();
      return;
    }

    // 2. El servidor gratuito probablemente está despertando: iniciamos temporizador amigable
    onStateChanged(ParkConnectionState.wakingServer, wakeupSecondsLeft: _wakeupSecondsLeft);

    _wakeupCountdownTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (_disposed) return;
      if (_wakeupSecondsLeft > 0) {
        _wakeupSecondsLeft -= 1;
      }
      onStateChanged(ParkConnectionState.wakingServer, wakeupSecondsLeft: _wakeupSecondsLeft);
    });

    _scheduleNextHealthCheck();
  }

  void _scheduleNextHealthCheck() {
    if (_disposed) return;
    _healthRetryTimer?.cancel();
    _healthRetryTimer = Timer(const Duration(seconds: 3), () async {
      if (_disposed) return;
      _healthAttempts += 1;
      final awake = await _pingHealth(timeout: const Duration(seconds: 6));
      if (_disposed) return;

      if (awake) {
        _wakeupCountdownTimer?.cancel();
        _healthRetryTimer?.cancel();
        await _openWebSocket();
        return;
      }

      // Tras ~75s sin respuesta (sin internet o servidor apagado), ofrecer reintento / vista previa
      if (_healthAttempts >= 18) {
        _wakeupCountdownTimer?.cancel();
        _isAttemptingConnect = false;
        onStateChanged(
          ParkConnectionState.offline,
          errorHint: 'No pudimos abrir el parquecito en este momento.',
        );
        return;
      }

      _scheduleNextHealthCheck();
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

  Future<void> _openWebSocket() async {
    if (_disposed) return;
    onStateChanged(ParkConnectionState.connecting);
    try {
      final wsUri = parkWebSocketUriFromHttp(serverHttpUrl);
      final channel = WebSocketChannel.connect(wsUri);
      await channel.ready.timeout(const Duration(seconds: 10));
      if (_disposed) {
        await channel.sink.close();
        return;
      }

      _channel = channel;
      _sub = channel.stream.listen(
        (raw) {
          if (_disposed) return;
          try {
            final parsed = jsonDecode(raw.toString());
            if (parsed is Map<String, dynamic>) {
              if (parsed['t'] == 'welcome') {
                _isAttemptingConnect = false;
                onStateChanged(ParkConnectionState.connected);
              }
              onMessage(parsed);
            }
          } catch (_) {}
        },
        onError: (_) => _handleSocketClosed(),
        onDone: () => _handleSocketClosed(),
      );

      // Enviar registro de entrada al parque
      if (_joinPayload != null) {
        send(_joinPayload!);
      }

      // Mantener la conexión viva cada 25s
      _pingTimer?.cancel();
      _pingTimer = Timer.periodic(const Duration(seconds: 25), (_) {
        send({'t': 'ping', 'ts': DateTime.now().millisecondsSinceEpoch});
      });
    } catch (_) {
      _handleSocketClosed();
    }
  }

  void _handleSocketClosed() {
    if (_disposed) return;
    _pingTimer?.cancel();
    if (!_isAttemptingConnect) {
      onStateChanged(
        ParkConnectionState.offline,
        errorHint: 'Se perdió la conexión con el parquecito.',
      );
    } else {
      _isAttemptingConnect = false;
      onStateChanged(
        ParkConnectionState.offline,
        errorHint: 'El parquecito tardó en responder. Intenta de nuevo.',
      );
    }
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

  void sendChat(String text) {
    final clean = text.trim();
    if (clean.isEmpty) return;
    send({'t': 'chat', 'text': clean});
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
    _cancelTimers();
    await _closeChannel();
  }
}
