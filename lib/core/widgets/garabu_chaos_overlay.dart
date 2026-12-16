import 'dart:async';
import 'dart:math';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../services/audio_service.dart';
import '../theme/garabu_theme.dart';

/// Capa global reactiva de efectos visuales y vibración rítmica para los 4 niveles de intensidad:
/// - Mantiene SIEMPRE el mismo árbol de widgets alrededor de `child` (jamás reparenta ni causa
///   mini-stutter al pasar de nivel 0 → 1 → 2 → 3 → 4).
/// - Muestra el motivo real del cambio de intensidad (ej. "3,000 m", "¡Punto de Partido!").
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
  String? _bannerLabel;
  int _bannerPulseId = 0;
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
      duration: const Duration(milliseconds: 420),
    );
    _level = _audio.chaosStateNotifier.value.level;
    _audio.chaosStateNotifier.addListener(_onChaosChanged);
    if (_level > 0) {
      _loopCtrl.repeat();
    }
  }

  @override
  void dispose() {
    _audio.chaosStateNotifier.removeListener(_onChaosChanged);
    _bannerTimer?.cancel();
    _heartbeatTimer?.cancel();
    _loopCtrl.dispose();
    _burstCtrl.dispose();
    super.dispose();
  }

  void _onChaosChanged() {
    if (!mounted) return;
    final state = _audio.chaosStateNotifier.value;
    final next = state.level.clamp(0, 4);
    final escalated = next > _level;
    _level = next;

    _heartbeatTimer?.cancel();
    _bannerTimer?.cancel();

    if (_level == 0) {
      _loopCtrl.stop();
      _burstCtrl.stop();
      setState(() {
        _showBanner = false;
        _bannerLabel = null;
      });
      return;
    }

    if (!_loopCtrl.isAnimating) {
      _loopCtrl.repeat();
    }

    if (escalated && state.showBanner && state.label != null && state.label!.isNotEmpty) {
      _burstCtrl.forward(from: 0.0);
      setState(() {
        _bannerLabel = state.label;
        _bannerPulseId = state.pulseId;
        _showBanner = true;
      });
      _bannerTimer = Timer(const Duration(milliseconds: 1850), () {
        if (mounted) setState(() => _showBanner = false);
      });
    } else {
      setState(() => _showBanner = false);
    }

    if (_level >= 3) {
      final intervalMs = _level >= 4 ? 2200 : 3400;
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

  @override
  Widget build(BuildContext context) {
    // Estructura fija en todo momento: `widget.child` jamás se reparenta ni reconstruye al subir de nivel!
    return Stack(
      fit: StackFit.expand,
      children: [
        // Solo escucha `_burstCtrl` (shake breve de 420ms) -> 0 trabajo en frames normales!
        AnimatedBuilder(
          animation: _burstCtrl,
          child: widget.child,
          builder: (context, child) {
            if (!_burstCtrl.isAnimating || _level <= 0) {
              return child!;
            }
            final decay = 1.0 - _burstCtrl.value;
            final amp = (_level == 1 ? 2.0 : (_level == 2 ? 3.5 : (_level == 3 ? 5.2 : 7.0))) *
                decay *
                decay;
            final t = _burstCtrl.value * 34.0;
            return Transform.translate(
              offset: Offset(sin(t) * amp, cos(t * 1.3) * amp * 0.7),
              child: child!,
            );
          },
        ),

        // Capa VFX liviana en bordes (solo activa cuando _level > 0)
        if (_level > 0)
          Positioned.fill(
            child: IgnorePointer(
              child: AnimatedBuilder(
                animation: Listenable.merge([_loopCtrl, _burstCtrl]),
                builder: (_, __) => CustomPaint(
                  painter: _ChaosVfxPainter(
                    level: _level,
                    phase: _loopCtrl.value,
                    burst: _burstCtrl.isAnimating ? (1.0 - _burstCtrl.value) : 0.0,
                    primary: _primaryColor(_level),
                    secondary: _secondaryColor(_level),
                  ),
                ),
              ),
            ),
          ),

        // Banner contextual con el motivo real del cambio (ej. "3,000 m", "¡Turbo 1,500 m!")
        if (_level > 0 && _showBanner && _bannerLabel != null)
          Positioned(
            top: MediaQuery.of(context).padding.top + 66,
            left: 0,
            right: 0,
            child: IgnorePointer(
              child: Center(
                child: TweenAnimationBuilder<double>(
                  key: ValueKey('chaos_badge_$_bannerPulseId'),
                  tween: Tween(begin: 0.74, end: 1.0),
                  duration: const Duration(milliseconds: 280),
                  curve: Curves.elasticOut,
                  builder: (_, sc, badge) => Transform.scale(scale: sc, child: badge),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        colors: [_primaryColor(_level), _secondaryColor(_level)],
                      ),
                      borderRadius: BorderRadius.circular(18),
                      border: Border.all(color: Colors.white, width: 2.4),
                      boxShadow: [
                        BoxShadow(
                          color: _primaryColor(_level).withValues(alpha: 0.55),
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
                        const SizedBox(width: 6),
                        Text(
                          _bannerLabel!,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 13.5,
                            fontWeight: FontWeight.w900,
                            letterSpacing: 0.6,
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
                            size: 16,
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

    final baseEdgeAlpha = switch (level) {
      1 => 0.13 + pulse * 0.06,
      2 => 0.20 + pulse * 0.09,
      3 => 0.28 + pulse * 0.13,
      _ => 0.36 + pulse * 0.15,
    };
    final edgeAlpha = (baseEdgeAlpha + burst * 0.26).clamp(0.0, 0.70);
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

    if (burst > 0.04) {
      canvas.drawRect(
        rect,
        Paint()..color = secondary.withValues(alpha: burst * 0.15),
      );
    }

    if (level >= 2) {
      final lineCount = level == 2 ? 8 : (level == 3 ? 14 : 20);
      final linePaint = Paint()
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round
        ..strokeWidth = level >= 4 ? 2.4 : 1.8;

      for (int i = 0; i < lineCount; i++) {
        final isLeft = i.isEven;
        final seed = (i * 73 + 19) % 100 / 100.0;
        final yProg = (seed + phase * (level >= 4 ? 3.0 : (level == 3 ? 2.0 : 1.0))) % 1.0;
        final y = yProg * h;
        final len = 26.0 + (i % 3) * 14.0 + level * 6.0;
        final inset = 4.0 + (i % 4) * 5.0;
        final x = isLeft ? inset : (w - inset);
        final a = (sin(yProg * pi) * (0.28 + level * 0.11)).clamp(0.0, 0.72);
        linePaint.color = (i % 3 == 0 ? const Color(0xFFFFEE58) : edgeColor).withValues(alpha: a);
        canvas.drawLine(Offset(x, y), Offset(x, y + len), linePaint);
      }
    }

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
