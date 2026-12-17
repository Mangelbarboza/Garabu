import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

/// Globo individual de chat sobre una mascota en el parque (hasta 2 simultáneos en pareja).
class ParkChatBubble {
  final String senderId;
  final String text;
  final int? bubbleColor;
  final DateTime expiresAt;

  const ParkChatBubble({
    required this.senderId,
    required this.text,
    this.bubbleColor,
    required this.expiresAt,
  });
}

/// Representa a una mascota paseando en el Parquecito Comunal (propia o de otro jugador).
class ParkPet {
  final String id;
  final String name;
  final String owners;
  final int level;
  final int streak;
  final bool isMe;
  Uint8List? spriteBytes;

  bool isCouple;
  int onlineOwners;
  bool inGame;

  double x;
  double y;
  double targetX;
  double targetY;
  bool facingLeft;
  double hopPhase;
  final List<ParkChatBubble> chatBubbles;

  String? get chatText => chatBubbles.isEmpty ? null : chatBubbles.last.text;
  DateTime? get chatExpiresAt => chatBubbles.isEmpty ? null : chatBubbles.last.expiresAt;
  int? get chatBubbleColor => chatBubbles.isEmpty ? null : chatBubbles.last.bubbleColor;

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
    this.isCouple = false,
    this.onlineOwners = 1,
    this.inGame = false,
    required this.x,
    required this.y,
    double? targetX,
    double? targetY,
    this.facingLeft = false,
    this.hopPhase = 0.0,
    String? chatText,
    DateTime? chatExpiresAt,
    int? chatBubbleColor,
    List<ParkChatBubble>? chatBubbles,
  })  : targetX = targetX ?? x,
        targetY = targetY ?? y,
        chatBubbles = chatBubbles != null
            ? List<ParkChatBubble>.from(chatBubbles)
            : (chatText != null && chatText.trim().isNotEmpty
                ? [
                    ParkChatBubble(
                      senderId: '_default',
                      text: chatText.trim(),
                      bubbleColor: chatBubbleColor,
                      expiresAt: chatExpiresAt ?? DateTime.now().add(kChatBubbleDuration),
                    ),
                  ]
                : []);

  bool get isMoving {
    final dx = targetX - x;
    final dy = targetY - y;
    return (dx * dx + dy * dy) > 0.00002;
  }

  /// Cantidad total de corazoncitos a mostrar: 1 si es soltero, 2 si es pareja (o visita activa).
  int get totalHearts => (isCouple || onlineOwners >= 2) ? 2 : 1;

  /// Cantidad de corazoncitos encendidos (el resto se dibuja gris sutil).
  int get litHearts => onlineOwners.clamp(1, totalHearts);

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

  void showChat(String text, {int? bubbleColor, String? senderId, DateTime? now}) {
    final clean = text.trim();
    if (clean.isEmpty) return;
    final refNow = now ?? DateTime.now();
    final key = (senderId != null && senderId.isNotEmpty) ? senderId : '_default';
    chatBubbles.removeWhere((b) => !refNow.isBefore(b.expiresAt) || b.senderId == key);
    chatBubbles.add(
      ParkChatBubble(
        senderId: key,
        text: clean,
        bubbleColor: bubbleColor,
        expiresAt: refNow.add(kChatBubbleDuration),
      ),
    );
    while (chatBubbles.length > 2) {
      chatBubbles.removeAt(0);
    }
  }

  /// Avanza la interpolación suave de caminata con saltitos y caduca los globos de chat.
  void step(double dt, DateTime now) {
    chatBubbles.removeWhere((b) => !now.isBefore(b.expiresAt));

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
      isCouple: map['isCouple'] == true,
      onlineOwners: (map['onlineOwners'] as num?)?.toInt() ?? 1,
      inGame: map['inGame'] == true,
      x: px,
      y: py,
    );
    final nowMs = DateTime.now().millisecondsSinceEpoch;
    final rawChats = map['chats'];
    if (rawChats is List && rawChats.isNotEmpty) {
      for (final item in rawChats) {
        if (item is Map) {
          final txt = (item['text'] as String?)?.trim() ?? '';
          final ts = (item['ts'] as num?)?.toInt();
          final col = (item['bubbleColor'] as num?)?.toInt();
          final sender = (item['senderId'] as String?) ?? '_default';
          if (txt.isNotEmpty && ts != null) {
            final age = nowMs - ts;
            if (age >= -5000 && age < kChatBubbleDuration.inMilliseconds) {
              pet.chatBubbles.add(
                ParkChatBubble(
                  senderId: sender,
                  text: txt,
                  bubbleColor: col,
                  expiresAt: DateTime.fromMillisecondsSinceEpoch(ts).add(kChatBubbleDuration),
                ),
              );
            }
          }
        }
      }
      while (pet.chatBubbles.length > 2) {
        pet.chatBubbles.removeAt(0);
      }
    } else {
      final rawChat = map['chat'] as String?;
      final rawTs = (map['chatTs'] as num?)?.toInt();
      final rawColor = (map['bubbleColor'] as num?)?.toInt();
      if (rawChat != null && rawChat.isNotEmpty && rawTs != null) {
        final chatAgeMs = nowMs - rawTs;
        if (chatAgeMs >= -5000 && chatAgeMs < kChatBubbleDuration.inMilliseconds) {
          pet.chatBubbles.add(
            ParkChatBubble(
              senderId: '_default',
              text: rawChat,
              bubbleColor: rawColor,
              expiresAt: DateTime.fromMillisecondsSinceEpoch(rawTs).add(kChatBubbleDuration),
            ),
          );
        }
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
