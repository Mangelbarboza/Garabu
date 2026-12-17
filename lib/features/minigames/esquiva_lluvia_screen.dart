import 'dart:async';
import 'dart:math';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/l10n/app_strings.dart';
import '../../core/services/audio_service.dart';
import '../../core/theme/garabu_theme.dart';
import '../../core/widgets/notebook_background.dart';
import '../canvas/presentation/widgets/eye_widget.dart';
import '../lobby/domain/couple_model.dart';
import '../pet/domain/pet_model.dart';
import 'widgets/garabu_minigame_widgets.dart';

class _ArenaHazard {
  double x;
  double y;
  final double vx;
  final double vy;
  final bool isStar;

  _ArenaHazard({
    required this.x,
    required this.y,
    required this.vx,
    required this.vy,
    this.isStar = false,
  });
}

class EsquivaLluviaScreen extends ConsumerStatefulWidget {
  final PetModel pet;
  final CoupleModel? couple;

  const EsquivaLluviaScreen({super.key, required this.pet, this.couple});

  @override
  ConsumerState<EsquivaLluviaScreen> createState() => _EsquivaLluviaScreenState();
}

class _EsquivaLluviaScreenState extends ConsumerState<EsquivaLluviaScreen> {
  final Random _random = Random();
  Timer? _loop;
  bool _gameOver = false;
  int _score = 0;
  int _ticks = 0;
  int _lives = 3;

  Offset _petPos = const Offset(0.5, 0.5);
  final List<_ArenaHazard> _objects = [];
  bool _invulnerable = false;
  late final GameMusicHandle _music;

  @override
  void initState() {
    super.initState();
    // Comienza directamente en Caos 1 y escala más rápido porque el juego es intenso
    _music = GameMusicHandle.start(ref, GameMusicMode.chaos);
    _reset();
  }

  @override
  void dispose() {
    _loop?.cancel();
    _music.dispose();
    super.dispose();
  }

  void _reset() {
    _loop?.cancel();
    _music.resetToInitial();
    setState(() {
      _gameOver = false;
      _score = 0;
      _ticks = 0;
      _lives = 3;
      _petPos = const Offset(0.5, 0.5);
      _objects.clear();
      _invulnerable = false;
    });
    _loop = Timer.periodic(const Duration(milliseconds: 16), (_) => _tick());
  }

  void _spawnHazard() {
    final edge = _random.nextInt(4);
    double x = 0.5;
    double y = 0.5;
    switch (edge) {
      case 0:
        x = _random.nextDouble();
        y = -0.05;
        break;
      case 1:
        x = _random.nextDouble();
        y = 1.05;
        break;
      case 2:
        x = -0.05;
        y = _random.nextDouble();
        break;
      default:
        x = 1.05;
        y = _random.nextDouble();
    }

    final targetX = (_petPos.dx + (_random.nextDouble() - 0.5) * 0.45).clamp(0.1, 0.9);
    final targetY = (_petPos.dy + (_random.nextDouble() - 0.5) * 0.45).clamp(0.1, 0.9);
    final dx = targetX - x;
    final dy = targetY - y;
    final len = max(sqrt(dx * dx + dy * dy), 0.001);
    final chaosExtra = max(0, _music.chaosLevel - 1);
    final speed = ((0.0065 + (_ticks / 20000.0)) * (1.0 + chaosExtra * 0.14)).clamp(0.0065, 0.022);

    _objects.add(
      _ArenaHazard(
        x: x,
        y: y,
        vx: (dx / len) * speed,
        vy: (dy / len) * speed,
        isStar: _random.nextDouble() < 0.24,
      ),
    );
  }

  void _tick() {
    if (!mounted || _gameOver) return;
    _ticks++;
    if (_ticks % 18 == 0) _score++;

    final s = ref.read(appStringsProvider);
    if (_ticks >= 2520) {
      _music.setChaosLevel(4, label: s.tr('42s · Ciclón', '42s · Cyclone'));
    } else if (_ticks >= 1560) {
      _music.setChaosLevel(3, label: s.tr('26s · Diluvio', '26s · Downpour'));
    } else if (_ticks >= 720) {
      _music.setChaosLevel(2, label: s.tr('12s · Tormenta', '12s · Storm'));
    }
    final spawnEvery = max(12, 34 - (_ticks ~/ 300) - max(0, _music.chaosLevel - 1) * 2);
    if (_ticks % spawnEvery == 0) {
      _spawnHazard();
      if (_music.chaosLevel >= 3 && _random.nextDouble() < 0.35) {
        _spawnHazard();
      }
    }

    final toRemove = <_ArenaHazard>[];
    for (final obj in _objects) {
      obj.x += obj.vx;
      obj.y += obj.vy;

      if (obj.x < -0.15 || obj.x > 1.15 || obj.y < -0.15 || obj.y > 1.15) {
        toRemove.add(obj);
        continue;
      }

      final dist = (Offset(obj.x, obj.y) - _petPos).distance;
      if (dist < 0.085) {
        toRemove.add(obj);
        if (obj.isStar) {
          _score += 25;
          ref.read(audioServiceProvider).playPowerUp();
        } else if (!_invulnerable) {
          _lives--;
          ref.read(audioServiceProvider).playBomb();
          if (_lives <= 0) {
            _endGame();
            return;
          }
          _invulnerable = true;
          Future.delayed(const Duration(milliseconds: 800), () {
            if (mounted) setState(() => _invulnerable = false);
          });
        }
      }
    }

    _objects.removeWhere(toRemove.contains);
    setState(() {});
  }

  void _endGame() {
    if (_gameOver) return;
    _gameOver = true;
    _loop?.cancel();
    setState(() {});
    finishSoloMinigame(
      context: context,
      ref: ref,
      pet: widget.pet,
      couple: widget.couple,
      gameKey: 'esquiva_lluvia',
      score: _score,
      coins: max(10, (_score / 6).round()),
      exp: 40,
      onReplay: _reset,
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: GarabuTheme.background,
      body: NotebookBackground(
        child: SafeArea(
          child: Column(
            children: [
              MinigameHudBar(
                onClose: () {
                  _loop?.cancel();
                  Navigator.of(context).pop();
                },
                score: _score,
                centerPill: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.92),
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: GarabuTheme.warmSand),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: List.generate(3, (i) {
                      return Icon(
                        i < _lives ? Icons.favorite_rounded : Icons.favorite_border_rounded,
                        size: 17,
                        color: i < _lives ? const Color(0xFFE91E63) : GarabuTheme.warmSand,
                      );
                    }),
                  ),
                ),
                couple: widget.couple,
                gameKey: 'esquiva_lluvia',
              ),
              Expanded(
                child: LayoutBuilder(
                  builder: (context, c) {
                    final w = c.maxWidth;
                    final h = c.maxHeight;
                    return Listener(
                      behavior: HitTestBehavior.opaque,
                      onPointerDown: (e) => setState(() {
                        _petPos = Offset(
                          (e.localPosition.dx / w).clamp(0.08, 0.92),
                          (e.localPosition.dy / h).clamp(0.08, 0.92),
                        );
                      }),
                      onPointerMove: (e) => setState(() {
                        _petPos = Offset(
                          (e.localPosition.dx / w).clamp(0.08, 0.92),
                          (e.localPosition.dy / h).clamp(0.08, 0.92),
                        );
                      }),
                      child: Stack(
                        children: [
                          for (final obj in _objects)
                            Positioned(
                              left: obj.x * w - 16,
                              top: obj.y * h - 16,
                              child: Container(
                                width: 32,
                                height: 32,
                                decoration: BoxDecoration(
                                  color: obj.isStar
                                      ? const Color(0xFFFFF8E1)
                                      : const Color(0xFF263238),
                                  shape: BoxShape.circle,
                                  border: Border.all(
                                    color: obj.isStar
                                        ? const Color(0xFFFFB300)
                                        : const Color(0xFFD32F2F),
                                    width: 2,
                                  ),
                                ),
                                child: Icon(
                                  obj.isStar ? Icons.star_rounded : Icons.bolt_rounded,
                                  size: 17,
                                  color: obj.isStar ? const Color(0xFFFFA000) : Colors.white,
                                ),
                              ),
                            ),
                          Positioned(
                            left: _petPos.dx * w - 34,
                            top: _petPos.dy * h - 34,
                            child: Opacity(
                              opacity: _invulnerable ? 0.55 : 1.0,
                              child: GarabuPetAvatar(
                                pet: widget.pet,
                                size: 68,
                                emotion: _invulnerable || _gameOver
                                    ? PetEmotion.sad
                                    : PetEmotion.happy,
                              ),
                            ),
                          ),
                        ],
                      ),
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
