import 'dart:convert';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../../core/l10n/app_strings.dart';

const _kQuickPhrasesPrefKey = 'garabu_park_quick_phrases_v1';

const List<String> kDefaultParkQuickPhrasesEs = [
  '¡Hola!',
  '♥',
  'Jaja',
  '¡Qué lindo!',
  '★',
];

const List<String> kDefaultParkQuickPhrasesEn = [
  'Hi!',
  '♥',
  'Haha',
  'So cute!',
  '★',
];

List<String> localizeParkQuickPhrases(List<String> raw, {required bool isEn}) {
  if (!isEn) return raw;
  const esToEn = {
    '¡Hola!': 'Hi!',
    'Jaja': 'Haha',
    '¡Qué lindo!': 'So cute!',
  };
  return raw.map((p) => esToEn[p] ?? p).toList();
}

final localizedParkQuickPhrasesProvider = Provider<List<String>>((ref) {
  final raw = ref.watch(parkQuickPhrasesProvider);
  final isEn = ref.watch(appStringsProvider).isEn;
  return localizeParkQuickPhrases(raw, isEn: isEn);
});

class ParkQuickPhrasesNotifier extends StateNotifier<List<String>> {
  ParkQuickPhrasesNotifier() : super(kDefaultParkQuickPhrasesEs) {
    _load();
  }

  Future<void> _load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_kQuickPhrasesPrefKey);
      if (raw != null && raw.isNotEmpty) {
        final decoded = jsonDecode(raw);
        if (decoded is List) {
          final list = decoded
              .map((e) => e.toString().trim())
              .where((e) => e.isNotEmpty)
              .take(6)
              .toList();
          if (list.isNotEmpty) {
            state = list;
          }
        }
      }
    } catch (_) {}
  }

  Future<void> savePhrases(List<String> next) async {
    final cleaned = next
        .map((e) => e.trim())
        .where((e) => e.isNotEmpty)
        .map((e) => e.length > 40 ? e.substring(0, 40) : e)
        .take(6)
        .toList();
    if (cleaned.isEmpty) return;
    state = cleaned;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_kQuickPhrasesPrefKey, jsonEncode(cleaned));
    } catch (_) {}
  }
}

final parkQuickPhrasesProvider =
    StateNotifierProvider<ParkQuickPhrasesNotifier, List<String>>((ref) {
  return ParkQuickPhrasesNotifier();
});
