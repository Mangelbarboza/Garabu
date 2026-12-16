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

class _TowerBlock {
  final double left; // 0..1
  final double width; // 0..1
  final Color color;

  const _TowerBlock({
    required this.left,
    required this.width,
    required this.color,
  });
}

class TorreGarabuScreen extends ConsumerStatefulWidget {
  final PetModel pet;
  final CoupleModel? couple;

  const TorreGarabuScreen({super.key, required this.pet, this.couple});

  @override
  ConsumerState<TorreGarabuScreen> createState() => _TorreGarabuScreenState();
}

class _TorreGarabuScreenState extends ConsumerState<TorreGarabuScreen> {
  static const List<Color> _palette = [
    Color(0xFFC19A6B),
    Color(0xFFE57373),
    Color(0xFFFFB74D),
    Color(0xFF81C784),
    Color(0xFF4FC3F7),
    Color(0xFFBA68C8),
  ];

  Timer? _loop;
  bool _gameOver = false;
  int _score = 0;
  int _perfectStreak = 0;
  bool _showPerfectFlash = false;

  final List<_TowerBlock> _stack = [];
  double _movingLeft = 0.0;
  double _movingWidth = 0.56;
  double _dir = 1.0;
  late final GameMusicHandle _music;

  @override
  void initState() {
    super.initState();
    _music = GameMusicHandle.start(ref, GameMusicMode.chill);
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
      _perfectStreak = 0;
      _showPerfectFlash = false;
      _stack
        ..clear()
        ..add(const _TowerBlock(left: 0.22, width: 0.56, color: Color(0xFF8D6E63)));
      _movingWidth = 0.56;
      _movingLeft = 0.0;
      _dir = 1.0;
    });
    _loop = Timer.periodic(const Duration(milliseconds: 16), (_) => _tick());
  }

  void _tick() {
    if (!mounted || _gameOver) return;
    final speed = (0.011 + (_stack.length * 0.00038) + _music.chaosLevel * 0.0022).clamp(0.011, 0.034);
    _movingLeft += speed * _dir;
    if (_movingLeft <= 0.0) {
      _movingLeft = 0.0;
      _dir = 1.0;
    } else if (_movingLeft + _movingWidth >= 1.0) {
      _movingLeft = 1.0 - _movingWidth;
      _dir = -1.0;
    }
    setState(() {});
  }

  void _placeBlock() {
    if (_gameOver) return;
    final prev = _stack.last;
    final overlapLeft = max(prev.left, _movingLeft);
    final overlapRight = min(prev.left + prev.width, _movingLeft + _movingWidth);
    final overlapWidth = overlapRight - overlapLeft;

    if (overlapWidth <= 0.025) {
      _endGame();
      return;
    }

    final isPerfect = (_movingLeft - prev.left).abs() < 0.026;
    final placedLeft = isPerfect ? prev.left : overlapLeft;
    final placedWidth = isPerfect ? prev.width : overlapWidth;

    if (isPerfect) {
      _perfectStreak++;
      _score += 20 + (_perfectStreak * 5);
      ref.read(audioServiceProvider).playCombo();
      _showPerfectFlash = true;
      Future.delayed(const Duration(milliseconds: 500), () {
        if (mounted) setState(() => _showPerfectFlash = false);
      });
    } else {
      _perfectStreak = 0;
      _score += 10;
      ref.read(audioServiceProvider).playBounce();
    }

    final s = ref.read(appStringsProvider);
    final floors = _stack.length; // el próximo piso que se está apilando
    if (floors >= 60) {
      _music.setChaosLevel(4, label: s.tr('60 Pisos', '60 Floors'));
    } else if (floors >= 42) {
      _music.setChaosLevel(3, label: s.tr('42 Pisos', '42 Floors'));
    } else if (floors >= 28) {
      _music.setChaosLevel(2, label: s.tr('28 Pisos', '28 Floors'));
    } else if (floors >= 15) {
      _music.setChaosLevel(1, label: s.tr('15 Pisos', '15 Floors'));
    }

    setState(() {
      _stack.add(
        _TowerBlock(
          left: placedLeft,
          width: placedWidth,
          color: _palette[_stack.length % _palette.length],
        ),
      );
      _movingWidth = placedWidth;
      _movingLeft = _dir > 0 ? 0.0 : (1.0 - _movingWidth);
    });
  }

  void _endGame() {
    if (_gameOver) return;
    _gameOver = true;
    _loop?.cancel();
    ref.read(audioServiceProvider).playCrack();
    setState(() {});
    finishSoloMinigame(
      context: context,
      ref: ref,
      pet: widget.pet,
      couple: widget.couple,
      gameKey: 'torre_garabu',
      score: _score,
      coins: max(8, (_score / 6).round()),
      exp: 35,
      onReplay: _reset,
    );
  }

  @override
  Widget build(BuildContext context) {
    const blockH = 26.0;
    final visibleStart = max(0, _stack.length - 12);
    final visibleBlocks = _stack.sublist(visibleStart);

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
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.92),
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: GarabuTheme.warmSand),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(Icons.layers_rounded, size: 16, color: GarabuTheme.primaryBrown),
                      const SizedBox(width: 4),
                      Text(
                        '${_stack.length - 1}',
                        style: const TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.bold,
                          color: GarabuTheme.deepEspresso,
                        ),
                      ),
                    ],
                  ),
                ),
                couple: widget.couple,
                gameKey: 'torre_garabu',
              ),
              Expanded(
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTapDown: (_) => _placeBlock(),
                  child: LayoutBuilder(
                    builder: (context, c) {
                      final w = min(c.maxWidth - 32, 340.0);
                      final offsetX = (c.maxWidth - w) / 2;
                      const baseBottom = 36.0;
                      final topBlock = visibleBlocks.last;
                      final topBlockBottom = baseBottom + (visibleBlocks.length * blockH);

                      return Stack(
                        children: [
                          // Bloques apilados
                          for (int i = 0; i < visibleBlocks.length; i++)
                            Positioned(
                              left: offsetX + visibleBlocks[i].left * w,
                              bottom: baseBottom + i * blockH,
                              child: Container(
                                width: visibleBlocks[i].width * w,
                                height: blockH - 2,
                                decoration: BoxDecoration(
                                  color: visibleBlocks[i].color,
                                  borderRadius: BorderRadius.circular(8),
                                  border: Border.all(color: GarabuTheme.deepEspresso.withValues(alpha: 0.4)),
                                ),
                              ),
                            ),

                          // Bloque en movimiento
                          if (!_gameOver)
                            Positioned(
                              left: offsetX + _movingLeft * w,
                              bottom: topBlockBottom + 6,
                              child: Container(
                                width: _movingWidth * w,
                                height: blockH - 2,
                                decoration: BoxDecoration(
                                  color: _palette[_stack.length % _palette.length],
                                  borderRadius: BorderRadius.circular(8),
                                  border: Border.all(color: GarabuTheme.deepEspresso, width: 1.5),
                                ),
                              ),
                            ),

                          // Tu Garabu subiendo en la cima de la torre
                          Positioned(
                            left: offsetX + (topBlock.left + topBlock.width / 2) * w - 28,
                            bottom: topBlockBottom + 36,
                            child: GarabuPetAvatar(
                              pet: widget.pet,
                              size: 56,
                              emotion: _gameOver ? PetEmotion.sad : PetEmotion.happy,
                              mouthOpen: _showPerfectFlash,
                            ),
                          ),

                          if (_showPerfectFlash)
                            const Positioned(
                              top: 24,
                              left: 0,
                              right: 0,
                              child: Center(
                                child: Icon(Icons.auto_awesome_rounded, color: Color(0xFFFFA000), size: 36),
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
