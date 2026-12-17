import 'dart:math';
import 'package:flutter/material.dart';
import '../../../core/theme/garabu_theme.dart';

/// Íconos vectoriales minimalistas hechos a medida para identificar cada minijuego al instante.
class GameCustomIcon extends StatelessWidget {
  final String gameId;
  final double size;

  const GameCustomIcon({
    super.key,
    required this.gameId,
    this.size = 46,
  });

  @override
  Widget build(BuildContext context) {
    final bg = _bgColor(gameId);
    final border = _accentColor(gameId).withValues(alpha: 0.45);

    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: border, width: 1.5),
      ),
      child: CustomPaint(
        painter: _GameIconPainter(
          gameId: gameId,
          accent: _accentColor(gameId),
        ),
      ),
    );
  }

  static Color _accentColor(String id) {
    switch (id) {
      case 'atrapa_garabutos':
        return const Color(0xFFFF8F00);
      case 'fusion_frutas':
        return const Color(0xFF0288D1);
      case 'batalla_cosquillas':
        return const Color(0xFFE91E63);
      case 'salto_garabu':
        return const Color(0xFF43A047);
      case 'garabu_run':
        return const Color(0xFF6D4C41);
      case 'garabu_colinas':
        return const Color(0xFFD84315);
      case 'brinca_nubes':
        return const Color(0xFF00ACC1);
      case 'vibora_frutal':
        return const Color(0xFF2E7D32);
      case 'frutas_match':
        return const Color(0xFFAB47BC);
      case 'corta_frutas':
        return const Color(0xFFE53935);
      case 'memoria_frutal':
        return const Color(0xFF5C6BC0);
      case 'torre_garabu':
        return const Color(0xFFF4511E);
      case 'esquiva_lluvia':
        return const Color(0xFF3949AB);
      case 'simon_garabu':
        return const Color(0xFF00897B);
      case 'tic_tac_toe':
        return const Color(0xFFEF6C00);
      case 'garabu_hockey':
        return const Color(0xFF00897B);
      case 'p2p_uno_frutal':
        return const Color(0xFFE53935);
      case 'p2p_conecta4':
        return const Color(0xFF8D6E63);
      case 'p2p_batalla_naval':
        return const Color(0xFF0288D1);
      case 'p2p_othello':
        return const Color(0xFF2E7D32);
      case 'p2p_memorama_duelo':
        return const Color(0xFF5C6BC0);
      case 'p2p_pong':
        return const Color(0xFF37474F);
      case 'p2p_penales':
        return const Color(0xFF43A047);
      case 'p2p_tiro_blanco':
        return const Color(0xFFD81B60);
      case 'p2p_duelo_reflejos':
        return const Color(0xFFFF8F00);
      case 'p2p_futbol_chapas':
        return const Color(0xFF388E3C);
      case 'p2p_mini_golf':
        return const Color(0xFF2E7D32);
      case 'p2p_billar':
        return const Color(0xFF1B5E20);
      case 'p2p_puntos_cajas':
        return const Color(0xFF5E35B1);
      case 'p2p_damas':
        return const Color(0xFF8D4E2A);
      case 'p2p_domino':
        return const Color(0xFF4E342E);
      case 'p2p_bingo':
        return const Color(0xFFC62828);
      case 'p2p_disco_garabu':
        return const Color(0xFFE91E63);
      case 'p2p_2v2_hockey':
        return const Color(0xFF00897B);
      case 'p2p_2v2_guerra_frutas':
        return const Color(0xFFE53935);
      case 'p2p_2v2_tira_cuerda':
        return const Color(0xFFF57C00);
      case 'trivia_pareja':
        return const Color(0xFFD81B60);
      case 'dibuja_adivina':
        return const Color(0xFF673AB7);
      default:
        return GarabuTheme.primaryBrown;
    }
  }

  static Color _bgColor(String id) {
    return _accentColor(id).withValues(alpha: 0.12);
  }
}

class _GameIconPainter extends CustomPainter {
  final String gameId;
  final Color accent;

  _GameIconPainter({required this.gameId, required this.accent});

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final stroke = Paint()
      ..color = accent
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.4
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    final fill = Paint()
      ..color = accent
      ..style = PaintingStyle.fill;
    final softFill = Paint()
      ..color = accent.withValues(alpha: 0.28)
      ..style = PaintingStyle.fill;

    switch (gameId) {
      case 'atrapa_garabutos':
        // Canasta recibiendo fruta cayendo
        canvas.drawCircle(Offset(w * 0.5, h * 0.28), w * 0.13, fill);
        canvas.drawLine(Offset(w * 0.5, h * 0.44), Offset(w * 0.5, h * 0.53), stroke);
        final basket = Path()
          ..moveTo(w * 0.22, h * 0.62)
          ..lineTo(w * 0.30, h * 0.82)
          ..lineTo(w * 0.70, h * 0.82)
          ..lineTo(w * 0.78, h * 0.62)
          ..close();
        canvas.drawPath(basket, softFill);
        canvas.drawPath(basket, stroke);
        break;

      case 'fusion_frutas':
        // Dos círculos pequeños fusionándose en un vaso/gota grande
        canvas.drawCircle(Offset(w * 0.30, h * 0.30), w * 0.11, softFill);
        canvas.drawCircle(Offset(w * 0.30, h * 0.30), w * 0.11, stroke);
        canvas.drawCircle(Offset(w * 0.70, h * 0.30), w * 0.11, softFill);
        canvas.drawCircle(Offset(w * 0.70, h * 0.30), w * 0.11, stroke);
        canvas.drawCircle(Offset(w * 0.50, h * 0.66), w * 0.21, fill);
        break;

      case 'batalla_cosquillas':
        // Carita feliz con líneas de cosquillas alrededor
        canvas.drawCircle(Offset(w * 0.5, h * 0.52), w * 0.26, softFill);
        canvas.drawCircle(Offset(w * 0.5, h * 0.52), w * 0.26, stroke);
        canvas.drawCircle(Offset(w * 0.41, h * 0.46), 2.1, fill);
        canvas.drawCircle(Offset(w * 0.59, h * 0.46), 2.1, fill);
        canvas.drawArc(
          Rect.fromCenter(center: Offset(w * 0.5, h * 0.54), width: w * 0.24, height: h * 0.18),
          0.15,
          pi - 0.3,
          false,
          stroke,
        );
        canvas.drawLine(Offset(w * 0.16, h * 0.26), Offset(w * 0.24, h * 0.32), stroke);
        canvas.drawLine(Offset(w * 0.84, h * 0.26), Offset(w * 0.76, h * 0.32), stroke);
        break;

      case 'salto_garabu':
        // Dos tubos/lápices con criatura volando entre medio
        canvas.drawRRect(
          RRect.fromRectAndRadius(Rect.fromLTWH(w * 0.62, h * 0.14, w * 0.18, h * 0.24), const Radius.circular(4)),
          softFill,
        );
        canvas.drawRRect(
          RRect.fromRectAndRadius(Rect.fromLTWH(w * 0.62, h * 0.64, w * 0.18, h * 0.24), const Radius.circular(4)),
          softFill,
        );
        canvas.drawCircle(Offset(w * 0.34, h * 0.48), w * 0.14, fill);
        final wing = Path()
          ..moveTo(w * 0.22, h * 0.48)
          ..quadraticBezierTo(w * 0.14, h * 0.36, w * 0.28, h * 0.40);
        canvas.drawPath(wing, stroke);
        break;

      case 'garabu_run':
        // Suelo + arco de salto + obstáculo
        canvas.drawLine(Offset(w * 0.14, h * 0.78), Offset(w * 0.86, h * 0.78), stroke);
        canvas.drawRRect(
          RRect.fromRectAndRadius(Rect.fromLTWH(w * 0.58, h * 0.56, w * 0.14, h * 0.22), const Radius.circular(3)),
          softFill,
        );
        canvas.drawRRect(
          RRect.fromRectAndRadius(Rect.fromLTWH(w * 0.58, h * 0.56, w * 0.14, h * 0.22), const Radius.circular(3)),
          stroke,
        );
        final arc = Path()
          ..moveTo(w * 0.22, h * 0.62)
          ..quadraticBezierTo(w * 0.42, h * 0.18, w * 0.62, h * 0.38);
        canvas.drawPath(arc, stroke);
        canvas.drawCircle(Offset(w * 0.36, h * 0.34), w * 0.11, fill);
        break;

      case 'brinca_nubes':
        // Escalera de plataformas + flecha hacia arriba
        canvas.drawLine(Offset(w * 0.20, h * 0.76), Offset(w * 0.46, h * 0.76), stroke..strokeWidth = 3.2);
        canvas.drawLine(Offset(w * 0.52, h * 0.56), Offset(w * 0.80, h * 0.56), stroke..strokeWidth = 3.2);
        canvas.drawLine(Offset(w * 0.24, h * 0.36), Offset(w * 0.52, h * 0.36), stroke..strokeWidth = 3.2);
        canvas.drawCircle(Offset(w * 0.38, h * 0.22), w * 0.10, fill);
        break;

      case 'vibora_frutal':
        // Serpiente en S y frutita al final
        final snake = Path()
          ..moveTo(w * 0.22, h * 0.72)
          ..lineTo(w * 0.52, h * 0.72)
          ..lineTo(w * 0.52, h * 0.46)
          ..lineTo(w * 0.26, h * 0.46)
          ..lineTo(w * 0.26, h * 0.26)
          ..lineTo(w * 0.60, h * 0.26);
        canvas.drawPath(snake, stroke..strokeWidth = 4.2);
        canvas.drawCircle(Offset(w * 0.76, h * 0.26), w * 0.10, fill);
        break;

      case 'frutas_match':
        // Cuadrícula 3x3 con 3 en línea resaltados
        for (int r = 0; r < 3; r++) {
          for (int c = 0; c < 3; c++) {
            final cx = w * (0.26 + c * 0.24);
            final cy = h * (0.26 + r * 0.24);
            canvas.drawCircle(Offset(cx, cy), w * 0.085, r == 1 ? fill : softFill);
          }
        }
        break;

      case 'corta_frutas':
        // Círculo partido en dos por un tajo diagonal
        canvas.drawArc(
          Rect.fromCenter(center: Offset(w * 0.46, h * 0.46), width: w * 0.42, height: h * 0.42),
          pi * 0.75,
          pi,
          true,
          softFill,
        );
        canvas.drawArc(
          Rect.fromCenter(center: Offset(w * 0.54, h * 0.54), width: w * 0.42, height: h * 0.42),
          -pi * 0.25,
          pi,
          true,
          fill,
        );
        canvas.drawLine(Offset(w * 0.18, h * 0.82), Offset(w * 0.82, h * 0.18), stroke..strokeWidth = 2.6);
        break;

      case 'memoria_frutal':
        // Dos tarjetitas volteadas
        canvas.drawRRect(
          RRect.fromRectAndRadius(Rect.fromLTWH(w * 0.18, h * 0.26, w * 0.34, h * 0.46), const Radius.circular(6)),
          softFill,
        );
        canvas.drawRRect(
          RRect.fromRectAndRadius(Rect.fromLTWH(w * 0.18, h * 0.26, w * 0.34, h * 0.46), const Radius.circular(6)),
          stroke,
        );
        canvas.drawRRect(
          RRect.fromRectAndRadius(Rect.fromLTWH(w * 0.46, h * 0.20, w * 0.36, h * 0.50), const Radius.circular(6)),
          fill,
        );
        canvas.drawCircle(
          Offset(w * 0.64, h * 0.45),
          w * 0.08,
          Paint()..color = Colors.white,
        );
        break;

      case 'torre_garabu':
        // Bloques apilados en torre
        canvas.drawRRect(
          RRect.fromRectAndRadius(Rect.fromLTWH(w * 0.20, h * 0.68, w * 0.60, h * 0.14), const Radius.circular(4)),
          fill,
        );
        canvas.drawRRect(
          RRect.fromRectAndRadius(Rect.fromLTWH(w * 0.26, h * 0.50, w * 0.48, h * 0.14), const Radius.circular(4)),
          softFill,
        );
        canvas.drawRRect(
          RRect.fromRectAndRadius(Rect.fromLTWH(w * 0.26, h * 0.50, w * 0.48, h * 0.14), const Radius.circular(4)),
          stroke,
        );
        canvas.drawRRect(
          RRect.fromRectAndRadius(Rect.fromLTWH(w * 0.34, h * 0.32, w * 0.36, h * 0.14), const Radius.circular(4)),
          fill,
        );
        canvas.drawCircle(Offset(w * 0.52, h * 0.20), w * 0.08, fill);
        break;

      case 'esquiva_lluvia':
        // Personaje al centro rodeado de meteoros/flechas
        canvas.drawCircle(Offset(w * 0.5, h * 0.5), w * 0.15, fill);
        canvas.drawLine(Offset(w * 0.18, h * 0.20), Offset(w * 0.32, h * 0.32), stroke);
        canvas.drawLine(Offset(w * 0.82, h * 0.24), Offset(w * 0.68, h * 0.36), stroke);
        canvas.drawLine(Offset(w * 0.22, h * 0.80), Offset(w * 0.34, h * 0.68), stroke);
        canvas.drawCircle(Offset(w * 0.78, h * 0.74), w * 0.07, softFill);
        canvas.drawCircle(Offset(w * 0.78, h * 0.74), w * 0.07, stroke);
        break;

      case 'simon_garabu':
        // 4 arcos de cuadrantes alrededor de un centro
        final rect = Rect.fromCenter(center: Offset(w * 0.5, h * 0.5), width: w * 0.62, height: h * 0.62);
        final p = Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 5.0
          ..strokeCap = StrokeCap.round;
        canvas.drawArc(rect, -pi * 0.9, pi * 0.35, false, p..color = const Color(0xFFE53935));
        canvas.drawArc(rect, -pi * 0.4, pi * 0.35, false, p..color = const Color(0xFF1E88E5));
        canvas.drawArc(rect, pi * 0.1, pi * 0.35, false, p..color = const Color(0xFF43A047));
        canvas.drawArc(rect, pi * 0.6, pi * 0.35, false, p..color = const Color(0xFFFB8C00));
        canvas.drawCircle(Offset(w * 0.5, h * 0.5), w * 0.10, fill);
        break;

      case 'garabu_hockey':
        // Mesa de Air Hockey: línea media, dos mazos y disco central
        canvas.drawLine(Offset(w * 0.16, h * 0.50), Offset(w * 0.84, h * 0.50), stroke);
        canvas.drawCircle(Offset(w * 0.50, h * 0.28), w * 0.13, softFill);
        canvas.drawCircle(Offset(w * 0.50, h * 0.28), w * 0.13, stroke);
        canvas.drawCircle(Offset(w * 0.50, h * 0.72), w * 0.13, softFill);
        canvas.drawCircle(Offset(w * 0.50, h * 0.72), w * 0.13, stroke);
        canvas.drawCircle(Offset(w * 0.66, h * 0.48), w * 0.08, fill);
        break;

      case 'p2p_uno_frutal':
        // Abanico de 2 cartas con óvalo central
        canvas.drawRRect(
          RRect.fromRectAndRadius(Rect.fromLTWH(w * 0.18, h * 0.24, w * 0.42, h * 0.56), const Radius.circular(6)),
          softFill,
        );
        canvas.drawRRect(
          RRect.fromRectAndRadius(Rect.fromLTWH(w * 0.18, h * 0.24, w * 0.42, h * 0.56), const Radius.circular(6)),
          stroke,
        );
        canvas.drawRRect(
          RRect.fromRectAndRadius(Rect.fromLTWH(w * 0.40, h * 0.18, w * 0.42, h * 0.56), const Radius.circular(6)),
          Paint()..color = Colors.white,
        );
        canvas.drawRRect(
          RRect.fromRectAndRadius(Rect.fromLTWH(w * 0.40, h * 0.18, w * 0.42, h * 0.56), const Radius.circular(6)),
          stroke,
        );
        canvas.drawCircle(Offset(w * 0.61, h * 0.46), w * 0.11, fill);
        break;

      case 'p2p_conecta4':
        // Rejilla de 4 fichas conectadas en diagonal
        canvas.drawRRect(
          RRect.fromRectAndRadius(Rect.fromLTWH(w * 0.16, h * 0.22, w * 0.68, h * 0.56), const Radius.circular(6)),
          softFill,
        );
        canvas.drawRRect(
          RRect.fromRectAndRadius(Rect.fromLTWH(w * 0.16, h * 0.22, w * 0.68, h * 0.56), const Radius.circular(6)),
          stroke,
        );
        for (int i = 0; i < 4; i++) {
          canvas.drawCircle(Offset(w * (0.28 + i * 0.15), h * (0.66 - i * 0.11)), w * 0.06, fill);
        }
        break;

      case 'p2p_batalla_naval':
        // Barquito de papel/boceto sobre olas
        final ship = Path()
          ..moveTo(w * 0.20, h * 0.58)
          ..lineTo(w * 0.80, h * 0.58)
          ..lineTo(w * 0.68, h * 0.72)
          ..lineTo(w * 0.32, h * 0.72)
          ..close();
        canvas.drawPath(ship, softFill);
        canvas.drawPath(ship, stroke);
        final sail = Path()
          ..moveTo(w * 0.48, h * 0.56)
          ..lineTo(w * 0.48, h * 0.24)
          ..lineTo(w * 0.70, h * 0.48)
          ..close();
        canvas.drawPath(sail, fill);
        break;

      case 'p2p_othello':
        // Tablero 2×2 con fichas opuestas
        canvas.drawRect(Rect.fromLTWH(w * 0.18, h * 0.18, w * 0.64, h * 0.64), stroke);
        canvas.drawLine(Offset(w * 0.50, h * 0.18), Offset(w * 0.50, h * 0.82), stroke);
        canvas.drawLine(Offset(w * 0.18, h * 0.50), Offset(w * 0.82, h * 0.50), stroke);
        canvas.drawCircle(Offset(w * 0.34, h * 0.34), w * 0.10, fill);
        canvas.drawCircle(Offset(w * 0.66, h * 0.66), w * 0.10, fill);
        canvas.drawCircle(Offset(w * 0.66, h * 0.34), w * 0.10, stroke);
        canvas.drawCircle(Offset(w * 0.34, h * 0.66), w * 0.10, stroke);
        break;

      case 'p2p_memorama_duelo':
        // Dos cartas emparejadas con destello
        canvas.drawRRect(
          RRect.fromRectAndRadius(Rect.fromLTWH(w * 0.16, h * 0.24, w * 0.30, h * 0.48), const Radius.circular(6)),
          softFill,
        );
        canvas.drawRRect(
          RRect.fromRectAndRadius(Rect.fromLTWH(w * 0.16, h * 0.24, w * 0.30, h * 0.48), const Radius.circular(6)),
          stroke,
        );
        canvas.drawRRect(
          RRect.fromRectAndRadius(Rect.fromLTWH(w * 0.54, h * 0.24, w * 0.30, h * 0.48), const Radius.circular(6)),
          softFill,
        );
        canvas.drawRRect(
          RRect.fromRectAndRadius(Rect.fromLTWH(w * 0.54, h * 0.24, w * 0.30, h * 0.48), const Radius.circular(6)),
          stroke,
        );
        canvas.drawCircle(Offset(w * 0.31, h * 0.48), w * 0.06, fill);
        canvas.drawCircle(Offset(w * 0.69, h * 0.48), w * 0.06, fill);
        break;

      case 'p2p_pong':
        // Dos paletas enfrentadas y pelotita con trayectoria
        canvas.drawLine(Offset(w * 0.28, h * 0.22), Offset(w * 0.62, h * 0.22), stroke..strokeWidth = 3.8);
        canvas.drawLine(Offset(w * 0.38, h * 0.78), Offset(w * 0.72, h * 0.78), stroke..strokeWidth = 3.8);
        canvas.drawCircle(Offset(w * 0.54, h * 0.50), w * 0.09, fill);
        break;

      case 'p2p_penales':
        // Arco de portería + balón
        final goal = Path()
          ..moveTo(w * 0.18, h * 0.66)
          ..lineTo(w * 0.18, h * 0.26)
          ..lineTo(w * 0.82, h * 0.26)
          ..lineTo(w * 0.82, h * 0.66);
        canvas.drawPath(goal, stroke..strokeWidth = 2.6);
        canvas.drawCircle(Offset(w * 0.58, h * 0.54), w * 0.12, softFill);
        canvas.drawCircle(Offset(w * 0.58, h * 0.54), w * 0.12, stroke);
        break;

      case 'p2p_tiro_blanco':
        // Diana concéntrica con flecha
        canvas.drawCircle(Offset(w * 0.50, h * 0.50), w * 0.32, softFill);
        canvas.drawCircle(Offset(w * 0.50, h * 0.50), w * 0.32, stroke);
        canvas.drawCircle(Offset(w * 0.50, h * 0.50), w * 0.18, stroke);
        canvas.drawCircle(Offset(w * 0.50, h * 0.50), w * 0.07, fill);
        break;

      case 'p2p_duelo_reflejos':
        // Rayo rápido de reflejos
        final bolt = Path()
          ..moveTo(w * 0.56, h * 0.16)
          ..lineTo(w * 0.28, h * 0.54)
          ..lineTo(w * 0.50, h * 0.54)
          ..lineTo(w * 0.42, h * 0.84)
          ..lineTo(w * 0.74, h * 0.44)
          ..lineTo(w * 0.52, h * 0.44)
          ..close();
        canvas.drawPath(bolt, fill);
        break;

      case 'p2p_futbol_chapas':
        // 3 chapas triangulares y balón
        canvas.drawCircle(Offset(w * 0.30, h * 0.68), w * 0.12, softFill);
        canvas.drawCircle(Offset(w * 0.30, h * 0.68), w * 0.12, stroke);
        canvas.drawCircle(Offset(w * 0.70, h * 0.68), w * 0.12, softFill);
        canvas.drawCircle(Offset(w * 0.70, h * 0.68), w * 0.12, stroke);
        canvas.drawCircle(Offset(w * 0.50, h * 0.34), w * 0.11, fill);
        break;

      case 'p2p_mini_golf':
        // Banderín en hoyo de golf + pelotita
        canvas.drawOval(
          Rect.fromCenter(center: Offset(w * 0.62, h * 0.74), width: w * 0.28, height: h * 0.12),
          softFill,
        );
        canvas.drawLine(Offset(w * 0.62, h * 0.74), Offset(w * 0.62, h * 0.20), stroke);
        final golfFlag = Path()
          ..moveTo(w * 0.62, h * 0.20)
          ..lineTo(w * 0.84, h * 0.30)
          ..lineTo(w * 0.62, h * 0.40)
          ..close();
        canvas.drawPath(golfFlag, fill);
        canvas.drawCircle(Offset(w * 0.28, h * 0.72), w * 0.11, fill);
        break;

      case 'p2p_billar':
        // Bola 8 con círculo interior y taco diagonal
        canvas.drawCircle(Offset(w * 0.54, h * 0.54), w * 0.28, fill);
        canvas.drawCircle(Offset(w * 0.54, h * 0.54), w * 0.12, Paint()..color = Colors.white);
        canvas.drawCircle(Offset(w * 0.54, h * 0.50), w * 0.04, fill);
        canvas.drawCircle(Offset(w * 0.54, h * 0.58), w * 0.04, fill);
        canvas.drawLine(Offset(w * 0.14, h * 0.16), Offset(w * 0.34, h * 0.36), stroke..strokeWidth = 3.0);
        break;

      case 'p2p_puntos_cajas':
        // 4 puntos formando una cajita sombreada
        canvas.drawRect(Rect.fromLTWH(w * 0.28, h * 0.28, w * 0.44, h * 0.44), softFill);
        canvas.drawRect(Rect.fromLTWH(w * 0.28, h * 0.28, w * 0.44, h * 0.44), stroke);
        for (final pt in [
          Offset(w * 0.28, h * 0.28),
          Offset(w * 0.72, h * 0.28),
          Offset(w * 0.28, h * 0.72),
          Offset(w * 0.72, h * 0.72),
        ]) {
          canvas.drawCircle(pt, w * 0.075, fill);
        }
        break;

      case 'p2p_damas':
        // Tablero 2x2 con ficha coronada
        canvas.drawRect(Rect.fromLTWH(w * 0.20, h * 0.20, w * 0.30, h * 0.30), softFill);
        canvas.drawRect(Rect.fromLTWH(w * 0.50, h * 0.50, w * 0.30, h * 0.30), softFill);
        canvas.drawRect(Rect.fromLTWH(w * 0.20, h * 0.20, w * 0.60, h * 0.60), stroke);
        canvas.drawCircle(Offset(w * 0.35, h * 0.35), w * 0.11, fill);
        canvas.drawCircle(Offset(w * 0.65, h * 0.65), w * 0.11, stroke);
        break;

      case 'p2p_domino':
        // Ficha de dominó vertical con puntos
        final domRect = RRect.fromRectAndRadius(
          Rect.fromLTWH(w * 0.30, h * 0.14, w * 0.40, h * 0.72),
          const Radius.circular(6),
        );
        canvas.drawRRect(domRect, softFill);
        canvas.drawRRect(domRect, stroke);
        canvas.drawLine(Offset(w * 0.32, h * 0.50), Offset(w * 0.68, h * 0.50), stroke);
        canvas.drawCircle(Offset(w * 0.50, h * 0.32), w * 0.06, fill);
        canvas.drawCircle(Offset(w * 0.41, h * 0.62), w * 0.055, fill);
        canvas.drawCircle(Offset(w * 0.59, h * 0.74), w * 0.055, fill);
        break;

      case 'p2p_bingo':
        // Cartón 3x3 de bingo con diagonal marcada
        canvas.drawRRect(
          RRect.fromRectAndRadius(Rect.fromLTWH(w * 0.18, h * 0.18, w * 0.64, h * 0.64), const Radius.circular(6)),
          softFill,
        );
        canvas.drawRRect(
          RRect.fromRectAndRadius(Rect.fromLTWH(w * 0.18, h * 0.18, w * 0.64, h * 0.64), const Radius.circular(6)),
          stroke,
        );
        for (int i = 0; i < 3; i++) {
          final px = w * (0.31 + i * 0.19);
          final py = h * (0.31 + i * 0.19);
          canvas.drawCircle(Offset(px, py), w * 0.075, fill);
        }
        break;

      case 'p2p_disco_garabu':
        // Tres discos de distinto tamaño chocando sobre la línea media
        canvas.drawLine(Offset(w * 0.14, h * 0.50), Offset(w * 0.86, h * 0.50), stroke..strokeWidth = 1.8);
        canvas.drawCircle(Offset(w * 0.36, h * 0.56), w * 0.21, softFill);
        canvas.drawCircle(Offset(w * 0.36, h * 0.56), w * 0.21, stroke..strokeWidth = 2.4);
        canvas.drawCircle(Offset(w * 0.36, h * 0.56), w * 0.10, fill);
        canvas.drawCircle(Offset(w * 0.68, h * 0.34), w * 0.13, fill);
        canvas.drawCircle(Offset(w * 0.72, h * 0.70), w * 0.08, stroke);
        break;

      case 'p2p_2v2_hockey':
        // 4 mazos (2 arriba, 2 abajo) + disco al centro
        for (final pos in [
          Offset(w * 0.30, h * 0.28),
          Offset(w * 0.70, h * 0.28),
          Offset(w * 0.30, h * 0.72),
          Offset(w * 0.70, h * 0.72),
        ]) {
          canvas.drawCircle(pos, w * 0.11, softFill);
          canvas.drawCircle(pos, w * 0.11, stroke);
        }
        canvas.drawCircle(Offset(w * 0.50, h * 0.50), w * 0.09, fill);
        break;

      case 'p2p_2v2_guerra_frutas':
        // Dos proyectiles cruzando la arena
        canvas.drawLine(Offset(w * 0.18, h * 0.50), Offset(w * 0.82, h * 0.50), stroke);
        canvas.drawCircle(Offset(w * 0.34, h * 0.32), w * 0.13, fill);
        canvas.drawCircle(Offset(w * 0.66, h * 0.68), w * 0.13, softFill);
        canvas.drawCircle(Offset(w * 0.66, h * 0.68), w * 0.13, stroke);
        break;

      case 'p2p_2v2_tira_cuerda':
        // Cuerda horizontal con banderín al centro
        canvas.drawLine(Offset(w * 0.16, h * 0.54), Offset(w * 0.84, h * 0.54), stroke..strokeWidth = 3.2);
        final flag = Path()
          ..moveTo(w * 0.50, h * 0.26)
          ..lineTo(w * 0.66, h * 0.36)
          ..lineTo(w * 0.50, h * 0.48)
          ..close();
        canvas.drawPath(flag, fill);
        canvas.drawLine(Offset(w * 0.50, h * 0.24), Offset(w * 0.50, h * 0.62), stroke);
        break;

      case 'garabu_colinas':
        // Colina curva con carrito doodle encima
        final hill = Path()
          ..moveTo(w * 0.12, h * 0.80)
          ..quadraticBezierTo(w * 0.46, h * 0.54, w * 0.88, h * 0.72);
        canvas.drawPath(hill, stroke..strokeWidth = 2.4);
        final carBody = RRect.fromRectAndRadius(
          Rect.fromLTWH(w * 0.24, h * 0.36, w * 0.48, h * 0.20),
          const Radius.circular(6),
        );
        canvas.drawRRect(carBody, softFill);
        canvas.drawRRect(carBody, stroke..strokeWidth = 2.0);
        canvas.drawCircle(Offset(w * 0.35, h * 0.59), w * 0.085, fill);
        canvas.drawCircle(Offset(w * 0.63, h * 0.59), w * 0.085, fill);
        break;

      case 'tic_tac_toe':
        // Rejilla # con X y O
        canvas.drawLine(Offset(w * 0.40, h * 0.18), Offset(w * 0.40, h * 0.82), stroke);
        canvas.drawLine(Offset(w * 0.60, h * 0.18), Offset(w * 0.60, h * 0.82), stroke);
        canvas.drawLine(Offset(w * 0.18, h * 0.40), Offset(w * 0.82, h * 0.40), stroke);
        canvas.drawLine(Offset(w * 0.18, h * 0.60), Offset(w * 0.82, h * 0.60), stroke);
        canvas.drawCircle(Offset(w * 0.71, h * 0.71), w * 0.07, fill);
        break;

      case 'trivia_pareja':
        // Dos corazones con signo ?
        canvas.drawCircle(Offset(w * 0.38, h * 0.42), w * 0.16, softFill);
        canvas.drawCircle(Offset(w * 0.62, h * 0.42), w * 0.16, softFill);
        final heart = Path()
          ..moveTo(w * 0.50, h * 0.76)
          ..cubicTo(w * 0.18, h * 0.56, w * 0.22, h * 0.24, w * 0.50, h * 0.38)
          ..cubicTo(w * 0.78, h * 0.24, w * 0.82, h * 0.56, w * 0.50, h * 0.76);
        canvas.drawPath(heart, stroke);
        break;

      case 'dibuja_adivina':
      default:
        // Lápiz haciendo un trazo ondulado
        final wave = Path()
          ..moveTo(w * 0.20, h * 0.74)
          ..quadraticBezierTo(w * 0.36, h * 0.54, w * 0.52, h * 0.70)
          ..quadraticBezierTo(w * 0.66, h * 0.82, w * 0.80, h * 0.62);
        canvas.drawPath(wave, stroke);
        canvas.drawLine(Offset(w * 0.36, h * 0.50), Offset(w * 0.70, h * 0.20), stroke..strokeWidth = 3.8);
        break;
    }
  }

  @override
  bool shouldRepaint(covariant _GameIconPainter oldDelegate) =>
      oldDelegate.gameId != gameId || oldDelegate.accent != accent;
}
