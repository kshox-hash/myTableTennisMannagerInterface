import "package:myttmi/core/ui/flat_tabs.dart";
import "package:myttmi/core/helpers/search_text.dart";
import "package:myttmi/features/home/widget/ef_nav_bar.dart";
import "package:myttmi/core/ui/edge_to_edge.dart";
import "dart:async";
import "package:myttmi/core/ui/panel_style.dart";
import "package:myttmi/core/clubs/club_crests.dart";
import "package:myttmi/core/ui/stagger_in.dart";
import "package:myttmi/core/ui/player_actions.dart";
import "package:myttmi/core/ui/user_avatar.dart";
import "package:myttmi/features/tournament/api/tournament_api.dart";
import "package:myttmi/core/ui/category_filter.dart";
import "package:myttmi/core/ui/app_button.dart";
import "package:flutter/foundation.dart";
import "package:flutter/material.dart";
import "package:myttmi/core/api/api_http.dart";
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
import "package:myttmi/features/tournament/widget/pro_match_card.dart";
import "package:myttmi/core/constants/app_config.dart";
import "package:share_plus/share_plus.dart";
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

/// Lo que muestra la barra de grupos de arriba (la publica la lista de grupos).
class _GroupBarData {
  final Object owner;
  final List<String> labels;
  final int selected;
  final ValueChanged<int> onTap;
  const _GroupBarData(this.owner, this.labels, this.selected, this.onTap);
}

class _TournamentMatchesScreenState extends State<TournamentMatchesScreen> {
  final _api = PlayerApi();
  /// Barra de grupos pegada debajo de la barra de arriba desde el principio
  /// (como la web): la lista de grupos dice qué grupos hay y cuál se ve.
  final _groupBar = ValueNotifier<_GroupBarData?>(null);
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
  // Todos / Programados / Finalizados y el buscador, como la web.
  int _status = 0;
  String _q = "";

  /// Debajo de "Partidos", en chico: la categoría elegida o el campeonato.
  String get _subtitle => _cats.where((c) => c.id == _cat).map((c) => c.label).firstOrNull ?? widget.tournamentName;

  Future<void> _share() => SharePlus.instance.share(ShareParams(
        text: "${AppConfig.webBaseUrl}/torneos/${widget.tournamentId}?tab=partidos${_cat == null ? "" : "&category=$_cat"}",
        subject: "Partidos · ${widget.tournamentName}",
      ));

  @override
  void initState() {
    super.initState();
    InstantLoad.run(() => TournamentApi().getTournamentById(widget.tournamentId), (_) {}).then((t) {
      if (!mounted) return;
      // Los grupos se piden ya, en paralelo con los partidos (antes esperaban
      // a que llegaran todos los partidos: un viaje más a Render).
      for (final c in t.categories) {
        InstantLoad.background(() => _api.getAllGroups(widget.tournamentId, c.idCategory)).ignore();
      }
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
      if (mounted && _anyPlaying) _refreshQuietly();
    });
    // Una sola pedida de todos los partidos al abrir (antes eran dos: una
    // para los escudos/llave y otra para la vista).
    // Al instante con lo último visto de este torneo; después, lo del servidor.
    _future = InstantLoad.run(() => _api.getAllTournamentMatches(widget.tournamentId), (all) {
      if (mounted) {
        setState(() {
          _future = Future.value(all);
          _allMatches = all;
        });
      }
    });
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
    _groupBar.dispose();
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

  /// Actualización en vivo (cada 4 s): se pide en silencio y solo se
  /// redibuja si el servidor mandó algo nuevo (si todo vino "no cambió",
  /// la pantalla queda igual: antes se rearmaba entera en cada vuelta).
  bool _refreshing = false;
  Future<void> _refreshQuietly() async {
    if (_refreshing) return;
    _refreshing = true;
    try {
      final mark = ApiFreshness.mark;
      final all = await _api.getAllTournamentMatches(widget.tournamentId);
      if (!mounted || !ApiFreshness.changedSince(mark)) return;
      setState(() {
        _future = Future.value(all);
        _allMatches = all;
      });
    } catch (_) {
    } finally {
      _refreshing = false;
    }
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

  List<Widget> _tabs() {
    final ms = _allMatches.where((m) => _cat == null || m.idCategory == _cat);
    final groups = {for (final m in ms) if (m.matchType == "group") "${m.idCategory}|${m.groupName}"}.length;
    final rounds = {for (final m in ms) if (m.matchType == "bracket") "${m.idCategory}|${m.round}"}.length;
    if (groups == 0 || rounds == 0) return const [];
    return [
      const SizedBox(height: 8),
      FlatTabs(
        labels: const ["Grupos", "Llaves"],
        counts: [groups, rounds],
        selected: _mode == _ViewMode.bracket ? 1 : 0,
        onTap: (i) => _setMode(i == 1 ? _ViewMode.bracket : _ViewMode.groups),
      ),
    ];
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
          bottom: false,
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          ValueListenableBuilder<_GroupBarData?>(
            valueListenable: _groupBar,
            builder: (context, bar, _) => bar == null || _mode == _ViewMode.bracket
                ? const SizedBox.shrink()
                : FlatTabs(
                    labels: bar.labels,
                    selected: bar.selected,
                    scrollable: true,
                    height: 44,
                    background: AppColors.scorifyInput,
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    onTap: bar.onTap,
                  ),
          ),
          Expanded(
            child: ScrollingHeaderPage(
              sidePadding: 16,
              header: [
                const SizedBox(height: 8),
                // Menos amontonado: volver, título e íconos en UNA línea (antes
                // eran botones grandes arriba y el título abajo).
                Row(children: [
                  IconButton(
                    tooltip: "Volver",
                    onPressed: () => Navigator.maybePop(context),
                    icon: Icon(Icons.arrow_back_rounded, color: AppColors.scorifyText),
                  ),
                  const SizedBox(width: 2),
                  Expanded(
                    // "Partidos" y abajo la categoría en chico (antes todo en
                    // una línea que se partía en dos).
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                      Text("Partidos", style: AppTypography.h1.copyWith(fontSize: 20, height: 1.2)),
                      if (_subtitle.trim().isNotEmpty)
                        Text(_subtitle,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(fontFamily: AppTypography.body, fontSize: 12, fontWeight: FontWeight.w600, color: AppColors.scorifyTextMuted)),
                    ]),
                  ),
                  IconButton(
                    tooltip: "Compartir",
                    onPressed: _share,
                    icon: Icon(Icons.share_outlined, color: AppColors.scorifyTextMuted, size: 22),
                  ),
                  // Jugadores inscritos.
                  IconButton(
                    tooltip: "Inscritos",
                    onPressed: () => Navigator.pushNamed(context, AppRoutes.tournamentPlayers, arguments: {
                      "tournamentId": widget.tournamentId,
                      "tournamentName": widget.tournamentName,
                    }),
                    icon: Icon(Icons.people_alt_rounded, color: AppColors.scorifyMint, size: 22),
                  ),
                ]),
                const SizedBox(height: 10),
                // Buscador y, al lado, qué partidos mostrar (antes una fila aparte).
                Row(children: [
                  Expanded(
                    child: TextField(
                      onChanged: (v) => setState(() => _q = v),
                      style: TextStyle(fontFamily: AppTypography.body, fontSize: 14, color: AppColors.scorifyText),
                      decoration: InputDecoration(
                        hintText: "Buscar jugador...",
                        hintStyle: TextStyle(fontFamily: AppTypography.body, fontSize: 14, color: AppColors.scorifyTextMuted),
                        prefixIcon: Icon(Icons.search_rounded, color: AppColors.scorifyTextMuted, size: 20),
                        filled: true,
                        fillColor: AppColors.scorifySurface2,
                        isDense: true,
                        contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                        enabledBorder: OutlineInputBorder(borderSide: BorderSide.none, borderRadius: BorderRadius.circular(6)),
                        focusedBorder: OutlineInputBorder(borderSide: BorderSide(color: AppColors.scorifyMint, width: 2), borderRadius: BorderRadius.circular(6)),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  // Mismo fondo y alto que el buscador: se ven como un par.
                  _StatusButton(
                    label: const ["Todos", "Programados", "Finalizados"][_status],
                    onTap: () async {
                      final picked = await showOptionsSheet<int>(
                        context,
                        title: "Mostrar partidos",
                        options: [for (final (i, l) in const ["Todos", "Programados", "Finalizados"].indexed) (value: i, label: l)],
                        selected: _status,
                      );
                      if (picked != null) setState(() => _status = picked.value);
                    },
                  ),
                ]),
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
                ..._tabs(),
                const SizedBox(height: 10),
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
                        return _GroupsByCategory(tournamentId: widget.tournamentId, matches: matches, status: _status, search: _q, bar: _groupBar);
                      },
                    ),
                  ),
            ),
          ),
          ]),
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
  /// 0 todos · 1 programados · 2 finalizados.
  final int status;
  final String search;
  final ValueNotifier<_GroupBarData?> bar;
  const _GroupsByCategory({required this.tournamentId, required this.matches, required this.status, required this.search, required this.bar});

  @override
  State<_GroupsByCategory> createState() => _GroupsByCategoryState();
}

class _GroupsByCategoryState extends State<_GroupsByCategory> {
  final _api = PlayerApi();
  late Future<List<(String label, CategoryGroupsView view)>> _future;

  @override
  void initState() {
    super.initState();
    _future = InstantLoad.run(_fetchAll, (d) {
      if (mounted) setState(() => _future = Future.value(d));
    });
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
            final q = foldSearch(widget.search);
            // En su orden, como la web.
            final byCat = [
              for (final c in categories)
                (c, c.$2.groups.where((g) => q.isEmpty || g.members.any((m) => matchesSearch(m.displayName, q))).toList()),
            ];
            final multiCat = byCat.where((c) => c.$2.isNotEmpty).length > 1;
            // Lista perezosa: solo se dibujan los grupos que están en pantalla.
            final items = <Widget Function()>[];
            // Atajos de la barra de grupos: (nombre, posición en la lista).
            final jumps = <(String, int)>[];
            if (widget.status == 0) {
              for (final (cat, gs) in byCat) {
                if (gs.isEmpty) continue;
                if (multiCat) items.add(() => _CategoryTitle(cat.$1));
                for (final g in gs) {
                  jumps.add((multiCat ? "${cat.$1} · ${_groupLabel(g.groupName)}" : _groupLabel(g.groupName), items.length));
                  items.add(() => Padding(
                        padding: const EdgeInsets.only(bottom: 12),
                        child: GroupCard(
                          group: g,
                          myUserId: myUserId,
                          highlight: widget.search,
                          qualifiers: cat.$2.qualifiersPerGroup,
                          hasSilver: cat.$2.hasSilver,
                        ),
                      ));
                }
              }
            } else {
              // Con filtro se listan solo esos partidos, grupo por grupo.
              for (final (cat, _) in byCat) {
                final ms = widget.matches.where((m) {
                  final done = m.status == "played" || m.status == "walkover";
                  return m.matchType == "group" &&
                      m.categoryLabel == cat.$1 &&
                      (widget.status == 2 ? done : m.status == "scheduled") &&
                      (q.isEmpty || matchesSearch(m.player1Name, q) || matchesSearch(m.player2Name, q));
                }).toList();
                if (ms.isEmpty) continue;
                if (categories.length > 1) items.add(() => _CategoryTitle(cat.$1));
                for (final g in cat.$2.groups) {
                  final own = ms.where((m) => m.groupName == g.groupName).toList()..sort((a, b) => a.matchNumber.compareTo(b.matchNumber));
                  if (own.isEmpty) continue;
                  items.add(() => Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: Text(_groupLabel(g.groupName),
                            style: TextStyle(fontFamily: AppTypography.display, fontSize: 14, fontWeight: FontWeight.w700, color: AppColors.scorifyText)),
                      ));
                  for (final m in own) {
                    items.add(() => Padding(padding: const EdgeInsets.only(bottom: 16), child: _filteredCard(context, m)));
                  }
                }
              }
            }
            return items.isEmpty
                ? ListView(children: const [
                    Padding(
                      padding: EdgeInsets.only(top: 30),
                      child: EmptyState(icon: Icons.checklist_rounded, message: "No hay partidos que coincidan con el filtro."),
                    ),
                  ])
                // Con varios grupos: barra fija arriba para saltar entre ellos.
                : jumps.length > 1
                    ? _GroupJumpList(items: items, jumps: jumps, bar: widget.bar)
                // Sin recorte a los lados: los grupos van de borde a borde.
                : BleedClip(child: ListView.builder(
                    clipBehavior: Clip.none,
                    padding: EdgeInsets.only(bottom: EFBottomNav.scrollBottom(context)),
                    itemCount: items.length,
                    itemBuilder: (_, i) => items[i](),
                  ));
          },
        );
      },
    );
  }

  Widget _filteredCard(BuildContext context, TournamentMatch m) {
    final done = m.status == "played" || m.status == "walkover";
    final live = !done && m.setScores.isNotEmpty;
    final closed = m.setScores.where((x) => (x.$1 >= 11 || x.$2 >= 11) && (x.$1 - x.$2).abs() >= 2).toList();
    final w1 = closed.where((x) => x.$1 > x.$2).length;
    final open = m.player1Id.isNotEmpty && m.player2Id.isNotEmpty;
    return ProMatchCard(
      p1: ProPlayer(id: m.player1Id, name: m.player1Name, club: m.player1Club),
      p2: ProPlayer(id: m.player2Id, name: m.player2Name, club: m.player2Club),
      winnerId: m.winnerId,
      sets1: live ? w1 : m.setsPlayer1,
      sets2: live ? closed.length - w1 : m.setsPlayer2,
      setScores: m.setScores,
      done: done,
      live: live,
      headerLeft: _groupLabel(m.groupName ?? ""),
      headerRight: m.status == "walkover"
          ? "W.O."
          : done
              ? (m.playedTableNumber != null ? "Mesa ${m.playedTableNumber}" : null)
              : (m.tableNumber != null ? "En mesa ${m.tableNumber}" : "Por jugar"),
      follow: !done && open ? (m.matchType, m.idMatch) : null,
      onTap: open
          ? () => Navigator.pushNamed(context, AppRoutes.matchDetail, arguments: {"matchType": m.matchType, "matchId": m.idMatch})
          : null,
    );
  }
}

/// Botón "Todos ▾" al lado del buscador, con su mismo fondo y alto.
class _StatusButton extends StatelessWidget {
  final String label;
  final VoidCallback onTap;
  const _StatusButton({required this.label, required this.onTap});

  @override
  Widget build(BuildContext context) => Material(
        color: AppColors.scorifySurface2,
        borderRadius: BorderRadius.circular(6),
        child: InkWell(
          borderRadius: BorderRadius.circular(6),
          onTap: onTap,
          child: Container(
            height: 42,
            padding: const EdgeInsets.fromLTRB(14, 0, 10, 0),
            alignment: Alignment.center,
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              Text(label,
                  style: TextStyle(fontFamily: AppTypography.body, fontSize: 14, fontWeight: FontWeight.w700, color: AppColors.scorifyText)),
              const SizedBox(width: 4),
              Icon(Icons.expand_more_rounded, size: 20, color: AppColors.scorifyMint),
            ]),
          ),
        ),
      );
}

/// Lista de grupos con una barra fija arriba (Grupo 1, Grupo 2…): tocar uno
/// lleva a ese grupo y, al hacer scroll, se marca el grupo que se está viendo.
/// La lista sigue siendo perezosa; usa el scroll del NestedScrollView.
class _GroupJumpList extends StatefulWidget {
  final List<Widget Function()> items;
  final List<(String, int)> jumps;
  /// Donde se publica la barra (arriba de la pantalla).
  final ValueNotifier<_GroupBarData?> bar;
  const _GroupJumpList({required this.items, required this.jumps, required this.bar});

  @override
  State<_GroupJumpList> createState() => _GroupJumpListState();
}

class _GroupJumpListState extends State<_GroupJumpList> {
  final _listKey = GlobalKey();
  late Map<int, GlobalKey> _keys;
  int _active = 0;
  bool _jumping = false;
  @override
  void initState() {
    super.initState();
    _makeKeys();
    _publishLater();
  }

  @override
  void didUpdateWidget(covariant _GroupJumpList old) {
    super.didUpdateWidget(old);
    if (old.jumps.length != widget.jumps.length) {
      _makeKeys();
      if (_active >= widget.jumps.length) _active = 0;
    }
    _publishLater();
  }

  @override
  void dispose() {
    // Se borra la barra solo si sigue siendo la de esta lista (después del
    // cuadro: no se puede avisar a otros widgets mientras se desarma).
    final bar = widget.bar;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      try {
        if (bar.value?.owner == this) bar.value = null;
      } catch (_) {}
    });
    super.dispose();
  }

  void _publish() {
    final labels = [for (final j in widget.jumps) j.$1];
    final cur = widget.bar.value;
    if (cur != null && cur.owner == this && cur.selected == _active && listEquals(cur.labels, labels)) return;
    widget.bar.value = _GroupBarData(this, labels, _active, _go);
  }

  void _publishLater() => WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _publish();
      });

  void _makeKeys() {
    _keys = {for (final j in widget.jumps) j.$2: GlobalKey()};
  }

  /// Distancia del grupo j al borde de arriba de la lista (null si no está dibujado).
  double? _top(int j) {
    final box = _keys[widget.jumps[j].$2]?.currentContext?.findRenderObject() as RenderBox?;
    final list = _listKey.currentContext?.findRenderObject() as RenderBox?;
    if (box == null || list == null || !box.attached) return null;
    return box.localToGlobal(Offset.zero, ancestor: list).dy;
  }

  void _setActive(int j) {
    if (j == _active) return;
    _active = j;
    _publish();
  }

  bool _onScroll(ScrollNotification n) {
    if (n.metrics.axis != Axis.vertical) return false;
    if (_jumping) return false;
    // Se mide DESPUÉS de dibujar: en el momento del aviso la lista todavía
    // está en la posición anterior (con la rueda del mouse quedaba atrasado).
    final m = n.metrics;
    if (!_pending) {
      _pending = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _pending = false;
        if (mounted && !_jumping) _detect(m);
      });
    }
    return false;
  }

  bool _pending = false;

  void _detect(ScrollMetrics m) {
    // Se marca el grupo que ocupa la parte de arriba: apenas el título del
    // siguiente sube al primer tercio de la lista (antes recién al llegar
    // arriba del todo, y se veía el Grupo 2 con el 1 marcado).
    final h = (_listKey.currentContext?.findRenderObject() as RenderBox?)?.size.height ?? 600;
    final limit = (h * 0.33).clamp(80.0, 240.0);
    int? best, firstBuilt;
    for (var j = 0; j < widget.jumps.length; j++) {
      final t = _top(j);
      if (t == null) continue;
      firstBuilt ??= j;
      if (t <= limit) best = j;
    }
    // Al final de la lista, el último grupo a la vista (su título puede no alcanzar a subir).
    if (m.pixels >= m.maxScrollExtent - 4) {
      for (var j = 0; j < widget.jumps.length; j++) {
        final t = _top(j);
        if (t != null && t < h - 40) best = j;
      }
    }
    final next = best ?? firstBuilt;
    if (next != null) _setActive(next);
  }

  Future<void> _go(int j) async {
    _setActive(j);
    _jumping = true;
    try {
      final ctrl = PrimaryScrollController.of(context);
      // Si el grupo todavía no está dibujado, avanzar de a una pantalla hasta que aparezca.
      for (var i = 0; i < 60; i++) {
        final c = _keys[widget.jumps[j].$2]?.currentContext;
        final ro = c?.findRenderObject();
        if (c != null && ro != null) {
          // Solo la lista de grupos (no las de más arriba).
          await Scrollable.of(c).position.ensureVisible(ro, duration: const Duration(milliseconds: 300), curve: Curves.easeOutCubic);
          break;
        }
        if (!ctrl.hasClients) break;
        final pos = ctrl.positions.last;
        var down = true;
        for (var k = 0; k < widget.jumps.length; k++) {
          if (_top(k) != null) { down = k < j; if (!down) break; }
        }
        final to = (pos.pixels + (down ? 1 : -1) * pos.viewportDimension).clamp(pos.minScrollExtent, pos.maxScrollExtent);
        if (to == pos.pixels) break;
        pos.jumpTo(to);
        await WidgetsBinding.instance.endOfFrame;
        if (!mounted) return;
      }
    } finally {
      _jumping = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final list = NotificationListener<ScrollNotification>(
      onNotification: _onScroll,
      child: BleedClip(
        child: ListView.builder(
          key: _listKey,
          clipBehavior: Clip.none,
          padding: EdgeInsets.only(bottom: EFBottomNav.scrollBottom(context)),
          itemCount: widget.items.length,
          itemBuilder: (_, i) {
            final k = _keys[i];
            return k == null ? widget.items[i]() : KeyedSubtree(key: k, child: widget.items[i]());
          },
        ),
      ),
    );
    // La barra de grupos ya no va aquí: se dibuja arriba de toda la
    // pantalla (ver _groupBar), pegada a la barra de arriba desde el principio.
    return list;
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
      padding: EdgeInsets.only(bottom: EFBottomNav.scrollBottom(context)),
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
        padding: EdgeInsets.only(bottom: EFBottomNav.scrollBottom(context)),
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
