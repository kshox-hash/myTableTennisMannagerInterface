import "dart:async";

import "package:flutter/material.dart";
import "package:myttmi/core/ui/edge_to_edge.dart";
import "package:myttmi/core/constants/app_colors.dart";
import "package:myttmi/core/constants/app_typography.dart";
import "package:myttmi/core/ui/panel_style.dart";
import "package:myttmi/core/ui/section_label.dart";
import "package:myttmi/features/tournament/api/tournament_api.dart";
import "package:myttmi/features/tournament/models/tables_queue_model.dart";
import "package:myttmi/routes/app_routes.dart";

/// "En vivo ahora" (igual que en la web): los partidos que están en mesa en
/// este momento, de TODAS las categorías, con su marcador. Antes había que
/// saber en qué categoría y grupo estaba un partido para encontrarlo. Se
/// actualiza sola cada 10 s; si no hay nada en mesa, no ocupa espacio.
class LiveNowSection extends StatefulWidget {
  final String tournamentId;
  const LiveNowSection({super.key, required this.tournamentId});

  @override
  State<LiveNowSection> createState() => _LiveNowSectionState();
}

class _LiveNowSectionState extends State<LiveNowSection> {
  List<TableSlot> _tables = const [];
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _load();
    _timer = Timer.periodic(const Duration(seconds: 10), (_) => _load());
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final board = await TournamentApi().getTablesQueue(widget.tournamentId);
      if (!mounted) return;
      setState(() => _tables = board.tables.where((t) => t.match != null).toList()
        ..sort((a, b) => a.tableNumber.compareTo(b.tableNumber)));
    } catch (_) {}
  }

  // Sets ganados y el set abierto (igual que la web).
  static (int, int, (int, int)?) _summary(List<(int, int)> sets) {
    bool closed(int a, int b) => (a >= 11 || b >= 11) && (a - b).abs() >= 2;
    var s1 = 0, s2 = 0;
    (int, int)? open;
    for (final s in sets) {
      if (closed(s.$1, s.$2)) {
        s.$1 > s.$2 ? s1++ : s2++;
      } else {
        open = s;
      }
    }
    return (s1, s2, open);
  }

  @override
  Widget build(BuildContext context) {
    if (_tables.isEmpty) return const SizedBox.shrink();
    final name = TextStyle(fontFamily: AppTypography.body, fontSize: 14, fontWeight: FontWeight.w600, color: AppColors.scorifyText);
    final score = TextStyle(fontFamily: AppTypography.display, fontSize: 16, fontWeight: FontWeight.w800, color: AppColors.scorifyText);
    // El que va arriba en sets en verde, el otro apagado (antes todo negro).
    Color tone(int a, int b) => a > b ? AppColors.scorifyButterfly : a < b ? AppColors.scorifyTextMuted : AppColors.scorifyText;
    return Padding(
      padding: const EdgeInsets.only(top: 22),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        WebSectionLabel("En vivo ahora", icon: Icons.sensors_rounded, count: _tables.length),
        const SizedBox(height: 8),
        // De borde a borde, sin tarjeta (como la web): líneas finas arriba,
        // abajo y entre partidos.
        EdgeToEdge(
          child: Container(
          decoration: BoxDecoration(
            border: Border.symmetric(horizontal: BorderSide(color: AppColors.scorifyHairline)),
          ),
          child: Column(children: [
            for (var i = 0; i < _tables.length; i++) ...[
              if (i > 0) Divider(height: 1, thickness: 1, color: AppColors.scorifyHairline),
              Builder(builder: (context) {
                final t = _tables[i];
                final m = t.match!;
                final started = m.setScores.isNotEmpty;
                final (s1, s2, open) = _summary(m.setScores);
                final phase = (m.groupName ?? "").isNotEmpty
                    ? "Grupo ${m.groupName!.replaceFirst(RegExp(r"^GR-", caseSensitive: false), "")}"
                    : (m.round != null ? "Llave" : null);
                return InkWell(
                  onTap: () => Navigator.pushNamed(context, AppRoutes.matchDetail,
                      arguments: {"matchType": m.matchType, "matchId": m.idMatch}),
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(16, 12, 10, 12),
                    child: Row(children: [
                      Container(
                        width: 46,
                        padding: const EdgeInsets.symmetric(vertical: 6),
                        decoration: BoxDecoration(color: AppColors.scorifySurface3, borderRadius: BorderRadius.circular(Panel.buttonRadius)),
                        child: Column(children: [
                          Text("MESA",
                              style: TextStyle(fontFamily: AppTypography.body, fontSize: 9, fontWeight: FontWeight.w700, letterSpacing: 0.8, color: AppColors.scorifyTextMuted)),
                          Text("${t.tableNumber}",
                              style: TextStyle(fontFamily: AppTypography.display, fontSize: 19, fontWeight: FontWeight.w800, height: 1.1, color: AppColors.scorifyInk)),
                        ]),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Text([m.categoryLabel.trim(), if (phase != null) phase].join(" · "),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(fontFamily: AppTypography.body, fontSize: 11.5, fontWeight: FontWeight.w600, color: AppColors.scorifyTextMuted)),
                          const SizedBox(height: 2),
                          Row(children: [
                            Expanded(child: Text(m.player1Name ?? "Por definir", maxLines: 1, overflow: TextOverflow.ellipsis, style: name)),
                            if (started) Text("$s1", style: score.copyWith(color: tone(s1, s2))),
                          ]),
                          Row(children: [
                            Expanded(child: Text(m.player2Name ?? "Por definir", maxLines: 1, overflow: TextOverflow.ellipsis, style: name)),
                            if (started) Text("$s2", style: score.copyWith(color: tone(s2, s1))),
                          ]),
                          const SizedBox(height: 2),
                          Text(
                            started
                                ? "● En vivo · Set ${s1 + s2 + 1}${open != null ? " · ${open.$1}-${open.$2}" : ""}"
                                : "En mesa · por empezar",
                            style: TextStyle(
                              fontFamily: AppTypography.body,
                              fontSize: 11.5,
                              fontWeight: FontWeight.w700,
                              color: started ? AppColors.scorifyNegative : AppColors.scorifyTextMuted,
                            ),
                          ),
                        ]),
                      ),
                      Icon(Icons.chevron_right_rounded, color: AppColors.scorifyTextMuted),
                    ]),
                  ),
                );
              }),
            ],
          ]),
        ),
        ),
      ]),
    );
  }
}
