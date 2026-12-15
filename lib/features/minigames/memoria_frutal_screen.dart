import 'dart:math';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/services/audio_service.dart';
import '../../core/services/offline_sync_service.dart';
import '../../core/theme/garabu_theme.dart';
import '../../core/widgets/notebook_background.dart';
import '../lobby/domain/couple_model.dart';
import '../pet/domain/pet_model.dart';
import 'widgets/garabu_minigame_widgets.dart';

class _MemCard {
  final String pairId; // 6 frutas + 'agua' + 'pet'
  bool revealed = false;
  bool matched = false;

  _MemCard(this.pairId);
}

class MemoriaFrutalScreen extends ConsumerStatefulWidget {
  final PetModel pet;
  final CoupleModel? couple;

  const MemoriaFrutalScreen({super.key, required this.pet, this.couple});

  @override
  ConsumerState<MemoriaFrutalScreen> createState() => _MemoriaFrutalScreenState();
}

class _MemoriaFrutalScreenState extends ConsumerState<MemoriaFrutalScreen> {
  final Random _random = Random();
  late final Map<String, Uint8List> _fruits;

  List<_MemCard> _cards = [];
  int? _firstIndex;
  bool _locked = false;
  int _score = 0;
  int _streak = 0;
  int _tries = 0;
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
    final ids = [...kRequiredFruitGameKeys, 'agua', 'pet'];
    final deck = [...ids, ...ids]..shuffle(_random);
    setState(() {
      _cards = deck.map(_MemCard.new).toList();
      _firstIndex = null;
      _locked = false;
      _score = 0;
      _streak = 0;
      _tries = 0;
    });
  }

  Future<void> _onTapCard(int index) async {
    if (_locked) return;
    final card = _cards[index];
    if (card.revealed || card.matched) return;

    ref.read(audioServiceProvider).playPop();
    setState(() => card.revealed = true);

    if (_firstIndex == null) {
      _firstIndex = index;
      return;
    }

    _tries++;
    final first = _cards[_firstIndex!];
    if (first.pairId == card.pairId) {
      _streak++;
      _score += 30 + (_streak * 10);
      ref.read(audioServiceProvider).playCombo();
      setState(() {
        first.matched = true;
        card.matched = true;
        _firstIndex = null;
      });

      if (_cards.every((c) => c.matched)) {
        final bonus = max(0, (24 - _tries) * 10);
        _score += bonus;
        ref.read(audioServiceProvider).playWin();
        setState(() {});
        await Future.delayed(const Duration(milliseconds: 450));
        if (!mounted) return;
        finishSoloMinigame(
          context: context,
          ref: ref,
          pet: widget.pet,
          couple: widget.couple,
          gameKey: 'memoria_frutal',
          score: _score,
          coins: max(14, (_score / 12).round()),
          exp: 45,
          onReplay: _reset,
        );
      }
    } else {
      _streak = 0;
      _locked = true;
      await Future.delayed(const Duration(milliseconds: 650));
      if (!mounted) return;
      setState(() {
        first.revealed = false;
        card.revealed = false;
        _firstIndex = null;
        _locked = false;
      });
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
                      const Icon(Icons.touch_app_rounded, size: 16, color: GarabuTheme.primaryBrown),
                      const SizedBox(width: 4),
                      Text(
                        '$_tries',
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
                gameKey: 'memoria_frutal',
              ),
              Expanded(
                child: Center(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 380, maxHeight: 380),
                      child: AspectRatio(
                        aspectRatio: 1,
                        child: GridView.builder(
                          physics: const NeverScrollableScrollPhysics(),
                          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                            crossAxisCount: 4,
                            crossAxisSpacing: 10,
                            mainAxisSpacing: 10,
                          ),
                          itemCount: _cards.length,
                          itemBuilder: (context, idx) {
                            final card = _cards[idx];
                            final faceUp = card.revealed || card.matched;

                            return GestureDetector(
                              onTap: () => _onTapCard(idx),
                              child: AnimatedContainer(
                                duration: const Duration(milliseconds: 180),
                                decoration: BoxDecoration(
                                  color: card.matched
                                      ? const Color(0xFFE8F5E9)
                                      : (faceUp ? Colors.white : GarabuTheme.primaryBrown),
                                  borderRadius: BorderRadius.circular(18),
                                  border: Border.all(
                                    color: card.matched
                                        ? const Color(0xFF66BB6A)
                                        : GarabuTheme.deepEspresso.withValues(alpha: 0.35),
                                    width: 1.8,
                                  ),
                                  boxShadow: [
                                    BoxShadow(
                                      color: Colors.black.withValues(alpha: 0.06),
                                      blurRadius: 6,
                                      offset: const Offset(0, 2),
                                    ),
                                  ],
                                ),
                                child: Center(
                                  child: faceUp
                                      ? (card.pairId == 'pet'
                                          ? GarabuPetAvatar(pet: widget.pet, size: 52)
                                          : GarabuFruitSprite(
                                              fruitKey: card.pairId,
                                              decodedFruits: _fruits,
                                              pet: widget.pet,
                                              size: 48,
                                            ))
                                      : Icon(
                                          Icons.pets_rounded,
                                          size: 26,
                                          color: Colors.white.withValues(alpha: 0.75),
                                        ),
                                ),
                              ),
                            );
                          },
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
