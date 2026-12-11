import "package:flutter/material.dart";
import "package:myttmi/core/constants/app_colors.dart";
import "package:myttmi/core/constants/app_typography.dart";
import "package:myttmi/core/helpers/search_text.dart";
import "package:myttmi/core/storage/session_storage.dart";
import "package:myttmi/core/ui/edge_to_edge.dart";
import "package:myttmi/core/ui/list_states.dart";
import "package:myttmi/core/ui/standard_fields.dart";
import "package:myttmi/features/player/api/player_api.dart";
import "package:myttmi/features/player/models/bracket_view_model.dart";
import "package:myttmi/features/player/models/player_category_view_model.dart";
import "package:myttmi/features/player/models/tournament_match_model.dart";
import "package:myttmi/features/tournament/models/tournament_model.dart";
import "package:myttmi/features/tournament/widget/bracket_tree_view.dart";
import "package:myttmi/features/tournament/widget/group_card.dart";
import "package:myttmi/routes/app_routes.dart";

// Pestañas del campeonato (Grupos · Ranking · Llaves), iguales a las de la
// web: arriba el selector de categoría y el buscador estándar.

String _gender(String g) => switch (g) { "female" => "Damas", "male" => "Varones", "mixed" => "Mixto", _ => g };

/// "Absoluto Serie A · Damas"
String tabCategoryLabel(TournamentCategory c) => "${c.categoryType} ${c.categoryRange} · ${_gender(c.gender)}".replaceAll("  ", " ");

bool categoryHasBracket(TournamentCategory c) => c.phase == "bracket" || c.phase == "finished";
bool categoryFinished(TournamentCategory c) => c.phase == "finished";

TextStyle get _title => AppTypography.sectionTitle;
TextStyle get _muted => TextStyle(fontFamily: AppTypography.body, fontSize: 14, color: AppColors.scorifyTextMuted);

Widget _note(String text) => Padding(padding: const EdgeInsets.only(top: 4), child: Text(text, style: _muted));

// ── Grupos ────────────────────────────────────────────────────────────────

class TournamentGroupsTab extends StatefulWidget {
  final Tournament tournament;
  final String? categoryId;
  final ValueChanged<String> onCategory;
  const TournamentGroupsTab({super.key, required this.tournament, required this.categoryId, required this.onCategory});

  @override
  State<TournamentGroupsTab> createState() => _TournamentGroupsTabState();
}

class _TournamentGroupsTabState extends State<TournamentGroupsTab> {
  static final _cache = <String, CategoryGroupsView>{};
  final _api = PlayerApi();
  String _search = "";
  Object? _error;
  late final Future<String?> _myUserId = SessionStorage().getUserId();

  TournamentCategory? get _cat {
    final cats = widget.tournament.categories;
    return cats.where((c) => c.idCategory == widget.categoryId).firstOrNull ?? cats.firstOrNull;
  }

  String _key(String c) => "${widget.tournament.idTournament}/$c";

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(covariant TournamentGroupsTab old) {
    super.didUpdateWidget(old);
    if (old.categoryId != widget.categoryId) _load();
  }

  Future<void> _load() async {
    final c = _cat;
    if (c == null || _cache.containsKey(_key(c.idCategory))) return;
    setState(() => _error = null);
    try {
      final v = await _api.getAllGroups(widget.tournament.idTournament, c.idCategory);
      _cache[_key(c.idCategory)] = v;
      if (mounted) setState(() {});
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final cat = _cat;
    final view = cat == null ? null : _cache[_key(cat.idCategory)];
    final q = foldSearch(_search);
    final groups = (view?.groups ?? []).where((g) => q.isEmpty || g.members.any((m) => matchesSearch(m.displayName, q))).toList();
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Text("Grupos", style: _title),
      const SizedBox(height: 14),
      AppSelectField<String>(
        title: "Categoría",
        options: [for (final c in widget.tournament.categories) (value: c.idCategory, label: tabCategoryLabel(c))],
        value: cat?.idCategory,
        onChanged: widget.onCategory,
      ),
      const SizedBox(height: 10),
      AppSearchField(onChanged: (v) => setState(() => _search = v)),
      const SizedBox(height: 20),
      if (cat == null)
        _note("Este campeonato todavía no tiene categorías.")
      else if (_error != null && view == null)
        ErrorStateView(message: "No pudimos cargar los grupos.", onRetry: _load)
      else if (view == null)
        const Padding(padding: EdgeInsets.only(top: 20), child: LoadingState())
      else if (view.groups.isEmpty)
        _note(categoryHasBracket(cat)
            ? "Esta categoría se juega directo en llave: mírala en Llaves."
            : "Los grupos de esta categoría aparecen cuando empiecen.")
      else ...[
        Text.rich(
          TextSpan(children: [
            const TextSpan(text: "Grupos "),
            TextSpan(text: "(${view.groups.length})", style: TextStyle(fontWeight: FontWeight.w400, color: AppColors.scorifyTextMuted)),
          ]),
          style: TextStyle(fontFamily: AppTypography.body, fontSize: 14, fontWeight: FontWeight.w700, color: AppColors.scorifyText),
        ),
        const SizedBox(height: 12),
        if (groups.isEmpty)
          _note("Nadie en los grupos coincide con \"${_search.trim()}\".")
        else
          FutureBuilder<String?>(
            future: _myUserId,
            builder: (context, snap) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              for (final g in groups)
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: GroupCard(
                    group: g,
                    myUserId: snap.data,
                    highlight: _search,
                    qualifiers: view.qualifiersPerGroup,
                    hasSilver: view.hasSilver,
                    outlined: true,
                  ),
                ),
            ]),
          ),
      ],
    ]);
  }
}

// ── Ranking ───────────────────────────────────────────────────────────────

/// Posiciones por categoría, compartidas entre Ranking y Campeones.
final categoryStandingsCache = <String, CategoryStandings>{};

class TournamentRankingTab extends StatefulWidget {
  final Tournament tournament;
  final String? categoryId;
  final ValueChanged<String> onCategory;
  const TournamentRankingTab({super.key, required this.tournament, required this.categoryId, required this.onCategory});

  @override
  State<TournamentRankingTab> createState() => _TournamentRankingTabState();
}

class _TournamentRankingTabState extends State<TournamentRankingTab> {
  final _api = PlayerApi();
  String _search = "";
  Object? _error;

  TournamentCategory? get _cat {
    final done = widget.tournament.categories.where(categoryFinished).toList();
    return done.where((c) => c.idCategory == widget.categoryId).firstOrNull ?? done.firstOrNull;
  }

  String _key(String c) => "${widget.tournament.idTournament}/$c";

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(covariant TournamentRankingTab old) {
    super.didUpdateWidget(old);
    if (old.categoryId != widget.categoryId) _load();
  }

  Future<void> _load() async {
    final c = _cat;
    if (c == null || categoryStandingsCache.containsKey(_key(c.idCategory))) return;
    setState(() => _error = null);
    try {
      final s = await _api.getCategoryStandings(widget.tournament.idTournament, c.idCategory);
      categoryStandingsCache[_key(c.idCategory)] = s;
      if (mounted) setState(() {});
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final cat = _cat;
    final data = cat == null ? null : categoryStandingsCache[_key(cat.idCategory)];
    final q = foldSearch(_search);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Text("Ranking", style: _title),
      const SizedBox(height: 14),
      AppSelectField<String>(
        title: "Categoría",
        options: [for (final c in widget.tournament.categories) (value: c.idCategory, label: tabCategoryLabel(c))],
        value: cat?.idCategory,
        onChanged: widget.onCategory,
        isDisabled: (id) => !widget.tournament.categories.any((c) => c.idCategory == id && categoryFinished(c)),
        disabledHint: "En juego",
        placeholder: "Ninguna categoría ha terminado",
      ),
      const SizedBox(height: 10),
      AppSearchField(onChanged: (v) => setState(() => _search = v)),
      const SizedBox(height: 12),
      if (cat == null)
        _note("El ranking aparece cuando termina una categoría.")
      else if (_error != null && data == null)
        ErrorStateView(message: "No pudimos cargar el ranking.", onRetry: _load)
      else if (data == null)
        const Padding(padding: EdgeInsets.only(top: 20), child: LoadingState())
      else if (data.standings.isEmpty)
        _note("Las posiciones aparecen cuando termina la categoría.")
      else
        StandingTiers(
          rows: data.standings.where((r) => q.isEmpty || matchesSearch(r.playerName, q)).toList(),
          source: data.source,
        ),
    ]);
  }
}

const _medals = {1: "assets/images/medal_gold.webp", 2: "assets/images/medal_silver.webp", 3: "assets/images/medal_bronze.webp"};

// En la llave el puesto dice la ronda en que perdió (3° = semifinal…); si la
// categoría fue solo de grupos, es el lugar en la tabla.
const _bracketRound = {
  1: "Campeón",
  2: "Final",
  3: "Semifinal",
  5: "Cuartos de final",
  9: "Octavos de final",
  17: "16avos de final",
  33: "32avos de final",
  65: "64avos de final",
};

void _openPlayer(BuildContext context, String id, String name) {
  if (id.isEmpty) return;
  Navigator.pushNamed(context, AppRoutes.playerProfile, arguments: {"userId": id, "playerName": name});
}

/// Ranking de la categoría agrupado por ronda alcanzada: un título por ronda
/// con sus puntos (una vez) y debajo los jugadores que llegaron ahí.
class StandingTiers extends StatelessWidget {
  final List<CategoryStandingRow> rows;
  final String source;
  const StandingTiers({super.key, required this.rows, required this.source});

  @override
  Widget build(BuildContext context) {
    final tiers = <(int, List<CategoryStandingRow>)>[];
    for (final r in rows) {
      if (tiers.isNotEmpty && tiers.last.$1 == r.position) {
        tiers.last.$2.add(r);
      } else {
        tiers.add((r.position, [r]));
      }
    }
    return EdgeToEdge(
      child: Container(
        decoration: BoxDecoration(border: Border(bottom: BorderSide(color: AppColors.scorifyHairline))),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          for (final (pos, players) in tiers) ...[
            Builder(builder: (context) {
              final pts = players.first.points;
              final same = players.every((p) => p.points == pts);
              final title = source == "bracket" && _bracketRound[pos] != null ? _bracketRound[pos]! : "$pos° lugar";
              return Container(
                decoration: BoxDecoration(border: Border(top: BorderSide(color: AppColors.scorifyHairline))),
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
                    child: Row(crossAxisAlignment: CrossAxisAlignment.baseline, textBaseline: TextBaseline.alphabetic, children: [
                      Expanded(child: _TierTitle(title)),
                      if (same) ...[
                        Text("$pts",
                            style: TextStyle(fontFamily: AppTypography.display, fontSize: 16, fontWeight: FontWeight.w800, color: AppColors.scorifyMint)),
                        const SizedBox(width: 4),
                        Text("pts", style: TextStyle(fontFamily: AppTypography.body, fontSize: 11, fontWeight: FontWeight.w600, color: AppColors.scorifyTextMuted)),
                      ],
                    ]),
                  ),
                  for (final p in players)
                    _PersonRow(
                      medal: _medals[pos],
                      name: p.playerName,
                      club: p.clubName,
                      trailing: same
                          ? null
                          : Text("${p.points} pts",
                              style: TextStyle(fontFamily: AppTypography.display, fontSize: 14, fontWeight: FontWeight.w800, color: AppColors.scorifyMint)),
                      onTap: () => _openPlayer(context, p.idUser, p.playerName),
                    ),
                ]),
              );
            }),
          ],
        ]),
      ),
    );
  }
}

class _TierTitle extends StatelessWidget {
  final String text;
  const _TierTitle(this.text);
  @override
  Widget build(BuildContext context) => Text(text.toUpperCase(),
      style: TextStyle(fontFamily: AppTypography.body, fontSize: 12, fontWeight: FontWeight.w700, letterSpacing: 0.6, color: AppColors.scorifyTextMuted));
}

class _PersonRow extends StatelessWidget {
  final String? medal;
  final String name;
  final String? club;
  final bool bold;
  final Widget? trailing;
  final VoidCallback onTap;
  const _PersonRow({this.medal, required this.name, this.club, this.bold = false, this.trailing, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 9),
        child: Row(children: [
          if (medal != null) ...[
            Image.asset(medal!, width: 32, height: 32, fit: BoxFit.contain),
            const SizedBox(width: 12),
          ],
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                      fontFamily: AppTypography.body, fontSize: 15, fontWeight: bold ? FontWeight.w700 : FontWeight.w600, color: AppColors.scorifyText)),
              if ((club ?? "").trim().isNotEmpty)
                Text(club!, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontFamily: AppTypography.body, fontSize: 12, color: AppColors.scorifyTextMuted)),
            ]),
          ),
          if (trailing != null) ...[const SizedBox(width: 8), trailing!],
        ]),
      ),
    );
  }
}

// ── Campeones ─────────────────────────────────────────────────────────────

/// Campeones de cada categoría como podio en lista: medalla, nombre y club.
class ChampionsList extends StatelessWidget {
  final List<(String label, CategoryStandings standings)> categories;
  const ChampionsList({super.key, required this.categories});

  @override
  Widget build(BuildContext context) {
    return EdgeToEdge(
      child: Container(
        decoration: BoxDecoration(border: Border(bottom: BorderSide(color: AppColors.scorifyHairline))),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          for (final (label, s) in categories)
            Container(
              decoration: BoxDecoration(border: Border(top: BorderSide(color: AppColors.scorifyHairline))),
              padding: const EdgeInsets.only(bottom: 4),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Padding(padding: const EdgeInsets.fromLTRB(16, 16, 16, 4), child: _TierTitle(label)),
                for (final p in s.standings.where((r) => r.position <= 3))
                  _PersonRow(
                    medal: _medals[p.position],
                    name: p.playerName,
                    club: p.clubName,
                    bold: p.position == 1,
                    trailing: p.position == 1
                        ? Text("Campeón",
                            style: TextStyle(fontFamily: AppTypography.body, fontSize: 12, fontWeight: FontWeight.w700, color: AppColors.scorifyPending))
                        : null,
                    onTap: () => _openPlayer(context, p.idUser, p.playerName),
                  ),
              ]),
            ),
        ]),
      ),
    );
  }
}

// ── Llaves ────────────────────────────────────────────────────────────────

class TournamentBracketsTab extends StatefulWidget {
  final Tournament tournament;
  final String? categoryId;
  final ValueChanged<String> onCategory;
  const TournamentBracketsTab({super.key, required this.tournament, required this.categoryId, required this.onCategory});

  @override
  State<TournamentBracketsTab> createState() => _TournamentBracketsTabState();
}

class _TournamentBracketsTabState extends State<TournamentBracketsTab> {
  static final _cache = <String, List<TournamentMatch>>{};
  final _api = PlayerApi();
  Object? _error;

  TournamentCategory? get _cat {
    final withBracket = widget.tournament.categories.where(categoryHasBracket).toList();
    return withBracket.where((c) => c.idCategory == widget.categoryId).firstOrNull ?? withBracket.firstOrNull;
  }

  String _key(String c) => "${widget.tournament.idTournament}/$c";

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(covariant TournamentBracketsTab old) {
    super.didUpdateWidget(old);
    if (old.categoryId != widget.categoryId) _load();
  }

  Future<void> _load() async {
    final c = _cat;
    if (c == null || _cache.containsKey(_key(c.idCategory))) return;
    setState(() => _error = null);
    try {
      final all = await _api.getAllTournamentMatches(widget.tournament.idTournament, categoryId: c.idCategory);
      _cache[_key(c.idCategory)] = all.where((m) => m.matchType == "bracket" && m.idCategory == c.idCategory).toList();
      if (mounted) setState(() {});
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final cat = _cat;
    final matches = cat == null ? null : _cache[_key(cat.idCategory)];
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Text("Llaves", style: _title),
      const SizedBox(height: 4),
      Text("Toca un nombre para seguir su camino; mantén presionado para ver al jugador.", style: _muted),
      const SizedBox(height: 14),
      AppSelectField<String>(
        title: "Categoría",
        options: [for (final c in widget.tournament.categories) (value: c.idCategory, label: tabCategoryLabel(c))],
        value: cat?.idCategory,
        onChanged: widget.onCategory,
        isDisabled: (id) => !widget.tournament.categories.any((c) => c.idCategory == id && categoryHasBracket(c)),
        disabledHint: "Sin llave",
        placeholder: "Ninguna llave generada aún",
      ),
      const SizedBox(height: 16),
      if (cat == null)
        _note("Todavía no se generó ninguna llave para este campeonato.")
      else if (_error != null && matches == null)
        ErrorStateView(message: "No pudimos cargar la llave.", onRetry: _load)
      else if (matches == null)
        const Padding(padding: EdgeInsets.only(top: 20), child: LoadingState())
      else if (matches.isEmpty)
        _note("Todavía no hay llave para esta categoría.")
      else
        BracketTreeView(key: ValueKey(cat.idCategory), matches: matches, rankingLevel: widget.tournament.rankingLevel),
    ]);
  }
}
