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
  win('audio/sfx_win.wav');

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
  final List<AudioPlayer> _sfxPool = [];
  int _sfxCursor = 0;

  bool _bgmStarted = false;
  bool _isBackgrounded = false;
  bool _isSleepingDuck = false;
  int _lastPetSfxMs = 0;
  final Map<GarabuSfx, int> _lastSfxAtMs = {};
  bool _sfxPoolConfigured = false;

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
        await _bgmPlayer!.setReleaseMode(ReleaseMode.loop);
        await _bgmPlayer!.setVolume(targetVol);
        await _bgmPlayer!.play(AssetSource('audio/bgm_cozy.wav'));
        _bgmStarted = true;
      } else if (_bgmPlayer!.state != PlayerState.playing) {
        await _bgmPlayer!.setVolume(targetVol);
        await _bgmPlayer!.resume();
      }
    } catch (e) {
      // Silencioso en tests o si el navegador bloquea autoplay hasta el primer toque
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
      } else if (_computedBgmVolume > 0.001) {
        await ensureBgmStarted();
      }
    } catch (_) {}
  }

  Future<void> _ensureSfxPool() async {
    if (_sfxPoolConfigured && _sfxPool.isNotEmpty) return;
    _sfxPoolConfigured = true;
    final ctx = AudioContext(
      android: const AudioContextAndroid(
        isSpeakerphoneOn: false,
        stayAwake: false,
        contentType: AndroidContentType.sonification,
        usageType: AndroidUsageType.game,
        audioFocus: AndroidAudioFocus.none,
      ),
      iOS: AudioContextIOS(
        category: AVAudioSessionCategory.ambient,
        options: const {AVAudioSessionOptions.mixWithOthers},
      ),
    );
    for (int i = 0; i < 6; i++) {
      final p = AudioPlayer(playerId: 'garabu_sfx_$i');
      try {
        await p.setAudioContext(ctx);
        await p.setPlayerMode(PlayerMode.lowLatency);
      } catch (_) {}
      _sfxPool.add(p);
    }
  }

  Future<void> playSfx(GarabuSfx sfx) async {
    final vol = (_settings.effectiveSoundVolume * 0.65).clamp(0.0, 1.0);
    if (vol <= 0.001) return;

    // Anti-saturación suave para el mismo SFX sin cortar otros sonidos (ej. gasolina + fruta)
    final nowMs = DateTime.now().millisecondsSinceEpoch;
    final prevMs = _lastSfxAtMs[sfx] ?? 0;
    if (nowMs - prevMs < 60) return;
    _lastSfxAtMs[sfx] = nowMs;

    try {
      await _ensureSfxPool();
      // Elegir un reproductor libre si hay disponible para no cortar un SFX que sigue sonando
      AudioPlayer? chosen;
      for (int i = 0; i < _sfxPool.length; i++) {
        final candidate = _sfxPool[(_sfxCursor + i) % _sfxPool.length];
        if (candidate.state != PlayerState.playing) {
          chosen = candidate;
          _sfxCursor = (_sfxCursor + i + 1) % _sfxPool.length;
          break;
        }
      }
      chosen ??= _sfxPool[_sfxCursor++ % _sfxPool.length];
      await chosen.setVolume(vol);
      await chosen.play(AssetSource(sfx.assetPath));
    } catch (_) {
      // Ignorar en entornos de prueba sin canal de audio nativo
    }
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
    if (now - _lastPetSfxMs < 420) return; // Evita saturación al acariciar rápido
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
    _bgmPlayer?.dispose();
    for (final p in _sfxPool) {
      p.dispose();
    }
  }
}
