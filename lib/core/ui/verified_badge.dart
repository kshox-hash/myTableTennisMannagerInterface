import "dart:math" as math;

import "package:flutter/material.dart";

/// Sello de verificado (igual al de la web, VerifiedBadge.tsx): roseta azul
/// fija en ambos temas con un ✓ blanco, para que se reconozca al tiro.
class VerifiedBadge extends StatelessWidget {
  final double size;
  final String label;
  const VerifiedBadge({super.key, this.size = 16, this.label = "Verificado"});

  @override
  Widget build(BuildContext context) => Semantics(
        label: label,
        child: Tooltip(
          message: label,
          child: CustomPaint(size: Size.square(size), painter: _VerifiedPainter()),
        ),
      );
}

class _VerifiedPainter extends CustomPainter {
  static const _blue = Color(0xFF1877F2);

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final r = size.width / 2;
    // Roseta de 8 puntas suaves (la forma del sello).
    final path = Path();
    const points = 8;
    for (var i = 0; i <= points * 2; i++) {
      final a = -math.pi / 2 + i * math.pi / points;
      final rr = i.isEven ? r : r * 0.82;
      final p = c + Offset(math.cos(a) * rr, math.sin(a) * rr);
      i == 0 ? path.moveTo(p.dx, p.dy) : path.lineTo(p.dx, p.dy);
    }
    path.close();
    canvas.drawPath(
      path,
      Paint()
        ..color = _blue
        ..style = PaintingStyle.fill
        ..strokeJoin = StrokeJoin.round,
    );
    canvas.drawPath(
      path,
      Paint()
        ..color = _blue
        ..style = PaintingStyle.stroke
        ..strokeWidth = r * 0.18
        ..strokeJoin = StrokeJoin.round,
    );
    // ✓ blanco.
    final s = size.width / 24;
    final check = Path()
      ..moveTo(8.5 * s, 12 * s)
      ..lineTo(10.9 * s, 14.4 * s)
      ..lineTo(15.5 * s, 9.8 * s);
    canvas.drawPath(
      check,
      Paint()
        ..color = Colors.white
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.2 * s
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
