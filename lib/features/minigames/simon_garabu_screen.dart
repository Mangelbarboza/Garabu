import 'dart:async';
import 'dart:math';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/services/audio_service.dart';
import '../../core/theme/garabu_theme.dart';
import '../../core/widgets/notebook_background.dart';
import '../canvas/presentation/widgets/eye_widget.dart';
import '../lobby/domain/couple_model.dart';
import '../pet/domain/pet_model.dart';
import 'widgets/garabu_minigame_widgets.dart';

class SimonGarabuScreen extends ConsumerStatefulWidget {
  final PetModel pet;
  final CoupleModel? couple;

  const SimonGarabuScreen({super.key, required this.pet, this.couple});

  @override
  ConsumerState<SimonGarabuScreen> createState() => _SimonGarabuScreenState();
}

class _SimonGarabuScreenState extends ConsumerState<SimonGarabuScreen> {
  static const List<String> _padFruits = ['manzana', 'uva', 'pera', 'naranja'];
  static const List<Color> _padColors = [
    Color(0xFFE53935),
    Color(0xFF8E24AA),
    Color(0xFF43A047),
    Color(0xFFFB8C00),
  ];
  static const List<GarabuSfx> _padSounds = [
    GarabuSfx.tick,
    GarabuSfx.pop,
    GarabuSfx.bounce,
    GarabuSfx.jump,
  ];

  final Random _random = Random();
  late final Map<String, Uint8List> _fruits;

  final List<int> _sequence = [];
  int _inputIdx = 0;
  int? _litPad;
  bool _isShowing = false;
  bool _gameOver = false;
  int _score = 0;
  late final GameMusicHandle _music;

  @override
  void initState() {
    super.initState();
    _fruits = decodePetFruits(widget.pet);
    _music = GameMusicHandle.start(ref, GameMusicMode.chill);
    _reset();
  }

  @override
  void dispose() {
    _music.dispose();
    super.dispose();
  }

  void _reset() {
    setState(() {
      _sequence.clear();
      _inputIdx = 0;
      _litPad = null;
      _isShowing = false;
      _gameOver = false;
      _score = 0;
    });
    Future.delayed(const Duration(milliseconds: 350), _nextRound);
  }

  Future<void> _nextRound() async {
    if (!mounted || _gameOver) return;
    _sequence.add(_random.nextInt(4));
    _inputIdx = 0;
    setState(() => _isShowing = true);

    await Future.delayed(const Duration(milliseconds: 350));
    for (final pad in _sequence) {
      if (!mounted || _gameOver) return;
      await _flashPad(pad, durationMs: max(240, 480 - _sequence.length * 16));
      await Future.delayed(const Duration(milliseconds: 140));
    }

    if (mounted) {
      setState(() => _isShowing = false);
    }
  }

  Future<void> _flashPad(int pad, {int durationMs = 260}) async {
    if (!mounted) return;
    setState(() => _litPad = pad);
    final audio = ref.read(audioServiceProvider);
    audio.hapticSelection();
    audio.playSfx(_padSounds[pad]);
    await Future.delayed(Duration(milliseconds: durationMs));
    if (mounted) setState(() => _litPad = null);
  }

  Future<void> _onPadTap(int pad) async {
    if (_isShowing || _gameOver || _sequence.isEmpty) return;

    await _flashPad(pad, durationMs: 180);
    if (!mounted) return;

    if (pad != _sequence[_inputIdx]) {
      _gameOver = true;
      ref.read(audioServiceProvider).playBomb();
      setState(() {});
      finishSoloMinigame(
        context: context,
        ref: ref,
        pet: widget.pet,
        couple: widget.couple,
        gameKey: 'simon_garabu',
        score: _score,
        coins: max(10, (_score / 5).round()),
        exp: 40,
        onReplay: _reset,
      );
      return;
    }

    _inputIdx++;
    if (_inputIdx >= _sequence.length) {
      _score += _sequence.length * 15;
      ref.read(audioServiceProvider).playCombo();
      setState(() {});
      await Future.delayed(const Duration(milliseconds: 500));
      _nextRound();
    }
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
                onClose: () => Navigator.of(context).pop(),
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
                      Icon(
                        _isShowing ? Icons.visibility_rounded : Icons.touch_app_rounded,
                        size: 16,
                        color: GarabuTheme.primaryBrown,
                      ),
                      const SizedBox(width: 4),
                      Text(
                        '${_sequence.length}',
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
                gameKey: 'simon_garabu',
              ),
              Expanded(
                child: Center(
                  child: Padding(
                    padding: const EdgeInsets.all(20),
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 350, maxHeight: 350),
                      child: AspectRatio(
                        aspectRatio: 1,
                        child: Stack(
                          alignment: Alignment.center,
                          children: [
                            GridView.count(
                              crossAxisCount: 2,
                              crossAxisSpacing: 16,
                              mainAxisSpacing: 16,
                              physics: const NeverScrollableScrollPhysics(),
                              children: List.generate(4, (i) {
                                final isLit = _litPad == i;
                                final c = _padColors[i];
                                return GestureDetector(
                                  onTap: () => _onPadTap(i),
                                  child: AnimatedContainer(
                                    duration: const Duration(milliseconds: 110),
                                    decoration: BoxDecoration(
                                      color: isLit ? c : c.withValues(alpha: 0.22),
                                      borderRadius: BorderRadius.circular(28),
                                      border: Border.all(color: c, width: isLit ? 3.5 : 2),
                                      boxShadow: isLit
                                          ? [
                                              BoxShadow(
                                                color: c.withValues(alpha: 0.55),
                                                blurRadius: 18,
                                                spreadRadius: 2,
                                              ),
                                            ]
                                          : null,
                                    ),
                                    child: Center(
                                      child: GarabuFruitSprite(
                                        fruitKey: _padFruits[i],
                                        decodedFruits: _fruits,
                                        pet: widget.pet,
                                        size: 56,
                                      ),
                                    ),
                                  ),
                                );
                              }),
                            ),
                            // Tu Garabu en el centro mirando cómo juegas
                            Container(
                              width: 92,
                              height: 92,
                              decoration: BoxDecoration(
                                color: GarabuTheme.paperWhite,
                                shape: BoxShape.circle,
                                border: Border.all(color: GarabuTheme.primaryBrown, width: 2.5),
                                boxShadow: [
                                  BoxShadow(
                                    color: Colors.black.withValues(alpha: 0.08),
                                    blurRadius: 10,
                                  ),
                                ],
                              ),
                              child: Center(
                                child: GarabuPetAvatar(
                                  pet: widget.pet,
                                  size: 74,
                                  emotion: _gameOver ? PetEmotion.sad : PetEmotion.happy,
                                  mouthOpen: _litPad != null,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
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
