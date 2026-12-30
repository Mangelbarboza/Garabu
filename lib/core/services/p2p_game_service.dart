import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:web_socket_channel/web_socket_channel.dart';
import '../../features/lobby/data/lobby_repository.dart';
import '../../features/park/data/park_socket_service.dart';

enum P2PConnectionState {
  idle,
  gatheringOffer,
  waitingForPartner,
  connecting,
  connected,
  disconnected,
  error,
}

/// Sesión multijugador en vivo entre ambos teléfonos/navegadores de la pareja.
///
/// Usa el servidor WebSocket propio de Garabu en Render (`couple_join` / `couple_msg`)
/// para conectar instantáneamente detrás de cualquier Wi-Fi, 4G/5G o NAT estricto
/// sin depender de TURN públicos externos.
///
/// En Firestore solo escribe 1 aviso ligero (`activeP2PGame`) mientras el anfitrión
/// espera para que su pareja vea el botón "Unirse" en el Dashboard y Centro de Juegos,
/// y **0 lecturas / 0 escrituras en Firebase** durante toda la partida en vivo.
class P2PGameSession {
  final LobbyRepository lobbyRepo;
  final String coupleId;
  final String gameKey;
  final String myUserId;
  final String myName;
  final bool reliable;

  final void Function(P2PConnectionState state, {String? errorMessage}) onStateChanged;
  final void Function(Map<String, dynamic> message) onMessage;
  final void Function(int pingMs)? onPingUpdated;

  WebSocketChannel? _channel;
  StreamSubscription? _wsSub;
  Timer? _pingTimer;
  Timer? _retryTimer;

  bool isHost = false;
  String? _sessionId;
  bool _disposed = false;
  int _connectAttempts = 0;
  P2PConnectionState _state = P2PConnectionState.idle;

  P2PConnectionState get state => _state;
  bool get isConnected => _state == P2PConnectionState.connected && _channel != null;

  P2PGameSession({
    required this.lobbyRepo,
    required this.coupleId,
    required this.gameKey,
    required this.myUserId,
    required this.myName,
    this.reliable = true,
    required this.onStateChanged,
    required this.onMessage,
    this.onPingUpdated,
  });

  String get _roomKey => '${coupleId}_$gameKey';

  void _setState(P2PConnectionState next, {String? errorMessage}) {
    if (_disposed) return;
    if (_state == next && errorMessage == null) return;
    _state = next;
    onStateChanged(next, errorMessage: errorMessage);
  }

  /// Determina automáticamente si existe una invitación fresca de tu pareja para unirse
  /// como invitado, tolerando pequeñas diferencias de reloj entre teléfonos.
  static bool canJoinExistingOffer({
    required Map<String, dynamic>? activeP2P,
    required String gameKey,
    required String myUserId,
    DateTime? now,
  }) {
    if (activeP2P == null) return false;
    if (activeP2P['gameKey'] != gameKey) return false;
    if (activeP2P['status'] != 'waiting_peer') return false;
    if (activeP2P['hostId'] == myUserId) return false;
    final offerSdp = activeP2P['offerSdp'] as String?;
    if (offerSdp == null || offerSdp.isEmpty) return false;

    final updatedAtRaw = activeP2P['updatedAt'] as String?;
    final updatedAt = updatedAtRaw != null ? DateTime.tryParse(updatedAtRaw) : null;
    if (updatedAt == null) return false;
    final refNow = now ?? DateTime.now();
    final diffSeconds = updatedAt.isUtc
        ? refNow.toUtc().difference(updatedAt).inSeconds.abs()
        : refNow.difference(updatedAt).inSeconds.abs();
    return diffSeconds <= 180;
  }

  /// Verifica si tu pareja está esperando en CUALQUIER juego P2P ahora mismo y devuelve
  /// el `gameKey` correspondiente (o `null` si no hay invitación fresca).
  static String? findPartnerWaitingGameKey({
    required Map<String, dynamic>? activeP2P,
    required String myUserId,
    DateTime? now,
  }) {
    if (activeP2P == null) return null;
    final gk = activeP2P['gameKey'] as String?;
    if (gk == null || gk.isEmpty) return null;
    if (!canJoinExistingOffer(
      activeP2P: activeP2P,
      gameKey: gk,
      myUserId: myUserId,
      now: now,
    )) {
      return null;
    }
    return gk;
  }

  /// Verifica que la respuesta SDP recibida pertenece realmente a la sesión activa del Host
  /// y no es un residuo viejo de una partida anterior.
  static bool canApplyAnswerForSession({
    required Map<String, dynamic>? activeP2P,
    required String? sessionId,
  }) {
    if (activeP2P == null || sessionId == null || sessionId.isEmpty) return false;
    if (activeP2P['sessionId'] != sessionId) return false;
    if (activeP2P['status'] != 'connected_handshake') return false;
    final answerSessionId = activeP2P['answerSessionId'] as String?;
    if (answerSessionId != null && answerSessionId != sessionId) return false;
    final answerSdp = activeP2P['answerSdp'] as String?;
    return answerSdp != null && answerSdp.isNotEmpty;
  }

  /// Desempate determinístico cuando ambos entran al mismo tiempo y crean ofertas simultáneas.
  /// Devuelve `true` si el usuario actual debe ceder el rol de Host y unirse como Invitado.
  static bool shouldYieldHostToPartner({
    required String myUserId,
    required String partnerHostId,
  }) {
    return myUserId.compareTo(partnerHostId) > 0;
  }

  /// Inicia el emparejamiento en vivo usando el servidor WebSocket de Garabu.
  Future<void> connect() async {
    if (_disposed) return;
    _retryTimer?.cancel();
    _pingTimer?.cancel();
    await _closeSocketOnly();
    _connectAttempts = 0;
    _sessionId = '${myUserId}_${DateTime.now().millisecondsSinceEpoch}';
    _setState(P2PConnectionState.gatheringOffer);
    await _attemptWebSocketConnect();
  }

  Future<void> _wakeServerHealth() async {
    try {
      final base = Uri.parse(kDefaultParkServerHttpUrl);
      final healthUri = base.replace(path: '/health');
      await http.get(healthUri).timeout(const Duration(seconds: 5));
    } catch (_) {}
  }

  Future<void> _attemptWebSocketConnect() async {
    if (_disposed) return;
    _connectAttempts += 1;

    // Despertar Render Free en paralelo si estaba en reposo
    if (_connectAttempts == 1 || _connectAttempts % 3 == 0) {
      unawaited(_wakeServerHealth());
    }

    try {
      final uri = parkWebSocketUriFromHttp(kDefaultParkServerHttpUrl);
      final channel = WebSocketChannel.connect(uri);
      await channel.ready.timeout(const Duration(seconds: 7));
      if (_disposed) {
        await channel.sink.close();
        return;
      }

      _channel = channel;
      _wsSub = channel.stream.listen(
        _handleIncomingRaw,
        onError: (_) => _handleSocketDropped(),
        onDone: _handleSocketDropped,
      );

      _sendRaw({
        't': 'couple_join',
        'roomKey': _roomKey,
        'gameKey': gameKey,
        'userId': myUserId,
        'name': myName,
      });
      _startPingLoop();
    } catch (e) {
      debugPrint('Intento WS pareja #$_connectAttempts falló: $e');
      await _closeSocketOnly();
      if (_disposed) return;
      if (_connectAttempts < 12) {
        _setState(
          P2PConnectionState.connecting,
          errorMessage: _connectAttempts >= 2
              ? 'Despertando servidor de juegos... (${_connectAttempts * 3}s)'
              : null,
        );
        _retryTimer?.cancel();
        _retryTimer = Timer(const Duration(milliseconds: 3200), () {
          if (!_disposed) _attemptWebSocketConnect();
        });
      } else {
        _setState(
          P2PConnectionState.error,
          errorMessage: 'No se pudo conectar al servidor de partidas. Revisa tu red o toca Reintentar.',
        );
      }
    }
  }

  void _handleSocketDropped() {
    if (_disposed) return;
    _pingTimer?.cancel();
    if (_state == P2PConnectionState.connected) {
      _setState(P2PConnectionState.disconnected);
    } else if (_state == P2PConnectionState.waitingForPartner && _connectAttempts < 12) {
      _retryTimer?.cancel();
      _retryTimer = Timer(const Duration(seconds: 2), () {
        if (!_disposed) _attemptWebSocketConnect();
      });
    } else if (_state != P2PConnectionState.error) {
      _setState(
        P2PConnectionState.error,
        errorMessage: 'Se perdió la conexión con el servidor. Toca Reintentar.',
      );
    }
  }

  void _handleIncomingRaw(dynamic raw) {
    if (_disposed) return;
    try {
      final decoded = jsonDecode(raw.toString());
      if (decoded is! Map<String, dynamic>) return;
      final type = decoded['t'] as String?;

      if (type == 'couple_pong') {
        final ts = (decoded['ts'] as num?)?.toInt();
        if (ts != null) {
          final rtt = (DateTime.now().millisecondsSinceEpoch - ts).clamp(1, 999);
          onPingUpdated?.call(rtt);
        }
        return;
      }

      if (type == 'couple_waiting') {
        _connectAttempts = 0;
        isHost = true;
        _setState(P2PConnectionState.waitingForPartner);
        unawaited(_publishWaitingInvite());
        return;
      }

      if (type == 'couple_matched') {
        _connectAttempts = 0;
        isHost = decoded['isHost'] == true;
        _setState(P2PConnectionState.connected);
        if (isHost) {
          unawaited(_markInvitePlaying());
        }
        _sendRaw({'t': 'couple_ping', 'ts': DateTime.now().millisecondsSinceEpoch});
        return;
      }

      if (type == 'couple_msg') {
        final payload = decoded['payload'];
        if (payload is Map) {
          onMessage(Map<String, dynamic>.from(payload));
        }
        return;
      }

      if (type == 'couple_peer_left') {
        _setState(P2PConnectionState.disconnected);
        return;
      }

      if (type == 'couple_error') {
        _setState(
          P2PConnectionState.error,
          errorMessage: 'La sala ya está ocupada. Toca Reintentar.',
        );
        return;
      }
    } catch (_) {}
  }

  Future<void> _publishWaitingInvite() async {
    try {
      await lobbyRepo.updateActiveP2PGame(
        coupleId: coupleId,
        p2pData: {
          'sessionId': _sessionId,
          'gameKey': gameKey,
          'hostId': myUserId,
          'hostName': myName,
          'offerSdp': 'ws_relay',
          'status': 'waiting_peer',
          'updatedAt': DateTime.now().toUtc().toIso8601String(),
        },
      );
    } catch (_) {}
  }

  Future<void> _markInvitePlaying() async {
    try {
      await lobbyRepo.updateActiveP2PGame(
        coupleId: coupleId,
        p2pData: {
          'sessionId': _sessionId,
          'gameKey': gameKey,
          'hostId': myUserId,
          'hostName': myName,
          'status': 'playing',
          'updatedAt': DateTime.now().toUtc().toIso8601String(),
        },
      );
    } catch (_) {}
  }

  void _startPingLoop() {
    _pingTimer?.cancel();
    _sendRaw({'t': 'couple_ping', 'ts': DateTime.now().millisecondsSinceEpoch});
    _pingTimer = Timer.periodic(const Duration(seconds: 2), (_) {
      if (_disposed || _channel == null) return;
      _sendRaw({'t': 'couple_ping', 'ts': DateTime.now().millisecondsSinceEpoch});
    });
  }

  void _sendRaw(Map<String, dynamic> payload) {
    if (_disposed || _channel == null) return;
    try {
      _channel!.sink.add(jsonEncode(payload));
    } catch (_) {}
  }

  /// Envía un mensaje JSON a tu pareja vía WebSocket relay (0 Firebase).
  void send(Map<String, dynamic> payload) {
    if (_disposed || _channel == null || _state != P2PConnectionState.connected) return;
    _sendRaw({'t': 'couple_msg', 'payload': payload});
  }

  Future<void> _closeSocketOnly() async {
    final sub = _wsSub;
    final ch = _channel;
    _wsSub = null;
    _channel = null;
    try {
      await sub?.cancel();
    } catch (_) {}
    try {
      await ch?.sink.close();
    } catch (_) {}
  }

  Future<void> dispose() async {
    if (_disposed) return;
    final wasWaitingHost = isHost && _state == P2PConnectionState.waitingForPartner;
    if (_channel != null) {
      _sendRaw({'t': 'couple_leave'});
    }
    _disposed = true;
    _retryTimer?.cancel();
    _pingTimer?.cancel();
    await _closeSocketOnly();

    if (wasWaitingHost) {
      try {
        await lobbyRepo.updateActiveP2PGame(
          coupleId: coupleId,
          p2pData: {
            'sessionId': _sessionId,
            'gameKey': gameKey,
            'hostId': myUserId,
            'status': 'cancelled',
            'updatedAt': DateTime.now().toUtc().toIso8601String(),
          },
        );
      } catch (_) {}
    }
  }
}
