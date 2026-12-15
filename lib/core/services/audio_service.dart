import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../features/settings/data/audio_settings_provider.dart';

enum GarabuSfx {
  tap('audio/sfx_tap.wav'),
  coin('audio/sfx_coin.wav'),
  pet('audio/sfx_pet.wav'),
  eat('audio/sfx_eat.wav'),
  merge('audio/sfx_merge.wav'),
  bomb('audio/sfx_bomb.wav'),
  win('audio/sfx_win.wav'),
  clack('audio/sfx_clack.wav'),
  splash('audio/sfx_splash.wav');

  final String assetPath;
  const GarabuSfx(this.assetPath);
}

final audioServiceProvider = Provider<AudioService>((ref) {
  final service = AudioService(ref);
  ref.listen<AudioSettingsState>(audioSettingsProvider, (_, next) {
    service.applySettings(next);
  });
  ref.onDispose(service.dispose);
  return service;
});

class AudioService {
  final Ref _ref;
  AudioPlayer? _bgmPlayer;

  /// Un reproductor dedicado y precargado POR cada SFX:
  /// jamás vuelve a llamar `setSource(AssetSource)` en caliente, eliminando
  /// por completo el leak nativo de Android SoundPool que congelaba la app.
  final Map<GarabuSfx, AudioPlayer> _sfxPlayers = {};
  final Map<GarabuSfx, Future<AudioPlayer?>> _sfxInitFutures = {};
  final Set<GarabuSfx> _sfxInFlight = {};
  final Map<GarabuSfx, int> _lastSfxAtMs = {};
  final Map<GarabuSfx, double> _lastSfxVol = {};

  // Motor continuo sutil para Garabu Colinas (loop sin cortes + RPM fluidas)
  AudioPlayer? _enginePlayer;
  bool _engineActive = false;
  bool _engineUpdating = false;
  int _lastEngineUpdateMs = 0;
  double _lastEngineRate = 0.82;
  double _lastEngineVol = 0.0;

  bool _bgmStarted = false;
  bool _isBackgrounded = false;
  bool _isSleepingDuck = false;
  int _lastPetSfxMs = 0;

  static final AudioContext _sfxAudioContext = AudioContext(
    android: const AudioContextAndroid(
      isSpeakerphoneOn: false,
      stayAwake: false,
      contentType: AndroidContentType.sonification,
      usageType: AndroidUsageType.game,
      audioFocus: AndroidAudioFocus.none,
    ),
    iOS: AudioContextIOS(
      category: AVAudioSessionCategory.ambient,
    ),
  );

  AudioService(this._ref);

  AudioSettingsState get _settings => _ref.read(audioSettingsProvider);

  double get _computedBgmVolume {
    final base = _settings.effectiveMusicVolume * 0.45; // Sutil y relajante
    return (_isSleepingDuck ? base * 0.45 : base).clamp(0.0, 1.0);
  }

  Future<void> ensureBgmStarted() async {
    if (_isBackgrounded) return;
    final targetVol = _computedBgmVolume;
    if (targetVol <= 0.001) return;

    try {
      _bgmPlayer ??= AudioPlayer(playerId: 'garabu_bgm');
      if (!_bgmStarted) {
        await _bgmPlayer!.setAudioContext(_sfxAudioContext);
        await _bgmPlayer!.setReleaseMode(ReleaseMode.loop);
        await _bgmPlayer!.setVolume(targetVol);
        await _bgmPlayer!.play(AssetSource('audio/bgm_cozy.wav'));
        _bgmStarted = true;
      } else if (_bgmPlayer!.state != PlayerState.playing) {
        await _bgmPlayer!.setVolume(targetVol);
        await _bgmPlayer!.resume();
      }
    } catch (e) {
      debugPrint('BGM pendiente de interacción: $e');
    }
  }

  Future<void> applySettings(AudioSettingsState settings) async {
    try {
      final vol = _computedBgmVolume;
      if (vol <= 0.001) {
        if (_bgmPlayer != null && _bgmStarted) {
          await _bgmPlayer!.pause();
        }
      } else {
        if (_bgmPlayer != null && _bgmStarted && !_isBackgrounded) {
          await _bgmPlayer!.setVolume(vol);
          if (_bgmPlayer!.state != PlayerState.playing) {
            await _bgmPlayer!.resume();
          }
        } else if (!_isBackgrounded) {
          await ensureBgmStarted();
        }
      }
      if (_engineActive && _enginePlayer != null) {
        final sfxVol = settings.effectiveSoundVolume;
        if (sfxVol <= 0.001) {
          await _enginePlayer!.setVolume(0.0);
        } else {
          await _enginePlayer!.setVolume((_lastEngineVol * sfxVol).clamp(0.0, 0.45));
        }
      }
    } catch (_) {}
  }

  Future<void> setSleepingDuck(bool isSleeping) async {
    if (_isSleepingDuck == isSleeping) return;
    _isSleepingDuck = isSleeping;
    try {
      if (_bgmPlayer != null && _bgmStarted) {
        await _bgmPlayer!.setVolume(_computedBgmVolume);
      }
    } catch (_) {}
  }

  Future<void> onAppLifecycleChanged(bool isResumed) async {
    _isBackgrounded = !isResumed;
    try {
      if (_isBackgrounded) {
        await _bgmPlayer?.pause();
        if (_engineActive) {
          await _enginePlayer?.pause();
        }
      } else {
        if (_computedBgmVolume > 0.001) {
          await ensureBgmStarted();
        }
        if (_engineActive) {
          await _enginePlayer?.resume();
        }
      }
    } catch (_) {}
  }

  Future<AudioPlayer?> _getOrInitSfxPlayer(GarabuSfx sfx) {
    final existing = _sfxPlayers[sfx];
    if (existing != null) return Future.value(existing);
    return _sfxInitFutures.putIfAbsent(sfx, () async {
      try {
        final p = AudioPlayer(playerId: 'garabu_sfx_${sfx.name}');
        await p.setAudioContext(_sfxAudioContext);
        if (!kIsWeb) {
          await p.setPlayerMode(PlayerMode.lowLatency);
        }
        await p.setReleaseMode(ReleaseMode.stop);
        await p.setSource(AssetSource(sfx.assetPath));
        _sfxPlayers[sfx] = p;
        return p;
      } catch (_) {
        _sfxInitFutures.remove(sfx);
        return null;
      }
    });
  }

  Future<void> playSfx(GarabuSfx sfx) async {
    if (_isBackgrounded) return;
    final vol = (_settings.effectiveSoundVolume * 0.65).clamp(0.0, 1.0);
    if (vol <= 0.001) return;

    // Anti-saturación por SFX y bloqueo de llamadas solapadas al canal nativo
    final nowMs = DateTime.now().millisecondsSinceEpoch;
    final prevMs = _lastSfxAtMs[sfx] ?? 0;
    if (nowMs - prevMs < 85) return;
    if (_sfxInFlight.contains(sfx)) return;
    _lastSfxAtMs[sfx] = nowMs;
    _sfxInFlight.add(sfx);

    try {
      final player = await _getOrInitSfxPlayer(sfx);
      if (player == null) return;
      final prevVol = _lastSfxVol[sfx];
      if (prevVol == null || (prevVol - vol).abs() > 0.02) {
        _lastSfxVol[sfx] = vol;
        await player.setVolume(vol);
      }
      // En lowLatency precargado, stop + resume dispara el SoundPool ya cargado en RAM
      // sin recargar el asset ni filtrar memoria nativa.
      await player.stop();
      await player.resume();
    } catch (_) {
      // Ignorar en entornos de prueba sin canal de audio nativo
    } finally {
      _sfxInFlight.remove(sfx);
    }
  }

  /// Inicia el sonido continuo y sutil del motor del carrito (sin cortes entre ciclos).
  Future<void> startEngineLoop() async {
    _engineActive = true;
    if (_isBackgrounded) return;
    final sfxScale = _settings.effectiveSoundVolume;
    if (sfxScale <= 0.001) return;
    try {
      if (_enginePlayer == null) {
        final p = AudioPlayer(playerId: 'garabu_colinas_engine');
        await p.setAudioContext(_sfxAudioContext);
        await p.setPlayerMode(PlayerMode.mediaPlayer);
        await p.setReleaseMode(ReleaseMode.loop);
        await p.setSource(AssetSource('audio/sfx_engine_loop.wav'));
        _enginePlayer = p;
      }
      _lastEngineRate = 0.80;
      _lastEngineVol = 0.16;
      await _enginePlayer!.setVolume((_lastEngineVol * sfxScale).clamp(0.0, 0.45));
      try {
        await _enginePlayer!.setPlaybackRate(_lastEngineRate);
      } catch (_) {}
      await _enginePlayer!.resume();
    } catch (_) {}
  }

  /// Modula las RPM y fuerza del motor de forma continua (~11 Hz máx para 0 sobrecarga).
  void updateEngineLoop({
    required double speed01,
    required bool accelerating,
    required bool braking,
  }) {
    if (!_engineActive || _isBackgrounded || _enginePlayer == null) return;
    final sfxScale = _settings.effectiveSoundVolume;
    if (sfxScale <= 0.001) return;
    final nowMs = DateTime.now().millisecondsSinceEpoch;
    if (nowMs - _lastEngineUpdateMs < 90 || _engineUpdating) return;
    _lastEngineUpdateMs = nowMs;

    final clampedSpd = speed01.clamp(0.0, 1.0);
    final targetRate = (0.76 +
            clampedSpd * 0.82 +
            (accelerating ? 0.28 : (braking ? 0.08 : 0.0)))
        .clamp(0.72, 1.88);
    final targetBaseVol = accelerating
        ? (0.24 + clampedSpd * 0.14)
        : (0.12 + clampedSpd * 0.07);

    // Suavizado exponencial para que el sonido del motor suba y baje fluido sin saltos
    final nextRate = _lastEngineRate + (targetRate - _lastEngineRate) * 0.42;
    final nextBaseVol = _lastEngineVol + (targetBaseVol - _lastEngineVol) * 0.42;

    if ((nextRate - _lastEngineRate).abs() < 0.015 &&
        (nextBaseVol - _lastEngineVol).abs() < 0.01) {
      return;
    }

    _lastEngineRate = nextRate;
    _lastEngineVol = nextBaseVol;
    _engineUpdating = true;

    () async {
      try {
        if (!_engineActive || _enginePlayer == null) return;
        await _enginePlayer!.setVolume((nextBaseVol * sfxScale).clamp(0.0, 0.45));
        await _enginePlayer!.setPlaybackRate(nextRate);
      } catch (_) {
      } finally {
        _engineUpdating = false;
      }
    }();
  }

  /// Detiene por completo el motor al terminar o salir de Garabu Colinas.
  Future<void> stopEngineLoop() async {
    _engineActive = false;
    _engineUpdating = false;
    try {
      await _enginePlayer?.pause();
    } catch (_) {}
  }

  Future<void> playTap() async {
    hapticSelection();
    await playSfx(GarabuSfx.tap);
  }

  Future<void> playCoin() async {
    hapticLight();
    await playSfx(GarabuSfx.coin);
  }

  Future<void> playPet() async {
    final now = DateTime.now().millisecondsSinceEpoch;
    if (now - _lastPetSfxMs < 420) return;
    _lastPetSfxMs = now;
    hapticLight();
    await playSfx(GarabuSfx.pet);
  }

  Future<void> playEat() async {
    hapticLight();
    await playSfx(GarabuSfx.eat);
  }

  Future<void> playMerge() async {
    hapticLight();
    await playSfx(GarabuSfx.merge);
  }

  Future<void> playBomb() async {
    hapticMedium();
    await playSfx(GarabuSfx.bomb);
  }

  Future<void> playWin() async {
    hapticMedium();
    await playSfx(GarabuSfx.win);
  }

  Future<void> playClack() async {
    hapticLight();
    await playSfx(GarabuSfx.clack);
  }

  Future<void> playSplash() async {
    hapticLight();
    await playSfx(GarabuSfx.splash);
  }

  void hapticSelection() {
    if (!_settings.hapticsEnabled || kIsWeb) return;
    try {
      HapticFeedback.selectionClick();
    } catch (_) {}
  }

  void hapticLight() {
    if (!_settings.hapticsEnabled || kIsWeb) return;
    try {
      HapticFeedback.lightImpact();
    } catch (_) {}
  }

  void hapticMedium() {
    if (!_settings.hapticsEnabled || kIsWeb) return;
    try {
      HapticFeedback.mediumImpact();
    } catch (_) {}
  }

  void dispose() {
    _engineActive = false;
    _bgmPlayer?.dispose();
    _enginePlayer?.dispose();
    for (final p in _sfxPlayers.values) {
      p.dispose();
    }
    _sfxPlayers.clear();
  }
}
