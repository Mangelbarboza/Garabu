import 'dart:async';
import 'dart:math';
import 'package:flutter/material.dart';
import '../../../pet/domain/pet_model.dart';

enum PetEmotion {
  happy,    // Acariciado / ronroneando / vitales excelentes: ojos '^ ^', sonrisa contenta
  eating,   // Masticando / boca abriendo y cerrando con lengüita
  sleeping, // Dormido (luz apagada): ojos cerrados pacíficos '- -', boquita relajada durmiente con respiración sutil
  hungry,   // Hambre muy baja: boquita hacia abajo
  thirsty,  // Sed muy baja: boquita seca ondulada
  sad,      // Ánimo bajo: puchero
  neutral,  // Estado normal: sonrisa suave
}

class EyeWidget extends StatelessWidget {
  final double size;
  final Color color;
  final bool hasEyelashes;
  final bool isLeft;
  final double blinkProgress; // 0.0 = Abierto, 1.0 = Cerrado
  final bool isHappy; // Ojos achinados felices estilo kawaii (^_^)
  final PetEmotion emotion;

  final Offset lookDirection;

  const EyeWidget({
    super.key,
    this.size = 28.0,
    required this.color,
    this.hasEyelashes = false,
    this.isLeft = true,
    this.blinkProgress = 0.0,
    this.isHappy = false,
    this.emotion = PetEmotion.neutral,
    this.lookDirection = Offset.zero,
  });

  @override
  Widget build(BuildContext context) {
    final lashExtra = hasEyelashes ? (size * (8.0 / 30.0)) : 0.0;
    return SizedBox(
      width: size,
      height: size + lashExtra,
      child: CustomPaint(
        painter: _EyePainter(
          color: color,
          hasEyelashes: hasEyelashes,
          isLeft: isLeft,
          blinkProgress: blinkProgress,
          isHappy: isHappy,
          emotion: emotion,
          lookDirection: lookDirection,
        ),
      ),
    );
  }
}

class _EyePainter extends CustomPainter {
  final Color color;
  final bool hasEyelashes;
  final bool isLeft;
  final double blinkProgress;
  final bool isHappy;
  final PetEmotion emotion;
  final Offset lookDirection;

  _EyePainter({
    required this.color,
    required this.hasEyelashes,
    required this.isLeft,
    required this.blinkProgress,
    required this.isHappy,
    this.emotion = PetEmotion.neutral,
    this.lookDirection = Offset.zero,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final eyeDiameter = size.width;
    final s = (eyeDiameter / 30.0).clamp(0.18, 2.5);
    final eyeCenter = Offset(
      eyeDiameter / 2,
      hasEyelashes ? (size.height - eyeDiameter / 2) : (size.height / 2),
    );

    final isLooking = lookDirection != Offset.zero;
    final isCheer = isHappy && !isLooking;
    final isAsleep = emotion == PetEmotion.sleeping;

    // Si está achinado de felicidad (^_^) o totalmente cerrado por sueño o parpadeo
    if (isCheer || isAsleep || (blinkProgress >= 0.85 && !isLooking)) {
      final linePaint = Paint()
        ..color = const Color(0xFF2C2420)
        ..style = PaintingStyle.stroke
        ..strokeWidth = (2.4 * s).clamp(0.85, 4.0)
        ..strokeCap = StrokeCap.round;

      final path = Path();
      if (isCheer) {
        // Arco hacia arriba (feliz)
        path.moveTo(eyeCenter.dx - eyeDiameter * 0.45, eyeCenter.dy + 2 * s);
        path.quadraticBezierTo(
          eyeCenter.dx,
          eyeCenter.dy - eyeDiameter * 0.4,
          eyeCenter.dx + eyeDiameter * 0.45,
          eyeCenter.dy + 2 * s,
        );
      } else {
        // Arco suave hacia abajo (sueño pacífico o parpadeo)
        path.moveTo(eyeCenter.dx - eyeDiameter * 0.45, eyeCenter.dy - 2 * s);
        path.quadraticBezierTo(
          eyeCenter.dx,
          eyeCenter.dy + eyeDiameter * 0.35,
          eyeCenter.dx + eyeDiameter * 0.45,
          eyeCenter.dy - 2 * s,
        );
      }
      canvas.drawPath(path, linePaint);

      // Pestañas cuando está cerrado (escaladas proporcionalmente)
      if (hasEyelashes) {
        final lashPaint = Paint()
          ..color = const Color(0xFF2C2420)
          ..style = PaintingStyle.stroke
          ..strokeWidth = (1.8 * s).clamp(0.7, 3.2)
          ..strokeCap = StrokeCap.round;

        final midX = eyeCenter.dx;
        final midY = eyeCenter.dy + (isHappy ? -eyeDiameter * 0.2 : eyeDiameter * 0.2);
        canvas.drawLine(Offset(midX - 5 * s, midY), Offset(midX - 9 * s, midY - 4 * s), lashPaint);
        canvas.drawLine(Offset(midX, midY), Offset(midX, midY - 5 * s), lashPaint);
        canvas.drawLine(Offset(midX + 5 * s, midY), Offset(midX + 9 * s, midY - 4 * s), lashPaint);
      }
      return;
    }

    // Escala vertical para parpadeo fluido
    final scaleY = (1.0 - (blinkProgress * 0.85)).clamp(0.15, 1.0);

    canvas.save();
    canvas.translate(eyeCenter.dx, eyeCenter.dy);
    canvas.scale(1.0, scaleY);
    canvas.translate(-eyeCenter.dx, -eyeCenter.dy);

    // Fondo blanco del globo ocular
    final scleraPaint = Paint()
      ..color = Colors.white
      ..style = PaintingStyle.fill;
    canvas.drawCircle(eyeCenter, eyeDiameter / 2, scleraPaint);

    // Borde exterior proporcional
    final borderPaint = Paint()
      ..color = const Color(0xFF2C2420)
      ..style = PaintingStyle.stroke
      ..strokeWidth = (2.0 * s).clamp(0.75, 3.5);
    canvas.drawCircle(eyeCenter, eyeDiameter / 2, borderPaint);

    // Iris del color seleccionado con desplazamiento de mirada
    final irisRadius = eyeDiameter * 0.35;
    final lookOffset = Offset(
      lookDirection.dx.clamp(-1.0, 1.0) * (irisRadius * 0.45),
      lookDirection.dy.clamp(-1.0, 1.0) * (irisRadius * 0.45),
    );
    final pupilCenter = eyeCenter + lookOffset;

    final irisPaint = Paint()
      ..color = color
      ..style = PaintingStyle.fill;
    canvas.drawCircle(pupilCenter, irisRadius, irisPaint);

    // Pupila oscura profunda
    final pupilPaint = Paint()
      ..color = const Color(0xFF151210)
      ..style = PaintingStyle.fill;
    canvas.drawCircle(pupilCenter, irisRadius * 0.55, pupilPaint);

    // Brillo / Reflejo de luz
    final shinePaint = Paint()
      ..color = Colors.white
      ..style = PaintingStyle.fill;
    canvas.drawCircle(
      pupilCenter + Offset(-irisRadius * 0.3, -irisRadius * 0.3),
      irisRadius * 0.28,
      shinePaint,
    );

    canvas.restore();

    // Pestañas normales si el ojo está abierto (escaladas proporcionalmente)
    if (hasEyelashes) {
      final lashPaint = Paint()
        ..color = const Color(0xFF2C2420)
        ..style = PaintingStyle.stroke
        ..strokeWidth = (1.8 * s).clamp(0.7, 3.2)
        ..strokeCap = StrokeCap.round;

      final topY = eyeCenter.dy - ((eyeDiameter / 2) * scaleY);
      final midX = eyeCenter.dx;

      if (isLeft) {
        canvas.drawLine(Offset(midX - 4 * s, topY + 2 * s), Offset(midX - 9 * s, topY - 5 * s), lashPaint);
        canvas.drawLine(Offset(midX, topY), Offset(midX - 1 * s, topY - 7 * s), lashPaint);
        canvas.drawLine(Offset(midX + 4 * s, topY + 2 * s), Offset(midX + 6 * s, topY - 5 * s), lashPaint);
      } else {
        canvas.drawLine(Offset(midX - 4 * s, topY + 2 * s), Offset(midX - 6 * s, topY - 5 * s), lashPaint);
        canvas.drawLine(Offset(midX, topY), Offset(midX + 1 * s, topY - 7 * s), lashPaint);
        canvas.drawLine(Offset(midX + 4 * s, topY + 2 * s), Offset(midX + 9 * s, topY - 5 * s), lashPaint);
      }
    }
  }

  @override
  bool shouldRepaint(covariant _EyePainter oldDelegate) {
    return oldDelegate.color != color ||
        oldDelegate.hasEyelashes != hasEyelashes ||
        oldDelegate.isLeft != isLeft ||
        oldDelegate.blinkProgress != blinkProgress ||
        oldDelegate.isHappy != isHappy ||
        oldDelegate.emotion != emotion ||
        oldDelegate.lookDirection != lookDirection;
  }
}

/// Widget para posicionar y arrastrar un ojo sobre el canvas interactivo
class DraggableEye extends StatelessWidget {
  final RelativePoint position;
  final Size canvasSize;
  final Color color;
  final bool hasEyelashes;
  final bool isLeft;
  final ValueChanged<RelativePoint> onPositionChanged;

  const DraggableEye({
    super.key,
    required this.position,
    required this.canvasSize,
    required this.color,
    required this.hasEyelashes,
    required this.isLeft,
    required this.onPositionChanged,
  });

  @override
  Widget build(BuildContext context) {
    const eyeSize = 32.0;
    final pixelX = (position.x * canvasSize.width) - (eyeSize / 2);
    final pixelY = (position.y * canvasSize.height) - (eyeSize / 2);

    return Positioned(
      left: pixelX,
      top: pixelY,
      child: GestureDetector(
        onPanUpdate: (details) {
          final newPixelX = pixelX + details.delta.dx + (eyeSize / 2);
          final newPixelY = pixelY + details.delta.dy + (eyeSize / 2);

          final clampedX = (newPixelX / canvasSize.width).clamp(0.08, 0.92);
          final clampedY = (newPixelY / canvasSize.height).clamp(0.08, 0.92);

          onPositionChanged(RelativePoint(x: clampedX, y: clampedY));
        },
        child: Container(
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            border: Border.all(color: Colors.brown.withValues(alpha: 0.3), width: 1.5),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.12),
                blurRadius: 4,
                offset: const Offset(0, 2),
              ),
            ],
          ),
          child: EyeWidget(
            size: eyeSize,
            color: color,
            hasEyelashes: hasEyelashes,
            isLeft: isLeft,
          ),
        ),
      ),
    );
  }
}

/// Widget para renderizar un ojo estático con coordenadas relativas fijas.
/// Si [eyeSize] no se especifica, escala automáticamente a la proporción del Dashboard (30 / 340).
class StaticEyeOverlay extends StatelessWidget {
  final RelativePoint position;
  final Size canvasSize;
  final Color color;
  final bool hasEyelashes;
  final bool isLeft;
  final double? eyeSize;
  final double blinkProgress;
  final bool isHappy;
  final PetEmotion emotion;
  final Offset lookDirection;

  const StaticEyeOverlay({
    super.key,
    required this.position,
    required this.canvasSize,
    required this.color,
    required this.hasEyelashes,
    required this.isLeft,
    this.eyeSize,
    this.blinkProgress = 0.0,
    this.isHappy = false,
    this.emotion = PetEmotion.neutral,
    this.lookDirection = Offset.zero,
  });

  /// Calcula el tamaño proporcional del ojo respecto al tamaño del contenedor de la mascota.
  static double proportionalEyeSize(Size canvasSize) {
    return (canvasSize.shortestSide * (30.0 / 340.0)).clamp(3.2, 42.0);
  }

  @override
  Widget build(BuildContext context) {
    final resolvedEyeSize = eyeSize ?? proportionalEyeSize(canvasSize);
    final pixelX = (position.x * canvasSize.width) - (resolvedEyeSize / 2);
    final pixelY = (position.y * canvasSize.height) - (resolvedEyeSize / 2);

    return Positioned(
      left: pixelX,
      top: pixelY,
      child: EyeWidget(
        size: resolvedEyeSize,
        color: color,
        hasEyelashes: hasEyelashes,
        isLeft: isLeft,
        blinkProgress: blinkProgress,
        isHappy: isHappy,
        emotion: emotion,
        lookDirection: lookDirection,
      ),
    );
  }
}

/// Widget animado para renderizar ojos que parpadean periódicamente y responden a felicidad
class BlinkingEyeOverlay extends StatefulWidget {
  final RelativePoint position;
  final Size canvasSize;
  final Color color;
  final bool hasEyelashes;
  final bool isLeft;
  final double eyeSize;
  final bool isHappy;

  const BlinkingEyeOverlay({
    super.key,
    required this.position,
    required this.canvasSize,
    required this.color,
    required this.hasEyelashes,
    required this.isLeft,
    this.eyeSize = 30.0,
    this.isHappy = false,
  });

  @override
  State<BlinkingEyeOverlay> createState() => _BlinkingEyeOverlayState();
}

class _BlinkingEyeOverlayState extends State<BlinkingEyeOverlay>
    with SingleTickerProviderStateMixin {
  late AnimationController _blinkController;
  Timer? _blinkTimer;
  final _random = Random();

  @override
  void initState() {
    super.initState();
    _blinkController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 140),
    );
    _scheduleNextBlink();
  }

  void _scheduleNextBlink() {
    _blinkTimer?.cancel();
    // Parpadea entre 3 y 5.5 segundos de forma natural
    final delayMs = 3000 + _random.nextInt(2500);
    _blinkTimer = Timer(Duration(milliseconds: delayMs), () async {
      if (!mounted) return;
      if (!widget.isHappy) {
        await _blinkController.forward();
        if (mounted) {
          await _blinkController.reverse();
        }
      }
      if (mounted) {
        _scheduleNextBlink();
      }
    });
  }

  @override
  void dispose() {
    _blinkTimer?.cancel();
    _blinkController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final pixelX = (widget.position.x * widget.canvasSize.width) - (widget.eyeSize / 2);
    final pixelY = (widget.position.y * widget.canvasSize.height) - (widget.eyeSize / 2);

    return Positioned(
      left: pixelX,
      top: pixelY,
      child: AnimatedBuilder(
        animation: _blinkController,
        builder: (context, _) {
          return EyeWidget(
            size: widget.eyeSize,
            color: widget.color,
            hasEyelashes: widget.hasEyelashes,
            isLeft: widget.isLeft,
            blinkProgress: _blinkController.value,
            isHappy: widget.isHappy,
          );
        },
      ),
    );
  }
}

class MouthWidget extends StatefulWidget {
  final double size;
  final bool isOpen;
  final bool isChewing;
  final PetEmotion emotion;

  const MouthWidget({
    super.key,
    this.size = 24.0,
    this.isOpen = false,
    this.isChewing = false,
    this.emotion = PetEmotion.neutral,
  });

  @override
  State<MouthWidget> createState() => _MouthWidgetState();
}

class _MouthWidgetState extends State<MouthWidget> with TickerProviderStateMixin {
  late AnimationController _breatheController;
  late AnimationController _chewController;

  @override
  void initState() {
    super.initState();
    _breatheController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2200),
    )..repeat(reverse: true);

    _chewController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 200),
    );
    if (widget.isChewing) {
      _chewController.repeat(reverse: true);
    }
  }

  @override
  void didUpdateWidget(covariant MouthWidget oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.isChewing != oldWidget.isChewing) {
      if (widget.isChewing) {
        _chewController.repeat(reverse: true);
      } else {
        _chewController.stop();
        _chewController.reset();
      }
    }
  }

  @override
  void dispose() {
    _breatheController.dispose();
    _chewController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: Listenable.merge([_breatheController, _chewController]),
      builder: (context, _) {
        final breathe = widget.emotion == PetEmotion.sleeping ? _breatheController.value : 0.0;
        final chew = widget.isChewing
            ? _chewController.value
            : (widget.isOpen ? 1.0 : 0.0);

        return SizedBox(
          width: widget.size,
          height: widget.size * 0.65,
          child: CustomPaint(
            painter: _MouthSmilePainter(
              openProgress: chew,
              emotion: widget.emotion,
              breathe: breathe,
            ),
          ),
        );
      },
    );
  }
}

class _MouthSmilePainter extends CustomPainter {
  final double openProgress;
  final PetEmotion emotion;
  final double breathe;

  _MouthSmilePainter({
    this.openProgress = 0.0,
    this.emotion = PetEmotion.neutral,
    this.breathe = 0.0,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final s = (size.width / 28.0).clamp(0.22, 2.2);
    final strokePaint = Paint()
      ..color = const Color(0xFF2C2420)
      ..strokeWidth = (2.4 * s).clamp(0.85, 3.8)
      ..strokeCap = StrokeCap.round
      ..style = PaintingStyle.stroke;

    final fillPaint = Paint()
      ..color = const Color(0xFF2C2420)
      ..style = PaintingStyle.fill;

    // 1. Durmiendo: boquita pequeña 'o' relajada de respiración
    if (emotion == PetEmotion.sleeping && openProgress < 0.1) {
      final cx = size.width * 0.5;
      final cy = size.height * 0.5;
      final rx = (size.width * 0.13) + (breathe * 1.6 * s);
      final ry = (size.height * 0.16) + (breathe * 2.2 * s);
      canvas.drawOval(
        Rect.fromCenter(center: Offset(cx, cy), width: rx * 2, height: ry * 2),
        strokePaint..strokeWidth = (2.0 * s).clamp(0.8, 3.4),
      );
      return;
    }

    // 2. Abierta o Masticando (openProgress > 0)
    if (openProgress > 0.05 || emotion == PetEmotion.eating) {
      final scale = openProgress.clamp(0.25, 1.0);
      final path = Path();
      path.moveTo(size.width * 0.1, size.height * 0.2);
      path.quadraticBezierTo(
        size.width * 0.5,
        size.height * (0.35 + (scale * 0.8)),
        size.width * 0.9,
        size.height * 0.2,
      );
      path.close();
      canvas.drawPath(path, fillPaint);

      final tonguePaint = Paint()
        ..color = const Color(0xFFFF8B94)
        ..style = PaintingStyle.fill;
      final tonguePath = Path();
      tonguePath.moveTo(size.width * 0.3, size.height * (0.4 + (scale * 0.15)));
      tonguePath.quadraticBezierTo(
        size.width * 0.5,
        size.height * (0.4 + (scale * 0.7)),
        size.width * 0.7,
        size.height * (0.4 + (scale * 0.15)),
      );
      tonguePath.close();
      canvas.drawPath(tonguePath, tonguePaint);
      return;
    }

    // 3. Hambriento o Triste
    if (emotion == PetEmotion.hungry || emotion == PetEmotion.sad) {
      final path = Path();
      path.moveTo(size.width * 0.18, size.height * 0.75);
      path.quadraticBezierTo(
        size.width * 0.5,
        size.height * 0.2,
        size.width * 0.82,
        size.height * 0.75,
      );
      canvas.drawPath(path, strokePaint);
      return;
    }

    // 4. Sediento: boquita ondulada / seca
    if (emotion == PetEmotion.thirsty) {
      final path = Path();
      path.moveTo(size.width * 0.15, size.height * 0.5);
      path.quadraticBezierTo(size.width * 0.35, size.height * 0.25, size.width * 0.5, size.height * 0.5);
      path.quadraticBezierTo(size.width * 0.65, size.height * 0.75, size.width * 0.85, size.height * 0.5);
      canvas.drawPath(path, strokePaint);
      return;
    }

    // 5. Feliz / Neutral: Sonrisa alegre por defecto
    final path = Path();
    path.moveTo(size.width * 0.1, size.height * 0.26);
    path.quadraticBezierTo(
      size.width * 0.5,
      size.height * 1.05,
      size.width * 0.9,
      size.height * 0.26,
    );
    canvas.drawPath(path, strokePaint);
  }

  @override
  bool shouldRepaint(covariant _MouthSmilePainter oldDelegate) =>
      oldDelegate.openProgress != openProgress ||
      oldDelegate.emotion != emotion ||
      oldDelegate.breathe != breathe;
}

/// Widget para posicionar y arrastrar la boca sobre el canvas interactivo
class DraggableMouth extends StatelessWidget {
  final RelativePoint position;
  final Size canvasSize;
  final ValueChanged<RelativePoint> onPositionChanged;

  const DraggableMouth({
    super.key,
    required this.position,
    required this.canvasSize,
    required this.onPositionChanged,
  });

  @override
  Widget build(BuildContext context) {
    const mouthWidth = 36.0;
    const mouthHeight = 24.0;
    final pixelX = (position.x * canvasSize.width) - (mouthWidth / 2);
    final pixelY = (position.y * canvasSize.height) - (mouthHeight / 2);

    return Positioned(
      left: pixelX,
      top: pixelY,
      child: GestureDetector(
        onPanUpdate: (details) {
          final newPixelX = pixelX + details.delta.dx + (mouthWidth / 2);
          final newPixelY = pixelY + details.delta.dy + (mouthHeight / 2);

          final clampedX = (newPixelX / canvasSize.width).clamp(0.08, 0.92);
          final clampedY = (newPixelY / canvasSize.height).clamp(0.08, 0.92);

          onPositionChanged(RelativePoint(x: clampedX, y: clampedY));
        },
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: 0.85),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: Colors.brown.withValues(alpha: 0.4), width: 1.5),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.1),
                blurRadius: 4,
                offset: const Offset(0, 2),
              ),
            ],
          ),
          child: const MouthWidget(size: 24.0),
        ),
      ),
    );
  }
}

/// Widget para renderizar la boca estática o animada
class StaticMouthOverlay extends StatelessWidget {
  final RelativePoint position;
  final Size canvasSize;
  final double size;
  final bool isOpen;
  final PetEmotion emotion;

  const StaticMouthOverlay({
    super.key,
    required this.position,
    required this.canvasSize,
    this.size = 28.0,
    this.isOpen = false,
    this.emotion = PetEmotion.neutral,
  });

  @override
  Widget build(BuildContext context) {
    final pixelX = (position.x * canvasSize.width) - (size / 2);
    final pixelY = (position.y * canvasSize.height) - (size * 0.3);

    return Positioned(
      left: pixelX,
      top: pixelY,
      child: MouthWidget(
        size: size,
        isOpen: isOpen,
        emotion: emotion,
      ),
    );
  }
}
