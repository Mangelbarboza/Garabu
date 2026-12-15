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
/// Usa "Vanilla ICE" (empaqueta todos los candidatos ICE + STUN dentro del SDP) para que
/// conectar a la pareja cueste únicamente **2 escrituras en Firestore en total**
/// (1 oferta del host + 1 respuesta del invitado) y **0 escrituras / 0 lecturas**
/// durante toda la partida en tiempo real y revanchas.
///
/// Incluye:
/// - Resolución determinística de entrada simultánea (glare): nunca se quedan ambos como Host.
/// - Espera real de candidatos STUN (`srflx`) para conectar entre redes Wi-Fi / 4G / 5G.
/// - Detección inmediata si el `RTCDataChannel` llega ya abierto al invitado.
/// - Saludo interno `_hello` / `_hello_ack` (~20ms) para asegurar que ambos lados escuchan antes del primer paquete.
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

  RTCPeerConnection? _pc;
  RTCDataChannel? _dc;
  StreamSubscription<CoupleModel?>? _signalingSub;
  Timer? _pingTimer;
  Timer? _connectTimeoutTimer;
  Timer? _helloRetryTimer;

  bool isHost = false;
  String? _sessionId;
  bool _remoteAnswerApplied = false;
  bool _isSwitchingToGuest = false;
  bool _channelReady = false;
  bool _peerConfirmed = false;
  bool _disposed = false;
  P2PConnectionState _state = P2PConnectionState.idle;

  P2PConnectionState get state => _state;
  bool get isConnected => _state == P2PConnectionState.connected && _dc != null;

  static const Map<String, dynamic> _rtcConfig = {
    'iceServers': [
      {'urls': 'stun:stun.l.google.com:19302'},
      {'urls': 'stun:stun1.l.google.com:19302'},
      {'urls': 'stun:stun2.l.google.com:19302'},
      {'urls': 'stun:openrelay.metered.ca:80'},
      {
        'urls': 'turn:openrelay.metered.ca:80',
        'username': 'openrelayproject',
        'credential': 'openrelayproject',
      },
      {
        'urls': 'turn:openrelay.metered.ca:443',
        'username': 'openrelayproject',
        'credential': 'openrelayproject',
      },
      {
        'urls': 'turn:openrelay.metered.ca:443?transport=tcp',
        'username': 'openrelayproject',
        'credential': 'openrelayproject',
      },
    ],
    'sdpSemantics': 'unified-plan',
  };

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

  /// Inicia el emparejamiento P2P automático.
  Future<void> connect() async {
    if (_disposed) return;
    _resetInternalRuntime();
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

  void _resetInternalRuntime() {
    _connectTimeoutTimer?.cancel();
    _helloRetryTimer?.cancel();
    _pingTimer?.cancel();
    _remoteAnswerApplied = false;
    _isSwitchingToGuest = false;
    _channelReady = false;
    _peerConfirmed = false;
  }

  Future<void> _closePeerOnly() async {
    _connectTimeoutTimer?.cancel();
    _helloRetryTimer?.cancel();
    _pingTimer?.cancel();
    final dc = _dc;
    final pc = _pc;
    _dc = null;
    _pc = null;
    try {
      await dc?.close();
    } catch (_) {}
    try {
      await pc?.close();
    } catch (_) {}
    try {
      await pc?.dispose();
    } catch (_) {}
  }

  Map<String, dynamic> _buildWaitingOfferPayload({
    required String offerSdp,
    required List<Map<String, dynamic>> offerCandidates,
  }) {
    return {
      'sessionId': _sessionId,
      'gameKey': gameKey,
      'hostId': myUserId,
      'hostName': myName,
      'offerSdp': offerSdp,
      'offerCandidates': offerCandidates,
      'answerSdp': null,
      'answerCandidates': null,
      'answerSessionId': null,
      'guestId': null,
      'guestName': null,
      'status': 'waiting_peer',
      'updatedAt': DateTime.now().toUtc().toIso8601String(),
    };
  }

  Future<void> _createAsHost() async {
    isHost = true;
    _remoteAnswerApplied = false;
    _sessionId = '${myUserId}_${DateTime.now().millisecondsSinceEpoch}';

    _pc = await createPeerConnection(_rtcConfig);
    _wirePeerConnectionCallbacks();

    final dcInit = RTCDataChannelInit()..ordered = reliable;
    if (!reliable) {
      dcInit.maxRetransmits = 0;
    }
    final dc = await _pc!.createDataChannel('garabu_p2p', dcInit);
    _attachDataChannel(dc);

    final offer = await _pc!.createOffer({});
    final gatheredCandidates = <Map<String, dynamic>>[];
    await _setLocalAndGatherIce(_pc!, offer, gatheredCandidates);

    if (_disposed) return;
    final fullOffer = await _pc!.getLocalDescription();
    if (fullOffer == null || fullOffer.sdp == null) {
      _setState(P2PConnectionState.error, errorMessage: 'No se pudo generar la oferta P2P.');
      return;
    }

    // Antes de publicar nuestra oferta, verificamos si nuestra pareja ya publicó mientras recogíamos ICE
    final latestCouple = await lobbyRepo.getCouple(coupleId);
    final latestOffer = latestCouple?.activeP2PGame;
    if (canJoinExistingOffer(
      activeP2P: latestOffer,
      gameKey: gameKey,
      myUserId: myUserId,
    )) {
      await _closePeerOnly();
      await _joinAsGuest(latestOffer!);
      return;
    }

    // ESCRITURA #1 (única del Host): publica oferta limpia con candidatos ICE+STUN incluidos
    await lobbyRepo.updateActiveP2PGame(
      coupleId: coupleId,
      p2pData: _buildWaitingOfferPayload(
        offerSdp: fullOffer.sdp!,
        offerCandidates: gatheredCandidates,
      ),
    );

    _setState(P2PConnectionState.waitingForPartner);

    // Esperar respuesta única del invitado (y resolver choques si ambos entraron a la vez)
    await _signalingSub?.cancel();
    _signalingSub = lobbyRepo.watchCouple(coupleId).listen((couple) async {
      if (_disposed || _remoteAnswerApplied || _isSwitchingToGuest) return;
      final data = couple?.activeP2PGame;
      if (data == null) return;

      // Caso A: nuestra pareja sobrescribió con otra oferta para este mismo juego (entrada simultánea)
      if (data['sessionId'] != _sessionId &&
          canJoinExistingOffer(
            activeP2P: data,
            gameKey: gameKey,
            myUserId: myUserId,
          )) {
        final partnerHostId = data['hostId'] as String? ?? '';
        if (shouldYieldHostToPartner(myUserId: myUserId, partnerHostId: partnerHostId)) {
          _isSwitchingToGuest = true;
          await _signalingSub?.cancel();
          _signalingSub = null;
          await _closePeerOnly();
          await _joinAsGuest(data);
        } else {
          // Nosotros conservamos prioridad de Host: republicamos nuestra oferta limpia
          await lobbyRepo.updateActiveP2PGame(
            coupleId: coupleId,
            p2pData: _buildWaitingOfferPayload(
              offerSdp: fullOffer.sdp!,
              offerCandidates: gatheredCandidates,
            ),
          );
        }
        return;
      }

      // Caso B: llegó la respuesta SDP fresca del invitado para ESTA sesión
      if (canApplyAnswerForSession(activeP2P: data, sessionId: _sessionId)) {
        final answerSdp = data['answerSdp'] as String;
        _remoteAnswerApplied = true;
        _setState(P2PConnectionState.connecting);
        _startConnectTimeout();
        try {
          await _pc?.setRemoteDescription(RTCSessionDescription(answerSdp, 'answer'));
          await _applyRemoteCandidates(data['answerCandidates'], remoteSdp: answerSdp);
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
    await _applyRemoteCandidates(offerData['offerCandidates'], remoteSdp: offerSdp);

    final answer = await _pc!.createAnswer({});
    final gatheredAnswerCandidates = <Map<String, dynamic>>[];
    await _setLocalAndGatherIce(_pc!, answer, gatheredAnswerCandidates);

    if (_disposed) return;
    final fullAnswer = await _pc!.getLocalDescription();
    if (fullAnswer == null || fullAnswer.sdp == null) {
      _setState(P2PConnectionState.error, errorMessage: 'No se pudo generar la respuesta P2P.');
      return;
    }

    // ESCRITURA #2 (única del Invitado): envía respuesta con ICE+STUN incluido
    final updatedPayload = Map<String, dynamic>.from(offerData);
    updatedPayload['answerSdp'] = fullAnswer.sdp;
    updatedPayload['answerCandidates'] = gatheredAnswerCandidates;
    updatedPayload['answerSessionId'] = _sessionId;
    updatedPayload['guestId'] = myUserId;
    updatedPayload['guestName'] = myName;
    updatedPayload['status'] = 'connected_handshake';
    updatedPayload['updatedAt'] = DateTime.now().toUtc().toIso8601String();

    await lobbyRepo.updateActiveP2PGame(
      coupleId: coupleId,
      p2pData: updatedPayload,
    );

    _startConnectTimeout();
  }

  void _startConnectTimeout() {
    if (_disposed || _peerConfirmed || _state == P2PConnectionState.connected) return;
    _connectTimeoutTimer?.cancel();
    _connectTimeoutTimer = Timer(const Duration(seconds: 18), () {
      if (_disposed || _peerConfirmed || _state == P2PConnectionState.connected) return;
      _setState(
        P2PConnectionState.error,
        errorMessage: 'La red tardó demasiado en enlazar P2P. Toca Reintentar.',
      );
    });
  }

  void _wirePeerConnectionCallbacks() {
    _pc?.onIceConnectionState = (iceState) {
      if (_disposed) return;
      if (iceState == RTCIceConnectionState.RTCIceConnectionStateFailed) {
        _connectTimeoutTimer?.cancel();
        _setState(
          P2PConnectionState.error,
          errorMessage: 'Red bloqueada (NAT/Firewall). Prueba en Wi-Fi o toca Reintentar.',
        );
      } else if (iceState == RTCIceConnectionState.RTCIceConnectionStateDisconnected ||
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
        _onDataChannelOpened();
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
        if (type == '_hello') {
          _sendRaw({'t': '_hello_ack'});
          _markPeerConfirmed();
          return;
        }
        if (type == '_hello_ack') {
          _markPeerConfirmed();
          return;
        }
        if (type == 'ping') {
          _sendRaw({'t': 'pong', 'ts': decoded['ts']});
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

        // Cualquier mensaje de juego también confirma que el canal está activo
        if (!_peerConfirmed) {
          _markPeerConfirmed();
        }
        onMessage(decoded);
      } catch (_) {}
    };

    // En flutter_webrtc 1.7.0 el DataChannel suele llegar YA en estado Open al Invitado:
    // verificamos inmediatamente para no quedarnos pegados esperando un evento pasado.
    if (dc.state == RTCDataChannelState.RTCDataChannelOpen) {
      _onDataChannelOpened();
    }
  }

  void _onDataChannelOpened() {
    if (_disposed || _channelReady) return;
    _channelReady = true;
    // ¡Canal P2P abierto! Cerramos Firestore -> 0 lecturas/escrituras desde este instante.
    _signalingSub?.cancel();
    _signalingSub = null;

    // Saludo rápido P2P para garantizar que ambos lados ya registraron onMessage
    _sendRaw({'t': '_hello'});
    _helloRetryTimer?.cancel();
    int retries = 0;
    _helloRetryTimer = Timer.periodic(const Duration(milliseconds: 220), (timer) {
      if (_disposed || _peerConfirmed || retries >= 8) {
        timer.cancel();
        if (!_disposed && !_peerConfirmed && _channelReady) {
          _markPeerConfirmed();
        }
        return;
      }
      retries++;
      _sendRaw({'t': '_hello'});
    });
  }

  void _markPeerConfirmed() {
    if (_disposed || _peerConfirmed) return;
    _peerConfirmed = true;
    _connectTimeoutTimer?.cancel();
    _helloRetryTimer?.cancel();
    _setState(P2PConnectionState.connected);
    _startPingLoop();
  }

  void _startPingLoop() {
    _pingTimer?.cancel();
    // Enviar primer ping de inmediato para mostrar latencia al instante
    if (isConnected) {
      _sendRaw({'t': 'ping', 'ts': DateTime.now().millisecondsSinceEpoch});
    }
    _pingTimer = Timer.periodic(const Duration(seconds: 2), (_) {
      if (!isConnected) return;
      _sendRaw({'t': 'ping', 'ts': DateTime.now().millisecondsSinceEpoch});
    });
  }

  Future<void> _applyRemoteCandidates(dynamic rawList, {String? remoteSdp}) async {
    if (_pc == null || rawList is! List) return;
    for (final item in rawList) {
      if (item is Map) {
        final cand = item['c']?.toString() ?? '';
        if (cand.isEmpty) continue;
        // Evitar duplicados si el candidato ya viene embebido dentro del SDP (Vanilla ICE)
        if (remoteSdp != null && remoteSdp.contains(cand)) continue;
        try {
          await _pc!.addCandidate(
            RTCIceCandidate(
              cand,
              item['m']?.toString(),
              (item['i'] as num?)?.toInt(),
            ),
          );
        } catch (_) {}
      }
    }
  }

  /// Registra los listeners ICE ANTES de llamar a `setLocalDescription` para no perder
  /// ningún candidato local ni STUN (`srflx`) que se emita inmediatamente al fijar el SDP.
  Future<void> _setLocalAndGatherIce(
    RTCPeerConnection pc,
    RTCSessionDescription desc,
    List<Map<String, dynamic>> collected,
  ) async {
    final completer = Completer<void>();
    Timer? hardTimeout;
    Timer? srflxTimeout;
    bool gotSrflx = false;

    void finish() {
      hardTimeout?.cancel();
      srflxTimeout?.cancel();
      if (!completer.isCompleted) completer.complete();
    }

    pc.onIceGatheringState = (state) {
      if (state == RTCIceGatheringState.RTCIceGatheringStateComplete) {
        finish();
      }
    };
    pc.onIceCandidate = (candidate) {
      final raw = candidate.candidate ?? '';
      if (raw.isEmpty) {
        finish();
        return;
      }
      collected.add({
        'c': raw,
        'm': candidate.sdpMid,
        'i': candidate.sdpMLineIndex,
      });
      if (raw.contains('typ relay')) {
        // Ya tenemos candidato TURN de respaldo además de host/srflx: cerramos rápido
        srflxTimeout?.cancel();
        srflxTimeout = Timer(const Duration(milliseconds: 250), finish);
      } else if (raw.contains('typ srflx') && !gotSrflx) {
        gotSrflx = true;
        // Ya tenemos IP pública STUN: damos 900 ms extra por si llega también TURN
        srflxTimeout = Timer(const Duration(milliseconds: 900), finish);
      }
    };

    hardTimeout = Timer(const Duration(milliseconds: 3400), finish);
    await pc.setLocalDescription(desc);
    if (pc.iceGatheringState == RTCIceGatheringState.RTCIceGatheringStateComplete) {
      finish();
    }
    await completer.future;
  }

  void _sendRaw(Map<String, dynamic> payload) {
    if (_disposed || _dc == null) return;
    try {
      _dc!.send(RTCDataChannelMessage(jsonEncode(payload)));
    } catch (_) {}
  }

  /// Envía un mensaje JSON directamente al otro teléfono (0 Firebase).
  void send(Map<String, dynamic> payload) {
    if (_disposed || _dc == null || _state != P2PConnectionState.connected) return;
    _sendRaw(payload);
  }

  Future<void> dispose() async {
    if (_disposed) return;
    final wasWaitingHost = isHost && _state == P2PConnectionState.waitingForPartner;
    if (isConnected) {
      _sendRaw({'t': 'bye'});
    }
    _disposed = true;
    await _signalingSub?.cancel();
    _signalingSub = null;
    await _closePeerOnly();

    // Si el Host salió antes de que su pareja entrara, marcamos la sala como cerrada
    // para que el otro teléfono no intente unirse a una oferta muerta.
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
