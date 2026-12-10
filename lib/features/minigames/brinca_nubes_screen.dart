import 'dart:async';
import 'dart:math';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/services/audio_service.dart';
import '../../core/services/offline_sync_service.dart';
import '../../core/theme/garabu_theme.dart';
import '../../core/widgets/notebook_background.dart';
import '../canvas/presentation/widgets/eye_widget.dart';
import '../lobby/domain/couple_model.dart';
import '../pet/domain/pet_model.dart';
import 'widgets/garabu_minigame_widgets.dart';

class _CloudPlatform {
  double x; // 0.1..0.9
  double y; // 0..1 (1 = fondo)
  final bool isBoost;
  final String? fruitKey;
  bool fruitCollected = false;

  _CloudPlatform({
    required this.x,
    required this.y,
    this.isBoost = false,
    this.fruitKey,
  });
}

class BrincaNubesScreen extends ConsumerStatefulWidget {
  final PetModel pet;
  final CoupleModel? couple;

  const BrincaNubesScreen({super.key, required this.pet, this.couple});

  @override
  ConsumerState<BrincaNubesScreen> createState() => _BrincaNubesScreenState();
}

class _BrincaNubesScreenState extends ConsumerState<BrincaNubesScreen> {
  final Random _random = Random();
  late final Map<String, Uint8List> _fruits;

  Timer? _loop;
  bool _gameOver = false;
  int _score = 0;

  double _petX = 0.5;
  double _petY = 0.72;
  double _vy = -0.022;
  final List<_CloudPlatform> _platforms = [];

  @override
  void initState() {
    super.initState();
    _fruits = decodePetFruits(widget.pet);
    _reset();
  }

  @override
  void dispose() {
    _loop?.cancel();
    super.dispose();
  }

  void _reset() {
    _loop?.cancel();
    _platforms.clear();
    // Plataforma inicial segura bajo la mascota
    _platforms.add(_CloudPlatform(x: 0.5, y: 0.86));
    for (int i = 1; i < 9; i++) {
      _platforms.add(_makePlatform(0.86 - i * 0.11));
    }

    setState(() {
      _gameOver = false;
      _score = 0;
      _petX = 0.5;
      _petY = 0.72;
      _vy = -0.022;
    });

    _loop = Timer.periodic(const Duration(milliseconds: 16), (_) => _tick());
  }

  _CloudPlatform _makePlatform(double y) {
    final hasFruit = _random.nextDouble() < 0.28;
    return _CloudPlatform(
      x: 0.16 + _random.nextDouble() * 0.68,
      y: y,
      isBoost: _random.nextDouble() < 0.15,
      fruitKey: hasFruit
          ? kRequiredFruitGameKeys[_random.nextInt(kRequiredFruitGameKeys.length)]
          : null,
    );
  }

  void _tick() {
    if (!mounted || _gameOver) return;

    _vy += 0.00085;
    _petY += _vy;

    // Aterrizar en plataformas solo al caer (_vy > 0)
    if (_vy > 0) {
      for (final p in _platforms) {
        if ((p.x - _petX).abs() < 0.15 &&
            _petY >= p.y - 0.06 &&
            _petY <= p.y + 0.02) {
          _vy = p.isBoost ? -0.036 : -0.0235;
          if (p.isBoost) {
            ref.read(audioServiceProvider).playMerge();
          } else {
            ref.read(audioServiceProvider).playTap();
          }
          break;
        }
      }
    }

    // Recoger frutas
    for (final p in _platforms) {
      if (p.fruitKey != null &&
          !p.fruitCollected &&
          (p.x - _petX).abs() < 0.11 &&
          (p.y - 0.06 - _petY).abs() < 0.07) {
        p.fruitCollected = true;
        _score += 20;
        ref.read(audioServiceProvider).playCoin();
      }
    }

    // Scroll de cámara hacia arriba si sube por encima del 42%
    if (_petY < 0.42) {
      final delta = 0.42 - _petY;
      _petY = 0.42;
      _score += (delta * 120).round();
      for (final p in _platforms) {
        p.y += delta;
      }
      _platforms.removeWhere((p) => p.y > 1.05);
      while (_platforms.length < 9) {
        final topY = _platforms.map((e) => e.y).reduce(min);
        _platforms.add(_makePlatform(topY - (0.105 + _random.nextDouble() * 0.03)));
      }
    }

    if (_petY > 1.06) {
      _endGame();
      return;
    }

    setState(() {});
  }

  void _endGame() {
    if (_gameOver) return;
    _gameOver = true;
    _loop?.cancel();
    ref.read(audioServiceProvider).playBomb();
    setState(() {});
    finishSoloMinigame(
      context: context,
      ref: ref,
      pet: widget.pet,
      couple: widget.couple,
      gameKey: 'brinca_nubes',
      score: _score,
      coins: max(8, (_score / 12).round()),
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
                couple: widget.couple,
                gameKey: 'brinca_nubes',
              ),
              Expanded(
                child: LayoutBuilder(
                  builder: (context, c) {
                    final w = c.maxWidth;
                    final h = c.maxHeight;
                    return Listener(
                      behavior: HitTestBehavior.opaque,
                      onPointerDown: (e) => setState(() => _petX = (e.localPosition.dx / w).clamp(0.08, 0.92)),
                      onPointerMove: (e) => setState(() => _petX = (e.localPosition.dx / w).clamp(0.08, 0.92)),
                      child: Stack(
                        children: [
                          for (final p in _platforms) ...[
                            Positioned(
                              left: p.x * w - 42,
                              top: p.y * h,
                              child: Container(
                                width: 84,
                                height: 14,
                                decoration: BoxDecoration(
                                  color: p.isBoost ? const Color(0xFF00ACC1) : GarabuTheme.primaryBrown,
                                  borderRadius: BorderRadius.circular(10),
                                  border: Border.all(
                                    color: p.isBoost ? const Color(0xFF006064) : GarabuTheme.deepEspresso,
                                    width: 1.4,
                                  ),
                                ),
                              ),
                            ),
                            if (p.fruitKey != null && !p.fruitCollected)
                              Positioned(
                                left: p.x * w - 16,
                                top: p.y * h - 34,
                                child: GarabuFruitSprite(
                                  fruitKey: p.fruitKey!,
                                  decodedFruits: _fruits,
                                  pet: widget.pet,
                                  size: 32,
                                ),
                              ),
                          ],
                          Positioned(
                            left: _petX * w - 34,
                            top: _petY * h - 54,
                            child: GarabuPetAvatar(
                              pet: widget.pet,
                              size: 68,
                              emotion: _gameOver ? PetEmotion.sad : PetEmotion.happy,
                              mouthOpen: _vy < -0.015,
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
