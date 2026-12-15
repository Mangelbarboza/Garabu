import 'dart:async';
import 'dart:math';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../services/audio_service.dart';
import '../theme/garabu_theme.dart';

/// Capa global reactiva de efectos visuales y vibración rítmica para los 4 niveles de Caos:
/// - Nivel 0: 0% sobrecarga (detiene animaciones y devuelve `child` intacto).
/// - Nivel 1 (CAOS I): viñeta ámbar sutil + chispas leves en bordes.
/// - Nivel 2 (CAOS II): viñeta naranja fuego + líneas de velocidad laterales + shake breve.
/// - Nivel 3 (CAOS III): pulso rojo carmesí + líneas cinéticas rápidas + brasas + micro-latido háptico.
/// - Nivel 4 (CAOS IV): energía fucsia/neón dorada + hipervelocidad + rayos garabato en esquinas + pulso háptico.
class GarabuChaosOverlay extends ConsumerStatefulWidget {
  final Widget child;

  const GarabuChaosOverlay({super.key, required this.child});

  @override
  ConsumerState<GarabuChaosOverlay> createState() => _GarabuChaosOverlayState();
}

class _GarabuChaosOverlayState extends ConsumerState<GarabuChaosOverlay>
    with TickerProviderStateMixin {
  late final AnimationController _loopCtrl;
  late final AnimationController _burstCtrl;
  late final AudioService _audio;

  int _level = 0;
  bool _showBanner = false;
  Timer? _bannerTimer;
  Timer? _heartbeatTimer;

  @override
  void initState() {
    super.initState();
    _audio = ref.read(audioServiceProvider);
    _loopCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2400),
    );
    _burstCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 460),
    );
    _level = _audio.chaosLevelNotifier.value;
    _audio.chaosLevelNotifier.addListener(_onChaosChanged);
    if (_level > 0) {
      _loopCtrl.repeat();
    }
  }

  @override
  void dispose() {
    _audio.chaosLevelNotifier.removeListener(_onChaosChanged);
    _bannerTimer?.cancel();
    _heartbeatTimer?.cancel();
    _loopCtrl.dispose();
    _burstCtrl.dispose();
    super.dispose();
  }

  void _onChaosChanged() {
    if (!mounted) return;
    final next = _audio.chaosLevelNotifier.value.clamp(0, 4);
    final escalated = next > _level;
    _level = next;

    _heartbeatTimer?.cancel();
    _bannerTimer?.cancel();

    if (_level == 0) {
      _loopCtrl.stop();
      _burstCtrl.stop();
      setState(() => _showBanner = false);
      return;
    }

    if (!_loopCtrl.isAnimating) {
      _loopCtrl.repeat();
    }

    if (escalated) {
      _burstCtrl.forward(from: 0.0);
      setState(() => _showBanner = true);
      _bannerTimer = Timer(const Duration(milliseconds: 1650), () {
        if (mounted) setState(() => _showBanner = false);
      });
    } else {
      setState(() {});
    }

    // Latido háptico sutil en los niveles más altos (Caos III y IV)
    if (_level >= 3) {
      final intervalMs = _level >= 4 ? 2100 : 3200;
      _heartbeatTimer = Timer.periodic(Duration(milliseconds: intervalMs), (_) {
        if (!mounted || _level < 3) return;
        if (_level >= 4) {
          _audio.hapticMedium();
        } else {
          _audio.hapticLight();
        }
      });
    }
  }

  Color _primaryColor(int lvl) {
    switch (lvl) {
      case 1:
        return const Color(0xFFFF9800);
      case 2:
        return const Color(0xFFFF5722);
      case 3:
        return const Color(0xFFE53935);
      default:
        return const Color(0xFFD500F9);
    }
  }

  Color _secondaryColor(int lvl) {
    switch (lvl) {
      case 1:
        return const Color(0xFFFFD54F);
      case 2:
        return const Color(0xFFFFAB40);
      case 3:
        return const Color(0xFFFF6E40);
      default:
        return const Color(0xFFFF1744);
    }
  }

  String _levelLabel(int lvl) {
    switch (lvl) {
      case 1:
        return 'CAOS I';
      case 2:
        return 'CAOS II';
      case 3:
        return 'CAOS III';
      default:
        return 'CAOS IV';
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_level <= 0) return widget.child;

    final primary = _primaryColor(_level);
    final secondary = _secondaryColor(_level);

    return AnimatedBuilder(
      animation: Listenable.merge([_loopCtrl, _burstCtrl]),
      builder: (context, child) {
        // Shake breve y contundente únicamente durante el estallido de subida de nivel
        Offset shakeOffset = Offset.zero;
        if (_burstCtrl.isAnimating) {
          final decay = (1.0 - _burstCtrl.value);
          final amp = (_level == 1 ? 2.0 : (_level == 2 ? 3.8 : (_level == 3 ? 5.6 : 7.6))) *
              decay *
              decay;
          final t = _burstCtrl.value * 36.0;
          shakeOffset = Offset(sin(t) * amp, cos(t * 1.3) * amp * 0.7);
        }

        return Stack(
          fit: StackFit.expand,
          children: [
            Transform.translate(
              offset: shakeOffset,
              child: child!,
            ),

            // Efectos visuales perimetrales no bloqueantes (viñeta, líneas de velocidad, brasas y rayos)
            Positioned.fill(
              child: IgnorePointer(
                child: CustomPaint(
                  painter: _ChaosVfxPainter(
                    level: _level,
                    phase: _loopCtrl.value,
                    burst: _burstCtrl.isAnimating ? (1.0 - _burstCtrl.value) : 0.0,
                    primary: primary,
                    secondary: secondary,
                  ),
                ),
              ),
            ),

            // Banner minimalista temporal al subir de nivel de Caos (sin estorbar el juego)
            if (_showBanner)
              Positioned(
                top: MediaQuery.of(context).padding.top + 66,
                left: 0,
                right: 0,
                child: IgnorePointer(
                  child: Center(
                    child: TweenAnimationBuilder<double>(
                      key: ValueKey('chaos_badge_$_level'),
                      tween: Tween(begin: 0.72, end: 1.0),
                      duration: const Duration(milliseconds: 280),
                      curve: Curves.elasticOut,
                      builder: (_, sc, badge) => Transform.scale(scale: sc, child: badge),
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                        decoration: BoxDecoration(
                          gradient: LinearGradient(colors: [primary, secondary]),
                          borderRadius: BorderRadius.circular(18),
                          border: Border.all(color: Colors.white, width: 2.4),
                          boxShadow: [
                            BoxShadow(
                              color: primary.withValues(alpha: 0.55),
                              blurRadius: 14,
                              spreadRadius: 1,
                            ),
                          ],
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              _level >= 4
                                  ? Icons.bolt_rounded
                                  : Icons.local_fire_department_rounded,
                              size: 17,
                              color: Colors.white,
                            ),
                            const SizedBox(width: 5),
                            Text(
                              _levelLabel(_level),
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 13.5,
                                fontWeight: FontWeight.w900,
                                letterSpacing: 1.4,
                                decoration: TextDecoration.none,
                                shadows: [
                                  Shadow(
                                    color: GarabuTheme.deepEspresso,
                                    blurRadius: 4,
                                  ),
                                ],
                              ),
                            ),
                            if (_level >= 3) ...[
                              const SizedBox(width: 5),
                              const Icon(
                                Icons.bolt_rounded,
                                size: 17,
                                color: Color(0xFFFFEE58),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
          ],
        );
      },
      child: widget.child,
    );
  }
}

class _ChaosVfxPainter extends CustomPainter {
  final int level;
  final double phase;
  final double burst;
  final Color primary;
  final Color secondary;

  const _ChaosVfxPainter({
    required this.level,
    required this.phase,
    required this.burst,
    required this.primary,
    required this.secondary,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final pulse = 0.5 + 0.5 * sin(phase * 2 * pi * (level >= 3 ? 2.0 : 1.0));

    // 1. Viñeta pulsante alrededor del borde (centro siempre 100% limpio para ver el juego!)
    final baseEdgeAlpha = switch (level) {
      1 => 0.14 + pulse * 0.07,
      2 => 0.22 + pulse * 0.10,
      3 => 0.30 + pulse * 0.14,
      _ => 0.38 + pulse * 0.16,
    };
    final edgeAlpha = (baseEdgeAlpha + burst * 0.28).clamp(0.0, 0.72);
    final edgeColor = Color.lerp(primary, secondary, pulse)!;

    final rect = Offset.zero & size;
    final vignette = Paint()
      ..shader = RadialGradient(
        center: Alignment.center,
        radius: level >= 4 ? 0.86 : 0.94,
        colors: [
          Colors.transparent,
          Colors.transparent,
          edgeColor.withValues(alpha: edgeAlpha * 0.45),
          edgeColor.withValues(alpha: edgeAlpha),
        ],
        stops: const [0.0, 0.58, 0.84, 1.0],
      ).createShader(rect);
    canvas.drawRect(rect, vignette);

    // Destello de impacto al subir de nivel
    if (burst > 0.04) {
      canvas.drawRect(
        rect,
        Paint()..color = secondary.withValues(alpha: burst * 0.16),
      );
    }

    // 2. Líneas de velocidad / acción en los bordes (Nivel 2..4)
    if (level >= 2) {
      final lineCount = level == 2 ? 8 : (level == 3 ? 14 : 20);
      final linePaint = Paint()
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round
        ..strokeWidth = level >= 4 ? 2.4 : 1.8;

      for (int i = 0; i < lineCount; i++) {
        final isLeft = i.isEven;
        final seed = (i * 73 + 19) % 100 / 100.0;
        final yProg = ((seed + phase * (level >= 4 ? 3.0 : (level == 3 ? 2.0 : 1.0))) % 1.0);
        final y = yProg * h;
        final len = 26.0 + (i % 3) * 14.0 + level * 6.0;
        final inset = 4.0 + (i % 4) * 5.0;
        final x = isLeft ? inset : (w - inset);
        final a = (sin(yProg * pi) * (0.28 + level * 0.11)).clamp(0.0, 0.72);
        linePaint.color = (i % 3 == 0 ? const Color(0xFFFFEE58) : edgeColor).withValues(alpha: a);
        canvas.drawLine(Offset(x, y), Offset(x, y + len), linePaint);
      }
    }

    // 3. Chispas / brasas ascendentes en los márgenes laterales (Nivel 1..4)
    final sparkCount = level == 1 ? 6 : (level == 2 ? 10 : (level == 3 ? 16 : 22));
    for (int i = 0; i < sparkCount; i++) {
      final isLeft = i.isEven;
      final seed = ((i * 41 + 7) % 97) / 97.0;
      final prog = (seed + phase * (1.0 + level * 0.5)) % 1.0;
      final y = h * (1.0 - prog);
      final edgeBand = 10.0 + ((i * 29) % 24);
      final wobble = sin(prog * pi * 4 + i) * 6.0;
      final x = isLeft ? edgeBand + wobble : w - edgeBand - wobble;
      final alpha = (sin(prog * pi) * (0.40 + level * 0.12)).clamp(0.0, 0.88);
      final r = 2.0 + (i % 3) * 1.1 + (level >= 4 ? 0.8 : 0.0);
      canvas.drawCircle(
        Offset(x, y),
        r,
        Paint()
          ..color = (i % 2 == 0 ? const Color(0xFFFFEE58) : secondary).withValues(alpha: alpha),
      );
    }

    // 4. Rayos garabato eléctricos en las 4 esquinas en CAOS IV (Nivel máximo!)
    if (level >= 4) {
      final boltPaint = Paint()
        ..color = const Color(0xFFFFEE58).withValues(alpha: 0.45 + pulse * 0.40)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.4
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round;

      final jitter = sin(phase * 2 * pi * 6) * 5.0;
      final corners = [
        [const Offset(6, 42), Offset(18 + jitter, 24), const Offset(12, 16), const Offset(32, 6)],
        [Offset(w - 6, 42), Offset(w - 18 - jitter, 24), Offset(w - 12, 16), Offset(w - 32, 6)],
        [Offset(6, h - 42), Offset(18 - jitter, h - 24), Offset(12, h - 16), Offset(32, h - 6)],
        [Offset(w - 6, h - 42), Offset(w - 18 + jitter, h - 24), Offset(w - 12, h - 16), Offset(w - 32, h - 6)],
      ];
      for (final pts in corners) {
        final p = Path()..moveTo(pts[0].dx, pts[0].dy);
        for (int k = 1; k < pts.length; k++) {
          p.lineTo(pts[k].dx, pts[k].dy);
        }
        canvas.drawPath(p, boltPaint);
      }
    }
  }

  @override
  bool shouldRepaint(covariant _ChaosVfxPainter oldDelegate) => true;
}
