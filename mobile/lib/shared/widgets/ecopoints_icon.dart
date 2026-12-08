import 'package:flutter/material.dart';

import '../../core/theme/app_colors.dart';

/// Ícone vetorial próprio dos EcoPoints: moeda geométrica com folha EcoTech.
/// Substitui ícones genéricos de estrelinhas por uma marca visual autêntica.
class EcoPointsIcon extends StatelessWidget {
  const EcoPointsIcon({
    this.size = 20,
    this.color = AppColors.goldText,
    super.key,
  });

  final double size;
  final Color color;

  @override
  Widget build(BuildContext context) => SizedBox.square(
    dimension: size,
    child: CustomPaint(painter: _EcoPointsPainter(color)),
  );
}

class _EcoPointsPainter extends CustomPainter {
  const _EcoPointsPainter(this.color);
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.shortestSide;
    final center = Offset(s / 2, s / 2);
    final strokeWidth = (s * 0.085).clamp(1.2, 2.4);

    // Anel externo da moeda
    final ringPaint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth;
    canvas.drawCircle(center, s * 0.44, ringPaint);

    // Folha geométrica central (remete à marca EcoTech)
    final leaf = Path()
      ..moveTo(s * 0.34, s * 0.67)
      ..cubicTo(s * 0.30, s * 0.45, s * 0.44, s * 0.30, s * 0.68, s * 0.31)
      ..cubicTo(s * 0.68, s * 0.55, s * 0.55, s * 0.69, s * 0.34, s * 0.67)
      ..close();

    final leafFill = Paint()
      ..color = color.withValues(alpha: 0.22)
      ..style = PaintingStyle.fill;
    canvas.drawPath(leaf, leafFill);

    final leafStroke = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth * 0.92
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    canvas.drawPath(leaf, leafStroke);

    // Nervura diagonal minimalista
    final vein = Path()
      ..moveTo(s * 0.33, s * 0.68)
      ..quadraticBezierTo(s * 0.48, s * 0.54, s * 0.58, s * 0.42);
    canvas.drawPath(vein, leafStroke);
  }

  @override
  bool shouldRepaint(covariant _EcoPointsPainter oldDelegate) =>
      oldDelegate.color != color;
}
