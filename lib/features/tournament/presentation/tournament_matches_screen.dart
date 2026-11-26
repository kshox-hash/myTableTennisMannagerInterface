import "package:myttmi/core/ui/effects.dart";
import "package:myttmi/core/helpers/search_text.dart";
import "package:myttmi/core/ui/motion.dart";
import "dart:async";
import "package:myttmi/core/ui/panel_style.dart";
import "package:myttmi/core/clubs/club_crests.dart";
import "package:myttmi/core/ui/stagger_in.dart";
import "package:myttmi/core/ui/player_actions.dart";
import "package:myttmi/core/ui/user_avatar.dart";
import "package:myttmi/features/tournament/api/tournament_api.dart";
import "package:myttmi/core/ui/category_filter.dart";
import "package:myttmi/core/ui/app_button.dart";
import "package:flutter/material.dart";
import "package:myttmi/core/favorites/favorite_button.dart";
import "package:myttmi/core/constants/app_colors.dart";
import "package:myttmi/core/constants/app_typography.dart";
import "package:myttmi/core/constants/match_status_labels.dart";
import "package:myttmi/core/storage/session_storage.dart";
import "package:myttmi/core/ui/app_toast.dart";
import "package:myttmi/core/ui/glass_card.dart";
import "package:myttmi/core/ui/list_states.dart";
import "package:myttmi/core/ui/prism_background.dart";
import "package:myttmi/core/ui/top_header.dart";
import "package:myttmi/features/player/api/player_api.dart";
import "package:myttmi/features/player/models/bracket_view_model.dart";
import "package:myttmi/features/player/models/tournament_match_model.dart";
import "package:myttmi/features/tournament/widget/bracket_tree_view.dart";
import "package:myttmi/features/tournament/widget/group_card.dart";
import "package:myttmi/routes/app_routes.dart";

// Como la web: ya no hay lista suelta de "Partidos"; los partidos se ven
// dentro de cada grupo y en la llave.
enum _ViewMode { groups, bracket }

TextStyle get _muted => TextStyle(
  fontFamily: AppTypography.body,
  fontSize: 12,
  fontWeight: FontWeight.w400,
  color: AppColors.scorifyTextMuted,
);

// "GR-3" → "Grupo 3"
String _groupLabel(String name) {
  final m = RegExp(r"^GR-?(\w+)$", caseSensitive: false).firstMatch(name.trim());
  return "Grupo ${m != null ? m.group(1) : name}";
}

void _openProfile(BuildContext context, String userId, String name) {
  if (userId.isEmpty) return;
  Navigator.pushNamed(
    context,
    AppRoutes.playerProfile,
    arguments: {"userId": userId, "playerName": name},
  );
}

class TournamentMatchesScreen extends StatefulWidget {
  final String tournamentId;
  final String tournamentName;

  /// "groups" o "bracket" para abrir directo en esa pestaña (ej. desde el
  /// link de "Resultados"); null usa la lista de partidos por defecto.
  final String? initialMode;

  /// Categoría con la que abre (p. ej. desde el resumen de una categoría);
  /// si no viene, la tuya o la primera.
  final String? initialCategoryId;

  const TournamentMatchesScreen({
    super.key,
    required this.tournamentId,
    required this.tournamentName,
    this.initialMode,
    this.initialCategoryId,
  });

  @override
  State<TournamentMatchesScreen> createState() => _TournamentMatchesScreenState();
}

class _TournamentMatchesScreenState extends State<TournamentMatchesScreen> {
  final _api = PlayerApi();
  Future<List<TournamentMatch>> _future = Future.value(const []);
  late _ViewMode _mode;
  /// Nivel del campeonato (elige la copa al final de la llave).
  String? _rankingLevel;
  // Llaves queda bloqueada hasta que exista algún partido de llave (mientras
  // se juegan los grupos no hay nada que mostrar ahí).
  bool _hasBracket = false;
  // Todos los partidos del torneo: con ellos la 🏆 de cada jugador arma su
  // recorrido sin pedir nada más (ver TournamentMatchesScope).
  List<TournamentMatch> _allMatches = const [];
  // Una categoría a la vez (arranca en la mía). null = todas.
  List<CategoryOption> _cats = const [];
  String? _cat;
  // La lista espera a saber la categoría inicial (si no, pedía todo y
  // enseguida volvía a pedir solo la mía).
  bool _catsLoaded = false;

  @override
  void initState() {
    super.initState();
    TournamentApi().getTournamentById(widget.tournamentId).then((t) {
      if (!mounted) return;
      final opts = categoryOptions(t.categories);
      setState(() {
        _rankingLevel = t.rankingLevel;
        _cats = opts;
        final wanted = widget.initialCategoryId;
        _cat = wanted != null && t.categories.any((c) => c.idCategory == wanted)
            ? wanted
            : CategoryFilterBar.initial(opts, t.categories.where((c) => c.isEnrolled).map((c) => c.idCategory));
        _catsLoaded = true;
      });
    }).catchError((_) {
      if (mounted) setState(() => _catsLoaded = true);
    });
    _mode = switch (widget.initialMode) {
      "groups" => _ViewMode.groups,
      "bracket" => _ViewMode.bracket,
      _ => _ViewMode.groups,
    };
    _liveTimer = Timer.periodic(const Duration(seconds: 4), (_) {
      if (mounted && _anyPlaying) _load();
    });
    // Una sola pedida de todos los partidos al abrir (antes eran dos: una
    // para los escudos/llave y otra para la vista).
    _future = _api.getAllTournamentMatches(widget.tournamentId);
    _future.then((all) {
      // Escudos de los clubes de cada categoría (grupos y llave).
      for (final c in {for (final m in all) m.idCategory}) {
        ClubCrests.load(widget.tournamentId, c);
      }
      if (!mounted) return;
      final has = all.any((m) => m.matchType == "bracket");
      setState(() {
        _hasBracket = has;
        _allMatches = all;
        _autoMode();
      });
      if (!has && _mode == _ViewMode.bracket) _setMode(_ViewMode.groups);
    }).catchError((_) {});
  }

  Timer? _liveTimer;

  bool get _anyPlaying => _allMatches.any((m) =>
      m.status != "played" && m.status != "walkover" && (m.tableNumber != null || m.setScores.isNotEmpty));

  @override
  void dispose() {
    _liveTimer?.cancel();
    super.dispose();
  }

  void _load() {
    // En modo Grupos/Llaves siempre se pide todo sin filtro de estado — esas
    // vistas necesitan ver las rondas futuras y las ya jugadas a la vez, si
    // no quedan incompletas.
    setState(() {
      _future = _api.getAllTournamentMatches(widget.tournamentId);
    });
    _future.then((all) {
      if (mounted) setState(() => _allMatches = all);
    }).catchError((_) {});
  }

  /// Categoría sin grupos pero con llave (la Plata, o una de llave directa):
  /// se abre en Llaves en vez de mostrar Grupos vacío.
  void _autoMode() {
    if (_cat == null) return;
    final ms = _allMatches.where((m) => m.idCategory == _cat);
    if (ms.isNotEmpty && !ms.any((m) => m.matchType == "group") && ms.any((m) => m.matchType == "bracket")) {
      _mode = _ViewMode.bracket;
    }
  }

  void _setMode(_ViewMode mode) {
    if (mode == _ViewMode.bracket && !_hasBracket) {
      showToast(context, "La llave se habilita cuando terminen los grupos.", error: true);
      return;
    }
    setState(() => _mode = mode);
    _load();
  }

  @override
  Widget build(BuildContext context) {
    return TournamentMatchesScope(
      matches: _allMatches,
      child: Scaffold(
      backgroundColor: AppColors.scorifyBg,
      body: PrismBackground(
        child: SafeArea(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: ScrollingHeaderPage(
              header: [
                const SizedBox(height: 16),
                // Como la web: "‹ Volver" en píldora y el título "Partidos".
                Row(children: [
                  TapFeedback(
                    onTap: () => Navigator.maybePop(context),
                    child: _HeaderButton(icon: Icons.arrow_back_rounded, label: "Volver"),
                  ),
                  const Spacer(),
                  // Jugadores inscritos (antes era un botón en cada fila de categoría).
                  TapFeedback(
                    onTap: () => Navigator.pushNamed(context, AppRoutes.tournamentPlayers, arguments: {
                      "tournamentId": widget.tournamentId,
                      "tournamentName": widget.tournamentName,
                    }),
                    child: _HeaderButton(icon: Icons.people_alt_rounded, label: "Jugadores", accent: true),
                  ),
                ]),
                const SizedBox(height: 14),
                Text("Grupos y llaves", style: AppTypography.h1.copyWith(fontSize: 24)),
                const SizedBox(height: 2),
                Text(widget.tournamentName, maxLines: 1, overflow: TextOverflow.ellipsis, style: AppTypography.bodyMuted.copyWith(fontSize: 13)),
                const SizedBox(height: 14),
                // Como la web: las pestañas aparecen solo cuando hay más de una
                // (Llaves recién cuando existe la llave; antes salía con candado).
                if (_hasBracket)
                  SlidingSegmented(
                    labels: const ["Grupos", "Llaves"],
                    selected: _mode == _ViewMode.bracket ? 1 : 0,
                    onTap: (i) => _setMode(i == 1 ? _ViewMode.bracket : _ViewMode.groups),
                  ),
                // Una sola línea de filtros: categoría a la izquierda y, en la
                // lista de partidos, el estado a la derecha (antes eran dos
                // filas de chips y se veía amontonado).
                if (_cats.length > 1) ...[
                  const SizedBox(height: 12),
                  CategoryFilterBar(
                    options: _cats,
                    selected: _cat,
                    onChanged: (id) => setState(() {
                      _cat = id;
                      _autoMode();
                    }),
                  ),
                ],
                const SizedBox(height: 14),
              ],
              // Se espera a saber la categoría: si no, Grupos pedía primero los
              // grupos de TODAS las categorías y después otra vez los de una.
              body: !_catsLoaded
                  ? const LoadingState()
                  : RefreshIndicator(
                    color: AppColors.scorifyMint,
                    onRefresh: () async {
                      _load();
                      await _future;
                    },
                    child: FutureBuilder<List<TournamentMatch>>(
                      future: _future,
                      builder: (context, snap) {
                        if (snap.connectionState == ConnectionState.waiting && !snap.hasData) {
                          return const LoadingState();
                        }
                        if (snap.hasError) {
                          return ListView(
                            children: staggerChildren([
                              ErrorStateView(
                                message: "No pudimos cargar los partidos.\n${snap.error}",
                                onRetry: _load,
                              ),
                            ]),
                          );
                        }

                        final all = snap.data ?? [];
                        final matches = _cat == null ? all : all.where((m) => m.idCategory == _cat).toList();

                        if (_mode == _ViewMode.bracket) {
                          return _BracketByCategory(matches: matches, rankingLevel: _rankingLevel);
                        }
                        return _GroupsByCategory(tournamentId: widget.tournamentId, matches: matches);
                      },
                    ),
                  ),
            ),
          ),
        ),
      ),
      ),
    );
  }
}

/// Partido "jugador vs jugador": tocar la tarjeta abre el partido y tocar
/// a un jugador abre su perfil.
class TournamentMatchCard extends StatelessWidget {
  final TournamentMatch match;
  const TournamentMatchCard({required this.match});

  /// "Absoluto Serie A · Grupo 1" / "· Semifinal".
  static String _context(TournamentMatch m) {
    final cat = "${m.categoryType} ${m.categoryRange}".replaceAll(RegExp(r"\s+"), " ").trim();
    String? stage;
    if (m.matchType == "group" && (m.groupName ?? "").isNotEmpty) {
      final g = RegExp(r"^GR-?(\w+)$", caseSensitive: false).firstMatch(m.groupName!.trim());
      stage = "Grupo ${g != null ? g.group(1) : m.groupName}";
    } else if (m.matchType == "bracket" && m.round != null && m.totalRounds != null) {
      stage = switch (m.totalRounds! - m.round!) {
        0 => "Final",
        1 => "Semifinal",
        2 => "Cuartos de final",
        3 => "Octavos de final",
        _ => "Ronda ${m.round}",
      };
    }
    return [if (cat.isNotEmpty) cat, if (stage != null) stage].join(" · ");
  }

  @override
  Widget build(BuildContext context) {
    final m = match;
    final played = m.status == "played" || m.status == "walkover";
    final live = !played && m.tableNumber != null;
    final (statusText, statusColor) = played
        ? (m.status == "walkover" ? "W.O." : "Finalizado", AppColors.scorifyTextMuted)
        : live
            ? ("En mesa ${m.tableNumber}", AppColors.scorifyLive)
            : (matchStatusText(m.status, m.resultReason), AppColors.scorifyTextMuted);
    final ctx = _context(m);
    final showScore = played || m.setScores.isNotEmpty;

    return GlassCard(
      onTap: () => Navigator.pushNamed(
        context,
        AppRoutes.matchDetail,
        arguments: {"matchType": m.matchType, "matchId": m.idMatch},
      ),
      padding: EdgeInsets.zero,
      child: Column(
        children: [
          // Encabezado en su propia franja (más clara y separada por una
          // línea) para que no se confunda con las filas de los jugadores.
          Container(
            padding: const EdgeInsets.fromLTRB(14, 9, 14, 9),
            decoration: BoxDecoration(
              color: AppColors.scorifySurface2,
              border: Border(bottom: BorderSide(color: AppColors.scorifyCardBorder)),
              borderRadius: const BorderRadius.vertical(top: Radius.circular(Panel.radius)),
            ),
            child: Row(
            children: [
              Expanded(
                child: Text(ctx.isEmpty ? "Partido ${m.matchNumber}" : ctx,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontFamily: AppTypography.body, fontSize: 12, fontWeight: FontWeight.w700, color: AppColors.scorifyTextMuted)),
              ),
              if (!played) ...[FavoriteButton(matchType: m.matchType, matchId: m.idMatch, size: 18), const SizedBox(width: 8)],
              Container(width: 7, height: 7, decoration: BoxDecoration(color: statusColor, shape: BoxShape.circle)),
              const SizedBox(width: 5),
              Text(statusText, style: TextStyle(fontFamily: AppTypography.body, fontSize: 12, fontWeight: FontWeight.w700, color: statusColor)),
            ],
          ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
            child: Column(children: [
          _ScoreRow(
            id: m.player1Id,
            name: m.player1Name,
            club: m.player1Club,
            sets: showScore ? m.setsPlayer1 : null,
            points: [for (final x in m.setScores) (x.$1, x.$2)],
            won: played && m.winnerId == m.player1Id,
            lost: played && m.winnerId != null && m.winnerId != m.player1Id,
          ),
          // Línea entre los dos jugadores.
          Padding(
            padding: const EdgeInsets.only(left: 44, top: 10, bottom: 10),
            child: Divider(height: 1, thickness: 1, color: AppColors.scorifyHairline),
          ),
          _ScoreRow(
            id: m.player2Id,
            name: m.player2Name,
            club: m.player2Club,
            sets: showScore ? m.setsPlayer2 : null,
            points: [for (final x in m.setScores) (x.$2, x.$1)],
            won: played && m.winnerId == m.player2Id,
            lost: played && m.winnerId != null && m.winnerId != m.player2Id,
          ),
            ]),
          ),
        ],
      ),
    );
  }
}

/// Fila de un jugador en la tarjeta de partido: avatar, nombre y club, los
/// puntos de cada set y los sets ganados en una caja (lima si ganó).
class _ScoreRow extends StatelessWidget {
  final String id;
  final String name;
  final String? club;
  final int? sets;
  final List<(int, int)> points; // (mío, rival) por set
  final bool won;
  final bool lost;
  const _ScoreRow({required this.id, required this.name, this.club, this.sets, required this.points, required this.won, required this.lost});

  @override
  Widget build(BuildContext context) {
    return Row(children: [
      Opacity(opacity: lost ? 0.6 : 1, child: UserAvatar(userId: id, size: 34, name: name)),
      const SizedBox(width: 10),
      Expanded(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontFamily: AppTypography.body,
                fontSize: 14,
                fontWeight: won ? FontWeight.w800 : FontWeight.w600,
                color: lost ? AppColors.scorifyTextMuted : AppColors.scorifyInk,
              )),
          if ((club ?? "").trim().isNotEmpty)
            Text(club!, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontFamily: AppTypography.body, fontSize: 11.5, color: AppColors.scorifyTextMuted)),
        ]),
      ),
      for (final p in points)
        SizedBox(
          width: 26,
          child: Text("${p.$1}",
              textAlign: TextAlign.center,
              style: TextStyle(
                fontFamily: AppTypography.display,
                fontSize: 14,
                fontWeight: p.$1 > p.$2 ? FontWeight.w800 : FontWeight.w500,
                color: p.$1 > p.$2 ? AppColors.scorifyInk : AppColors.scorifyTextFaint,
              )),
        ),
      if (sets != null) ...[
        const SizedBox(width: 8),
        Container(
          width: 34,
          height: 34,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: won ? AppColors.scorifyButterfly : AppColors.scorifySurface3,
            borderRadius: BorderRadius.circular(10),
          ),
          child: Text("$sets",
              style: TextStyle(
                fontFamily: AppTypography.display,
                fontSize: 16,
                fontWeight: FontWeight.w800,
                color: won ? AppColors.scorifyOnButterfly : AppColors.scorifyText,
              )),
        ),
      ],
    ]);
  }
}

class _Player extends StatelessWidget {
  final String id;
  final String name;
  final bool winner;
  const _Player({required this.id, required this.name, required this.winner});

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: () => _openProfile(context, id, name),
      borderRadius: BorderRadius.circular(Panel.radius),
      child: Padding(
        padding: const EdgeInsets.all(2),
        child: Column(
          children: [
            Container(
              padding: const EdgeInsets.all(2),
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: winner ? AppColors.scorifyButterfly : Colors.transparent,
              ),
              child: UserAvatar(userId: id, size: 40),
            ),
            const SizedBox(height: 8),
            Text(
              name,
              textAlign: TextAlign.center,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontFamily: AppTypography.body,
                fontSize: 13,
                height: 1.25,
                fontWeight: winner ? FontWeight.w600 : FontWeight.w600,
                color: AppColors.scorifyText,
              ),
            ),
            const SizedBox(height: 2),
            PlayerActions(playerId: id, playerName: name, showProfile: false),
          ],
        ),
      ),
    );
  }
}

/// Todos los grupos de todas las categorías del torneo (no solo "los
/// míos") — una card por grupo, con el propio resaltado si el jugador
/// logueado está en él.
class _GroupsByCategory extends StatefulWidget {
  final String tournamentId;
  final List<TournamentMatch> matches;
  const _GroupsByCategory({required this.tournamentId, required this.matches});

  @override
  State<_GroupsByCategory> createState() => _GroupsByCategoryState();
}

class _GroupsByCategoryState extends State<_GroupsByCategory> {
  /// Buscador: por jugador o por grupo ("3", "Grupo 3").
  String _q = "";

  final _api = PlayerApi();
  late Future<List<(String label, CategoryGroupsView view)>> _future;

  @override
  void initState() {
    super.initState();
    _future = _fetchAll();
  }

  @override
  void didUpdateWidget(covariant _GroupsByCategory oldWidget) {
    super.didUpdateWidget(oldWidget);
    // Solo se vuelven a pedir los grupos si de verdad cambió algo (un
    // resultado, un punto, una mesa). Antes la lista era "distinta" en cada
    // redibujo del padre y se pedían todos los grupos de nuevo cada vez.
    if (_sig(oldWidget.matches) != _sig(widget.matches)) {
      _future = _fetchAll();
    }
  }

  static String _sig(List<TournamentMatch> ms) => [
        for (final m in ms) "${m.idMatch}:${m.status}:${m.tableNumber}:${m.winnerId}:${m.setScores.join(",")}",
      ].join("|");

  /// Grupo elegido en la barra de grupos (null = todos).
  String? _only;

  // Una sola vez (antes se pedía en cada redibujo, p. ej. al escribir en el
  // buscador, y la lista parpadeaba sin "mi grupo").
  late final Future<String?> _myUserId = SessionStorage().getUserId();


  Future<List<(String label, CategoryGroupsView view)>> _fetchAll() async {
    final byCategory = <String, String>{}; // idCategory -> label
    for (final m in widget.matches) {
      byCategory.putIfAbsent(m.idCategory, () => m.categoryLabel);
    }
    final results = await Future.wait(
      byCategory.entries.map((e) async {
        final view = await _api.getAllGroups(widget.tournamentId, e.key);
        return (label: e.value, view: view);
      }),
    );
    return [for (final r in results) (r.label, r.view)];
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<List<(String label, CategoryGroupsView view)>>(
      future: _future,
      builder: (context, snap) {
        if (snap.connectionState == ConnectionState.waiting && !snap.hasData) {
          return const LoadingState();
        }
        if (snap.hasError) {
          return ListView(
            children: [
              ErrorStateView(
                message: "No pudimos cargar los grupos.\n${snap.error}",
                onRetry: () => setState(() {
                  _future = _fetchAll();
                }),
              ),
            ],
          );
        }

        final categories = (snap.data ?? []).where((c) => c.$2.groups.isNotEmpty).toList();
        if (categories.isEmpty) {
          // Solo llave (p. ej. la Plata): decirlo claro en vez de "no hay grupos".
          final onlyBracket = widget.matches.isNotEmpty && widget.matches.every((m) => m.matchType == "bracket");
          return ListView(
            children: [
              Padding(
                padding: const EdgeInsets.only(top: 30),
                child: EmptyState(
                  icon: onlyBracket ? Icons.account_tree_rounded : Icons.groups_rounded,
                  message: onlyBracket
                      ? "Esta categoría no tiene grupos: se juega solo en llave. Mírala en la pestaña Llaves."
                      : "Todavía no hay grupos generados.",
                ),
              ),
            ],
          );
        }

        return FutureBuilder<String?>(
          future: _myUserId,
          builder: (context, userSnap) {
            final myUserId = userSnap.data;
            // Sin importar mayúsculas, tildes ni el orden de las palabras.
            final q = foldSearch(_q).replaceFirst(RegExp(r"^grupos*"), "");
            bool hit(GroupFullView g) =>
                q.isEmpty ||
                foldSearch(g.groupName).replaceFirst(RegExp(r"^gr-?"), "") == q ||
                g.members.any((m) => matchesSearch(m.displayName, q));
            // Mi grupo primero; después el resto en su orden.
            List<GroupFullView> ordered(List<GroupFullView> gs) {
              final mine = gs.where((g) => myUserId != null && g.members.any((m) => m.idUser == myUserId));
              return [...mine, ...gs.where((g) => !mine.contains(g))].where(hit).toList();
            }
            // Se calcula una sola vez por dibujo (antes se reordenaba cada
            // categoría unas 6 veces).
            final byCat = [for (final c in categories) (c, ordered(c.$2.groups))];
            final anyHit = byCat.any((c) => c.$2.isNotEmpty);
            final totalGroups = byCat.fold<int>(0, (n, c) => n + c.$2.length);
            final multiCat = byCat.where((c) => c.$2.isNotEmpty).length > 1;
            // Lista perezosa: solo se dibujan los grupos que están en pantalla
            // (con 33 grupos antes se armaban todas las tablas y partidos de
            // una). La barra de grupos ahora muestra solo el elegido.
            final items = <Widget Function()>[];
            for (final (cat, gs) in byCat) {
              final shown = _only == null ? gs : gs.where((g) => g.idGroup == _only).toList();
              if (shown.isEmpty) continue;
              if (multiCat) items.add(() => _CategoryTitle(cat.$1));
              for (final g in shown) {
                final card = GroupCard(
                  group: g,
                  myUserId: myUserId,
                  isMyGroup: myUserId != null && g.members.any((m) => m.idUser == myUserId),
                  qualifiers: cat.$2.qualifiersPerGroup,
                  hasSilver: cat.$2.hasSilver,
                );
                items.add(() => Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      // Al saltar a un grupo desde los chips, la tarjeta destella.
                      child: _only == g.idGroup ? FlashOnMount(key: ValueKey("flash-${g.idGroup}"), child: card) : card,
                    ));
              }
            }
            void jumpTo(GroupFullView g) => setState(() => _only = _only == g.idGroup ? null : g.idGroup);
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // Buscador: ir directo a una persona o a un grupo.
                TextField(
                  onChanged: (v) => setState(() => _q = v),
                  style: TextStyle(fontFamily: AppTypography.body, fontSize: 15, fontWeight: FontWeight.w600, color: AppColors.scorifyText),
                  decoration: InputDecoration(
                    hintText: "Nombre del jugador o N° de grupo",
                    hintStyle: TextStyle(fontFamily: AppTypography.body, fontSize: 14.5, fontWeight: FontWeight.w500, color: AppColors.scorifyTextMuted),
                    prefixIcon: Icon(Icons.search_rounded, color: AppColors.scorifyMint, size: 21),
                    filled: true,
                    fillColor: AppColors.scorifyInput,
                    isDense: true,
                    contentPadding: const EdgeInsets.symmetric(vertical: 14),
                    enabledBorder: OutlineInputBorder(borderSide: BorderSide(color: AppColors.scorifyCardBorder), borderRadius: BorderRadius.circular(Panel.buttonRadius)),
                    focusedBorder: OutlineInputBorder(borderSide: BorderSide(color: AppColors.scorifyMint, width: 1.5), borderRadius: BorderRadius.circular(Panel.buttonRadius)),
                  ),
                ),
                // Barra de grupos (fija arriba): con muchos grupos, saltar a uno de un toque.
                if (totalGroups > 3) ...[
                  const SizedBox(height: 10),
                  SizedBox(
                    height: 36,
                    child: ListView(
                      scrollDirection: Axis.horizontal,
                      children: [
                        if (_only != null)
                          Padding(
                            padding: const EdgeInsets.only(right: 6),
                            child: _GroupChip(label: "Todos", mine: false, selected: false, onTap: () => setState(() => _only = null)),
                          ),
                        for (final (cat, gs) in byCat)
                          if (gs.isNotEmpty) ...[
                            if (multiCat)
                              Padding(
                                padding: const EdgeInsets.only(right: 8),
                                child: Center(
                                  child: Text(cat.$1,
                                      style: TextStyle(fontFamily: AppTypography.body, fontSize: 12, fontWeight: FontWeight.w700, color: AppColors.scorifyTextMuted)),
                                ),
                              ),
                            for (final g in gs)
                              Padding(
                                padding: const EdgeInsets.only(right: 6),
                                child: _GroupChip(
                                  label: groupLabel(g.groupName),
                                  mine: myUserId != null && g.members.any((m) => m.idUser == myUserId),
                                  selected: _only == g.idGroup,
                                  onTap: () => jumpTo(g),
                                ),
                              ),
                            const SizedBox(width: 10),
                          ],
                      ],
                    ),
                  ),
                ],
                const SizedBox(height: 12),
                Expanded(
                  child: !anyHit
                      ? ListView(children: [
                          Padding(
                            padding: const EdgeInsets.only(top: 30),
                            child: Center(child: Text("Ningún jugador ni grupo coincide con \"${_q.trim()}\".", style: AppTypography.bodyMuted)),
                          ),
                        ])
                      : ListView.builder(
                          padding: const EdgeInsets.only(bottom: 24),
                          itemCount: items.length,
                          itemBuilder: (_, i) => items[i](),
                        ),
                ),
              ],
            );
          },
        );
      },
    );
  }
}

/// Botón de la cabecera ("Volver", "Jugadores"): fondo más claro que la
/// página, borde y ícono, para que se vea como botón (antes se perdía).
class _HeaderButton extends StatelessWidget {
  final IconData icon;
  final String label;
  final bool accent;
  const _HeaderButton({required this.icon, required this.label, this.accent = false});

  @override
  Widget build(BuildContext context) => Container(
        height: 42,
        padding: const EdgeInsets.symmetric(horizontal: 16),
        decoration: BoxDecoration(
          color: AppColors.scorifySurface3,
          border: Border.all(color: accent ? AppColors.scorifyMint.withValues(alpha: 0.6) : AppColors.scorifyCardBorderStrong),
          borderRadius: BorderRadius.circular(99),
        ),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Icon(icon, size: 18, color: accent ? AppColors.scorifyMint : AppColors.scorifyInk),
          const SizedBox(width: 7),
          Text(label, style: TextStyle(fontFamily: AppTypography.body, fontSize: 14.5, fontWeight: FontWeight.w700, color: AppColors.scorifyInk)),
        ]),
      );
}

/// Un grupo en la barra de grupos: toca y salta a él. El tuyo con ★.
class _GroupChip extends StatelessWidget {
  final String label;
  final bool mine;
  final bool selected;
  final VoidCallback onTap;
  const _GroupChip({required this.label, required this.mine, required this.onTap, this.selected = false});

  @override
  Widget build(BuildContext context) {
    // Tu grupo SIEMPRE en lima sólido (se ve de lejos); el elegido en celeste.
    // Si tu grupo además está elegido: lima con anillo blanco.
    final bg = mine ? AppColors.scorifyButterfly : (selected ? AppColors.scorifyMint : AppColors.scorifyCardFill);
    final fg = mine ? AppColors.scorifyOnButterfly : (selected ? AppColors.scorifyOnMint : AppColors.scorifyText);
    return Material(
      color: bg,
      shape: StadiumBorder(
          side: BorderSide(
              color: mine && selected ? AppColors.scorifyInk : (selected || mine ? bg : AppColors.scorifyHairline),
              width: mine && selected ? 2 : 1)),
      child: InkWell(
        onTap: onTap,
        customBorder: const StadiumBorder(),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14),
          child: Center(
            child: Text(
              mine ? "★ $label · Tú" : label,
              style: TextStyle(fontFamily: AppTypography.body, fontSize: 13, fontWeight: FontWeight.w700, color: fg),
            ),
          ),
        ),
      ),
    );
  }
}

/// Agrupa los partidos de llave por categoría — la mayoría de los torneos
/// tienen una sola, pero si hay más de una se muestran todas apiladas, cada
/// una con su propio cuadro.
class _BracketByCategory extends StatelessWidget {
  final List<TournamentMatch> matches;
  final String? rankingLevel;
  const _BracketByCategory({required this.matches, this.rankingLevel});

  @override
  Widget build(BuildContext context) {
    final bracketMatches = matches.where((m) => m.matchType == "bracket").toList();
    if (bracketMatches.isEmpty) {
      return ListView(
        children: const [
          Padding(
            padding: EdgeInsets.only(top: 30),
            child: EmptyState(icon: Icons.account_tree_rounded, message: "Todavía no hay llave generada."),
          ),
        ],
      );
    }

    final byCategory = <String, List<TournamentMatch>>{};
    for (final m in bracketMatches) {
      byCategory.putIfAbsent(m.idCategory, () => []).add(m);
    }

    return ListView(
      padding: const EdgeInsets.only(bottom: 24),
      children: [
        for (final entry in byCategory.entries) ...[
          _CategoryTitle(entry.value.first.categoryLabel),
          BracketTreeView(matches: entry.value, rankingLevel: rankingLevel),
          const SizedBox(height: 20),
        ],
      ],
    );
  }
}

class _CategoryTitle extends StatelessWidget {
  final String text;
  const _CategoryTitle(this.text);

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 10),
        // Mismo título de sección que el resto de la app.
        child: Text(
          text.toUpperCase(),
          style: TextStyle(fontFamily: AppTypography.body, fontSize: 11, fontWeight: FontWeight.w800, letterSpacing: 1.3, color: AppColors.scorifySection),
        ),
      );
}

/// Selector de pestañas de ancho parejo (mismo estilo que los filtros de
/// Campeonatos). Una pestaña bloqueada se ve apagada y con candado.
class _Segmented extends StatelessWidget {
  final List<({String label, bool selected, bool locked, VoidCallback onTap})> items;
  const _Segmented({required this.items});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(color: AppColors.scorifyCardFill, borderRadius: BorderRadius.circular(99)),
      child: Row(
        children: [
          for (final it in items)
            Expanded(
              child: DecoratedBox(decoration: selectedPillDecoration(it.selected), child: Material(
                color: Colors.transparent,
                shape: const RoundedRectangleBorder(borderRadius: BorderRadius.all(Radius.circular(Panel.buttonRadius))),
                child: InkWell(
                  onTap: () {
                    it.onTap();
                  },
                  customBorder: const RoundedRectangleBorder(borderRadius: BorderRadius.all(Radius.circular(Panel.buttonRadius))),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 10),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        if (it.locked) ...[
                          Icon(Icons.lock_rounded, size: 14, color: AppColors.scorifyTextFaint),
                          const SizedBox(width: 4),
                        ],
                        Text(
                          it.label,
                          style: TextStyle(
                            fontFamily: AppTypography.body,
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                            color: it.selected
                                ? AppColors.scorifyText
                                : it.locked
                                    ? AppColors.scorifyTextFaint
                                    : AppColors.scorifyText,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              )),
            ),
        ],
      ),
    );
  }
}


/// Lista "Partidos" con scroll infinito: pide de a 20 y trae los siguientes
/// al acercarse al final, y solo dibuja las tarjetas visibles
/// (ListView.builder). Antes se pedían hasta 100 de una y se dibujaban todos.
class _PagedMatchList extends StatefulWidget {
  final String tournamentId;
  final String? status;
  final String? categoryId;
  final String? stage;
  const _PagedMatchList({super.key, required this.tournamentId, this.status, this.categoryId, this.stage});

  @override
  State<_PagedMatchList> createState() => _PagedMatchListState();
}

class _PagedMatchListState extends State<_PagedMatchList> {
  static const _pageSize = 20;
  final _api = PlayerApi();
  final List<TournamentMatch> _items = [];
  int _total = 0;
  bool _loading = false;
  bool _firstLoad = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _loadMore();
  }

  // Sin ScrollController propio: la lista usa el del NestedScrollView de la
  // página (el encabezado sube con ella), así que el "cerca del final" se
  // detecta con la notificación de scroll.
  bool _onScroll(ScrollNotification n) {
    if (n.depth == 0 && n.metrics.axis == Axis.vertical && n.metrics.pixels >= n.metrics.maxScrollExtent - 400) _loadMore();
    return false;
  }

  bool get _hasMore => _firstLoad || _items.length < _total;

  Future<void> _loadMore() async {
    if (_loading || !_hasMore) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final page = await _api.getTournamentMatchesPage(
        widget.tournamentId,
        status: widget.status,
        categoryId: widget.categoryId,
        stage: widget.stage,
        limit: _pageSize,
        offset: _items.length,
      );
      if (!mounted) return;
      setState(() {
        _items.addAll(page.items);
        _total = page.total;
        _firstLoad = false;
      });
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _refresh() async {
    setState(() {
      _items.clear();
      _total = 0;
      _firstLoad = true;
    });
    await _loadMore();
  }

  static String _sectionKey(TournamentMatch m) {
    final stage = m.groupName != null
        ? _groupLabel(m.groupName!)
        : m.round != null
            ? "Llave · ${matchRoundLabel(m.round!, m.totalRounds)}"
            : "Llave";
    return "${m.categoryLabel}|$stage";
  }

  @override
  Widget build(BuildContext context) {
    if (_firstLoad && _loading) return const LoadingState();
    if (_items.isEmpty && _error != null) {
      return ListView(children: [ErrorStateView(message: "No pudimos cargar los partidos.\n$_error", onRetry: _refresh)]);
    }
    if (_items.isEmpty) {
      return ListView(
        children: const [
          Padding(
            padding: EdgeInsets.only(top: 30),
            child: EmptyState(icon: Icons.sports_tennis_rounded, message: "No hay partidos con ese filtro."),
          ),
        ],
      );
    }

    // Lista plana de títulos de sección + tarjetas (un título cuando cambia
    // el grupo/ronda respecto del partido anterior; el servidor ya los manda
    // ordenados así).
    final rows = <Object>[];
    String? last;
    for (final m in _items) {
      final key = _sectionKey(m);
      if (key != last) {
        rows.add(key);
        last = key;
      }
      rows.add(m);
    }

    return RefreshIndicator(
      color: AppColors.scorifyMint,
      onRefresh: _refresh,
      child: NotificationListener<ScrollNotification>(
        onNotification: _onScroll,
        child: ListView.builder(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.only(bottom: 24),
        itemCount: rows.length + 1,
        itemBuilder: (context, i) {
          if (i == rows.length) {
            if (_loading) {
              return Padding(
                padding: EdgeInsets.symmetric(vertical: 16),
                child: Center(child: SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2.4, color: AppColors.scorifyMint))),
              );
            }
            if (_error != null) {
              return TextButton(onPressed: _loadMore, child: const Text("No se pudieron cargar más. Reintentar"));
            }
            return Padding(
              padding: const EdgeInsets.symmetric(vertical: 14),
              child: Center(
                child: Text(
                  _hasMore ? "" : "${_items.length} de $_total partidos",
                  style: _muted,
                ),
              ),
            );
          }
          final row = rows[i];
          if (row is String) {
            final parts = row.split("|");
            return Padding(
              padding: const EdgeInsets.only(top: 6, bottom: 10),
              child: Row(
                children: [
                  Container(width: 4, height: 18, decoration: BoxDecoration(color: AppColors.scorifyMint, borderRadius: BorderRadius.circular(Panel.radius))),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(parts.last,
                        style: TextStyle(fontFamily: AppTypography.body, fontSize: 16, fontWeight: FontWeight.w600, color: AppColors.scorifyText)),
                  ),
                  Text(parts.first, style: _muted),
                ],
              ),
            );
          }
          return Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: TournamentMatchCard(match: row as TournamentMatch),
          );
        },
        ),
      ),
    );
  }
}
