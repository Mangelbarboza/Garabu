import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

/// Representa a una mascota paseando en el Parquecito Comunal (propia o de otro jugador).
class ParkPet {
  final String id;
  final String name;
  final String owners;
  final int level;
  final int streak;
  final bool isMe;
  final Uint8List? spriteBytes;

  double x;
  double y;
  double targetX;
  double targetY;
  bool facingLeft;
  double hopPhase;
  String? chatText;
  DateTime? chatExpiresAt;

  static const double kWalkSpeedPerSec = 0.27;
  static const Duration kChatBubbleDuration = Duration(milliseconds: 5500);

  ParkPet({
    required this.id,
    required this.name,
    required this.owners,
    required this.level,
    required this.streak,
    this.isMe = false,
    this.spriteBytes,
    required this.x,
    required this.y,
    double? targetX,
    double? targetY,
    this.facingLeft = false,
    this.hopPhase = 0.0,
    this.chatText,
    this.chatExpiresAt,
  })  : targetX = targetX ?? x,
        targetY = targetY ?? y;

  bool get isMoving {
    final dx = targetX - x;
    final dy = targetY - y;
    return (dx * dx + dy * dy) > 0.00002;
  }

  /// Altura de saltito al caminar (0 cuando está quieto, rebote alegre al moverse).
  double get hopOffsetY => isMoving ? -sin(hopPhase).abs() * 14.0 : 0.0;

  /// Inclinación alegre acompañando cada brinquito.
  double get hopTiltRad => isMoving ? sin(hopPhase) * 0.09 : 0.0;

  /// Escala de la sombrita en el pasto (se encoge un poco cuando salta más alto).
  double get shadowScale => isMoving ? (1.0 - sin(hopPhase).abs() * 0.24) : 1.0;

  void setDestination(double nx, double ny) {
    targetX = nx.clamp(0.07, 0.93);
    targetY = ny.clamp(0.11, 0.91);
  }

  void showChat(String text, {DateTime? now}) {
    final clean = text.trim();
    if (clean.isEmpty) return;
    chatText = clean;
    chatExpiresAt = (now ?? DateTime.now()).add(kChatBubbleDuration);
  }

  /// Avanza la interpolación suave de caminata con saltitos y caduca el globo de chat.
  void step(double dt, DateTime now) {
    if (chatExpiresAt != null && !now.isBefore(chatExpiresAt!)) {
      chatText = null;
      chatExpiresAt = null;
    }

    final dx = targetX - x;
    final dy = targetY - y;
    final dist = sqrt(dx * dx + dy * dy);

    if (dist <= 0.004) {
      x = targetX;
      y = targetY;
      hopPhase = 0.0;
      return;
    }

    if (dx.abs() > 0.002) {
      facingLeft = dx < 0;
    }

    final stepDist = min(dist, kWalkSpeedPerSec * dt);
    x += (dx / dist) * stepDist;
    y += (dy / dist) * stepDist;
    hopPhase += dt * 11.5;
  }

  static Uint8List? decodeSprite(String? raw) {
    if (raw == null || raw.isEmpty) return null;
    try {
      final clean = raw.contains('base64,') ? raw.split('base64,').last : raw;
      return base64Decode(clean);
    } catch (_) {
      return null;
    }
  }

  factory ParkPet.fromServerMap(Map<String, dynamic> map, {bool isMe = false}) {
    final px = ((map['x'] as num?)?.toDouble() ?? 0.5).clamp(0.07, 0.93);
    final py = ((map['y'] as num?)?.toDouble() ?? 0.5).clamp(0.11, 0.91);
    final pet = ParkPet(
      id: (map['id'] as String?) ?? '',
      name: (map['name'] as String?) ?? 'Garabu',
      owners: (map['owners'] as String?) ?? '',
      level: (map['level'] as num?)?.toInt() ?? 1,
      streak: (map['streak'] as num?)?.toInt() ?? 1,
      isMe: isMe,
      spriteBytes: decodeSprite(map['sprite'] as String?),
      x: px,
      y: py,
    );
    final rawChat = map['chat'] as String?;
    final rawTs = (map['chatTs'] as num?)?.toInt();
    if (rawChat != null && rawChat.isNotEmpty && rawTs != null) {
      final chatAgeMs = DateTime.now().millisecondsSinceEpoch - rawTs;
      if (chatAgeMs >= 0 && chatAgeMs < kChatBubbleDuration.inMilliseconds) {
        pet.chatText = rawChat;
        pet.chatExpiresAt = DateTime.fromMillisecondsSinceEpoch(rawTs).add(kChatBubbleDuration);
      }
    }
    return pet;
  }
}

/// Mensajes cálidos en español durante el despertar del servidor gratuito (sin tecnicismos).
String buildParkWakeupMessage(int remainingSeconds) {
  if (remainingSeconds > 32) {
    return 'Abriendo las puertas del parquecito...';
  }
  if (remainingSeconds > 20) {
    return 'Regando el pasto y preparando los caminitos...';
  }
  if (remainingSeconds > 10) {
    return 'Encendiendo la fuente del parque...';
  }
  if (remainingSeconds > 0) {
    return '¡Ya casi llegamos a pasear!';
  }
  return 'Dando los últimos toques, un segundito más...';
}
