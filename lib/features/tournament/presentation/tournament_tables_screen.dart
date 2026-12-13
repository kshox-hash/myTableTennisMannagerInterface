import "package:myttmi/core/ui/page_lights.dart";
import "package:myttmi/core/ui/panel_style.dart";
import "package:myttmi/core/ui/category_filter.dart";
import "package:myttmi/core/ui/section_card.dart";
import "package:flutter/material.dart";
import "package:myttmi/core/api/api_http.dart";
import "package:myttmi/core/storage/session_storage.dart";
import "package:myttmi/core/constants/app_colors.dart";
import "package:myttmi/core/constants/app_typography.dart";
import "package:myttmi/core/ui/glass_card.dart";
import "package:myttmi/core/ui/list_states.dart";
import "package:myttmi/core/ui/prism_background.dart";
import "package:myttmi/core/ui/top_header.dart";
import "package:myttmi/features/tournament/api/tournament_api.dart";
import "package:myttmi/features/tournament/models/tables_queue_model.dart";

/// Versión de solo lectura del panel de Mesas del admin — mesas en juego
/// ahora mismo + los próximos partidos de la cola real de despacho, para que
/// cualquier jugador sepa qué se viene sin tener que preguntarle al admin.
class TournamentTablesScreen extends StatefulWidget {
  final String tournamentId;
  final String tournamentName;

  const TournamentTablesScreen({
    super.key,
    required this.tournamentId,
    required this.tournamentName,
  });

  @override
  State<TournamentTablesScreen> createState() => _TournamentTablesScreenState();
}

class _TournamentTablesScreenState extends State<TournamentTablesScreen> {
  final _api = TournamentApi();
  Future<TablesQueueBoard>? _future;
  String? _myUserId;
  // Cola filtrada por categoría (las mesas son físicas y compartidas: esas
  // se ven todas). null = todas; arranca en la categoría de mi partido.
  String? _cat;
  bool _catChosen = false;

  @override
  void initState() {
    super.initState();
    SessionStorage().getUserId().then((id) {
      if (mounted) setState(() => _myUserId = id);
    });
    _future = InstantLoad.run(() => _api.getTablesQueue(widget.tournamentId), (d) {
      if (mounted) setState(() => _future = Future.value(d));
    });
  }

  void _load() {
    setState(() {
      _future = _api.getTablesQueue(widget.tournamentId);
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.scorifyBg,
      body: PrismBackground(
        lights: PageLights.torneo,
        child: SafeArea(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: ScrollingHeaderPage(
              header: [
                const SizedBox(height: 16),
                TopHeader(title: "Mesas", subtitle: widget.tournamentName),
                const SizedBox(height: 14),
              ],
              body: RefreshIndicator(
                    color: AppColors.scorifyMint,
                    onRefresh: () async {
                      _load();
                      await _future;
                    },
                    child: FutureBuilder<TablesQueueBoard>(
                      future: _future,
                      builder: (context, snap) {
                        if (snap.connectionState == ConnectionState.waiting && !snap.hasData) {
                          return const LoadingState();
                        }
                        if (snap.hasError) {
                          return ListView(
                            children: [
                              ErrorStateView(
                                message:
                                    "No pudimos cargar las mesas.\n${snap.error}",
                                onRetry: _load,
                              ),
                            ],
                          );
                        }

                        final board = snap.data!;
                        final labels = <String>{for (final m in board.nextMatches) m.categoryLabel}.toList();
                        final options = [for (final l in labels) (id: l, label: l)];
                        if (!_catChosen && options.isNotEmpty) {
                          _cat = CategoryFilterBar.initial(
                            options,
                            board.nextMatches.where((m) => _myUserId != null && m.involves(_myUserId!)).map((m) => m.categoryLabel),
                          );
                          _catChosen = true;
                        }
                        // La posición es la de la cola completa (el orden real de las mesas).
                        final queue = [
                          for (final e in board.nextMatches.asMap().entries)
                            if (_cat == null || e.value.categoryLabel == _cat) e,
                        ];
                        return ListView(
                          physics: const BouncingScrollPhysics(),
                          children: [
                            _MyTurnCard(board: board, myUserId: _myUserId),
                            const SectionLabel("Mesas", icon: Icons.table_restaurant_rounded),
                            const SizedBox(height: 10),
                            GridView.count(
                              crossAxisCount: 2,
                              shrinkWrap: true,
                              physics: const NeverScrollableScrollPhysics(),
                              mainAxisSpacing: 10,
                              crossAxisSpacing: 10,
                              childAspectRatio: 1.5,
                              children: board.tables
                                  .map((t) => _TableCard(slot: t))
                                  .toList(),
                            ),
                            const SizedBox(height: 20),
                            const SectionLabel("Próximos partidos", icon: Icons.schedule_rounded),
                            const SizedBox(height: 4),
                            Text(
                              "Orden estimado en que se repartirían las mesas.",
                              style: AppTypography.bodyMuted,
                            ),
                            const SizedBox(height: 12),
                            if (options.length > 1) ...[
                              CategoryFilterBar(options: options, selected: _cat, onChanged: (id) => setState(() => _cat = id)),
                              const SizedBox(height: 12),
                            ],
                            if (queue.isEmpty)
                              const Padding(
                                padding: EdgeInsets.only(top: 12),
                                child: EmptyState(
                                  icon: Icons.sports_tennis_rounded,
                                  message: "No hay partidos esperando mesa.",
                                ),
                              )
                            else
                              ...queue.map(
                                (entry) => Padding(
                                  padding: const EdgeInsets.only(bottom: 8),
                                  child: _QueueRow(
                                    position: entry.key + 1,
                                    match: entry.value,
                                  ),
                                ),
                              ),
                          ],
                        );
                      },
                    ),
                  ),
            ),
          ),
        ),
      ),
    );
  }
}

class _TableCard extends StatelessWidget {
  final TableSlot slot;
  const _TableCard({required this.slot});

  @override
  Widget build(BuildContext context) {
    final m = slot.match;
    final occupied = m != null;

    return GlassCard(
      borderColor: occupied
          ? AppColors.scorifyMint.withOpacity(0.45)
          : AppColors.scorifyCardBorder,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Row(
            children: [
              Text(
                "Mesa ${slot.tableNumber}",
                style: AppTypography.bodyText.copyWith(
                  fontWeight: FontWeight.w600,
                ),
              ),
              const Spacer(),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: occupied
                      ? AppColors.scorifyMint.withOpacity(0.16)
                      : Colors.white.withOpacity(0.06),
                  borderRadius: BorderRadius.circular(Panel.radius),
                ),
                child: Text(
                  occupied ? (m.calledOutOfOrder ? "Adelantado" : "En juego") : "Libre",
                  style: AppTypography.caption.copyWith(
                    color: occupied
                        ? AppColors.scorifyMint
                        : AppColors.scorifyTextMuted,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          if (occupied) ...[
            Text(
              m.categoryLabel,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppTypography.caption,
            ),
            Text(
              "${m.player1Name ?? "—"} vs ${m.player2Name ?? "—"}",
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppTypography.bodyMuted.copyWith(
                color: AppColors.scorifyText,
              ),
            ),
          ] else
            Text("Sin partido asignado", style: AppTypography.bodyMuted),
        ],
      ),
    );
  }
}

class _QueueRow extends StatelessWidget {
  final int position;
  final QueueMatch match;
  const _QueueRow({required this.position, required this.match});

  @override
  Widget build(BuildContext context) {
    return GlassCard(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      child: Row(
        children: [
          Container(
            width: 24,
            height: 24,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: AppColors.scorifyCardFill,
              shape: BoxShape.circle,
            ),
            child: Text(
              "$position",
              style: AppTypography.caption.copyWith(
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        match.categoryLabel,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppTypography.caption,
                      ),
                    ),
                    Text(match.matchLabel, style: AppTypography.caption),
                  ],
                ),
                Text(
                  "${match.player1Name ?? "—"} vs ${match.player2Name ?? "—"}",
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTypography.bodyText,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// "Tu turno": dónde está el partido del jugador — en una mesa ahora, o en
/// qué lugar de la cola y cuántos partidos faltan. Cuando queda 2° o 1°, el
/// servidor además le manda una notificación (queue_notice_scheduler.ts).
class _MyTurnCard extends StatelessWidget {
  final TablesQueueBoard board;
  final String? myUserId;
  const _MyTurnCard({required this.board, required this.myUserId});

  @override
  Widget build(BuildContext context) {
    final me = myUserId;
    if (me == null) return const SizedBox.shrink();

    final onTable = board.tables.where((t) => t.match?.involves(me) ?? false).firstOrNull;
    final queueIndex = board.nextMatches.indexWhere((m) => m.involves(me));
    if (onTable == null && queueIndex < 0) return const SizedBox.shrink();

    final match = onTable?.match ?? board.nextMatches[queueIndex];
    final rival = match.rivalOf(me) ?? "Por definir";
    final ahead = queueIndex;

    final (Color bg, Color fg, String big, String bigLabel, String title) = onTable != null
        ? (AppColors.scorifyLive, AppColors.scorifyOnLive, "${onTable.tableNumber}", "Mesa",
            match.calledOutOfOrder ? "¡Tu partido se adelantó! Ve a la mesa ${onTable.tableNumber}" : "¡Te toca! Ve a la mesa ${onTable.tableNumber}")
        : ahead == 0
            ? (AppColors.scorifyMint, AppColors.scorifyOnMint, "1°", "en la cola", "¡Eres el próximo!")
            : (AppColors.scorifySurface2, AppColors.scorifyText, "${ahead + 1}°", "en la cola",
                ahead == 1 ? "Falta 1 partido para el tuyo" : "Faltan $ahead partidos para el tuyo");

    return Padding(
      padding: const EdgeInsets.only(bottom: 22),
      child: SectionCard(
        title: "Tu turno",
        icon: Icons.sports_tennis_rounded,
        titleColor: AppColors.scorifyMint,
        gradient: AppColors.featuredGradient,
        child: Row(
          children: [
            Container(
              width: 72,
              height: 72,
              decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(Panel.radius)),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(big, style: TextStyle(fontFamily: AppTypography.body, fontSize: 24, fontWeight: FontWeight.w600, color: fg, height: 1.1)),
                  Text(bigLabel, style: TextStyle(fontFamily: AppTypography.body, fontSize: 11, fontWeight: FontWeight.w600, color: fg)),
                ],
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title,
                      style: TextStyle(fontFamily: AppTypography.body, fontSize: 16, fontWeight: FontWeight.w600, color: AppColors.scorifyText, height: 1.25)),
                  const SizedBox(height: 4),
                  Text("vs $rival · ${match.matchLabel}",
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontFamily: AppTypography.body, fontSize: 12, fontWeight: FontWeight.w400, color: AppColors.scorifyTextMuted)),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
