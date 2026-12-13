import "package:myttmi/core/ui/page_lights.dart";
import "package:myttmi/features/shell/section_hubs.dart";
import "package:myttmi/features/home/widget/ef_nav_bar.dart";
import "package:flutter/material.dart";
import "package:myttmi/core/constants/app_colors.dart";
import "package:myttmi/core/constants/app_typography.dart";
import "package:myttmi/core/ui/edge_to_edge.dart";
import "package:myttmi/core/ui/list_states.dart";
import "package:myttmi/core/ui/prism_background.dart";
import "package:myttmi/core/ui/top_header.dart";
import "package:myttmi/features/tournament/api/tournament_api.dart";
import "package:myttmi/routes/app_routes.dart";
import "package:myttmi/core/favorites/favorite_matches.dart";
import "package:myttmi/routes/cyber_page_route.dart";
import "package:myttmi/features/favorites/favorites_screen.dart";

/// "Campeonatos que sigo": los que sigues como visita (sin jugar). Desde acá
/// se abre su ficha, donde están los grupos, la llave y los resultados, y
/// el botón para dejar de seguirlo.
class FollowingScreen extends StatefulWidget {
  /// Dentro de la sección "Campeonatos" como "Siguiendo".
  final bool embedded;
  const FollowingScreen({super.key, this.embedded = false});

  @override
  State<FollowingScreen> createState() => _FollowingScreenState();
}

class _FollowingScreenState extends State<FollowingScreen> {
  final _api = TournamentApi();
  List<FollowedTournament>? _items;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _error = null);
    try {
      final r = await _api.getFollowing();
      if (mounted) setState(() => _items = r);
    } catch (e) {
      if (mounted) setState(() => _error = e.toString().replaceFirst("Exception: ", ""));
    }
  }

  Future<void> _open(FollowedTournament f) async {
    try {
      final t = await _api.getTournamentById(f.idTournament);
      if (!mounted) return;
      await Navigator.pushNamed(context, AppRoutes.tournamentDetail, arguments: t);
      _load(); // pudo dejar de seguirlo desde la ficha
    } catch (_) {}
  }

  static const _months = ["ene", "feb", "mar", "abr", "may", "jun", "jul", "ago", "sep", "oct", "nov", "dic"];
  String _date(DateTime? d) => d == null ? "Sin fecha" : "${d.day} ${_months[d.month - 1]} ${d.year}";

  /// Fila de borde a borde (estilo lista) con línea fina abajo (y arriba si es la primera).
  Widget _row({required bool first, required VoidCallback onTap, required Widget child}) {
    final line = BorderSide(color: AppColors.scorifyHairline);
    return EdgeToEdge(
      child: DecoratedBox(
        decoration: BoxDecoration(border: Border(top: first ? line : BorderSide.none, bottom: line)),
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: onTap,
            child: Padding(padding: const EdgeInsets.fromLTRB(16, 14, 12, 14), child: child),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final items = _items;
    final list = RefreshIndicator(
            color: AppColors.scorifyMint,
            onRefresh: _load,
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: EdgeInsets.fromLTRB(16, 16, 16, EFBottomNav.scrollBottom(context)),
              children: [
                if (!widget.embedded) ...[
                  const TopHeader(title: "Campeonatos que sigo", subtitle: "Sin jugarlos: te avisamos de lo importante."),
                  const SizedBox(height: 16),
                ] else ...[
                  // Partidos guardados (♥): antes era otra opción del menú.
                  ValueListenableBuilder<List<FavoriteMatch>>(
                    valueListenable: FavoriteMatches.items,
                    builder: (context, favs, _) => _row(
                      first: true,
                      onTap: () => Navigator.push(context, CyberPageRoute(builder: (_) => const FavoritesScreen())),
                      child: Row(
                        children: [
                          Icon(Icons.favorite_rounded, color: AppColors.scorifyBadge, size: 22),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text("Partidos guardados",
                                    style: TextStyle(fontFamily: AppTypography.body, fontSize: 15, fontWeight: FontWeight.w700, color: AppColors.scorifyText)),
                                const SizedBox(height: 3),
                                Text(
                                  favs.isEmpty ? "Toca ♥ en un partido para seguirlo en vivo" : "${favs.length} ${favs.length == 1 ? "partido" : "partidos"} en vivo",
                                  style: AppTypography.bodyMuted.copyWith(fontSize: 12.5),
                                ),
                              ],
                            ),
                          ),
                          Icon(Icons.chevron_right_rounded, color: AppColors.scorifyTextMuted),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 18),
                  Text("CAMPEONATOS QUE SIGUES",
                      style: TextStyle(fontFamily: AppTypography.body, fontSize: 11, fontWeight: FontWeight.w800, letterSpacing: 1.3, color: AppColors.scorifySection)),
                  const SizedBox(height: 10),
                ],
                if (_error != null)
                  ErrorStateView(message: _error!, onRetry: _load)
                else if (items == null)
                  const LoadingState()
                else if (items.isEmpty)
                  EmptyState(
                    icon: Icons.notifications_none_rounded,
                    message: "Todavía no sigues ningún campeonato. Entra a uno y toca \"Seguir\" para recibir avisos de los grupos, la llave y los campeones.",
                    actionLabel: "Ver campeonatos",
                    // Pestaña "Todos" de Campeonatos.
                    onAction: () => CompetitionsHub.segment.value = 0,
                  )
                else
                  for (final (i, f) in items.indexed) ...[
                    _row(
                      first: i == 0,
                      onTap: () => _open(f),
                      child: Row(
                        children: [
                          Icon(Icons.notifications_active_rounded, color: AppColors.scorifyMint, size: 22),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  f.name,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(fontFamily: AppTypography.body, fontSize: 15, fontWeight: FontWeight.w700, color: AppColors.scorifyText),
                                ),
                                const SizedBox(height: 3),
                                Text(
                                  [
                                    _date(f.eventDate),
                                    if (f.address != null && f.address!.isNotEmpty) f.address!,
                                    if (f.status == "cancelled") "Cancelado",
                                  ].join(" · "),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: AppTypography.bodyMuted.copyWith(fontSize: 12.5),
                                ),
                              ],
                            ),
                          ),
                          Icon(Icons.chevron_right_rounded, color: AppColors.scorifyTextMuted),
                        ],
                      ),
                    ),
                  ],
              ],
            ),
          );
    if (widget.embedded) return list;
    return Scaffold(
      backgroundColor: AppColors.scorifyBg,
      body: PrismBackground(lights: PageLights.campeonatos, child: SafeArea(child: list)),
    );
  }
}
