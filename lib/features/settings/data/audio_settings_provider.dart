import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

class AudioSettingsState {
  final double musicVolume; // 0.0 a 1.0
  final double soundVolume; // 0.0 a 1.0
  final bool isMusicMuted;
  final bool isSoundMuted;
  final bool hapticsEnabled;

  const AudioSettingsState({
    this.musicVolume = 0.8,
    this.soundVolume = 0.9,
    this.isMusicMuted = false,
    this.isSoundMuted = false,
    this.hapticsEnabled = true,
  });

  double get effectiveMusicVolume => isMusicMuted ? 0.0 : musicVolume;
  double get effectiveSoundVolume => isSoundMuted ? 0.0 : soundVolume;

  AudioSettingsState copyWith({
    double? musicVolume,
    double? soundVolume,
    bool? isMusicMuted,
    bool? isSoundMuted,
    bool? hapticsEnabled,
  }) {
    return AudioSettingsState(
      musicVolume: musicVolume ?? this.musicVolume,
      soundVolume: soundVolume ?? this.soundVolume,
      isMusicMuted: isMusicMuted ?? this.isMusicMuted,
      isSoundMuted: isSoundMuted ?? this.isSoundMuted,
      hapticsEnabled: hapticsEnabled ?? this.hapticsEnabled,
    );
  }

  Map<String, dynamic> toMap() => {
        'musicVolume': musicVolume,
        'soundVolume': soundVolume,
        'isMusicMuted': isMusicMuted,
        'isSoundMuted': isSoundMuted,
        'hapticsEnabled': hapticsEnabled,
      };

  factory AudioSettingsState.fromMap(Map<String, dynamic> map) {
    return AudioSettingsState(
      musicVolume: (map['musicVolume'] as num?)?.toDouble() ?? 0.8,
      soundVolume: (map['soundVolume'] as num?)?.toDouble() ?? 0.9,
      isMusicMuted: map['isMusicMuted'] as bool? ?? false,
      isSoundMuted: map['isSoundMuted'] as bool? ?? false,
      hapticsEnabled: map['hapticsEnabled'] as bool? ?? true,
    );
  }
}

class AudioSettingsNotifier extends StateNotifier<AudioSettingsState> {
  static const String _prefsKey = 'garabu_audio_settings_v1';

  AudioSettingsNotifier() : super(const AudioSettingsState()) {
    _load();
  }

  Future<void> _load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_prefsKey);
      if (raw != null && raw.isNotEmpty) {
        state = AudioSettingsState.fromMap(jsonDecode(raw) as Map<String, dynamic>);
      }
    } catch (e) {
      debugPrint('Error cargando ajustes de audio: $e');
    }
  }

  Future<void> _persist() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_prefsKey, jsonEncode(state.toMap()));
    } catch (e) {
      debugPrint('Error guardando ajustes de audio: $e');
    }
  }

  void setMusicVolume(double volume) {
    final clamped = volume.clamp(0.0, 1.0);
    state = state.copyWith(
      musicVolume: clamped,
      isMusicMuted: clamped == 0.0,
    );
    _persist();
  }

  void setSoundVolume(double volume) {
    final clamped = volume.clamp(0.0, 1.0);
    state = state.copyWith(
      soundVolume: clamped,
      isSoundMuted: clamped == 0.0,
    );
    _persist();
  }

  void toggleMusicMute() {
    state = state.copyWith(isMusicMuted: !state.isMusicMuted);
    _persist();
  }

  void toggleSoundMute() {
    state = state.copyWith(isSoundMuted: !state.isSoundMuted);
    _persist();
  }

  void setHapticsEnabled(bool enabled) {
    state = state.copyWith(hapticsEnabled: enabled);
    _persist();
  }
}

final audioSettingsProvider =
    StateNotifierProvider<AudioSettingsNotifier, AudioSettingsState>((ref) {
  return AudioSettingsNotifier();
});
