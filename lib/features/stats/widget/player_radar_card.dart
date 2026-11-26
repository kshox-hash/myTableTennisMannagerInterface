import "dart:math" as math;

import "package:flutter/material.dart";
import "package:myttmi/core/constants/app_colors.dart";
import "package:myttmi/core/constants/app_typography.dart";
import "package:myttmi/core/ui/panel_style.dart";

/// Un atributo de la carta: nombre corto, valor 0..1 y qué significa en
/// palabras ("Ganaste 45 de 52 partidos").
class RadarStat {
  final String label;
  final double value; // 0..1
  final String detail;
  const RadarStat(this.label, this.value, this.detail);
  int get score => (value.clamp(0.0, 1.0) * 99).round();
}

/// Carta de jugador estilo videojuego: puntaje general grande y la "estrella"
/// (gráfico radar) con los atributos, armados con los datos reales.
class PlayerRadarCard extends StatefulWidget {
  final List<RadarStat> stats;
  /// null = todavía no juega (carta vacía con mensaje).
  final int? overall;
  const PlayerRadarCard({super.key, required this.stats, required this.overall});

  @override
  State<PlayerRadarCard> createState() => _PlayerRadarCardState();
}

class _PlayerRadarCardState extends State<PlayerRadarCard> with SingleTickerProviderStateMixin {
  // La estrella "crece" desde el centro al aparecer (una vez).
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 700))..forward();
  late final Animation<double> _t = CurvedAnimation(parent: _c, curve: Curves.easeOutCubic);

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  (String, Color) get _tier {
    final o = widget.overall ?? 0;
    if (o >= 80) return ("ORO", const Color(0xFFF2C230));
    if (o >= 65) return ("PLATA", const Color(0xFFC0C7CF));
    return ("BRONCE", const Color(0xFFD08A4E));
  }

  @override
  Widget build(BuildContext context) {
    final empty = widget.overall == null;
    final (tierName, tierColor) = _tier;
    final accent = empty ? AppColors.scorifyTextMuted : tierColor;

    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(Panel.radius),
        // Degradado sutil del color del nivel, como las cartas de juego.
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            Color.alphaBlend(accent.withValues(alpha: AppColors.isLight ? 0.10 : 0.16), AppColors.scorifyCardFill),
            AppColors.scorifyCardFill,
          ],
        ),
        border: Border.all(color: accent.withValues(alpha: 0.45), width: 1.2),
      ),
      padding: const EdgeInsets.fromLTRB(16, 16, 12, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text("Tu carta de jugador",
              style: TextStyle(fontFamily: AppTypography.display, fontSize: 17, fontWeight: FontWeight.w800, color: AppColors.scorifyInk)),
          const SizedBox(height: 2),
          Text("Se arma sola con los resultados de todos tus partidos.",
              style: TextStyle(fontFamily: AppTypography.body, fontSize: 12.5, fontWeight: FontWeight.w500, color: AppColors.scorifyTextMuted)),
          const SizedBox(height: 6),
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              // Puntaje general y nivel.
              SizedBox(
                width: 92,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      empty ? "—" : "${widget.overall}",
                      style: TextStyle(fontFamily: AppTypography.display, fontSize: 54, height: 1, fontWeight: FontWeight.w800, color: AppColors.scorifyInk),
                    ),
                    const SizedBox(height: 4),
                    Text("NIVEL GENERAL",
                        style: TextStyle(fontFamily: AppTypography.body, fontSize: 11, fontWeight: FontWeight.w800, letterSpacing: 1, color: AppColors.scorifyTextMuted)),
                    const SizedBox(height: 10),
                    if (!empty)
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                        decoration: BoxDecoration(color: tierColor, borderRadius: BorderRadius.circular(99)),
                        child: Text(tierName,
                            style: const TextStyle(fontFamily: AppTypography.body, fontSize: 11, fontWeight: FontWeight.w800, letterSpacing: 1, color: Color(0xFF1A1405))),
                      ),
                  ],
                ),
              ),
              Expanded(
                child: AspectRatio(
                  aspectRatio: 1.08,
                  child: AnimatedBuilder(
                    animation: _t,
                    builder: (_, __) => CustomPaint(
                      painter: _RadarPainter(
                        stats: widget.stats,
                        progress: _t.value,
                        showScores: !empty,
                        fill: empty ? AppColors.scorifyTextMuted : AppColors.scorifyMint,
                        grid: AppColors.scorifyHairline,
                        label: AppColors.scorifyText,
                        muted: AppColors.scorifyTextMuted,
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
          // Las explicaciones, plegadas: el número ya está en cada punta.
          if (!empty) _Explain(stats: widget.stats),
          if (empty) ...[
            const SizedBox(height: 10),
            Text("Juega tu primer partido y tu carta se arma sola con tus resultados.",
                textAlign: TextAlign.center,
                style: TextStyle(fontFamily: AppTypography.body, fontSize: 13, fontWeight: FontWeight.w500, color: AppColors.scorifyTextMuted)),
          ],
        ],
      ),
    );
  }

}

/// "¿Qué mide cada punta?": se abre al tocar (lo que antes era la lista
/// de barras, que repetía la estrella).
class _Explain extends StatefulWidget {
  final List<RadarStat> stats;
  const _Explain({required this.stats});

  @override
  State<_Explain> createState() => _ExplainState();
}

class _ExplainState extends State<_Explain> {
  bool _open = false;

  @override
  Widget build(BuildContext context) {
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      InkWell(
        onTap: () => setState(() => _open = !_open),
        borderRadius: BorderRadius.circular(8),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            Text(_open ? "Ocultar" : "¿Qué mide cada punta?",
                style: TextStyle(fontFamily: AppTypography.body, fontSize: 13, fontWeight: FontWeight.w700, color: AppColors.scorifyMint)),
            Icon(_open ? Icons.expand_less_rounded : Icons.expand_more_rounded, size: 18, color: AppColors.scorifyMint),
          ]),
        ),
      ),
      if (_open)
        for (final s in widget.stats)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 5),
            child: Text.rich(
              TextSpan(children: [
                TextSpan(text: "${s.label}: ", style: TextStyle(fontWeight: FontWeight.w800, color: AppColors.scorifyInk)),
                TextSpan(text: s.detail),
              ]),
              style: TextStyle(fontFamily: AppTypography.body, fontSize: 13, height: 1.3, fontWeight: FontWeight.w500, color: AppColors.scorifyTextMuted),
            ),
          ),
    ]);
  }
}

class _RadarPainter extends CustomPainter {
  final List<RadarStat> stats;
  final double progress;
  final bool showScores;
  final Color fill, grid, label, muted;
  _RadarPainter({required this.stats, required this.progress, this.showScores = true, required this.fill, required this.grid, required this.label, required this.muted});

  @override
  void paint(Canvas canvas, Size size) {
    final n = stats.length;
    if (n < 3) return;
    final center = Offset(size.width / 2, size.height / 2 + 4);
    final radius = math.min(size.width, size.height) / 2 - 22;
    Offset at(int i, double r) {
      final a = -math.pi / 2 + i * 2 * math.pi / n;
      return center + Offset(math.cos(a) * r, math.sin(a) * r);
    }

    // Red: 4 anillos poligonales y los rayos.
    final gridPaint = Paint()
      ..color = grid
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1;
    for (var ring = 1; ring <= 4; ring++) {
      final p = Path();
      for (var i = 0; i < n; i++) {
        final o = at(i, radius * ring / 4);
        i == 0 ? p.moveTo(o.dx, o.dy) : p.lineTo(o.dx, o.dy);
      }
      p.close();
      canvas.drawPath(p, gridPaint);
    }
    for (var i = 0; i < n; i++) {
      canvas.drawLine(center, at(i, radius), gridPaint);
    }

    // La estrella con los valores (crece al aparecer).
    final shape = Path();
    for (var i = 0; i < n; i++) {
      final v = (0.08 + 0.92 * stats[i].value.clamp(0.0, 1.0)) * progress;
      final o = at(i, radius * v);
      i == 0 ? shape.moveTo(o.dx, o.dy) : shape.lineTo(o.dx, o.dy);
    }
    shape.close();
    canvas.drawPath(shape, Paint()..color = fill.withValues(alpha: 0.28));
    canvas.drawPath(
      shape,
      Paint()
        ..color = fill
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.2
        ..strokeJoin = StrokeJoin.round,
    );
    for (var i = 0; i < n; i++) {
      final v = (0.08 + 0.92 * stats[i].value.clamp(0.0, 1.0)) * progress;
      canvas.drawCircle(at(i, radius * v), 3.2, Paint()..color = fill);
    }

    // Nombre y número en cada punta ("Victoria" / "74").
    for (var i = 0; i < n; i++) {
      final tp = TextPainter(
        textAlign: TextAlign.center,
        text: TextSpan(children: [
          TextSpan(
            text: stats[i].label,
            style: TextStyle(fontFamily: AppTypography.body, fontSize: 11, fontWeight: FontWeight.w700, color: muted),
          ),
          if (showScores)
            TextSpan(
              text: "\n${stats[i].score}",
              style: TextStyle(fontFamily: AppTypography.display, fontSize: 15, height: 1.15, fontWeight: FontWeight.w800, color: label),
            ),
        ]),
        textDirection: TextDirection.ltr,
      )..layout();
      final o = at(i, radius + (showScores ? 19 : 13));
      canvas.save();
      tp.paint(canvas, o - Offset(tp.width / 2, tp.height / 2));
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(covariant _RadarPainter old) => old.progress != progress || old.stats != stats || old.fill != fill;
}
