import 'dart:async';
import 'dart:math';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/l10n/app_strings.dart';
import '../../core/services/audio_service.dart';
import '../../core/services/offline_sync_service.dart';
import '../../core/theme/garabu_theme.dart';
import '../../core/utils/image_utils.dart';
import '../../core/widgets/garabu_image.dart';
import '../../core/widgets/notebook_background.dart';
import '../auth/data/auth_repository.dart';
import '../canvas/presentation/widgets/eye_widget.dart';
import '../lobby/data/lobby_repository.dart';
import '../lobby/domain/couple_model.dart';
import '../pet/data/pet_repository.dart';
import '../pet/domain/pet_model.dart';

enum GarabutoType {
  fruit,
  star,
  heart,
  bomb,
}

class FallingGarabuto {
  final UniqueKey id = UniqueKey();
  final GarabutoType type;
  final String? fruitKey; // 'banano', 'manzana', 'pera', 'naranja', 'uva', 'pina'
  double x; // 0.0 a 1.0
  double y; // 0.0 a 1.0
  final double speed;
  final double rotation;

  FallingGarabuto({
    required this.type,
    this.fruitKey,
    required this.x,
    required this.y,
    required this.speed,
    required this.rotation,
  });

  int get points {
    switch (type) {
      case GarabutoType.fruit:
        return 10;
      case GarabutoType.heart:
        return 20;
      case GarabutoType.star:
        return 30;
      case GarabutoType.bomb:
        return 0;
    }
  }

  Color get accentColor {
    switch (type) {
      case GarabutoType.fruit:
        return GarabuTheme.primaryBrown;
      case GarabutoType.heart:
        return const Color(0xFFE91E63);
      case GarabutoType.star:
        return const Color(0xFFFFB300);
      case GarabutoType.bomb:
        return const Color(0xFF263238);
    }
  }
}

class ScorePopup {
  final UniqueKey id = UniqueKey();
  final Offset position;
  final String text;
  final Color color;
  double opacity = 1.0;
  double offsetY = 0.0;

  ScorePopup({
    required this.position,
    required this.text,
    required this.color,
  });
}

String formatStopwatchSeconds(int totalSeconds) {
  final mins = (totalSeconds ~/ 60).toString().padLeft(2, '0');
  final secs = (totalSeconds % 60).toString().padLeft(2, '0');
  return '$mins:$secs';
}

class AtrapaGarabutosScreen extends ConsumerStatefulWidget {
  final PetModel pet;
  final CoupleModel? couple;

  const AtrapaGarabutosScreen({
    super.key,
    required this.pet,
    this.couple,
  });

  @override
  ConsumerState<AtrapaGarabutosScreen> createState() => _AtrapaGarabutosScreenState();
}

class _AtrapaGarabutosScreenState extends ConsumerState<AtrapaGarabutosScreen>
    with SingleTickerProviderStateMixin {
  final Random _random = Random();
  Timer? _gameTimer;
  Timer? _stopwatchTimer;
  Timer? _reactionResetTimer;

  static const int _maxHearts = 3;
  static const int _maxHalfLives = 6; // 2 medias vidas = 1 corazón entero

  int _score = 0;
  int _halfLives = _maxHalfLives;
  int _elapsedSeconds = 0;
  int _msSinceLastSpawn = 0;
  bool _isPlaying = true;
  double _basketNormalizedX = 0.5;
  final List<FallingGarabuto> _items = [];
  final List<ScorePopup> _popups = [];

  final Map<String, Uint8List> _decodedFruitBytes = {};

  PetEmotion _petReactionEmotion = PetEmotion.happy;
  bool _isBombShaking = false;
  bool _isHoldingTouch = false;

  bool get _isItemCloseToMouth {
    for (final it in _items) {
      if (it.type != GarabutoType.bomb &&
          it.y > 0.65 &&
          it.y < 0.88 &&
          (it.x - _basketNormalizedX).abs() < 0.18) {
        return true;
      }
    }
    return false;
  }

  @override
  void initState() {
    super.initState();
    _music = GameMusicHandle.start(ref, GameMusicMode.chill);
    for (final key in kRequiredFruitGameKeys) {
      final raw = widget.pet.drawnFruits[key];
      if (raw != null && raw.isNotEmpty) {
        final bytes = decodeDataUri(raw);
        if (bytes != null) {
          _decodedFruitBytes[key] = bytes;
        }
      }
    }
    _startGame();
  }

  late final GameMusicHandle _music;

  @override
  void dispose() {
    _gameTimer?.cancel();
    _stopwatchTimer?.cancel();
    _reactionResetTimer?.cancel();
    _music.dispose();
    super.dispose();
  }

  /// Dificultad progresiva: empieza lento (0.0) y escala suavemente con el tiempo y puntaje.
  double get _difficultyFactor {
    final byTime = _elapsedSeconds / 90.0; // alcanza 1.0 al 1:30 y sigue subiendo suavemente
    final byScore = _score / 600.0;
    return (byTime * 0.65 + byScore * 0.35).clamp(0.0, 2.2);
  }

  int get _currentSpawnIntervalMs {
    return (920 - (_difficultyFactor * 235) - (_music.chaosLevel * 32)).round().clamp(240, 920);
  }

  void _startGame() {
    _music.resetToInitial();
    _score = 0;
    _halfLives = _maxHalfLives;
    _elapsedSeconds = 0;
    _msSinceLastSpawn = 0;
    _isPlaying = true;
    _items.clear();
    _popups.clear();
    _petReactionEmotion = PetEmotion.happy;
    _isBombShaking = false;

    _gameTimer?.cancel();
    _gameTimer = Timer.periodic(const Duration(milliseconds: 20), (timer) {
      if (!_isPlaying) return;
      _msSinceLastSpawn += 20;
      if (_msSinceLastSpawn >= _currentSpawnIntervalMs) {
        _msSinceLastSpawn = 0;
        _spawnGarabuto();
      }
      _updatePhysics();
    });

    _stopwatchTimer?.cancel();
    _stopwatchTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) {
        timer.cancel();
        return;
      }
      if (_isPlaying) {
        setState(() => _elapsedSeconds++);
      }
    });
  }

  void _spawnGarabuto() {
    final diff = _difficultyFactor;
    final s = ref.read(appStringsProvider);
    if (diff >= 2.00) {
      _music.setChaosLevel(4, label: s.tr('¡Velocidad Máx!', 'Max Speed!'));
    } else if (diff >= 1.60) {
      _music.setChaosLevel(3, label: s.tr('¡Tormenta!', 'Storm!'));
    } else if (diff >= 1.15) {
      _music.setChaosLevel(2, label: s.tr('¡Lluvia Intensa!', 'Heavy Rain!'));
    } else if (diff >= 0.65) {
      _music.setChaosLevel(1, label: s.tr('¡Más Rápido!', 'Faster!'));
    }
    final chaos = _music.chaosLevel;
    final bombChance = (0.12 + diff * 0.07 + chaos * 0.025).clamp(0.12, 0.34);
    // Más probabilidad de corazón si faltan vidas
    final heartChance = _halfLives < _maxHalfLives ? 0.11 : 0.04;
    const starChance = 0.08;

    final randVal = _random.nextDouble();
    GarabutoType chosenType;
    String? fruitKey;

    if (randVal < bombChance) {
      chosenType = GarabutoType.bomb;
    } else if (randVal < bombChance + heartChance) {
      chosenType = GarabutoType.heart;
    } else if (randVal < bombChance + heartChance + starChance) {
      chosenType = GarabutoType.star;
    } else {
      chosenType = GarabutoType.fruit;
      fruitKey = kRequiredFruitGameKeys[_random.nextInt(kRequiredFruitGameKeys.length)];
    }

    // Empieza lento (~0.0052) y acelera progresivamente + empuje real por cada nivel de Caos
    final baseSpeed = 0.0052 + (diff * 0.0044);
    final speed = ((baseSpeed + _random.nextDouble() * 0.0032) * (1.0 + chaos * 0.11))
        .clamp(0.0048, 0.024);
    final rotation = (_random.nextDouble() - 0.5) * 0.35;

    _items.add(
      FallingGarabuto(
        type: chosenType,
        fruitKey: fruitKey,
        x: 0.1 + (_random.nextDouble() * 0.8),
        y: -0.06,
        speed: speed,
        rotation: rotation,
      ),
    );
  }

  void _updatePhysics() {
    if (!mounted) return;

    final caughtIndices = <int>[];
    final expiredIndices = <int>[];
    bool triggerGameOver = false;

    for (int i = 0; i < _items.length; i++) {
      final item = _items[i];
      item.y += item.speed;

      // Colisión con la mascota (y: 0.76 a 0.91)
      if (item.y >= 0.76 && item.y <= 0.91) {
        final distanceX = (item.x - _basketNormalizedX).abs();
        if (distanceX < 0.145) {
          caughtIndices.add(i);

          if (item.type == GarabutoType.bomb) {
            ref.read(audioServiceProvider).playBomb();
            _halfLives = max(0, _halfLives - 2);
            _petReactionEmotion = PetEmotion.sad;
            _isBombShaking = true;
            _popups.add(ScorePopup(
              position: Offset(item.x, 0.74),
              text: '-1 vida',
              color: const Color(0xFFD32F2F),
            ));
            _reactionResetTimer?.cancel();
            _reactionResetTimer = Timer(const Duration(milliseconds: 700), () {
              if (mounted) {
                setState(() {
                  _isBombShaking = false;
                  _petReactionEmotion = PetEmotion.happy;
                });
              }
            });
            if (_halfLives <= 0) {
              triggerGameOver = true;
            }
          } else if (item.type == GarabutoType.heart) {
            ref.read(audioServiceProvider).playPowerUp();
            if (_halfLives < _maxHalfLives) {
              _halfLives = min(_maxHalfLives, _halfLives + 2);
              _popups.add(ScorePopup(
                position: Offset(item.x, 0.74),
                text: '+1 vida',
                color: const Color(0xFFE91E63),
              ));
            } else {
              _score += item.points;
              _popups.add(ScorePopup(
                position: Offset(item.x, 0.74),
                text: '+${item.points}',
                color: const Color(0xFFE91E63),
              ));
            }
            _petReactionEmotion = PetEmotion.happy;
          } else {
            if (item.type == GarabutoType.star) {
              ref.read(audioServiceProvider).playCombo();
            } else {
              ref.read(audioServiceProvider).playPop();
            }
            _score += item.points;
            _petReactionEmotion = PetEmotion.happy;
            _popups.add(ScorePopup(
              position: Offset(item.x, 0.74),
              text: '+${item.points}',
              color: item.accentColor,
            ));
          }
        }
      } else if (item.y > 0.99) {
        expiredIndices.add(i);
        // Si se pasa una fruta sin atraparla, resta medio corazón (2 frutas perdidas = 1 corazón entero)
        if (item.type == GarabutoType.fruit) {
          _halfLives = max(0, _halfLives - 1);
          ref.read(audioServiceProvider).playCrack();
          _petReactionEmotion = PetEmotion.sad;
          _popups.add(ScorePopup(
            position: Offset(item.x.clamp(0.12, 0.88), 0.90),
            text: '-½',
            color: const Color(0xFFD84315),
          ));
          _reactionResetTimer?.cancel();
          _reactionResetTimer = Timer(const Duration(milliseconds: 520), () {
            if (mounted) {
              setState(() => _petReactionEmotion = PetEmotion.happy);
            }
          });
          if (_halfLives <= 0) {
            triggerGameOver = true;
          }
        }
      }
    }

    for (final p in _popups) {
      p.offsetY -= 0.004;
      p.opacity = (p.opacity - 0.035).clamp(0.0, 1.0);
    }
    _popups.removeWhere((p) => p.opacity <= 0.05);

    final toRemove = {...caughtIndices, ...expiredIndices}.toList()
      ..sort((a, b) => b.compareTo(a));
    for (final idx in toRemove) {
      if (idx < _items.length) {
        _items.removeAt(idx);
      }
    }

    setState(() {});

    if (triggerGameOver) {
      _endGame();
    }
  }

  Future<void> _endGame() async {
    if (!_isPlaying) return;
    setState(() => _isPlaying = false);
    _gameTimer?.cancel();
    _stopwatchTimer?.cancel();

    final earnedCoins = (8 + (_score / 60.0).round()).clamp(8, 25);
    final authUser = ref.read(currentUserProvider);
    final userId = authUser?.id ?? widget.couple?.user1Id;
    final s = ref.read(appStringsProvider);

    final offlineNotifier = ValueNotifier<bool>(false);
    bool notifierDisposed = false;
    unawaited(
      ref
          .read(offlineSyncServiceProvider)
          .submitSoloGameReward(
            petRepo: ref.read(petRepositoryProvider),
            lobbyRepo: ref.read(lobbyRepositoryProvider),
            reward: PendingSoloReward(
              petId: widget.pet.id,
              coupleId: widget.couple?.id,
              userId: userId,
              gameKey: 'atrapa_garabutos',
              score: _score,
              extraRecordKey: 'atrapa_garabutos_time',
              extraRecordValue: _elapsedSeconds,
              coins: earnedCoins,
              exp: 40,
              createdAt: DateTime.now(),
            ),
          )
          .then((savedOffline) {
            if (!notifierDisposed) offlineNotifier.value = savedOffline;
            return savedOffline;
          })
          .catchError((_) => false),
    );

    if (!mounted) {
      notifierDisposed = true;
      offlineNotifier.dispose();
      return;
    }

    final u1 = widget.couple?.user1Name ?? s.tr('Jugador 1', 'Player 1');
    final u2 = widget.couple?.user2Name ?? s.tr('Pareja', 'Partner');
    final recU1 = max(
      widget.couple?.gameRecords['atrapa_garabutos_${widget.couple?.user1Id}'] ?? 0,
      userId == widget.couple?.user1Id ? _score : 0,
    );
    final recU2 = max(
      widget.couple?.gameRecords['atrapa_garabutos_${widget.couple?.user2Id}'] ?? 0,
      userId == widget.couple?.user2Id ? _score : 0,
    );
    final timeU1 = max(
      widget.couple?.gameRecords['atrapa_garabutos_time_${widget.couple?.user1Id}'] ?? 0,
      userId == widget.couple?.user1Id ? _elapsedSeconds : 0,
    );
    final timeU2 = max(
      widget.couple?.gameRecords['atrapa_garabutos_time_${widget.couple?.user2Id}'] ?? 0,
      userId == widget.couple?.user2Id ? _elapsedSeconds : 0,
    );

    await showDialog(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => AlertDialog(
        backgroundColor: GarabuTheme.paperWhite,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
        title: Row(
          children: [
            const Icon(Icons.emoji_events_rounded, color: Color(0xFFFFA000), size: 28),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                s.tr('¡Fin de la Partida!', 'Game Over!'),
                style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 18),
              ),
            ),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              '$_score',
              style: const TextStyle(
                fontSize: 42,
                fontWeight: FontWeight.bold,
                color: GarabuTheme.primaryBrown,
              ),
            ),
            Text(
              s.tr(
                'Puntos · Tiempo: ${formatStopwatchSeconds(_elapsedSeconds)}',
                'Points · Time: ${formatStopwatchSeconds(_elapsedSeconds)}',
              ),
              style: const TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: GarabuTheme.textSecondary,
              ),
            ),
            const SizedBox(height: 14),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              decoration: BoxDecoration(
                color: const Color(0xFFFFF8E1),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: const Color(0xFFFFD54F)),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const Icon(Icons.monetization_on_rounded, color: Color(0xFFFFA000), size: 20),
                  const SizedBox(width: 6),
                  Text(
                    s.tr('+$earnedCoins Monedas · +40 EXP', '+$earnedCoins Coins · +40 EXP'),
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.bold,
                      color: Color(0xFFE65100),
                    ),
                  ),
                ],
              ),
            ),
            if (widget.couple != null) ...[
              const SizedBox(height: 12),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: GarabuTheme.warmSand),
                ),
                child: Column(
                  children: [
                    Text(
                      s.tr('Récords', 'Records'),
                      style: const TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.bold,
                        color: GarabuTheme.textSecondary,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      '$u1: $recU1 pts (${formatStopwatchSeconds(timeU1)})',
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.bold,
                        color: GarabuTheme.deepEspresso,
                      ),
                    ),
                    if (!widget.couple!.isSoloMode) ...[
                      const SizedBox(height: 2),
                      Text(
                        '$u2: $recU2 pts (${formatStopwatchSeconds(timeU2)})',
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.bold,
                          color: GarabuTheme.deepEspresso,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ],
            ValueListenableBuilder<bool>(
              valueListenable: offlineNotifier,
              builder: (_, savedOffline, __) {
                if (!savedOffline) return const SizedBox.shrink();
                return Padding(
                  padding: const EdgeInsets.only(top: 10),
                  child: Text(
                    s.tr(
                      'Modo sin conexión: tus monedas se sincronizarán al recuperar internet.',
                      'Offline mode: your coins will sync when back online.',
                    ),
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      fontSize: 11.5,
                      color: Color(0xFF0277BD),
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                );
              },
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () {
              Navigator.of(ctx).pop();
              Navigator.of(context).pop();
            },
            child: Text(
              s.tr('Volver a Casa', 'Back Home'),
              style: const TextStyle(color: GarabuTheme.textSecondary),
            ),
          ),
          ElevatedButton(
            onPressed: () {
              Navigator.of(ctx).pop();
              _startGame();
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: GarabuTheme.primaryBrown,
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
            ),
            child: Text(
              s.tr('Reintentar', 'Retry'),
              style: const TextStyle(fontWeight: FontWeight.bold),
            ),
          ),
        ],
      ),
    );
    notifierDisposed = true;
    offlineNotifier.dispose();
  }

  Widget _buildFallingItemWidget(FallingGarabuto item) {
    if (item.type == GarabutoType.fruit && item.fruitKey != null) {
      final bytes = _decodedFruitBytes[item.fruitKey!];
      final rawUrl = widget.pet.drawnFruits[item.fruitKey!];
      return SizedBox(
        width: 48,
        height: 48,
        child: bytes != null
            ? Image.memory(bytes, fit: BoxFit.contain, gaplessPlayback: true)
            : (rawUrl != null && rawUrl.isNotEmpty)
                ? GarabuImage(imageUrl: rawUrl, fit: BoxFit.contain)
                : const Icon(Icons.eco_rounded, color: GarabuTheme.primaryBrown, size: 30),
      );
    }

    IconData icon;
    if (item.type == GarabutoType.bomb) {
      icon = Icons.dangerous_rounded;
    } else if (item.type == GarabutoType.heart) {
      icon = Icons.favorite_rounded;
    } else {
      icon = Icons.star_rounded;
    }

    return Container(
      width: 42,
      height: 42,
      decoration: BoxDecoration(
        color: item.accentColor.withValues(alpha: 0.18),
        shape: BoxShape.circle,
        border: Border.all(color: item.accentColor, width: 2),
        boxShadow: [
          BoxShadow(
            color: item.accentColor.withValues(alpha: 0.25),
            blurRadius: 6,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Center(
        child: Icon(icon, color: item.accentColor, size: 22),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.of(context).size;
    final u1 = widget.couple?.user1Name ?? 'P1';
    final u2 = widget.couple?.user2Name ?? 'P2';
    final recU1 = widget.couple?.gameRecords['atrapa_garabutos_${widget.couple?.user1Id}'] ?? 0;
    final recU2 = widget.couple?.gameRecords['atrapa_garabutos_${widget.couple?.user2Id}'] ?? 0;

    return Scaffold(
      backgroundColor: GarabuTheme.background,
      body: SafeArea(
        child: Stack(
          children: [
            const NotebookBackground(),

            // Controles de movimiento manteniendo clic o dedo (estables en móvil y PC)
            Listener(
              behavior: HitTestBehavior.opaque,
              onPointerDown: (event) {
                _isHoldingTouch = true;
                final normalized = (event.localPosition.dx / size.width).clamp(0.08, 0.92);
                setState(() => _basketNormalizedX = normalized);
              },
              onPointerMove: (event) {
                if (_isHoldingTouch) {
                  final normalized = (event.localPosition.dx / size.width).clamp(0.08, 0.92);
                  setState(() => _basketNormalizedX = normalized);
                }
              },
              onPointerUp: (_) => _isHoldingTouch = false,
              onPointerCancel: (_) => _isHoldingTouch = false,
              child: SizedBox(
                width: size.width,
                height: size.height,
                child: Stack(
                  children: [
                    // Frutas dibujadas, corazones, estrellas y bombas cayendo
                    for (final item in _items)
                      Positioned(
                        left: item.x * size.width - 24,
                        top: item.y * size.height - 24,
                        child: Transform.rotate(
                          angle: item.rotation,
                          child: _buildFallingItemWidget(item),
                        ),
                      ),

                    // Popups flotantes
                    for (final popup in _popups)
                      Positioned(
                        left: popup.position.dx * size.width - 24,
                        top: (popup.position.dy + popup.offsetY) * size.height,
                        child: Opacity(
                          opacity: popup.opacity,
                          child: Text(
                            popup.text,
                            style: TextStyle(
                              fontSize: 17,
                              fontWeight: FontWeight.bold,
                              color: popup.color,
                              shadows: [
                                Shadow(
                                  color: Colors.white.withValues(alpha: 0.92),
                                  blurRadius: 4,
                                  offset: const Offset(0, 1),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),

                    // Mascota grande con ojos reactivos, boca y ropa equipada
                    Positioned(
                      left: (_basketNormalizedX * size.width) - 48,
                      top: (size.height * 0.74) - 20,
                      child: Transform.translate(
                        offset: Offset(
                          _isBombShaking ? (_random.nextDouble() - 0.5) * 12 : 0,
                          0,
                        ),
                        child: SizedBox(
                          width: 92,
                          height: 92,
                          child: Stack(
                            clipBehavior: Clip.none,
                            children: [
                              GarabuImage(
                                imageUrl: widget.pet.bodyImageUrl,
                                width: 92,
                                height: 92,
                                fit: BoxFit.contain,
                              ),
                              StaticEyeOverlay(
                                position: widget.pet.eyesConfig.leftEye,
                                canvasSize: const Size(92, 92),
                                color: Color(widget.pet.eyesConfig.color),
                                hasEyelashes: widget.pet.eyesConfig.hasEyelashes,
                                isLeft: true,
                                emotion: _petReactionEmotion,
                                isHappy: false,
                              ),
                              StaticEyeOverlay(
                                position: widget.pet.eyesConfig.rightEye,
                                canvasSize: const Size(92, 92),
                                color: Color(widget.pet.eyesConfig.color),
                                hasEyelashes: widget.pet.eyesConfig.hasEyelashes,
                                isLeft: false,
                                emotion: _petReactionEmotion,
                                isHappy: false,
                              ),
                              Positioned(
                                left: widget.pet.eyesConfig.resolvedMouth.x * 92 - (92 * 32 / 340) / 2,
                                top: widget.pet.eyesConfig.resolvedMouth.y * 92 - (92 * 32 / 340) * 0.28,
                                child: MouthWidget(
                                  size: 92 * (32.0 / 340.0),
                                  isOpen: _isItemCloseToMouth,
                                  emotion: _petReactionEmotion,
                                ),
                              ),
                              for (final id in widget.pet.resolvedEquippedGarmentIds)
                                ...widget.pet.closet
                                    .where((g) => g.id == id && g.imageUrl.isNotEmpty)
                                    .map((garment) {
                                  const scaleFactor = 92.0 / 340.0;
                                  return Transform.translate(
                                    offset: Offset(
                                      garment.offsetX * scaleFactor,
                                      garment.offsetY * scaleFactor,
                                    ),
                                    child: Transform.rotate(
                                      angle: garment.rotation,
                                      child: Transform.scale(
                                        scale: garment.scale,
                                        child: GarabuImage(
                                          imageUrl: garment.imageUrl,
                                          width: 92,
                                          height: 92,
                                          fit: BoxFit.contain,
                                        ),
                                      ),
                                    ),
                                  );
                                }),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),

            // HUD Superior: Cerrar, Vidas (3 corazones), Cronómetro y Puntos
            Positioned(
              top: 10,
              left: 12,
              right: 12,
              child: Column(
                children: [
                  Row(
                    children: [
                      IconButton(
                        icon: const Icon(Icons.close_rounded, color: GarabuTheme.deepEspresso),
                        style: IconButton.styleFrom(
                          backgroundColor: Colors.white.withValues(alpha: 0.9),
                        ),
                        onPressed: () {
                          _gameTimer?.cancel();
                          _stopwatchTimer?.cancel();
                          Navigator.of(context).pop();
                        },
                      ),
                      const SizedBox(width: 8),
                      // 3 Vidas (Corazones)
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.92),
                          borderRadius: BorderRadius.circular(18),
                          border: Border.all(color: GarabuTheme.warmSand),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: List.generate(_maxHearts, (index) {
                            final heartUnits = (_halfLives - index * 2).clamp(0, 2);
                            if (heartUnits == 2) {
                              return const Padding(
                                padding: EdgeInsets.symmetric(horizontal: 2),
                                child: Icon(
                                  Icons.favorite_rounded,
                                  color: Color(0xFFE91E63),
                                  size: 19,
                                ),
                              );
                            }
                            if (heartUnits == 1) {
                              return const Padding(
                                padding: EdgeInsets.symmetric(horizontal: 2),
                                child: SizedBox(
                                  width: 19,
                                  height: 19,
                                  child: Stack(
                                    children: [
                                      Icon(
                                        Icons.favorite_border_rounded,
                                        color: Color(0xFFE91E63),
                                        size: 19,
                                      ),
                                      ClipRect(
                                        clipper: _LeftHalfClipper(),
                                        child: Icon(
                                          Icons.favorite_rounded,
                                          color: Color(0xFFE91E63),
                                          size: 19,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              );
                            }
                            return const Padding(
                              padding: EdgeInsets.symmetric(horizontal: 2),
                              child: Icon(
                                Icons.favorite_border_rounded,
                                color: GarabuTheme.warmSand,
                                size: 19,
                              ),
                            );
                          }),
                        ),
                      ),
                      const Spacer(),
                      // Cronómetro ascendente
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.92),
                          borderRadius: BorderRadius.circular(18),
                          border: Border.all(color: GarabuTheme.warmSand),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(Icons.timer_outlined, size: 16, color: GarabuTheme.primaryBrown),
                            const SizedBox(width: 4),
                            Text(
                              formatStopwatchSeconds(_elapsedSeconds),
                              style: const TextStyle(
                                fontSize: 13.5,
                                fontWeight: FontWeight.bold,
                                color: GarabuTheme.deepEspresso,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 6),
                      // Puntaje actual
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                        decoration: BoxDecoration(
                          color: GarabuTheme.primaryBrown,
                          borderRadius: BorderRadius.circular(18),
                        ),
                        child: Text(
                          '$_score pts',
                          style: const TextStyle(
                            fontSize: 13.5,
                            fontWeight: FontWeight.bold,
                            color: Colors.white,
                          ),
                        ),
                      ),
                    ],
                  ),
                  if (widget.couple != null) ...[
                    const SizedBox(height: 6),
                    Align(
                      alignment: Alignment.centerRight,
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.88),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: GarabuTheme.warmSand),
                        ),
                        child: Text(
                          'Récords · $u1: $recU1  |  $u2: $recU2',
                          style: const TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.bold,
                            color: GarabuTheme.deepEspresso,
                          ),
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _LeftHalfClipper extends CustomClipper<Rect> {
  const _LeftHalfClipper();

  @override
  Rect getClip(Size size) => Rect.fromLTWH(0, 0, size.width * 0.5, size.height);

  @override
  bool shouldReclip(covariant CustomClipper<Rect> oldClipper) => false;
}
