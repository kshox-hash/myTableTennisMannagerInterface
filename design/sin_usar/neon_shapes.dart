import 'dart:math' as math;

import 'package:flutter/material.dart';

/// Fondo de neón para las tarjetas de Inicio: un hexágono y líneas en
/// diagonal que brillan, en degradado morado → celeste, sobre negro profundo.
/// Va dibujado (sin imágenes), así sirve para cualquier estado de la tarjeta;
/// las formas van hacia la derecha y el lado del texto queda limpio.
/// Es estático: se pinta una vez (RepaintBoundary en quien lo usa).
class NeonShapesPainter extends CustomPainter {
  /// Tarjetas chicas: formas más chicas, más tenues y en la esquina.
  final bool compact;
  /// Invierte el degradado (celeste → morado) para variar entre tarjetas.
  final bool flip;
  const NeonShapesPainter({this.compact = false, this.flip = false});

  static const _purple = Color(0xFFB26BFF);
  static const _cyan = Color(0xFF00C8F0);

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final colors = flip ? const [_cyan, _purple] : const [_purple, _cyan];
    // El degradado cubre solo la zona de las formas (la mitad derecha): así
    // se ven los dos colores, no solo el del final.
    final shapesRect = Rect.fromLTWH(w * (compact ? 0.6 : 0.5), 0, w * (compact ? 0.4 : 0.5), h);
    final shader = LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: colors)
        .createShader(shapesRect);

    // Resplandor de fondo detrás de las formas.
    final glowCenter = Offset(w * (compact ? 0.95 : 0.82), h * (compact ? 0.15 : 0.5));
    canvas.drawCircle(
      glowCenter,
      (compact ? h * 0.9 : h * 0.85),
      Paint()
        ..shader = RadialGradient(colors: [colors.first.withValues(alpha: compact ? 0.16 : 0.20), colors.first.withValues(alpha: 0)])
            .createShader(Rect.fromCircle(center: glowCenter, radius: compact ? h * 0.9 : h * 0.85)),
    );

    // Hexágono.
    final c = Offset(w * (compact ? 0.98 : 0.86), h * (compact ? 0.10 : 0.52));
    final r = compact ? h * 0.48 : math.min(h * 0.44, w * 0.19);
    final hex = Path();
    for (var i = 0; i < 6; i++) {
      final a = math.pi / 6 + i * math.pi / 3 + 0.18;
      final p = Offset(c.dx + r * math.cos(a), c.dy + r * math.sin(a));
      i == 0 ? hex.moveTo(p.dx, p.dy) : hex.lineTo(p.dx, p.dy);
    }
    hex.close();

    // Diagonales (como la X de la foto).
    final lines = Path();
    if (compact) {
      lines
        ..moveTo(w * 0.62, h * 0.0)
        ..lineTo(w * 1.0, h * 0.62);
    } else {
      lines
        ..moveTo(w * 0.60, h)
        ..lineTo(w, h * 0.12)
        ..moveTo(w * 0.78, h)
        ..lineTo(w, h * 0.52);
    }

    final opacity = compact ? 0.55 : 0.9;
    final glow = Paint()
      ..shader = shader
      ..style = PaintingStyle.stroke
      ..strokeWidth = compact ? 7 : 11
      ..strokeJoin = StrokeJoin.round
      ..color = Colors.white.withValues(alpha: opacity * 0.85)
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 9);
    final core = Paint()
      ..shader = shader
      ..style = PaintingStyle.stroke
      ..strokeWidth = compact ? 2 : 2.8
      ..strokeJoin = StrokeJoin.round
      ..color = Colors.white.withValues(alpha: opacity);

    canvas.saveLayer(Offset.zero & size, Paint()..color = Colors.white.withValues(alpha: opacity));
    for (final p in [hex, lines]) {
      canvas.drawPath(p, glow);
      canvas.drawPath(p, glow);
      canvas.drawPath(p, core);
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(NeonShapesPainter old) => old.compact != compact || old.flip != flip;
}
