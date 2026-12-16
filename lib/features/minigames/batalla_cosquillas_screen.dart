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

class BatallaCosquillasScreen extends ConsumerStatefulWidget {
  final PetModel pet;
  final CoupleModel? couple;

  const BatallaCosquillasScreen({
    super.key,
    required this.pet,
    this.couple,
  });

  @override
  ConsumerState<BatallaCosquillasScreen> createState() => _BatallaCosquillasScreenState();
}

class _TickleFlea {
  final String id;
  Offset normalizedPos;
  final bool isGolden;

  _TickleFlea({
    required this.id,
    required this.normalizedPos,
    this.isGolden = false,
  });
}

class _FloatingBurst {
  final Key key = UniqueKey();
  final Offset position;
  final String text;
  final Color color;

  _FloatingBurst({
    required this.position,
    required this.text,
    required this.color,
  });
}

class _BatallaCosquillasScreenState extends ConsumerState<BatallaCosquillasScreen>
    with TickerProviderStateMixin {
  final Random _random = Random();

  int _score = 0;
  int _timeLeft = 30;
  bool _isPlaying = false;
  double _laughMeter = 0.0;
  bool _isFeverMode = false;
  bool _isLaughingHard = false;

  final List<_TickleFlea> _fleas = [];
  final List<_FloatingBurst> _bursts = [];

  Timer? _countdownTimer;
  Timer? _fleaSpawnTimer;
  Timer? _fleaJumpTimer;
  Timer? _laughResetTimer;

  late AnimationController _wiggleController;
  late Animation<double> _wiggleAngle;
  late AnimationController _fleaBounceController;

  final GlobalKey _petContainerKey = GlobalKey();
  late final GameMusicHandle _music;
  int _lastFleaTimerChaos = 1;

  @override
  void initState() {
    super.initState();
    _music = GameMusicHandle.start(ref, GameMusicMode.chaos);

    _wiggleController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 140),
    );
    _wiggleAngle = Tween<double>(begin: -0.055, end: 0.055).animate(
      CurvedAnimation(parent: _wiggleController, curve: Curves.easeInOut),
    );

    _fleaBounceController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 380),
    )..repeat(reverse: true);

    _startGame();
  }

  @override
  void dispose() {
    _countdownTimer?.cancel();
    _fleaSpawnTimer?.cancel();
    _fleaJumpTimer?.cancel();
    _laughResetTimer?.cancel();
    _wiggleController.dispose();
    _fleaBounceController.dispose();
    _music.dispose();
    super.dispose();
  }

  void _scheduleFleaTimersForChaos(int chaos) {
    _lastFleaTimerChaos = chaos;
    final extra = max(0, chaos - 1);
    final spawnMs = (720 - extra * 95).clamp(400, 720);
    final jumpMs = (880 - extra * 120).clamp(480, 880);
    _fleaSpawnTimer?.cancel();
    _fleaSpawnTimer = Timer.periodic(Duration(milliseconds: spawnMs), (_) {
      if (!_isPlaying || !mounted) return;
      _spawnFlea();
    });
    _fleaJumpTimer?.cancel();
    _fleaJumpTimer = Timer.periodic(Duration(milliseconds: jumpMs), (_) {
      if (!_isPlaying || !mounted) return;
      _jumpFleas();
    });
  }

  void _checkChaosEscalation() {
    final s = ref.read(appStringsProvider);
    if (_score >= 720 || (_timeLeft <= 5 && _score >= 360)) {
      _music.setChaosLevel(4, label: s.tr('¡Frenesí Final!', 'Final Frenzy!'));
    } else if (_score >= 460 || _timeLeft <= 10) {
      _music.setChaosLevel(3, label: s.tr('¡Invasión!', 'Invasion!'));
    } else if (_score >= 220 || _timeLeft <= 18) {
      _music.setChaosLevel(2, label: s.tr('¡Plaga Veloz!', 'Fast Swarm!'));
    }
    if (_music.chaosLevel != _lastFleaTimerChaos) {
      _scheduleFleaTimersForChaos(_music.chaosLevel);
    }
  }

  void _startGame() {
    _music.resetToInitial();
    _lastFleaTimerChaos = 1;
    setState(() {
      _score = 0;
      _timeLeft = 30;
      _isPlaying = true;
      _laughMeter = 0.0;
      _isFeverMode = false;
      _isLaughingHard = false;
      _fleas.clear();
      _bursts.clear();
    });

    _countdownTimer?.cancel();
    _countdownTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) return;
      if (_timeLeft <= 1) {
        timer.cancel();
        _endGame();
      } else {
        setState(() {
          _timeLeft--;
          _checkChaosEscalation();
          if (_isFeverMode && _laughMeter > 0.0) {
            _laughMeter = max(0.0, _laughMeter - 0.18);
            if (_laughMeter <= 0.0) {
              _isFeverMode = false;
            }
          }
        });
      }
    });

    _scheduleFleaTimersForChaos(1);

    for (int i = 0; i < 3; i++) {
      _spawnFlea();
    }
  }

  void _spawnFlea() {
    if (_fleas.length >= 6 + _music.chaosLevel) return;

    final isGolden = _random.nextDouble() < 0.20;
    final newFlea = _TickleFlea(
      id: 'flea_${DateTime.now().microsecondsSinceEpoch}_${_random.nextInt(999)}',
      normalizedPos: Offset(
        0.18 + _random.nextDouble() * 0.64,
        0.20 + _random.nextDouble() * 0.60,
      ),
      isGolden: isGolden,
    );
    setState(() => _fleas.add(newFlea));
  }

  void _jumpFleas() {
    final jumpRange = 0.30 + _music.chaosLevel * 0.07;
    setState(() {
      for (final flea in _fleas) {
        flea.normalizedPos = Offset(
          (flea.normalizedPos.dx + (_random.nextDouble() - 0.5) * jumpRange).clamp(0.15, 0.85),
          (flea.normalizedPos.dy + (_random.nextDouble() - 0.5) * jumpRange).clamp(0.18, 0.82),
        );
      }
    });
  }

  void _handleScratchAt(Offset globalPos) {
    if (!_isPlaying) return;

    final renderBox = _petContainerKey.currentContext?.findRenderObject() as RenderBox?;
    if (renderBox == null) return;

    final localPos = renderBox.globalToLocal(globalPos);
    final size = renderBox.size;
    final normalizedTouch = Offset(
      localPos.dx / size.width,
      localPos.dy / size.height,
    );

    if (!_wiggleController.isAnimating) {
      _wiggleController.repeat(reverse: true);
      Future.delayed(const Duration(milliseconds: 300), () {
        if (mounted && _wiggleController.isAnimating) {
          _wiggleController.stop();
          _wiggleController.reset();
        }
      });
    }

    final hitIndices = <int>[];
    for (int i = 0; i < _fleas.length; i++) {
      final dist = (_fleas[i].normalizedPos - normalizedTouch).distance;
      if (dist < 0.13) {
        hitIndices.add(i);
      }
    }

    if (hitIndices.isNotEmpty) {
      ref.read(audioServiceProvider).playPop();
      hitIndices.sort((a, b) => b.compareTo(a));

      _isLaughingHard = true;
      _laughResetTimer?.cancel();
      _laughResetTimer = Timer(const Duration(milliseconds: 360), () {
        if (mounted) setState(() => _isLaughingHard = false);
      });

      for (final idx in hitIndices) {
        final hitFlea = _fleas.removeAt(idx);
        final points = hitFlea.isGolden
            ? (_isFeverMode ? 60 : 30)
            : (_isFeverMode ? 20 : 10);
        _score += points;
        _checkChaosEscalation();

        if (!_isFeverMode) {
          _laughMeter = (_laughMeter + (hitFlea.isGolden ? 0.28 : 0.16)).clamp(0.0, 1.0);
          if (_laughMeter >= 1.0) {
            _activateFeverMode();
          }
        }

        final burst = _FloatingBurst(
          position: Offset(
            hitFlea.normalizedPos.dx * size.width,
            hitFlea.normalizedPos.dy * size.height,
          ),
          text: '+$points',
          color: hitFlea.isGolden ? const Color(0xFFFFB300) : const Color(0xFFE91E63),
        );

        _bursts.add(burst);
        Future.delayed(const Duration(milliseconds: 620), () {
          if (mounted) setState(() => _bursts.remove(burst));
        });
      }

      setState(() {});
    }
  }

  void _activateFeverMode() {
    _isFeverMode = true;
    ref.read(audioServiceProvider).playPowerUp();
    final renderBox = _petContainerKey.currentContext?.findRenderObject() as RenderBox?;
    final centerPos = renderBox != null
        ? Offset(renderBox.size.width / 2, renderBox.size.height * 0.25)
        : const Offset(140, 80);

    final burst = _FloatingBurst(
      position: centerPos,
      text: 'x2!',
      color: const Color(0xFFFF5722),
    );
    _bursts.add(burst);
    Future.delayed(const Duration(milliseconds: 900), () {
      if (mounted) setState(() => _bursts.remove(burst));
    });

    for (int i = 0; i < 4; i++) {
      _spawnFlea();
    }
  }

  void _endGame() {
    if (!_isPlaying) return;
    setState(() => _isPlaying = false);
    _countdownTimer?.cancel();
    _fleaSpawnTimer?.cancel();
    _fleaJumpTimer?.cancel();

    finishSoloMinigame(
      context: context,
      ref: ref,
      pet: widget.pet,
      couple: widget.couple,
      gameKey: 'batalla_cosquillas',
      score: _score,
      coins: (8 + (_score / 75.0).round()).clamp(8, 25),
      exp: 45,
      onReplay: _startGame,
    );
  }

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.of(context).size;
    final petDim = min(size.width * 0.80, 310.0);

    return Scaffold(
      backgroundColor: GarabuTheme.background,
      body: NotebookBackground(
        child: SafeArea(
          child: Column(
            children: [
              // HUD minimalista: Cerrar, Récords, Timer, Puntaje
              MinigameHudBar(
                onClose: () {
                  _countdownTimer?.cancel();
                  _fleaSpawnTimer?.cancel();
                  _fleaJumpTimer?.cancel();
                  Navigator.of(context).pop();
                },
                score: _score,
                couple: widget.couple,
                gameKey: 'batalla_cosquillas',
                extraRight: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                  decoration: BoxDecoration(
                    color: _timeLeft <= 5 ? const Color(0xFFFFEBEE) : Colors.white.withValues(alpha: 0.92),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(
                      color: _timeLeft <= 5 ? Colors.redAccent : GarabuTheme.warmSand,
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.timer_outlined,
                        size: 15,
                        color: _timeLeft <= 5 ? Colors.redAccent : GarabuTheme.primaryBrown,
                      ),
                      const SizedBox(width: 4),
                      Text(
                        '${_timeLeft}s',
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.bold,
                          color: _timeLeft <= 5 ? Colors.redAccent : GarabuTheme.deepEspresso,
                        ),
                      ),
                    ],
                  ),
                ),
              ),

              // Barra minimalista de fiebre x2 (solo ícono + barra + chip x2)
              Padding(
                padding: const EdgeInsets.fromLTRB(24, 6, 24, 4),
                child: Row(
                  children: [
                    Icon(
                      _isFeverMode ? Icons.local_fire_department_rounded : Icons.mood_rounded,
                      size: 20,
                      color: _isFeverMode ? const Color(0xFFFF5722) : const Color(0xFFE91E63),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(10),
                        child: LinearProgressIndicator(
                          value: _laughMeter,
                          minHeight: 10,
                          backgroundColor: GarabuTheme.warmSand.withValues(alpha: 0.32),
                          valueColor: AlwaysStoppedAnimation<Color>(
                            _isFeverMode ? const Color(0xFFFF5722) : const Color(0xFFE91E63),
                          ),
                        ),
                      ),
                    ),
                    if (_isFeverMode) ...[
                      const SizedBox(width: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                        decoration: BoxDecoration(
                          color: const Color(0xFFFF5722),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: const Text(
                          'x2',
                          style: TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.bold,
                            color: Colors.white,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),

              // Mascota interactiva con pulguitas y ojos/ropa proporcionales
              Expanded(
                child: Center(
                  child: Listener(
                    behavior: HitTestBehavior.opaque,
                    onPointerDown: (e) => _handleScratchAt(e.position),
                    child: AnimatedBuilder(
                      animation: _wiggleController,
                      builder: (context, child) {
                        final angle = _wiggleController.isAnimating ? _wiggleAngle.value : 0.0;
                        return Transform.rotate(angle: angle, child: child);
                      },
                      child: Container(
                        key: _petContainerKey,
                        width: petDim,
                        height: petDim,
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.68),
                          borderRadius: BorderRadius.circular(30),
                          border: Border.all(
                            color: _isFeverMode ? const Color(0xFFFF5722) : GarabuTheme.warmSand,
                            width: _isFeverMode ? 2.5 : 1.5,
                          ),
                          boxShadow: [
                            BoxShadow(
                              color: _isFeverMode
                                  ? const Color(0xFFFF5722).withValues(alpha: 0.22)
                                  : Colors.black.withValues(alpha: 0.05),
                              blurRadius: 16,
                              offset: const Offset(0, 6),
                            ),
                          ],
                        ),
                        child: Stack(
                          clipBehavior: Clip.none,
                          children: [
                            GarabuPetAvatar(
                              pet: widget.pet,
                              size: petDim,
                              emotion: PetEmotion.happy,
                              mouthOpen: _isLaughingHard || _isFeverMode,
                              eyesOpen: !_isLaughingHard && !_isFeverMode,
                            ),

                            // Pulguitas estilo boceto
                            AnimatedBuilder(
                              animation: _fleaBounceController,
                              builder: (context, _) {
                                final bounce = _fleaBounceController.value * 5.0;
                                return Stack(
                                  children: _fleas.map((flea) {
                                    final fleaX = flea.normalizedPos.dx * petDim;
                                    final fleaY = flea.normalizedPos.dy * petDim;
                                    return Positioned(
                                      left: fleaX - 22,
                                      top: (fleaY - 22) - bounce,
                                      child: _FleaWidget(isGolden: flea.isGolden),
                                    );
                                  }).toList(),
                                );
                              },
                            ),

                            // Estallidos minimalistas
                            ..._bursts.map(
                              (b) => Positioned(
                                key: b.key,
                                left: b.position.dx - 24,
                                top: b.position.dy - 24,
                                child: _BurstBubbleWidget(burst: b),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 16),
            ],
          ),
        ),
      ),
    );
  }
}

class _FleaWidget extends StatelessWidget {
  final bool isGolden;

  const _FleaWidget({required this.isGolden});

  @override
  Widget build(BuildContext context) {
    final baseColor = isGolden ? const Color(0xFFFFB300) : GarabuTheme.deepEspresso;
    final bgColor = isGolden ? const Color(0xFFFFF8E1) : const Color(0xFFECEFF1);

    return Container(
      width: 44,
      height: 44,
      decoration: BoxDecoration(
        color: bgColor,
        shape: BoxShape.circle,
        border: Border.all(color: baseColor, width: 2),
        boxShadow: [
          BoxShadow(
            color: baseColor.withValues(alpha: isGolden ? 0.45 : 0.2),
            blurRadius: 6,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Center(
        child: Icon(
          isGolden ? Icons.bug_report_rounded : Icons.pest_control_rounded,
          color: baseColor,
          size: 24,
        ),
      ),
    );
  }
}

class _BurstBubbleWidget extends StatefulWidget {
  final _FloatingBurst burst;

  const _BurstBubbleWidget({required this.burst});

  @override
  State<_BurstBubbleWidget> createState() => _BurstBubbleWidgetState();
}

class _BurstBubbleWidgetState extends State<_BurstBubbleWidget>
    with SingleTickerProviderStateMixin {
  late AnimationController _anim;

  @override
  void initState() {
    super.initState();
    _anim = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 560),
    )..forward();
  }

  @override
  void dispose() {
    _anim.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _anim,
      builder: (context, child) {
        final dy = -26 * _anim.value;
        final opacity = (1.0 - _anim.value).clamp(0.0, 1.0);
        final scale = 0.85 + 0.35 * _anim.value;

        return Transform.translate(
          offset: Offset(0, dy),
          child: Transform.scale(
            scale: scale,
            child: Opacity(
              opacity: opacity,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: widget.burst.color, width: 1.5),
                ),
                child: Text(
                  widget.burst.text,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.bold,
                    color: widget.burst.color,
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}
