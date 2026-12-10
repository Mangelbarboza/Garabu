import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart';
import '../../features/lobby/data/lobby_repository.dart';
import '../../features/lobby/domain/couple_model.dart';

enum P2PConnectionState {
  idle,
  gatheringOffer,
  waitingForPartner,
  connecting,
  connected,
  disconnected,
  error,
}

/// Sesión directa WebRTC DataChannel entre ambos teléfonos/navegadores de la pareja.
///
/// Usa "Vanilla ICE" (empaqueta todos los candidatos ICE dentro del SDP) para que
/// conectar a la pareja cueste únicamente **2 escrituras en Firestore en total**
/// (1 oferta del host + 1 respuesta del invitado) y **0 escrituras / 0 lecturas**
/// durante toda la partida en tiempo real y revanchas.
class P2PGameSession {
  final LobbyRepository lobbyRepo;
  final String coupleId;
  final String gameKey;
  final String myUserId;
  final String myName;

  final void Function(P2PConnectionState state, {String? errorMessage}) onStateChanged;
  final void Function(Map<String, dynamic> message) onMessage;
  final void Function(int pingMs)? onPingUpdated;

  RTCPeerConnection? _pc;
  RTCDataChannel? _dc;
  StreamSubscription<CoupleModel?>? _signalingSub;
  Timer? _pingTimer;

  bool isHost = false;
  String? _sessionId;
  bool _remoteAnswerApplied = false;
  bool _disposed = false;
  P2PConnectionState _state = P2PConnectionState.idle;

  P2PConnectionState get state => _state;
  bool get isConnected => _state == P2PConnectionState.connected && _dc != null;

  static const Map<String, dynamic> _rtcConfig = {
    'iceServers': [
      {'urls': 'stun:stun.l.google.com:19302'},
      {'urls': 'stun:stun1.l.google.com:19302'},
      {'urls': 'stun:stun2.l.google.com:19302'},
      {'urls': 'stun:stun3.l.google.com:19302'},
    ],
    'sdpSemantics': 'unified-plan',
  };

  P2PGameSession({
    required this.lobbyRepo,
    required this.coupleId,
    required this.gameKey,
    required this.myUserId,
    required this.myName,
    required this.onStateChanged,
    required this.onMessage,
    this.onPingUpdated,
  });

  void _setState(P2PConnectionState next, {String? errorMessage}) {
    if (_disposed) return;
    _state = next;
    onStateChanged(next, errorMessage: errorMessage);
  }

  /// Determina automáticamente si existe una invitación fresca de tu pareja para unirse
  /// como invitado, o si debes crear una nueva sala como anfitrión (Host).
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
    return refNow.difference(updatedAt).inSeconds <= 120;
  }

  /// Inicia el emparejamiento P2P automático.
  Future<void> connect() async {
    if (_disposed) return;
    _setState(P2PConnectionState.gatheringOffer);

    try {
      final couple = await lobbyRepo.getCouple(coupleId);
      final existing = couple?.activeP2PGame;

      if (canJoinExistingOffer(
        activeP2P: existing,
        gameKey: gameKey,
        myUserId: myUserId,
      )) {
        await _joinAsGuest(existing!);
      } else {
        await _createAsHost();
      }
    } catch (e) {
      debugPrint('Error iniciando sesión P2P: $e');
      _setState(P2PConnectionState.error, errorMessage: 'No se pudo iniciar la conexión P2P.');
    }
  }

  Future<void> _createAsHost() async {
    isHost = true;
    _remoteAnswerApplied = false;
    _sessionId = '${myUserId}_${DateTime.now().millisecondsSinceEpoch}';

    _pc = await createPeerConnection(_rtcConfig);
    _wirePeerConnectionCallbacks();

    final dcInit = RTCDataChannelInit()
      ..ordered = false
      ..maxRetransmits = 0;
    final dc = await _pc!.createDataChannel('garabu_p2p', dcInit);
    _attachDataChannel(dc);

    final offer = await _pc!.createOffer({});
    await _pc!.setLocalDescription(offer);
    await _waitForIceGatheringComplete(_pc!);

    if (_disposed) return;
    final fullOffer = await _pc!.getLocalDescription();
    if (fullOffer == null || fullOffer.sdp == null) {
      _setState(P2PConnectionState.error, errorMessage: 'No se pudo generar la oferta P2P.');
      return;
    }

    // ESCRITURA #1 (única del Host): publica oferta con candidatos ICE incluidos
    await lobbyRepo.updateActiveP2PGame(
      coupleId: coupleId,
      p2pData: {
        'sessionId': _sessionId,
        'gameKey': gameKey,
        'hostId': myUserId,
        'hostName': myName,
        'offerSdp': fullOffer.sdp,
        'status': 'waiting_peer',
        'updatedAt': DateTime.now().toIso8601String(),
      },
    );

    _setState(P2PConnectionState.waitingForPartner);

    // Esperar respuesta única del invitado y cerrar listener apenas conecte P2P
    _signalingSub?.cancel();
    _signalingSub = lobbyRepo.watchCouple(coupleId).listen((couple) async {
      if (_disposed || _remoteAnswerApplied) return;
      final data = couple?.activeP2PGame;
      if (data == null || data['sessionId'] != _sessionId) return;

      final answerSdp = data['answerSdp'] as String?;
      if (answerSdp != null && answerSdp.isNotEmpty) {
        _remoteAnswerApplied = true;
        _setState(P2PConnectionState.connecting);
        try {
          await _pc?.setRemoteDescription(RTCSessionDescription(answerSdp, 'answer'));
        } catch (e) {
          debugPrint('Error aplicando respuesta SDP: $e');
          _setState(P2PConnectionState.error, errorMessage: 'Error conectando con tu pareja.');
        }
      }
    });
  }

  Future<void> _joinAsGuest(Map<String, dynamic> offerData) async {
    isHost = false;
    _sessionId = offerData['sessionId'] as String?;
    _setState(P2PConnectionState.connecting);

    _pc = await createPeerConnection(_rtcConfig);
    _wirePeerConnectionCallbacks();
    _pc!.onDataChannel = (dc) {
      _attachDataChannel(dc);
    };

    final offerSdp = offerData['offerSdp'] as String;
    await _pc!.setRemoteDescription(RTCSessionDescription(offerSdp, 'offer'));

    final answer = await _pc!.createAnswer({});
    await _pc!.setLocalDescription(answer);
    await _waitForIceGatheringComplete(_pc!);

    if (_disposed) return;
    final fullAnswer = await _pc!.getLocalDescription();
    if (fullAnswer == null || fullAnswer.sdp == null) {
      _setState(P2PConnectionState.error, errorMessage: 'No se pudo generar la respuesta P2P.');
      return;
    }

    // ESCRITURA #2 (única del Invitado): envía respuesta con ICE incluido
    final updatedPayload = Map<String, dynamic>.from(offerData);
    updatedPayload['answerSdp'] = fullAnswer.sdp;
    updatedPayload['guestId'] = myUserId;
    updatedPayload['guestName'] = myName;
    updatedPayload['status'] = 'connected_handshake';
    updatedPayload['updatedAt'] = DateTime.now().toIso8601String();

    await lobbyRepo.updateActiveP2PGame(
      coupleId: coupleId,
      p2pData: updatedPayload,
    );
  }

  void _wirePeerConnectionCallbacks() {
    _pc?.onIceConnectionState = (iceState) {
      if (_disposed) return;
      if (iceState == RTCIceConnectionState.RTCIceConnectionStateFailed ||
          iceState == RTCIceConnectionState.RTCIceConnectionStateDisconnected ||
          iceState == RTCIceConnectionState.RTCIceConnectionStateClosed) {
        if (_state == P2PConnectionState.connected) {
          _setState(P2PConnectionState.disconnected);
        }
      }
    };
  }

  void _attachDataChannel(RTCDataChannel dc) {
    _dc = dc;
    dc.onDataChannelState = (dcState) {
      if (_disposed) return;
      if (dcState == RTCDataChannelState.RTCDataChannelOpen) {
        // ¡Canal P2P directo abierto! Cerramos Firestore -> 0 lecturas/escrituras desde aquí.
        _signalingSub?.cancel();
        _signalingSub = null;
        _setState(P2PConnectionState.connected);
        _startPingLoop();
      } else if (dcState == RTCDataChannelState.RTCDataChannelClosed ||
          dcState == RTCDataChannelState.RTCDataChannelClosing) {
        if (_state == P2PConnectionState.connected) {
          _setState(P2PConnectionState.disconnected);
        }
      }
    };

    dc.onMessage = (RTCDataChannelMessage msg) {
      if (_disposed || msg.isBinary) return;
      try {
        final decoded = jsonDecode(msg.text);
        if (decoded is! Map<String, dynamic>) return;

        final type = decoded['t'];
        if (type == 'ping') {
          send({'t': 'pong', 'ts': decoded['ts']});
          return;
        }
        if (type == 'pong') {
          final ts = (decoded['ts'] as num?)?.toInt();
          if (ts != null) {
            final rtt = (DateTime.now().millisecondsSinceEpoch - ts).clamp(1, 999);
            onPingUpdated?.call(rtt);
          }
          return;
        }
        if (type == 'bye') {
          _setState(P2PConnectionState.disconnected);
          return;
        }

        onMessage(decoded);
      } catch (_) {}
    };
  }

  void _startPingLoop() {
    _pingTimer?.cancel();
    _pingTimer = Timer.periodic(const Duration(seconds: 2), (_) {
      if (!isConnected) return;
      send({'t': 'ping', 'ts': DateTime.now().millisecondsSinceEpoch});
    });
  }

  /// Espera a que se recolecten los candidatos ICE locales y STUN para empaquetarlos
  /// en una sola escritura SDP (evita 20+ escrituras de Trickle ICE en Firestore).
  Future<void> _waitForIceGatheringComplete(RTCPeerConnection pc) async {
    if (pc.iceGatheringState == RTCIceGatheringState.RTCIceGatheringStateComplete) {
      return;
    }
    final completer = Completer<void>();
    Timer? hardTimeout;
    Timer? softTimeout;

    void finish() {
      hardTimeout?.cancel();
      softTimeout?.cancel();
      if (!completer.isCompleted) completer.complete();
    }

    pc.onIceGatheringState = (state) {
      if (state == RTCIceGatheringState.RTCIceGatheringStateComplete) {
        finish();
      }
    };
    pc.onIceCandidate = (candidate) {
      if (candidate.candidate == null || candidate.candidate!.isEmpty) {
        finish();
      } else {
        // Una vez tenemos al menos 1 candidato, damos 700 ms extra para los demás STUN
        softTimeout ??= Timer(const Duration(milliseconds: 700), finish);
      }
    };

    hardTimeout = Timer(const Duration(milliseconds: 2200), finish);
    await completer.future;
  }

  /// Envía un mensaje JSON directamente al otro teléfono (0 Firebase).
  void send(Map<String, dynamic> payload) {
    if (_disposed || _dc == null || _state != P2PConnectionState.connected) return;
    try {
      _dc!.send(RTCDataChannelMessage(jsonEncode(payload)));
    } catch (_) {}
  }

  Future<void> dispose() async {
    if (_disposed) return;
    if (isConnected) {
      send({'t': 'bye'});
    }
    _disposed = true;
    _pingTimer?.cancel();
    await _signalingSub?.cancel();
    try {
      await _dc?.close();
    } catch (_) {}
    try {
      await _pc?.close();
    } catch (_) {}
    _dc = null;
    _pc = null;
  }
}
