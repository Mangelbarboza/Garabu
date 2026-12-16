import 'dart:async';
import 'dart:math';
import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../features/settings/data/audio_settings_provider.dart';

enum GarabuBgmTrack {
  intro('audio/bgm_intro.mp3'),
  principal1('audio/bgm_principal_1.mp3'),
  principal2('audio/bgm_principal_2.mp3'),
  chill('audio/bgm_chill.mp3'),
  chaos('audio/bgm_caos.mp3'),
  chaos2('audio/bgm_caos_2.mp3'),
  chaos3('audio/bgm_caos_3.mp3'),
  chaos4('audio/bgm_caos_4.mp3'),
  clouds('audio/bgm_nubes.mp3');

  final String assetPath;
  const GarabuBgmTrack(this.assetPath);
}

enum GameMusicMode {
  chill,  // Juegos tranquilos default (también fase inicial de juegos escalables)
  clouds, // Juegos de cielo / nubes (Brinca Nubes, Salto Garabu, Esquiva Lluvia)
  chaos,  // Juegos frenéticos (Corta Frutas, Pulgas, Hockey, Pong, Reflejos, 2v2)
}

enum GarabuSfx {
  tap('audio/sfx_tap.wav'),
  coin('audio/sfx_coin.wav'),
  pet('audio/sfx_pet.wav'),
  eat('audio/sfx_eat.wav'),
  merge('audio/sfx_merge.wav'),
  bomb('audio/sfx_bomb.wav'),
  win('audio/sfx_win.wav'),
  clack('audio/sfx_clack.wav'),
  splash('audio/sfx_splash.wav'),
  jump('audio/sfx_jump.wav'),
  crack('audio/sfx_crack.wav'),
  slice('audio/sfx_slice.wav'),
  pop('audio/sfx_pop.wav'),
  whoosh('audio/sfx_whoosh.wav'),
  bounce('audio/sfx_bounce.wav'),
  powerup('audio/sfx_powerup.wav'),
  whistle('audio/sfx_whistle.wav'),
  tick('audio/sfx_tick.wav'),
  combo('audio/sfx_combo.wav');

  final String assetPath;
  const GarabuSfx(this.assetPath);
}

class ChaosVisualState {
  final int level; // 0 = normal, 1..4 = intensidad creciente
  final String? label; // Motivo real del cambio (ej: "3,000 m", "¡Punto de Partido!")
  final bool showBanner;
  final int pulseId;

  const ChaosVisualState({
    this.level = 0,
    this.label,
    this.showBanner = false,
    this.pulseId = 0,
  });
}

class _BgmDeck {
  final AudioPlayer player;
  GarabuBgmTrack? track;
  GarabuBgmTrack? preloadedTrack;
  bool looping = false;
  double fadeGain = 0.0; // 0..1 multiplicado por targetBgmVolume
  double startGain = 0.0;
  double targetGain = 0.0;
  int fadeElapsedMs = 0;
  int fadeDurationMs = 0;
  bool stopAfterFade = false;
  bool endingFadeTriggered = false;
  Duration? duration;
  StreamSubscription<Duration>? durSub;
  StreamSubscription<Duration>? posSub;
  StreamSubscription<void>? completeSub;

  _BgmDeck(String id) : player = AudioPlayer(playerId: id);

  bool get isFading => fadeDurationMs > 0 && fadeElapsedMs < fadeDurationMs;

  void beginFade({
    required double to,
    required int durationMs,
    bool stopOnFinish = false,
  }) {
    startGain = fadeGain;
    targetGain = to.clamp(0.0, 1.0);
    fadeElapsedMs = 0;
    fadeDurationMs = max(1, durationMs);
    stopAfterFade = stopOnFinish;
  }

  void dispose() {
    durSub?.cancel();
    posSub?.cancel();
    completeSub?.cancel();
    player.dispose();
  }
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
  final Random _rng = Random();

  // Dos decks alternos para fades y crossfades 100% suaves sin cortes
  _BgmDeck? _deckA;
  _BgmDeck? _deckB;
  int _activeDeckIdx = 0;
  Timer? _fadeTicker;
  Timer? _ambientTimer;
  Timer? _preloadTimer;

  bool _introStarted = false;
  bool _introFinished = false;
  GarabuBgmTrack? _lastPrincipalTrack;
  bool _inGameMusic = false;
  int _musicSessionCounter = 0;
  int _activeGameSessionId = 0;
  int _chaosPulseId = 0;
  GarabuBgmTrack? _currentGameTrack;

  /// Estado visual y táctil de Caos activo (nivel 0..4 + motivo real del cambio).
  final ValueNotifier<ChaosVisualState> chaosStateNotifier =
      ValueNotifier<ChaosVisualState>(const ChaosVisualState());
  int get currentChaosLevel => chaosStateNotifier.value.level;

  /// Un reproductor dedicado y precargado POR cada SFX:
  /// jamás vuelve a llamar `setSource(AssetSource)` en caliente, eliminando
  /// por completo el leak nativo de Android SoundPool.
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

  bool _isBackgrounded = false;
  bool _isSleepingDuck = false;
  int _lastPetSfxMs = 0;
  bool _disposed = false;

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
    final base = _settings.effectiveMusicVolume * 0.50;
    return (_isSleepingDuck ? base * 0.42 : base).clamp(0.0, 1.0);
  }

  _BgmDeck? get _activeDeck => _activeDeckIdx == 0 ? _deckA : _deckB;

  Future<void> _ensureDecks() async {
    if (_deckA != null && _deckB != null) return;
    _deckA = _BgmDeck('garabu_bgm_a');
    _deckB = _BgmDeck('garabu_bgm_b');
    for (final deck in [_deckA!, _deckB!]) {
      try {
        await deck.player.setAudioContext(_sfxAudioContext);
      } catch (_) {}
      deck.durSub = deck.player.onDurationChanged.listen((d) {
        deck.duration = d;
      });
      deck.posSub = deck.player.onPositionChanged.listen((pos) {
        _onDeckPosition(deck, pos);
      });
      deck.completeSub = deck.player.onPlayerComplete.listen((_) {
        _onDeckComplete(deck);
      });
    }
  }

  void _onDeckPosition(_BgmDeck deck, Duration pos) {
    if (_disposed || deck.looping || deck.endingFadeTriggered || deck.track == null) return;
    final dur = deck.duration;
    if (dur == null || dur.inMilliseconds < 4000) return;

    final remainingMs = dur.inMilliseconds - pos.inMilliseconds;
    // Fade-out suave automático al final de Intro (~2.6s) y Principal 1/2 (~3.4s)
    final fadeWindowMs = deck.track == GarabuBgmTrack.intro ? 2600 : 3400;
    if (remainingMs <= fadeWindowMs && remainingMs > 120) {
      deck.endingFadeTriggered = true;
      deck.beginFade(
        to: 0.0,
        durationMs: remainingMs.clamp(600, fadeWindowMs),
        stopOnFinish: false,
      );
      _ensureFadeTicker();
    }
  }

  void _onDeckComplete(_BgmDeck deck) {
    if (_disposed || deck.looping) return;
    final finishedTrack = deck.track;
    deck.track = null;
    deck.fadeGain = 0.0;
    deck.endingFadeTriggered = false;
    deck.duration = null;

    if (_inGameMusic || _isBackgrounded) return;

    if (finishedTrack == GarabuBgmTrack.intro) {
      _introFinished = true;
      // Después de Intro: silencio de 5 a 10 segundos y luego suena Principal 1 o 2
      final waitSec = 5 + _rng.nextInt(6);
      _scheduleAmbientMenuTrack(Duration(seconds: waitSec));
    } else if (finishedTrack == GarabuBgmTrack.principal1 ||
        finishedTrack == GarabuBgmTrack.principal2) {
      // Estilo Minecraft: pausa silenciosa tranquila de 16 a 36 segundos antes de la siguiente pista
      final waitSec = 16 + _rng.nextInt(21);
      _scheduleAmbientMenuTrack(Duration(seconds: waitSec));
    }
  }

  void _scheduleAmbientMenuTrack(Duration delay) {
    _ambientTimer?.cancel();
    if (_disposed || _inGameMusic) return;
    _ambientTimer = Timer(delay, () {
      if (_disposed || _inGameMusic || _isBackgrounded) return;
      if (_computedBgmVolume <= 0.001) {
        // Si está silenciado, reintentar más tarde sin molestar
        _scheduleAmbientMenuTrack(const Duration(seconds: 15));
        return;
      }
      final next = _pickNextPrincipalTrack();
      _playOnFreshDeck(
        track: next,
        looping: false,
        fadeInMs: 2200,
        fadeOutOldMs: 1200,
      );
    });
  }

  GarabuBgmTrack _pickNextPrincipalTrack() {
    if (_lastPrincipalTrack == null) {
      _lastPrincipalTrack = _rng.nextBool()
          ? GarabuBgmTrack.principal1
          : GarabuBgmTrack.principal2;
      return _lastPrincipalTrack!;
    }
    // 72% probabilidad de alternar pista y 28% aleatorio libre para sentirse orgánico
    final switchTrack = _rng.nextDouble() < 0.72;
    if (switchTrack) {
      _lastPrincipalTrack = _lastPrincipalTrack == GarabuBgmTrack.principal1
          ? GarabuBgmTrack.principal2
          : GarabuBgmTrack.principal1;
    }
    return _lastPrincipalTrack!;
  }

  void _ensureFadeTicker() {
    if (_fadeTicker != null || _disposed) return;
    const stepMs = 50;
    _fadeTicker = Timer.periodic(const Duration(milliseconds: stepMs), (_) {
      if (_disposed) {
        _fadeTicker?.cancel();
        _fadeTicker = null;
        return;
      }
      bool anyActiveFade = false;
      final master = _computedBgmVolume;
      for (final deck in [_deckA, _deckB]) {
        if (deck == null || !deck.isFading) continue;
        deck.fadeElapsedMs += stepMs;
        final rawT = (deck.fadeElapsedMs / deck.fadeDurationMs).clamp(0.0, 1.0);
        // Curva smoothstep para que el fade sea imperceptible y musical
        final smoothT = rawT * rawT * (3.0 - 2.0 * rawT);
        deck.fadeGain = deck.startGain + (deck.targetGain - deck.startGain) * smoothT;
        final vol = (deck.fadeGain * master).clamp(0.0, 1.0);
        deck.player.setVolume(vol).catchError((_) {});

        if (rawT < 1.0) {
          anyActiveFade = true;
        } else {
          deck.fadeDurationMs = 0;
          if (deck.stopAfterFade) {
            deck.stopAfterFade = false;
            deck.track = null;
            deck.preloadedTrack = null;
            deck.duration = null;
            deck.endingFadeTriggered = false;
            deck.player.stop().catchError((_) {});
          }
        }
      }
      if (!anyActiveFade) {
        _fadeTicker?.cancel();
        _fadeTicker = null;
      }
    });
  }

  Future<bool> _playOnFreshDeck({
    required GarabuBgmTrack track,
    required bool looping,
    required int fadeInMs,
    required int fadeOutOldMs,
  }) async {
    if (_disposed || _isBackgrounded) return false;
    final master = _computedBgmVolume;
    if (master <= 0.001) return false;

    try {
      await _ensureDecks();
      final prevDeck = _activeDeck;
      if (prevDeck != null && prevDeck.track != null) {
        prevDeck.beginFade(
          to: 0.0,
          durationMs: fadeOutOldMs,
          stopOnFinish: true,
        );
      }

      _activeDeckIdx = _activeDeckIdx == 0 ? 1 : 0;
      final nextDeck = _activeDeck!;
      final alreadyPreloaded = nextDeck.preloadedTrack == track && nextDeck.looping == looping;
      nextDeck.track = track;
      nextDeck.preloadedTrack = null;
      nextDeck.looping = looping;
      nextDeck.duration = null;
      nextDeck.endingFadeTriggered = false;
      nextDeck.fadeGain = 0.0;
      nextDeck.stopAfterFade = false;

      if (alreadyPreloaded) {
        // Cero extracción de MP3 ni inicialización de códec en caliente -> 0 lag al cambiar de pista!
        await nextDeck.player.setVolume(0.0);
        await nextDeck.player.resume();
      } else {
        await nextDeck.player.stop();
        await nextDeck.player.setReleaseMode(looping ? ReleaseMode.loop : ReleaseMode.stop);
        await nextDeck.player.setVolume(0.0);
        await nextDeck.player.play(AssetSource(track.assetPath));
      }

      nextDeck.beginFade(to: 1.0, durationMs: fadeInMs, stopOnFinish: false);
      _ensureFadeTicker();
      return true;
    } catch (e) {
      debugPrint('BGM pendiente de interacción ($track): $e');
      return false;
    }
  }

  /// Precarga silenciosamente la siguiente pista de Caos en el deck inactivo para que
  /// cuando llegue el hito el cambio sea instantáneo sin micro-lag de decodificación MP3.
  void _schedulePreloadNextChaos(int sessionId, int nextChaosLevel) {
    _preloadTimer?.cancel();
    if (_disposed || _isBackgrounded || nextChaosLevel < 1 || nextChaosLevel > 4) return;
    if (_computedBgmVolume <= 0.001) return;

    final targetTrack = switch (nextChaosLevel) {
      1 => GarabuBgmTrack.chaos,
      2 => GarabuBgmTrack.chaos2,
      3 => GarabuBgmTrack.chaos3,
      _ => GarabuBgmTrack.chaos4,
    };

    _preloadTimer = Timer(const Duration(milliseconds: 1700), () async {
      if (_disposed || !_inGameMusic || sessionId != _activeGameSessionId || _isBackgrounded) {
        return;
      }
      try {
        await _ensureDecks();
        final standby = _activeDeckIdx == 0 ? _deckB : _deckA;
        if (standby == null || standby.track != null || standby.isFading) return;
        if (standby.preloadedTrack == targetTrack) return;
        await standby.player.setReleaseMode(ReleaseMode.loop);
        await standby.player.setVolume(0.0);
        await standby.player.setSource(AssetSource(targetTrack.assetPath));
        standby.looping = true;
        standby.preloadedTrack = targetTrack;
      } catch (_) {}
    });
  }

  /// Al abrir la app por primera vez: siempre reproduce `Intro` con fade-in y fade-out suave,
  /// y tras 5–10s inicia el ciclo estilo Minecraft con `Principal 1` y `Principal 2`.
  Future<void> ensureBgmStarted() async {
    if (_disposed || _isBackgrounded || _inGameMusic) return;
    if (_computedBgmVolume <= 0.001) return;

    if (!_introStarted) {
      final ok = await _playOnFreshDeck(
        track: GarabuBgmTrack.intro,
        looping: false,
        fadeInMs: 1200,
        fadeOutOldMs: 400,
      );
      if (ok) {
        _introStarted = true;
      }
      return;
    }

    // Si ya pasó Intro y el usuario desmuteó o volvió, reanudar el deck si estaba pausado
    final active = _activeDeck;
    if (active != null && active.track != null && active.player.state == PlayerState.paused) {
      try {
        await active.player.setVolume((active.fadeGain * _computedBgmVolume).clamp(0.0, 1.0));
        await active.player.resume();
      } catch (_) {}
    } else if (_introFinished && (active == null || active.track == null) && _ambientTimer == null) {
      _scheduleAmbientMenuTrack(Duration(seconds: 5 + _rng.nextInt(6)));
    }
  }

  /// Inicia música de minijuego (Tranquilos default, Nubes o Caos) haciendo fade suave.
  /// Devuelve un `sessionId` que debe pasarse a `escalateToChaos` y `returnToMenuMusic`.
  int enterGameMusic(GameMusicMode mode) {
    _ambientTimer?.cancel();
    _ambientTimer = null;
    _inGameMusic = true;
    _introStarted = true;
    _introFinished = true;
    _musicSessionCounter += 1;
    final sessionId = _musicSessionCounter;
    _activeGameSessionId = sessionId;

    final track = switch (mode) {
      GameMusicMode.chill => GarabuBgmTrack.chill,
      GameMusicMode.clouds => GarabuBgmTrack.clouds,
      GameMusicMode.chaos => GarabuBgmTrack.chaos,
    };
    _currentGameTrack = track;
    chaosStateNotifier.value = ChaosVisualState(
      level: mode == GameMusicMode.chaos ? 1 : 0,
      showBanner: false,
      pulseId: _chaosPulseId,
    );

    _playOnFreshDeck(
      track: track,
      looping: true,
      fadeInMs: 1100,
      fadeOutOldMs: 750,
    );
    // Precargar la siguiente pista de Caos en segundo plano cuando el deck inactivo quede libre
    _schedulePreloadNextChaos(sessionId, mode == GameMusicMode.chaos ? 2 : 1);
    return sessionId;
  }

  /// Crossfade dinámico sin lag hacia niveles progresivos de Caos (1..4), mostrando
  /// el motivo real del cambio (ej. "3,000 m", "¡Punto de Partido!"), vibración y efectos.
  void setChaosLevel(int sessionId, int level, {String? label}) {
    if (_disposed || !_inGameMusic || sessionId != _activeGameSessionId) return;
    final clamped = level.clamp(0, 4);
    if (clamped == 0) {
      chaosStateNotifier.value = const ChaosVisualState(level: 0);
      return;
    }

    final targetTrack = switch (clamped) {
      1 => GarabuBgmTrack.chaos,
      2 => GarabuBgmTrack.chaos2,
      3 => GarabuBgmTrack.chaos3,
      _ => GarabuBgmTrack.chaos4,
    };

    final prevLevel = chaosStateNotifier.value.level;
    if (clamped != prevLevel) {
      _chaosPulseId++;
      chaosStateNotifier.value = ChaosVisualState(
        level: clamped,
        label: label,
        showBanner: label != null && label.trim().isNotEmpty,
        pulseId: _chaosPulseId,
      );
      if (clamped > prevLevel) {
        triggerChaosHaptics(clamped);
        if (clamped >= 3) {
          playCombo();
        } else {
          playPowerUp();
        }
      }
    }

    if (_currentGameTrack != targetTrack) {
      _currentGameTrack = targetTrack;
      _playOnFreshDeck(
        track: targetTrack,
        looping: true,
        fadeInMs: 1350,
        fadeOutOldMs: 1250,
      );
    }

    if (clamped < 4) {
      _schedulePreloadNextChaos(sessionId, clamped + 1);
    }
  }

  /// Crossfade dinámico suave hacia `Caos` nivel 1 cuando un juego tranquilo/nubes se pone intenso.
  void escalateToChaos(int sessionId, {String? label}) {
    setChaosLevel(sessionId, 1, label: label);
  }

  /// Al salir de un minijuego, apaga suavemente su música y vuelve al modo Minecraft del menú.
  void returnToMenuMusic(int sessionId) {
    if (_disposed || sessionId != _activeGameSessionId) return;
    _preloadTimer?.cancel();
    _preloadTimer = null;
    _inGameMusic = false;
    _currentGameTrack = null;
    chaosStateNotifier.value = const ChaosVisualState(level: 0);

    for (final deck in [_deckA, _deckB]) {
      if (deck != null && deck.track != null) {
        deck.beginFade(to: 0.0, durationMs: 1050, stopOnFinish: true);
      }
    }
    _ensureFadeTicker();

    // Silencio natural de 6 a 12 segundos antes de que reaparezca Principal 1 o 2
    _scheduleAmbientMenuTrack(Duration(seconds: 6 + _rng.nextInt(7)));
  }

  Future<void> applySettings(AudioSettingsState settings) async {
    try {
      final vol = _computedBgmVolume;
      if (vol <= 0.001) {
        for (final deck in [_deckA, _deckB]) {
          if (deck != null && deck.track != null) {
            await deck.player.pause();
          }
        }
      } else {
        bool resumedAny = false;
        for (final deck in [_deckA, _deckB]) {
          if (deck != null && deck.track != null && !_isBackgrounded) {
            final gain = deck.fadeGain <= 0.01 && !deck.isFading ? 1.0 : deck.fadeGain;
            deck.fadeGain = gain;
            await deck.player.setVolume((gain * vol).clamp(0.0, 1.0));
            if (deck.player.state != PlayerState.playing) {
              await deck.player.resume();
            }
            resumedAny = true;
          }
        }
        if (!resumedAny && !_isBackgrounded) {
          if (_inGameMusic && _currentGameTrack != null) {
            await _playOnFreshDeck(
              track: _currentGameTrack!,
              looping: true,
              fadeInMs: 900,
              fadeOutOldMs: 400,
            );
          } else {
            await ensureBgmStarted();
          }
        }
      }
      if (_engineActive && _enginePlayer != null) {
        final sfxVol = settings.effectiveSoundVolume;
        await _enginePlayer!.setVolume(
          sfxVol <= 0.001 ? 0.0 : (_lastEngineVol * sfxVol).clamp(0.0, 0.45),
        );
      }
    } catch (_) {}
  }

  Future<void> setSleepingDuck(bool isSleeping) async {
    if (_isSleepingDuck == isSleeping) return;
    _isSleepingDuck = isSleeping;
    try {
      final vol = _computedBgmVolume;
      for (final deck in [_deckA, _deckB]) {
        if (deck != null && deck.track != null) {
          await deck.player.setVolume((deck.fadeGain * vol).clamp(0.0, 1.0));
        }
      }
    } catch (_) {}
  }

  Future<void> onAppLifecycleChanged(bool isResumed) async {
    _isBackgrounded = !isResumed;
    try {
      if (_isBackgrounded) {
        _ambientTimer?.cancel();
        _ambientTimer = null;
        await _deckA?.player.pause();
        await _deckB?.player.pause();
        if (_engineActive) {
          await _enginePlayer?.pause();
        }
      } else {
        if (_computedBgmVolume > 0.001) {
          final active = _activeDeck;
          if (active != null && active.track != null) {
            await active.player.setVolume((active.fadeGain * _computedBgmVolume).clamp(0.0, 1.0));
            await active.player.resume();
          } else if (_inGameMusic && _currentGameTrack != null) {
            await _playOnFreshDeck(
              track: _currentGameTrack!,
              looping: true,
              fadeInMs: 800,
              fadeOutOldMs: 300,
            );
          } else {
            await ensureBgmStarted();
          }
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
    if (_disposed || _isBackgrounded) return;
    final vol = (_settings.effectiveSoundVolume * 0.68).clamp(0.0, 1.0);
    if (vol <= 0.001) return;

    final nowMs = DateTime.now().millisecondsSinceEpoch;
    final prevMs = _lastSfxAtMs[sfx] ?? 0;
    if (nowMs - prevMs < 80) return;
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

  Future<void> stopEngineLoop() async {
    _engineActive = false;
    _engineUpdating = false;
    try {
      await _enginePlayer?.pause();
    } catch (_) {}
  }

  // ─── SFX DE IDENTIDAD AUDITIVA GARABU ────────────────────────────────────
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

  Future<void> playJump() async {
    hapticLight();
    await playSfx(GarabuSfx.jump);
  }

  Future<void> playCrack() async {
    hapticMedium();
    await playSfx(GarabuSfx.crack);
  }

  Future<void> playSlice() async {
    hapticLight();
    await playSfx(GarabuSfx.slice);
  }

  Future<void> playPop() async {
    hapticSelection();
    await playSfx(GarabuSfx.pop);
  }

  Future<void> playWhoosh() async {
    hapticLight();
    await playSfx(GarabuSfx.whoosh);
  }

  Future<void> playBounce() async {
    hapticLight();
    await playSfx(GarabuSfx.bounce);
  }

  Future<void> playPowerUp() async {
    hapticMedium();
    await playSfx(GarabuSfx.powerup);
  }

  Future<void> playWhistle() async {
    hapticMedium();
    await playSfx(GarabuSfx.whistle);
  }

  Future<void> playTick() async {
    hapticSelection();
    await playSfx(GarabuSfx.tick);
  }

  Future<void> playCombo() async {
    hapticLight();
    await playSfx(GarabuSfx.combo);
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

  void hapticHeavy() {
    if (!_settings.hapticsEnabled || kIsWeb) return;
    try {
      HapticFeedback.heavyImpact();
    } catch (_) {}
  }

  /// Patrón rítmico de vibración escalado según el nivel de Caos (1..4).
  void triggerChaosHaptics(int level) {
    if (!_settings.hapticsEnabled || kIsWeb || level <= 0) return;
    final clamped = level.clamp(1, 4);
    if (clamped == 1) {
      hapticMedium();
      return;
    }
    () async {
      for (int i = 0; i < clamped; i++) {
        if (_disposed || chaosStateNotifier.value.level < clamped) break;
        if (clamped >= 3 || i == clamped - 1) {
          hapticHeavy();
        } else {
          hapticMedium();
        }
        if (i < clamped - 1) {
          await Future.delayed(Duration(milliseconds: clamped >= 4 ? 75 : 95));
        }
      }
    }();
  }

  void dispose() {
    _disposed = true;
    _fadeTicker?.cancel();
    _ambientTimer?.cancel();
    _preloadTimer?.cancel();
    _engineActive = false;
    chaosStateNotifier.dispose();
    _deckA?.dispose();
    _deckB?.dispose();
    _enginePlayer?.dispose();
    for (final p in _sfxPlayers.values) {
      p.dispose();
    }
    _sfxPlayers.clear();
  }
}

/// Helper limpio para que cualquier minijuego gestione su música (Tranquilos, Nubes o Caos),
/// escale dinámicamente por los 4 niveles de Caos y vuelva con fade suave al menú.
class GameMusicHandle {
  final AudioService _audio;
  final GameMusicMode initialMode;
  int _sessionId;
  int _chaosLevel;

  GameMusicHandle._(this._audio, this.initialMode, this._sessionId, this._chaosLevel);

  factory GameMusicHandle.start(WidgetRef ref, GameMusicMode mode) {
    final audio = ref.read(audioServiceProvider);
    final id = audio.enterGameMusic(mode);
    return GameMusicHandle._(
      audio,
      mode,
      id,
      mode == GameMusicMode.chaos ? 1 : 0,
    );
  }

  int get chaosLevel => _chaosLevel;

  /// Sube el nivel de Caos progresivamente (1 → 2 → 3 → 4) con crossfade sin lag,
  /// vibración, efectos visuales y etiqueta explicando el motivo real del cambio.
  void setChaosLevel(int level, {String? label}) {
    final clamped = level.clamp(1, 4);
    if (clamped <= _chaosLevel || _sessionId == 0) return;
    _chaosLevel = clamped;
    _audio.setChaosLevel(_sessionId, clamped, label: label);
  }

  void escalateToChaos({String? label}) => setChaosLevel(1, label: label);

  void resetToInitial() {
    final baseLevel = initialMode == GameMusicMode.chaos ? 1 : 0;
    if (_chaosLevel == baseLevel) return;
    _chaosLevel = baseLevel;
    _sessionId = _audio.enterGameMusic(initialMode);
  }

  void dispose() {
    if (_sessionId != 0) {
      _audio.returnToMenuMusic(_sessionId);
      _sessionId = 0;
    }
  }
}
