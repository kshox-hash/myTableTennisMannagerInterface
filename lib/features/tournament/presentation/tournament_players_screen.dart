import "package:myttmi/core/ui/page_lights.dart";
import "package:myttmi/core/ui/edge_to_edge.dart";
import "package:myttmi/features/home/widget/ef_nav_bar.dart";
import "package:myttmi/core/helpers/search_text.dart";
import "package:myttmi/core/ui/panel_style.dart";
import "package:myttmi/core/ui/user_avatar.dart";
import "package:myttmi/core/storage/session_storage.dart";
import "package:myttmi/features/tournament/models/tournament_model.dart";
import "package:myttmi/features/tournament/api/tournament_api.dart";
import "package:myttmi/core/ui/category_filter.dart";
import "package:flutter/material.dart";
import "package:myttmi/core/api/api_http.dart";
import "package:myttmi/core/constants/app_colors.dart";
import "package:myttmi/core/constants/app_typography.dart";
import "package:myttmi/core/ui/list_states.dart";
import "package:myttmi/core/ui/prism_background.dart";
import "package:myttmi/core/ui/top_header.dart";
import "package:myttmi/features/player/api/player_api.dart";
import "package:myttmi/features/player/models/player_category_view_model.dart";
import "package:myttmi/routes/app_routes.dart";

class _PlayersData {
  final List<TournamentParticipant> participants;
  // Si ya hay partidos de grupo/llave generados, los inscritos ya se pueden
  // ver organizados en "Partidos" — evitamos repetir esa lista acá.
  final bool groupsGenerated;
  final List<CategoryOption> categories;
  _PlayersData({required this.participants, required this.groupsGenerated, this.categories = const []});
}

class TournamentPlayersScreen extends StatefulWidget {
  final String tournamentId;
  final String tournamentName;

  const TournamentPlayersScreen({
    super.key,
    required this.tournamentId,
    required this.tournamentName,
  });

  @override
  State<TournamentPlayersScreen> createState() =>
      _TournamentPlayersScreenState();
}

class _TournamentPlayersScreenState extends State<TournamentPlayersScreen> {
  final _api = PlayerApi();
  late Future<_PlayersData> _future;
  // Una categoría a la vez (arranca en la mía). null = todas.
  String? _cat;
  bool _catChosen = false;
  // Buscador por nombre o club ("¿cuándo juega Matías?").
  String _q = "";
  final _search = TextEditingController();

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }



  @override
  void initState() {
    super.initState();
    _future = InstantLoad.run(_fetchAll, (d) {
      if (mounted) setState(() => _future = Future.value(d));
    });
  }

  Future<_PlayersData> _fetchAll() async {
    final results = await Future.wait([
      _api.getTournamentParticipants(widget.tournamentId),
      _api.getAllTournamentMatches(widget.tournamentId), // todas las páginas (antes solo 100)
      TournamentApi().getTournamentById(widget.tournamentId).then<Tournament?>((t) => t, onError: (_) => null),
      SessionStorage().getUserId(),
    ]);
    final participants = results[0] as List<TournamentParticipant>;
    final matches = results[1] as List<dynamic>;
    final t = results[2] as Tournament?;
    final myId = results[3] as String?;
    final options = t == null ? <CategoryOption>[] : categoryOptions(t.categories);
    if (!_catChosen) {
      _cat = CategoryFilterBar.initial(options, participants.where((p) => p.idUser == myId).map((p) => p.idCategory));
      _catChosen = true;
    }
    return _PlayersData(
      participants: participants,
      groupsGenerated: matches.isNotEmpty,
      categories: options,
    );
  }

  void _reload() {
    setState(() {
      _future = _fetchAll();
    });
  }

  void _goGroups() {
    Navigator.pushNamed(
      context,
      AppRoutes.tournamentMatches,
      arguments: {
        "tournamentId": widget.tournamentId,
        "tournamentName": widget.tournamentName,
        "initialMode": "groups",
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.scorifyBg,
      body: PrismBackground(
        lights: PageLights.torneo,
        // Sin margen abajo: la barra de navegación flota sobre la lista.
        child: SafeArea(
          bottom: false,
          child: Padding(
            padding: EdgeInsets.zero,
            child: ScrollingHeaderPage(
              sidePadding: 16,
              header: [
                const SizedBox(height: 16),
                TopHeader(title: widget.tournamentName, subtitle: "Inscritos"),
                const SizedBox(height: 14),
              ],
              body: FutureBuilder<_PlayersData>(
                    future: _future,
                    builder: (context, snap) {
                      if (snap.connectionState == ConnectionState.waiting && !snap.hasData) {
                        return const LoadingState();
                      }
                      if (snap.hasError) {
                        return ErrorStateView(
                          message:
                              "No pudimos cargar los inscritos.\n${snap.error}",
                          onRetry: _reload,
                        );
                      }

                      final all = snap.data?.participants ?? [];
                      final options = snap.data?.categories ?? const <CategoryOption>[];
                      final q = foldSearch(_q);
                      final players = all
                          .where((p) => _cat == null || p.idCategory == _cat)
                          .where((p) => matchesSearch("${p.playerName} ${p.clubName ?? ""}", q))
                          .toList();
                      final bar = Padding(
                        padding: const EdgeInsets.only(bottom: 14),
                        child: Column(
                          children: [
                            if (options.length > 1) ...[
                              CategoryFilterBar(options: options, selected: _cat, onChanged: (id) => setState(() => _cat = id)),
                              const SizedBox(height: 10),
                            ],
                            TextField(
                              controller: _search,
                              onChanged: (v) => setState(() => _q = v),
                              style: AppTypography.bodyText,
                              decoration: InputDecoration(
                                hintText: "Buscar jugador o club",
                                hintStyle: AppTypography.bodyMuted,
                                prefixIcon: Icon(Icons.search_rounded, color: AppColors.scorifyTextMuted, size: 20),
                                filled: true,
                                fillColor: AppColors.scorifyInput,
                                isDense: true,
                                border: OutlineInputBorder(borderRadius: BorderRadius.circular(Panel.radius), borderSide: BorderSide.none),
                              ),
                            ),
                          ],
                        ),
                      );
                      final groupsGenerated =
                          snap.data?.groupsGenerated ?? false;
                      if (players.isEmpty) {
                        return ListView(
                          children: [
                            bar,
                            const EmptyState(
                              icon: Icons.people_outline_rounded,
                              message: "Todavía no hay inscritos.",
                            ),
                          ],
                        );
                      }

                      final byCategory =
                          <String, List<TournamentParticipant>>{};
                      for (final p in players) {
                        byCategory
                            .putIfAbsent(p.categoryLabel, () => [])
                            .add(p);
                      }
                      final categories = byCategory.keys.toList()..sort();

                      // Lista de borde a borde (como Campeonatos y los grupos).
                      return BleedClip(child: ListView(
                        clipBehavior: Clip.none,
                        padding: EdgeInsets.only(bottom: EFBottomNav.scrollBottom(context)),
                        children: [
                          bar,
                          if (groupsGenerated) ...[
                            EdgeToEdge(
                              child: Material(
                              color: AppColors.scorifyMint.withValues(alpha: 0.12),
                              child: InkWell(
                                onTap: _goGroups,
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                                  child: Row(
                                    children: [
                                      Container(
                                        width: 42,
                                        height: 42,
                                        decoration: BoxDecoration(color: AppColors.scorifyMint, shape: BoxShape.circle),
                                        child: Icon(Icons.groups_rounded, color: AppColors.scorifyOnMint, size: 22),
                                      ),
                                      const SizedBox(width: 14),
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment: CrossAxisAlignment.start,
                                          children: [
                                            Text("Los grupos ya se armaron",
                                                style: TextStyle(fontFamily: AppTypography.body, fontSize: 14, fontWeight: FontWeight.w600, color: AppColors.scorifyText)),
                                            SizedBox(height: 2),
                                            Text("Toca para ver los grupos y la llave",
                                                style: TextStyle(fontFamily: AppTypography.body, fontSize: 12, fontWeight: FontWeight.w400, color: AppColors.scorifyTextMuted)),
                                          ],
                                        ),
                                      ),
                                      Icon(Icons.chevron_right_rounded, color: AppColors.scorifyMint),
                                    ],
                                  ),
                                ),
                              ),
                            )),
                            const SizedBox(height: 16),
                          ],
                          for (final cat in categories) ...[
                            _CategoryPlayers(
                              label: cat,
                              players: byCategory[cat]!..sort((a, b) => a.playerName.compareTo(b.playerName)),
                            ),
                            const SizedBox(height: 14),
                          ],
                        ],
                      ));
                    },
                  ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Categoría con sus inscritos: encabezado con el total y una fila por
/// jugador (avatar recortado en círculo, nombre, club y "ver perfil").
class _CategoryPlayers extends StatefulWidget {
  final String label;
  final List<TournamentParticipant> players;
  const _CategoryPlayers({required this.label, required this.players});

  @override
  State<_CategoryPlayers> createState() => _CategoryPlayersState();
}

class _CategoryPlayersState extends State<_CategoryPlayers> {
  bool _open = true;

  @override
  Widget build(BuildContext context) {
    final players = widget.players;
    return EdgeToEdge(
      child: Column(
        children: [
          Material(
            color: AppColors.scorifyMint.withValues(alpha: 0.09),
            child: InkWell(
            onTap: () => setState(() => _open = !_open),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 12, 12),
              child: Row(
                children: [
                  Expanded(
                    child: Text(widget.label,
                        style: TextStyle(fontFamily: AppTypography.display, fontSize: 17, fontWeight: FontWeight.w800, color: AppColors.scorifyInk)),
                  ),
                  Text("${players.length} inscritos",
                      style: TextStyle(fontFamily: AppTypography.body, fontSize: 12, fontWeight: FontWeight.w600, color: AppColors.scorifyTextMuted)),
                  const SizedBox(width: 6),
                  Icon(_open ? Icons.keyboard_arrow_up_rounded : Icons.keyboard_arrow_down_rounded, color: AppColors.scorifyMint),
                ],
              ),
            ),
          )),
          if (_open) ...[
            const SizedBox(height: 4),
            for (var i = 0; i < players.length; i++)
              InkWell(
                onTap: () => Navigator.pushNamed(
                  context,
                  AppRoutes.playerProfile,
                  arguments: {"userId": players[i].idUser, "playerName": players[i].playerName},
                ),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                  child: Row(
                    children: [
                      SizedBox(
                        width: 24,
                        child: Text("${i + 1}",
                            style: TextStyle(fontFamily: AppTypography.body, fontSize: 12, fontWeight: FontWeight.w600, color: AppColors.scorifyTextMuted)),
                      ),
                      UserAvatar(userId: players[i].idUser, url: players[i].avatarUrl, size: 36),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(players[i].playerName,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(fontFamily: AppTypography.body, fontSize: 14, fontWeight: FontWeight.w600, color: AppColors.scorifyText)),
                            Text((players[i].clubName ?? "").trim().isEmpty ? "Sin club" : players[i].clubName!,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(fontFamily: AppTypography.body, fontSize: 12, fontWeight: FontWeight.w400, color: AppColors.scorifyTextMuted)),
                          ],
                        ),
                      ),
                      Icon(Icons.visibility_rounded, size: 19, color: AppColors.scorifyMint),
                    ],
                  ),
                ),
              ),
          ],
        ],
      ),
    );
  }
}
