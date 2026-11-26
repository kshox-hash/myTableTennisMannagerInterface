import "package:flutter/material.dart";
import "package:myttmi/core/ui/motion.dart";
import "package:myttmi/core/constants/app_colors.dart";
import "package:myttmi/core/constants/app_typography.dart";
import "package:myttmi/core/ui/app_button.dart";
import "package:myttmi/core/ui/section_card.dart";

/// Tarjetas del partido. El árbitro elige cuál mostrar:
///   amarilla → advertencia (no da puntos)
///   roja     → descalificación: el rival gana el partido (W.O.)
/// "yr1" / "yr2" (amarilla + roja con punto de castigo) quedan solo para leer
/// partidos antiguos que las tengan.
class MatchCard {
  final int player; // 1 | 2
  final String kind; // yellow | red (yr1 | yr2 antiguas)
  final int set; // set en que se mostró (1..)
  const MatchCard({required this.player, required this.kind, required this.set});

  static const order = ["yellow", "yr1", "yr2", "red"];
  static const points = {"yellow": 0, "yr1": 1, "yr2": 2, "red": 0};
  static const labels = {
    "yellow": "Amarilla",
    "yr1": "Amarilla + roja (1 punto)",
    "yr2": "Amarilla + roja (2 puntos)",
    "red": "Roja (descalificación)",
  };
  static const icons = {"yellow": "🟨", "yr1": "🟨🟥", "yr2": "🟨🟥", "red": "🟥"};

  static List<MatchCard> parse(dynamic json) {
    if (json is! List) return const [];
    return [
      for (final c in json)
        if (c is Map && (c["player"] == 1 || c["player"] == 2) && order.contains(c["kind"]))
          MatchCard(player: c["player"] as int, kind: c["kind"] as String, set: (c["set"] as num?)?.toInt() ?? 1),
    ];
  }

  Map<String, dynamic> toJson() => {"player": player, "kind": kind, "set": set};
}

/// Cómo empieza el partido: quién saca primero y quién queda a la izquierda
/// del árbitro en el set 1.
class TossResult {
  final int firstServer;
  final int leftAtStart;
  const TossResult(this.firstServer, this.leftAtStart);
}

/// Antes de empezar: el sorteo lo hace el árbitro en la mesa (moneda o
/// pelota escondida); aquí solo se deja a cada jugador en su lado, tal como
/// los ve desde la silla, y se marca quién saca primero.
class TossCard extends StatefulWidget {
  final String p1;
  final String p2;
  final ValueChanged<TossResult> onDone;
  const TossCard({super.key, required this.p1, required this.p2, required this.onDone});

  @override
  State<TossCard> createState() => _TossCardState();
}

class _TossCardState extends State<TossCard> {
  int _left = 1;
  int? _server;

  String _name(int p) => p == 1 ? widget.p1 : widget.p2;

  Widget _box(int p) {
    final on = _server == p;
    return Expanded(
      child: TapFeedback(
        onTap: () => setState(() => _server = p),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          height: 128,
          padding: const EdgeInsets.symmetric(horizontal: 10),
          decoration: BoxDecoration(
            color: on ? AppColors.scorifyButterfly.withValues(alpha: 0.10) : Colors.transparent,
            border: Border.all(color: on ? AppColors.scorifyButterfly : AppColors.scorifyCardBorder, width: 2),
            borderRadius: BorderRadius.circular(16),
          ),
          child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
              decoration: BoxDecoration(
                color: on ? AppColors.scorifyButterfly : AppColors.scorifyInput,
                borderRadius: BorderRadius.circular(99),
              ),
              child: Text(on ? "SACA" : "TOCA SI SACA",
                  style: TextStyle(
                    fontFamily: AppTypography.body,
                    fontSize: 11,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 0.5,
                    color: on ? AppColors.scorifyOnButterfly : AppColors.scorifyTextMuted,
                  )),
            ),
            const SizedBox(height: 10),
            Text(_name(p),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
                style: TextStyle(fontFamily: AppTypography.display, fontSize: 15.5, height: 1.2, fontWeight: FontWeight.w800, color: AppColors.scorifyText)),
          ]),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final muted = TextStyle(fontFamily: AppTypography.body, fontSize: 12, fontWeight: FontWeight.w600, color: AppColors.scorifyTextMuted);
    return SectionCard(
      title: "Antes de empezar",
      icon: Icons.sports_tennis_rounded,
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            "Haz el sorteo en la mesa. Después deja a cada jugador en su lado, como los ves desde tu silla, y toca quién saca primero.",
            style: TextStyle(fontFamily: AppTypography.body, fontSize: 13, height: 1.4, color: AppColors.scorifyTextMuted),
          ),
          const SizedBox(height: 12),
          Row(children: [_box(_left), const SizedBox(width: 10), _box(3 - _left)]),
          const SizedBox(height: 6),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4),
            child: Row(children: [Text("Tu izquierda", style: muted), const Spacer(), Text("Tu derecha", style: muted)]),
          ),
          const SizedBox(height: 10),
          Center(
            child: Material(
              color: AppColors.scorifyInput,
              borderRadius: BorderRadius.circular(99),
              child: InkWell(
                borderRadius: BorderRadius.circular(99),
                onTap: () => setState(() => _left = 3 - _left),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 9),
                  child: Row(mainAxisSize: MainAxisSize.min, children: [
                    Icon(Icons.swap_horiz_rounded, size: 18, color: AppColors.scorifyText),
                    const SizedBox(width: 6),
                    Text("Cambiar de lado",
                        style: TextStyle(fontFamily: AppTypography.body, fontSize: 13.5, fontWeight: FontWeight.w700, color: AppColors.scorifyText)),
                  ]),
                ),
              ),
            ),
          ),
          const SizedBox(height: 14),
          AppButton(
            label: "Empezar partido",
            icon: Icons.play_arrow_rounded,
            height: 48,
            onPressed: _server == null ? null : () => widget.onDone(TossResult(_server!, _left)),
          ),
        ],
      ),
    );
  }
}


/// Tiempo muerto en curso (lo manda el árbitro con el marcador en vivo).
class LiveTimeout {
  final int player;
  final DateTime endsAt;
  const LiveTimeout(this.player, this.endsAt);

  static LiveTimeout? parse(dynamic json) {
    if (json is! Map || (json["player"] != 1 && json["player"] != 2)) return null;
    final t = DateTime.tryParse("${json["ends_at"]}");
    return t == null ? null : LiveTimeout(json["player"] as int, t);
  }

  /// "Tiempo · camilo 0:51", o null si ya terminó.
  String? text(String p1, String p2) {
    final left = endsAt.difference(DateTime.now()).inSeconds;
    if (left <= 0) return null;
    final who = (player == 1 ? p1 : p2).trim().split(RegExp(r"\s+")).first;
    return "Tiempo · $who ${left ~/ 60}:${(left % 60).toString().padLeft(2, "0")}";
  }
}
