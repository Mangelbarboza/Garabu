import 'dart:async';
import 'park_duel_repository.dart';

/// Sesión de duelo en vivo iniciada desde el Parquecito Comunal.
/// Reutiliza el WebSocket del parque (0 Firebase en partida, <50ms, sin bloqueos NAT)
/// y registra el marcador permanente no reiniciable al finalizar.
class ParkDuelSession {
  final String duelId;
  final String gameKey;
  final bool isHost;
  final String myPetId;
  final String myPetName;
  final String opponentPetId;
  final String opponentName;
  final void Function(String duelId, Map<String, dynamic> payload) _sendRelay;
  final void Function(String duelId) _sendLeave;
  final ParkDuelRepository _duelRepo;

  final _messageController = StreamController<Map<String, dynamic>>.broadcast();
  final _endedController = StreamController<void>.broadcast();
  bool _closed = false;

  ParkDuelSession({
    required this.duelId,
    required this.gameKey,
    required this.isHost,
    required this.myPetId,
    required this.myPetName,
    required this.opponentPetId,
    required this.opponentName,
    required void Function(String duelId, Map<String, dynamic> payload) sendRelay,
    required void Function(String duelId) sendLeave,
    required ParkDuelRepository duelRepo,
  })  : _sendRelay = sendRelay,
        _sendLeave = sendLeave,
        _duelRepo = duelRepo;

  Stream<Map<String, dynamic>> get incomingMessages => _messageController.stream;
  Stream<void> get onEnded => _endedController.stream;
  bool get isClosed => _closed;

  void dispatchIncoming(Map<String, dynamic> payload) {
    if (!_closed && !_messageController.isClosed) {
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
    if (_closed) return;
    _sendRelay(duelId, payload);
  }

  Future<void> recordResult({required bool iWon, bool isDraw = false}) async {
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
    _sendLeave(duelId);
    _messageController.close();
    _endedController.close();
  }
}

/// Puente ligero para inyectar una sesión de duelo del Parque en cualquiera de los 11 juegos P2P
/// sin duplicar lógica ni alterar los constructores de cada pantalla.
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
