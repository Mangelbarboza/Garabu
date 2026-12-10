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

class _PipeObstacle {
  double x; // 0..1.3
  final double gapCenterY; // 0.25..0.72
  final double gapHeight;
  bool passed = false;
  bool fruitCollected = false;
  final String fruitKey;

  _PipeObstacle({
    required this.x,
    required this.gapCenterY,
    required this.gapHeight,
    required this.fruitKey,
  });
}

class SaltoGarabuScreen extends ConsumerStatefulWidget {
  final PetModel pet;
  final CoupleModel? couple;

  const SaltoGarabuScreen({super.key, required this.pet, this.couple});

  @override
  ConsumerState<SaltoGarabuScreen> createState() => _SaltoGarabuScreenState();
}

class _SaltoGarabuScreenState extends ConsumerState<SaltoGarabuScreen> {
  final Random _random = Random();
  late final Map<String, Uint8List> _fruits;

  Timer? _loop;
  bool _started = false;
  bool _gameOver = false;
  int _score = 0;

  double _petY = 0.48;
  double _vy = 0.0;
  final List<_PipeObstacle> _pipes = [];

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
    setState(() {
      _started = false;
      _gameOver = false;
      _score = 0;
      _petY = 0.48;
      _vy = 0.0;
      _pipes.clear();
    });
  }

  void _flap() {
    if (_gameOver) return;
    ref.read(audioServiceProvider).playTap();
    if (!_started) {
      _started = true;
      _spawnPipe(1.1);
      _spawnPipe(1.72);
      _loop = Timer.periodic(const Duration(milliseconds: 16), (_) => _tick());
    }
    setState(() {
      _vy = -0.0155;
    });
  }

  void _spawnPipe(double startX) {
    final gapH = (0.31 - (_score * 0.002)).clamp(0.22, 0.31);
    _pipes.add(
      _PipeObstacle(
        x: startX,
        gapCenterY: 0.28 + _random.nextDouble() * 0.44,
        gapHeight: gapH,
        fruitKey: kRequiredFruitGameKeys[_random.nextInt(kRequiredFruitGameKeys.length)],
      ),
    );
  }

  void _tick() {
    if (!mounted || _gameOver) return;

    _vy += 0.00082;
    _petY += _vy;

    final speed = (0.0068 + (_score * 0.00012)).clamp(0.0068, 0.0125);
    const petX = 0.26;
    const petHalfW = 0.052;
    const petHalfH = 0.042;

    bool hit = _petY < 0.03 || _petY > 0.94;

    for (final p in _pipes) {
      p.x -= speed;

      // Puntaje al cruzar
      if (!p.passed && p.x < petX - 0.06) {
        p.passed = true;
        _score += 5;
        ref.read(audioServiceProvider).playMerge();
      }

      // Recoger fruta en el centro del hueco
      if (!p.fruitCollected &&
          (p.x - petX).abs() < 0.08 &&
          (p.gapCenterY - _petY).abs() < 0.08) {
        p.fruitCollected = true;
        _score += 10;
        ref.read(audioServiceProvider).playCoin();
      }

      // Colisión con tubos
      if ((p.x - petX).abs() < (0.065 + petHalfW)) {
        final topLimit = p.gapCenterY - p.gapHeight / 2;
        final bottomLimit = p.gapCenterY + p.gapHeight / 2;
        if (_petY - petHalfH < topLimit || _petY + petHalfH > bottomLimit) {
          hit = true;
        }
      }
    }

    _pipes.removeWhere((p) => p.x < -0.15);
    if (_pipes.isNotEmpty && _pipes.last.x < 0.56) {
      _spawnPipe(1.18);
    }

    if (hit) {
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
      gameKey: 'salto_garabu',
      score: _score,
      coins: max(8, (_score / 3).round()),
      exp: 35,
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
                gameKey: 'salto_garabu',
              ),
              Expanded(
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTapDown: (_) => _flap(),
                  child: LayoutBuilder(
                    builder: (context, c) {
                      final w = c.maxWidth;
                      final h = c.maxHeight;
                      return Stack(
                        children: [
                          // Columnas estilo lápices de madera
                          for (final p in _pipes) ...[
                            Positioned(
                              left: p.x * w - 26,
                              top: 0,
                              child: Container(
                                width: 52,
                                height: max(0, (p.gapCenterY - p.gapHeight / 2) * h),
                                decoration: BoxDecoration(
                                  color: GarabuTheme.primaryBrown.withValues(alpha: 0.85),
                                  borderRadius: const BorderRadius.vertical(bottom: Radius.circular(14)),
                                  border: Border.all(color: GarabuTheme.deepEspresso, width: 1.5),
                                ),
                              ),
                            ),
                            Positioned(
                              left: p.x * w - 26,
                              top: (p.gapCenterY + p.gapHeight / 2) * h,
                              bottom: 0,
                              child: Container(
                                width: 52,
                                decoration: BoxDecoration(
                                  color: GarabuTheme.primaryBrown.withValues(alpha: 0.85),
                                  borderRadius: const BorderRadius.vertical(top: Radius.circular(14)),
                                  border: Border.all(color: GarabuTheme.deepEspresso, width: 1.5),
                                ),
                              ),
                            ),
                            if (!p.fruitCollected)
                              Positioned(
                                left: p.x * w - 18,
                                top: p.gapCenterY * h - 18,
                                child: GarabuFruitSprite(
                                  fruitKey: p.fruitKey,
                                  decodedFruits: _fruits,
                                  pet: widget.pet,
                                  size: 36,
                                ),
                              ),
                          ],

                          // Mascota Garabu volando con inclinación dinámica
                          Positioned(
                            left: 0.26 * w - 34,
                            top: _petY * h - 34,
                            child: Transform.rotate(
                              angle: (_vy * 28).clamp(-0.45, 0.65),
                              child: GarabuPetAvatar(
                                pet: widget.pet,
                                size: 68,
                                emotion: _gameOver ? PetEmotion.sad : PetEmotion.happy,
                                mouthOpen: _vy < -0.005,
                              ),
                            ),
                          ),

                          if (!_started)
                            Center(
                              child: Container(
                                padding: const EdgeInsets.all(18),
                                decoration: BoxDecoration(
                                  color: Colors.white.withValues(alpha: 0.9),
                                  shape: BoxShape.circle,
                                  border: Border.all(color: GarabuTheme.primaryBrown, width: 2),
                                ),
                                child: const Icon(
                                  Icons.touch_app_rounded,
                                  size: 34,
                                  color: GarabuTheme.primaryBrown,
                                ),
                              ),
                            ),
                        ],
                      );
                    },
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
