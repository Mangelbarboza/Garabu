import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

class ParkBubbleColorOption {
  final String name;
  final int value;

  const ParkBubbleColorOption(this.name, this.value);

  Color get color => Color(value);
}

/// Paleta curada y sutil para distinguir quién habla en el globo del Parquecito Comunal.
const List<ParkBubbleColorOption> kParkBubbleColorOptions = [
  ParkBubbleColorOption('Terracota', 0xFF8D5B4C),
  ParkBubbleColorOption('Azul cielo', 0xFF2E86AB),
  ParkBubbleColorOption('Rosa suave', 0xFFD86C8A),
  ParkBubbleColorOption('Verde salvia', 0xFF4F8A5B),
  ParkBubbleColorOption('Lavanda', 0xFF7E68A8),
  ParkBubbleColorOption('Ámbar miel', 0xFFD98A2B),
  ParkBubbleColorOption('Coral', 0xFFE0634F),
  ParkBubbleColorOption('Menta', 0xFF2E9E8F),
];

/// Resuelve el color efectivo del borde del globo: si aún no eligió uno en Ajustes,
/// asigna dos tonos distintos por defecto a cada miembro de la pareja.
int resolveParkBubbleColor({
  required int? savedColor,
  required bool isUser1,
}) {
  if (savedColor != null) return savedColor;
  return isUser1
      ? kParkBubbleColorOptions[0].value // Terracota
      : kParkBubbleColorOptions[1].value; // Azul cielo
}

final parkChatColorProvider =
    StateNotifierProvider<ParkChatColorNotifier, int?>((ref) {
  return ParkChatColorNotifier();
});

class ParkChatColorNotifier extends StateNotifier<int?> {
  static const String _prefKey = 'garabu_park_bubble_color_v1';

  ParkChatColorNotifier() : super(null) {
    _load();
  }

  Future<void> _load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final saved = prefs.getInt(_prefKey);
      if (saved != null) {
        state = saved;
      }
    } catch (_) {}
  }

  Future<void> setColor(int colorValue) async {
    state = colorValue;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setInt(_prefKey, colorValue);
    } catch (_) {}
  }
}
