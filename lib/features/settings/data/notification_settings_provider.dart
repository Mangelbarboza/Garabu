import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

class NotificationSettings {
  final bool hungerEnabled;
  final bool thirstEnabled;
  final bool sleepEnabled;
  final bool boredomEnabled;
  final bool lettersEnabled;
  final bool coupleGamesEnabled;
  final bool partnerActivityEnabled;

  const NotificationSettings({
    this.hungerEnabled = true,
    this.thirstEnabled = true,
    this.sleepEnabled = true,
    this.boredomEnabled = true,
    this.lettersEnabled = true,
    this.coupleGamesEnabled = true,
    this.partnerActivityEnabled = true,
  });

  NotificationSettings copyWith({
    bool? hungerEnabled,
    bool? thirstEnabled,
    bool? sleepEnabled,
    bool? boredomEnabled,
    bool? lettersEnabled,
    bool? coupleGamesEnabled,
    bool? partnerActivityEnabled,
  }) {
    return NotificationSettings(
      hungerEnabled: hungerEnabled ?? this.hungerEnabled,
      thirstEnabled: thirstEnabled ?? this.thirstEnabled,
      sleepEnabled: sleepEnabled ?? this.sleepEnabled,
      boredomEnabled: boredomEnabled ?? this.boredomEnabled,
      lettersEnabled: lettersEnabled ?? this.lettersEnabled,
      coupleGamesEnabled: coupleGamesEnabled ?? this.coupleGamesEnabled,
      partnerActivityEnabled: partnerActivityEnabled ?? this.partnerActivityEnabled,
    );
  }

  Map<String, dynamic> toMap() => {
        'hungerEnabled': hungerEnabled,
        'thirstEnabled': thirstEnabled,
        'sleepEnabled': sleepEnabled,
        'boredomEnabled': boredomEnabled,
        'lettersEnabled': lettersEnabled,
        'coupleGamesEnabled': coupleGamesEnabled,
        'partnerActivityEnabled': partnerActivityEnabled,
      };

  factory NotificationSettings.fromMap(Map<String, dynamic> map) {
    return NotificationSettings(
      hungerEnabled: map['hungerEnabled'] as bool? ?? true,
      thirstEnabled: map['thirstEnabled'] as bool? ?? true,
      sleepEnabled: map['sleepEnabled'] as bool? ?? true,
      boredomEnabled: map['boredomEnabled'] as bool? ?? true,
      lettersEnabled: map['lettersEnabled'] as bool? ?? true,
      coupleGamesEnabled: map['coupleGamesEnabled'] as bool? ?? true,
      partnerActivityEnabled: map['partnerActivityEnabled'] as bool? ?? true,
    );
  }
}

class NotificationSettingsNotifier extends StateNotifier<NotificationSettings> {
  static const String _prefsKey = 'garabu_notification_settings_v1';

  NotificationSettingsNotifier() : super(const NotificationSettings()) {
    _load();
  }

  Future<void> _load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_prefsKey);
      if (raw != null && raw.isNotEmpty) {
        final map = jsonDecode(raw) as Map<String, dynamic>;
        state = NotificationSettings.fromMap(map);
      }
    } catch (e) {
      debugPrint('Error cargando preferencias de notificaciones: $e');
    }
  }

  Future<void> _persist() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_prefsKey, jsonEncode(state.toMap()));
    } catch (e) {
      debugPrint('Error guardando preferencias de notificaciones: $e');
    }
  }

  void setHunger(bool value) {
    state = state.copyWith(hungerEnabled: value);
    _persist();
  }

  void setThirst(bool value) {
    state = state.copyWith(thirstEnabled: value);
    _persist();
  }

  void setSleep(bool value) {
    state = state.copyWith(sleepEnabled: value);
    _persist();
  }

  void setBoredom(bool value) {
    state = state.copyWith(boredomEnabled: value);
    _persist();
  }

  void setLetters(bool value) {
    state = state.copyWith(lettersEnabled: value);
    _persist();
  }

  void setCoupleGames(bool value) {
    state = state.copyWith(coupleGamesEnabled: value);
    _persist();
  }

  void setPartnerActivity(bool value) {
    state = state.copyWith(partnerActivityEnabled: value);
    _persist();
  }
}

final notificationSettingsProvider =
    StateNotifierProvider<NotificationSettingsNotifier, NotificationSettings>((ref) {
  return NotificationSettingsNotifier();
});
