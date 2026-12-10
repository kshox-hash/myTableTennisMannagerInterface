import "package:myttmi/core/ui/effects.dart";
import "package:flutter/material.dart";
import "package:myttmi/core/constants/app_colors.dart";
import "package:myttmi/core/constants/app_typography.dart";
import "package:myttmi/core/ui/section_card.dart";
import "package:myttmi/features/stats/models/performance_model.dart";
import "package:myttmi/features/stats/widget/player_radar_card.dart";

TextStyle _t(double size, {FontWeight w = FontWeight.w600, Color? c, double? h}) =>
    TextStyle(fontFamily: AppTypography.body, fontSize: size, fontWeight: w, height: h, color: c ?? AppColors.scorifyText);

int _pct(int a, int b) => b == 0 ? 0 : (a * 100 / b).round();

/// Datos clave en formato "atributo" (los usa la pantalla; el análisis y la
/// tabla trabajan directo con [PlayerPerformance]). Todo POR PARTIDO.
List<RadarStat> radarFromPerformance(PlayerPerformance p) {
  double rate(WonLost x) => x.total == 0 ? 0 : x.won / x.total;
  return [
    RadarStat("Partidos", rate(p.matches), "Ganaste ${p.matches.won} de ${p.matches.total} partidos"),
    RadarStat("Cerrar ventajas", rate(p.firstSetWon), "Cerraste ${p.firstSetWon.won} de ${p.firstSetWon.total} partidos tras ganar el 1er set"),
    RadarStat("Set decisivo", rate(p.decisive), "Ganaste ${p.decisive.won} de ${p.decisive.total} partidos definidos en el último set"),
    RadarStat("Remontadas", rate(p.comeback), "Diste vuelta ${p.comeback.won} de ${p.comeback.total} partidos tras perder el 1er set"),
    RadarStat("Sin ceder un set", p.matches.won == 0 ? 0 : p.cleanWins / p.matches.won,
        "Ganaste ${p.cleanWins} de tus ${p.matches.won} victorias sin perder un set"),
  ];
}

/// "Tu análisis": lo que dicen tus PARTIDOS, en frases. Solo concluye algo
/// cuando hay datos suficientes (con "1 de 1" no se puede decir nada).
class InsightsCard extends StatelessWidget {
  final PlayerPerformance p;
  final List<RadarStat> radar;
  const InsightsCard({super.key, required this.p, required this.radar});

  List<Widget> _analyze() {
    final items = <Widget>[];
    final played = p.matches.total;
    final mPct = _pct(p.matches.won, played);

    if (played == 0) {
      return [
        const _Insight(
          icon: Icons.sports_tennis_rounded,
          color: Color(0xFF05B8DB),
          title: "Aún sin partidos",
          text: "Cuando termines tus primeros partidos, aquí verás cómo se definen: si cierras los que empiezas ganando, si remontas, cómo te va en el set decisivo y hasta dónde llegas en los campeonatos.",
        ),
      ];
    }

    // 1) Panorama.
    final perTen = (p.matches.won * 10 / played).toStringAsFixed(1).replaceAll(".0", "").replaceAll(".", ",");
    items.add(_Insight(
      icon: Icons.sports_tennis_rounded,
      color: mPct >= 55 ? AppColors.scorifyButterfly : (mPct >= 45 ? AppColors.scorifyMint : AppColors.scorifyLive),
      title: "Ganas $perTen de cada 10 partidos",
      text: played < 5
          ? "Llevas $played ${played == 1 ? "partido" : "partidos"}. Con 5 o más el análisis empieza a ser confiable."
          : "${p.matches.won} ganados y ${p.matches.lost} perdidos en $played partidos.",
    ));

    // 2) Cuando empiezas ganando: ¿cierras o se te escapan?
    final f = p.firstSetWon;
    if (f.total >= 4) {
      final c = _pct(f.won, f.total);
      items.add(_Insight(
        icon: c >= 75 ? Icons.lock_rounded : Icons.lock_open_rounded,
        color: c >= 75 ? AppColors.scorifyButterfly : AppColors.scorifyLive,
        title: c >= 75 ? "Cuando empiezas ganando, cierras" : "Se te escapan partidos que empiezas ganando",
        text: "Ganaste el primer set en ${f.total} partidos y terminaste ganando ${f.won} ($c%)."
            "${f.lost > 0 ? " Te dieron vuelta ${f.lost}." : ""}",
      ));
    }

    // 3) Cuando empiezas perdiendo: ¿remontas?
    final cb = p.comeback;
    if (cb.total >= 4) {
      final c = _pct(cb.won, cb.total);
      final epic = p.bigComeback.won > 0
          ? " Incluso ganaste ${p.bigComeback.won} ${p.bigComeback.won == 1 ? "partido" : "partidos"} yendo 0-2 o 0-3."
          : "";
      items.add(_Insight(
        icon: Icons.local_fire_department_rounded,
        color: c >= 35 ? AppColors.scorifyButterfly : AppColors.scorifyLive,
        title: c >= 35 ? "No te rindes" : "Si pierdes el 1er set, te cuesta",
        text: "Perdiste el primer set en ${cb.total} partidos y diste vuelta $c% (${cb.won}).$epic",
      ));
    }

    // 4) Partidos al set decisivo.
    final d = p.decisive;
    if (d.total >= 3) {
      final c = _pct(d.won, d.total);
      items.add(_Insight(
        icon: Icons.psychology_rounded,
        color: c >= 55 ? AppColors.scorifyButterfly : (c <= 45 ? AppColors.scorifyLive : AppColors.scorifyMint),
        title: c >= 55 ? "Fuerte en los partidos ajustados" : (c <= 45 ? "Los partidos ajustados se te van" : "Parejo en los partidos ajustados"),
        text: "${d.total} de tus partidos llegaron al último set y ganaste ${d.won} ($c%).",
      ));
    }

    // 5) Victorias y derrotas claras.
    if (p.matches.won + p.matches.lost >= 5) {
      final w = p.cleanWins, l = p.cleanLosses;
      items.add(_Insight(
        icon: Icons.bolt_rounded,
        color: w >= l ? AppColors.scorifyButterfly : AppColors.scorifyLive,
        title: w >= l ? "Ganas con autoridad" : "Algunos rivales te superan claro",
        text: "Ganaste $w ${w == 1 ? "partido" : "partidos"} sin ceder un set y perdiste $l sin ganar ninguno.",
      ));
    }

    // 6) En los campeonatos (una sola frase).
    final decided = p.champion + p.elimBracket + p.elimGroups;
    if (decided > 0) {
      final reached = p.champion + p.elimBracket;
      final parts = <String>["Pasaste a la llave en $reached de $decided ${decided == 1 ? "categoría" : "categorías"}"];
      if (p.finals.total > 0) parts.add("jugaste ${p.finals.total} ${p.finals.total == 1 ? "final" : "finales"} y ganaste ${p.finals.won}");
      if (p.podiums > 0) parts.add("subiste al podio ${p.podiums} ${p.podiums == 1 ? "vez" : "veces"}");
      items.add(_Insight(
        icon: Icons.emoji_events_rounded,
        color: const Color(0xFFF2C230),
        title: p.champion > 0 ? "Campeón ${p.champion} ${p.champion == 1 ? "vez" : "veces"}" : "En los campeonatos",
        text: "${parts.join(", ")}.${decided >= 3 && reached * 2 < decided ? " Salir de grupos es tu primer objetivo." : ""}",
      ));
    }

    // 7) Tendencia: último campeonato vs el anterior.
    if (p.tournaments.length >= 2) {
      final a = p.tournaments[0], b = p.tournaments[1];
      final dRate = ((a.winRate - b.winRate) * 100).round();
      final dPts = a.points - b.points;
      final better = dRate > 0 || (dRate == 0 && dPts > 0);
      final worse = dRate < 0 || (dRate == 0 && dPts < 0);
      final pts = (a.points > 0 || b.points > 0)
          ? " Puntos de ranking: ${a.points} (antes ${b.points}${dPts == 0 ? "" : ", ${dPts > 0 ? "+" : ""}$dPts"})."
          : "";
      items.add(_Insight(
        icon: better ? Icons.arrow_upward_rounded : (worse ? Icons.arrow_downward_rounded : Icons.drag_handle_rounded),
        color: better ? AppColors.scorifyButterfly : (worse ? AppColors.scorifyNegative : AppColors.scorifyTextMuted),
        title: better ? "Vas mejorando" : (worse ? "Bajaste respecto al anterior" : "Igual que en el anterior"),
        text: "En ${a.name} ganaste ${a.won} de ${a.played} (${(a.winRate * 100).round()}%); en ${b.name}, ${b.won} de ${b.played} (${(b.winRate * 100).round()}%).$pts",
      ));
    }

    // 8) Qué trabajar: lo más flojo con datos suficientes.
    final candidates = <(String, int, String)>[
      if (f.total >= 4) ("cerrar los partidos que empiezas ganando", _pct(f.won, f.total), "no bajes la intensidad después de ganar el primer set"),
      if (cb.total >= 4) ("las remontadas", _pct(cb.won, cb.total), "prepara un plan B para cuando pierdes el primer set"),
      if (d.total >= 3) ("los partidos al set decisivo", _pct(d.won, d.total), "entrena finales de partido: saque y devolución con el marcador apretado"),
      if (decided >= 2) ("salir de grupos", _pct(p.champion + p.elimBracket, decided), "apunta a ganar los partidos de grupo contra rivales de tu nivel"),
    ];
    // Cada dato tiene su vara: cerrar ventajas se espera alto (75%), el resto ~50%.
    int gap((String, int, String) c) => c.$2 - (c.$1.startsWith("cerrar") ? 75 : 50);
    candidates.sort((a, b) => gap(a).compareTo(gap(b)));
    if (candidates.isNotEmpty && gap(candidates.first) < -5) {
      final c = candidates.first;
      items.add(_Insight(
        icon: Icons.fitness_center_rounded,
        color: AppColors.scorifyLive,
        title: "Para subir de nivel",
        text: "Lo que más te cuesta: ${c.$1} (${c.$2}%). Consejo: ${c.$3}.",
      ));
    }
    return items;
  }

  @override
  Widget build(BuildContext context) {
    final items = _analyze();
    return SectionCard(
      flat: true,
      title: "Tu análisis",
      icon: Icons.insights_rounded,
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
      child: Column(children: [
        for (var i = 0; i < items.length; i++) ...[
          if (i > 0) Divider(height: 1, thickness: 1, color: AppColors.scorifyHairline),
          items[i],
        ],
      ]),
    );
  }
}

class _Insight extends StatelessWidget {
  final IconData icon;
  final Color color;
  final String title;
  final String text;
  const _Insight({required this.icon, required this.color, required this.title, required this.text});

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 11),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Container(
            width: 34,
            height: 34,
            decoration: BoxDecoration(color: color.withValues(alpha: 0.16), shape: BoxShape.circle),
            child: Icon(icon, size: 18, color: color),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(title, style: _t(14.5, w: FontWeight.w800, c: AppColors.scorifyInk)),
              const SizedBox(height: 2),
              Text(text, style: _t(13, w: FontWeight.w500, c: AppColors.scorifyTextMuted, h: 1.35)),
            ]),
          ),
        ]),
      );
}

/// Una fila de la tabla: (dato, qué mide, cuántos, de cuántos, ¿un % alto es malo?).
typedef _Row = (String, String, int, int, bool);

/// "Tu rendimiento": todo POR PARTIDO en una tabla simple — qué mide cada
/// fila, cuántos, de cuántos y el %.
class PerformanceTable extends StatelessWidget {
  final PlayerPerformance p;
  const PerformanceTable({super.key, required this.p});

  @override
  Widget build(BuildContext context) {
    final decided = p.champion + p.elimBracket + p.elimGroups;
    // null = título de sección.
    final rows = <_Row?>[
      ("Partidos ganados", "De todos los que jugaste", p.matches.won, p.matches.total, false),
      null,
      ("Ganando el 1er set", "Partidos que cerraste tras ganar el 1er set", p.firstSetWon.won, p.firstSetWon.total, false),
      ("Remontadas", "Ganados tras perder el 1er set", p.comeback.won, p.comeback.total, false),
      ("Remontadas épicas", "Ganados yendo 0-2 (a 5 sets) o 0-3 (a 7)", p.bigComeback.won, p.bigComeback.total, false),
      ("Al set decisivo", "Ganados que se definieron en el último set", p.decisive.won, p.decisive.total, false),
      ("Victorias claras", "De tus victorias, las 2-0 o 3-0", p.cleanWins, p.matches.won, false),
      ("Derrotas claras", "De tus derrotas, las 0-2 o 0-3", p.cleanLosses, p.matches.lost, true),
      null,
      ("Pasaste a la llave", "Categorías en que saliste de grupos", p.champion + p.elimBracket, decided, false),
      ("Finales", "Finales jugadas y cuántas ganaste", p.finals.won, p.finals.total, false),
      ("Podios", "Categorías en que quedaste 1°, 2° o 3°", p.podiums, decided, false),
      ("Títulos", "Categorías que ganaste", p.champion, decided, false),
    ];
    const sections = ["Cómo se definen tus partidos", "Campeonatos"];
    var sec = 0;
    final head = _t(11, w: FontWeight.w800, c: AppColors.scorifyTextMuted);
    return SectionCard(
      flat: true,
      title: "Tu rendimiento",
      icon: Icons.table_chart_rounded,
      padding: const EdgeInsets.fromLTRB(14, 10, 14, 6),
      child: Column(children: [
        Row(children: [
          const Expanded(child: SizedBox()),
          SizedBox(width: 50, child: Text("CANT.", textAlign: TextAlign.center, style: head)),
          SizedBox(width: 40, child: Text("DE", textAlign: TextAlign.center, style: head)),
          SizedBox(width: 52, child: Text("%", textAlign: TextAlign.right, style: head)),
        ]),
        const SizedBox(height: 4),
        for (final r in rows)
          if (r == null)
            Padding(
              padding: const EdgeInsets.only(top: 14, bottom: 4),
              child: Align(
                alignment: Alignment.centerLeft,
                child: Text(sections[sec++].toUpperCase(),
                    style: _t(11, w: FontWeight.w800, c: AppColors.scorifyMint).copyWith(letterSpacing: 1)),
              ),
            )
          else if (r.$4 > 0 || r.$1 == "Partidos ganados")
            _TableRow(label: r.$1, hint: r.$2, won: r.$3, total: r.$4, highIsBad: r.$5),
        if (p.matches.total == 0)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 10),
            child: Text("Se llena sola con tus partidos terminados.", style: _t(12.5, w: FontWeight.w500, c: AppColors.scorifyTextMuted)),
          ),
      ]),
    );
  }
}

class _TableRow extends StatelessWidget {
  final String label;
  final String hint;
  final int won;
  final int total;
  /// true = un % alto es malo (p. ej. derrotas claras): los colores se invierten.
  final bool highIsBad;
  const _TableRow({required this.label, required this.hint, required this.won, required this.total, this.highIsBad = false});

  @override
  Widget build(BuildContext context) {
    final pct = total == 0 ? null : (won * 100 / total).round();
    // Menos de 5 casos: el % no es confiable, se muestra apagado.
    final few = total > 0 && total < 5;
    final good = pct == null ? 0 : (highIsBad ? 100 - pct : pct);
    final color = pct == null || few
        ? AppColors.scorifyTextMuted
        : good >= 60
            ? AppColors.scorifyButterfly
            : (good >= 40 ? AppColors.scorifyInk : AppColors.scorifyLive);
    final num = TextStyle(fontFamily: AppTypography.display, fontSize: 16, fontWeight: FontWeight.w800, color: AppColors.scorifyInk);
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 9),
      decoration: BoxDecoration(border: Border(top: BorderSide(color: AppColors.scorifyHairline))),
      child: Row(children: [
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(label, style: _t(14, w: FontWeight.w700, c: AppColors.scorifyInk)),
            Text(hint, style: _t(11.5, w: FontWeight.w500, c: AppColors.scorifyTextMuted)),
            if (few) Text("Pocos datos todavía", style: _t(11, w: FontWeight.w700, c: AppColors.scorifyPending)),
          ]),
        ),
        // Los números cuentan desde 0 la primera vez que se ven.
        SizedBox(width: 50, child: CountUp(won, textAlign: TextAlign.center, style: num)),
        SizedBox(width: 40, child: CountUp(total, textAlign: TextAlign.center, style: num.copyWith(color: AppColors.scorifyTextMuted))),
        SizedBox(
          width: 52,
          child: pct == null
              ? Text("—", textAlign: TextAlign.right, style: num.copyWith(color: color))
              : CountUp(pct, suffix: "%", textAlign: TextAlign.right, style: num.copyWith(color: color)),
        ),
      ]),
    );
  }
}
