import 'dart:async';
import 'park_duel_repository.dart';

/// Sesión de duelo en vivo iniciada desde el Parquecito Comunal (1v1, espectador o 2v2).
/// Reutiliza el WebSocket del parque (0 Firebase en partida, <50ms, sin bloqueos NAT)
/// y registra el marcador permanente no reiniciable al finalizar.
class ParkDuelSession {
  final String duelId;
  final String gameKey;
  final bool isHost;
  final bool isSpectator;
  final int slot; // 1v1: 0/1 · 2v2: 0,1 = Equipo A · 2,3 = Equipo B
  final int teamSizeA;
  final int teamSizeB;
  final String myPetId;
  final String myPetName;
  final String? myTeamLabel;
  final String opponentPetId;
  final String opponentName;
  final void Function(String duelId, Map<String, dynamic> payload) _sendRelay;
  final void Function(String duelId) _sendLeave;
  final ParkDuelRepository _duelRepo;

  final _messageController = StreamController<Map<String, dynamic>>.broadcast();
  final _endedController = StreamController<void>.broadcast();
  final _pingController = StreamController<int>.broadcast();
  Timer? _pingTimer;
  int? _lastPingMs;
  bool _closed = false;

  ParkDuelSession({
    required this.duelId,
    required this.gameKey,
    required this.isHost,
    this.isSpectator = false,
    this.slot = 0,
    this.teamSizeA = 1,
    this.teamSizeB = 1,
    required this.myPetId,
    required this.myPetName,
    this.myTeamLabel,
    required this.opponentPetId,
    required this.opponentName,
    required void Function(String duelId, Map<String, dynamic> payload) sendRelay,
    required void Function(String duelId) sendLeave,
    required ParkDuelRepository duelRepo,
  })  : _sendRelay = sendRelay,
        _sendLeave = sendLeave,
        _duelRepo = duelRepo {
    if (!isSpectator) {
      _startPingLoop();
    }
  }

  void _startPingLoop() {
    _pingTimer?.cancel();
    // Primer ping rápido tras 350ms para que ambos sockets ya escuchen
    Future.delayed(const Duration(milliseconds: 350), _sendPing);
    _pingTimer = Timer.periodic(const Duration(milliseconds: 2500), (_) => _sendPing());
  }

  void _sendPing() {
    if (_closed || isSpectator) return;
    _sendRelay(duelId, {
      't': '_duel_ping',
      'ts': DateTime.now().millisecondsSinceEpoch,
      'from': myPetId,
    });
  }

  bool get is2v2 => gameKey.startsWith('p2p_2v2_');
  bool get isTeamA => slot < 2;
  String get resolvedMyTeamName =>
      (myTeamLabel != null && myTeamLabel!.isNotEmpty) ? myTeamLabel! : myPetName;

  Stream<Map<String, dynamic>> get incomingMessages => _messageController.stream;
  Stream<void> get onEnded => _endedController.stream;
  Stream<int> get pingUpdates => _pingController.stream;
  int? get lastPingMs => _lastPingMs;
  bool get isClosed => _closed;

  void dispatchIncoming(Map<String, dynamic> payload) {
    if (_closed) return;
    final t = payload['t'];
    if (t == '_duel_ping') {
      if (!isSpectator) {
        _sendRelay(duelId, {
          't': '_duel_pong',
          'ts': payload['ts'],
          'to': payload['from'],
        });
      }
      return;
    }
    if (t == '_duel_pong') {
      if (payload['to'] == myPetId) {
        final ts = (payload['ts'] as num?)?.toInt();
        if (ts != null) {
          final rtt = (DateTime.now().millisecondsSinceEpoch - ts).clamp(1, 999);
          _lastPingMs = rtt;
          if (!_pingController.isClosed) {
            _pingController.add(rtt);
          }
        }
      }
      return;
    }
    if (!_messageController.isClosed) {
      _messageController.add(payload);
    }
  }

  void dispatchEnded() {
    if (_closed) return;
    _closed = true;
    if (!_endedController.isClosed) {
      _endedController.add(null);
    }
  }

  void send(Map<String, dynamic> payload) {
    if (_closed || isSpectator) return;
    _sendRelay(duelId, payload);
  }

  Future<void> recordResult({required bool iWon, bool isDraw = false}) async {
    if (isSpectator) return;
    // En 2v2 solo el líder de cada equipo (slot 0 o slot 2) escribe para garantizar 1 escritura/duelo
    if (is2v2 && slot != 0 && slot != 2) return;
    try {
      await _duelRepo.recordDuelOutcome(
        myPetId: myPetId,
        myPetName: myPetName,
        opponentPetId: opponentPetId,
        opponentPetName: opponentName,
        isHost: isHost,
        iWon: iWon,
        isDraw: isDraw,
      );
    } catch (_) {}
  }

  void leave() {
    if (_closed) return;
    _closed = true;
    _pingTimer?.cancel();
    _sendLeave(duelId);
    _messageController.close();
    _endedController.close();
    _pingController.close();
  }
}

/// Puente ligero para inyectar una sesión de duelo del Parque en cualquiera de los juegos P2P / 2v2.
class ParkDuelBridge {
  static ParkDuelSession? _pending;
  static bool _inParkDuel = false;

  static bool get isInParkDuel => _inParkDuel;

  static void stage(ParkDuelSession session) {
    _pending = session;
    _inParkDuel = true;
  }

  static ParkDuelSession? consumeForGame(String gameKey) {
    final s = _pending;
    if (s != null && s.gameKey == gameKey) {
      _pending = null;
      return s;
    }
    return null;
  }

  static void clear() {
    _pending = null;
    _inParkDuel = false;
  }
}
