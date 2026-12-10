import "dart:async";
import "package:myttmi/features/home/widget/ef_nav_bar.dart";
import "package:myttmi/core/ui/edge_to_edge.dart";
import "package:myttmi/core/ui/motion.dart";
import "package:myttmi/core/ui/panel_style.dart";
import "package:myttmi/core/clubs/club_crests.dart";
import "package:myttmi/core/api/api_http.dart";
import "package:myttmi/core/ui/stagger_in.dart";
import "package:myttmi/core/ui/user_avatar.dart";
import "package:flutter/material.dart";
import "package:myttmi/core/ui/card_border.dart";
import "package:myttmi/core/constants/app_colors.dart";
import "package:myttmi/core/constants/app_typography.dart";
import "package:myttmi/core/constants/match_status_labels.dart";
import "package:myttmi/core/storage/session_storage.dart";
import "package:myttmi/core/ui/glass_card.dart";
import "package:myttmi/core/ui/list_states.dart";
import "package:myttmi/core/ui/prism_background.dart";
import "package:myttmi/core/ui/section_header.dart";
import "package:myttmi/core/ui/top_header.dart";
import "package:myttmi/features/player/api/player_api.dart";
import "package:myttmi/features/player/models/bracket_view_model.dart";
import "package:myttmi/features/player/models/player_category_view_model.dart";
import "package:myttmi/features/tournament/widget/group_card.dart";
import "package:myttmi/features/tournament/widget/pro_match_card.dart";
import "package:myttmi/routes/app_routes.dart";
import "package:myttmi/core/ui/sets_pill.dart";

const _playedStatuses = {"played", "walkover"};

class _CategoryData {
  final PlayerCategoryView view;
  final CategoryStandings generalStandings;
  final String? myUserId;

  /// Fase de grupos para quien no juega esta categoría: todos los grupos
  /// (sin esto, la pantalla decía que todavía no había grupos).
  final List<GroupFullView> allGroups;
  final GroupFullView? myGroup;
  final int? qualifiersPerGroup;
  final bool hasSilver;
  _CategoryData({
    required this.view,
    required this.generalStandings,
    this.myUserId,
    this.allGroups = const [],
    this.myGroup,
    this.qualifiersPerGroup,
    this.hasSilver = false,
  });
}

class MyCategoryScreen extends StatefulWidget {
  final String tournamentId;
  final String tournamentName;
  final String categoryId;
  final String categoryLabel;

  const MyCategoryScreen({
    super.key,
    required this.tournamentId,
    required this.tournamentName,
    required this.categoryId,
    required this.categoryLabel,
  });

  @override
  State<MyCategoryScreen> createState() => _MyCategoryScreenState();
}

class _MyCategoryScreenState extends State<MyCategoryScreen> {
  final _api = PlayerApi();
  late Future<_CategoryData> _future;

  @override
  void initState() {
    super.initState();
    // Al instante con lo último visto de esta categoría; después, lo del servidor.
    _future = InstantLoad.run(_fetchAll, (d) {
      if (mounted) setState(() => _future = Future.value(d));
    });
    _liveTimer = Timer.periodic(const Duration(seconds: 4), (_) async {
      try {
        final d = await _future;
        if (!mounted || (d.view.phase != "groups" && d.view.phase != "bracket")) return;
        // Se pide en silencio y solo se redibuja si llegó algo nuevo: si el
        // servidor contestó "no cambió" (304) en todo, la pantalla queda igual
        // (antes se rearmaba entera cada 4 s y se notaba un tirón).
        final mark = ApiFreshness.mark;
        final next = await _fetchAll();
        if (mounted && ApiFreshness.changedSince(mark)) {
          setState(() => _future = Future.value(next));
        }
      } catch (_) {}
    });
  }

  Timer? _liveTimer;

  @override
  void dispose() {
    _liveTimer?.cancel();
    super.dispose();
  }

  void _load() {
    setState(() {
      _future = _fetchAll();
    });
  }

  Future<_CategoryData> _fetchAll() async {
    // Escudos de los clubes aparte (no bloquea ni cambia el orden de los datos).
    ClubCrests.load(widget.tournamentId, widget.categoryId);
    final results = await Future.wait([
      _api.getCategoryView(widget.tournamentId, widget.categoryId),
      _api.getCategoryStandings(widget.tournamentId, widget.categoryId),
      SessionStorage().getUserId(),
    ]);
    final view = results[0] as PlayerCategoryView;
    final showAllGroups = view.phase == "groups" && view.standings.isEmpty;
    // Mi grupo se ve igual que en la web: tabla y partidos de todos.
    // Si solo se muestra mi grupo, se pide solo ese (no los 40 de la categoría).
    final all = showAllGroups || view.myGroupId != null
        ? await _api.getAllGroups(widget.tournamentId, widget.categoryId, onlyGroup: showAllGroups ? null : view.myGroupId)
        : null;
    return _CategoryData(
      view: view,
      generalStandings: results[1] as CategoryStandings,
      myUserId: results[2] as String?,
      allGroups: showAllGroups ? all?.groups ?? const [] : const [],
      myGroup: all?.groups.where((g) => g.idGroup == view.myGroupId).firstOrNull,
      qualifiersPerGroup: all?.qualifiersPerGroup ?? view.qualifiersPerGroup,
      hasSilver: all?.hasSilver ?? view.hasSilver,
    );
  }

  void _goMatchTyped(PlayerMatch m, String type) {
    Navigator.pushNamed(
      context,
      AppRoutes.matchDetail,
      arguments: {"matchType": type, "matchId": m.idMatch},
    );
  }

  /// Tarjeta de uno de mis partidos (MatchCard de MyCategoryPage.tsx).
  Widget _proCard(PlayerMatch m, String type, String? myId, int? totalRounds) {
    final p1 = m.mySlot == "player1";
    final done = m.status == "played" || m.status == "walkover";
    final bye = m.status == "bye";
    final sets = [for (final x in m.setScores ?? const <SetScore>[]) p1 ? (x.p1, x.p2) : (x.p2, x.p1)];
    final live = !done && sets.isNotEmpty;
    final closed = [for (final x in sets) if ((x.$1 >= 11 || x.$2 >= 11) && (x.$1 - x.$2).abs() >= 2) x];
    final w = closed.where((x) => x.$1 > x.$2).length;
    final opp = p1 ? m.player2Id : m.player1Id;
    final status = bye
        ? "Pase directo"
        : m.status == "walkover"
            ? "W.O."
            : done
                ? (m.playedTableNumber != null ? "Mesa ${m.playedTableNumber}" : null)
                : (m.tableNumber != null ? "En mesa ${m.tableNumber}" : "Por jugar");
    final ref = (m.refereeName ?? "").trim().isEmpty || m.refereeName!.contains("sin nombre") ? null : "Árbitro: ${m.refereeName}";
    final right = [?status, ?ref].join(" · ");
    final open = !bye && opp != null;
    return ProMatchCard(
      p1: ProPlayer(id: myId, name: "Tú", club: myId == null ? null : ClubCrests.clubOf(myId)),
      p2: bye ? const ProPlayer(id: null, name: "Pasa directo") : ProPlayer(id: opp, name: m.opponentName ?? "Por definir", club: m.opponentClub),
      winnerId: m.winnerId,
      sets1: live ? w : (p1 ? m.setsPlayer1 : m.setsPlayer2),
      sets2: live ? closed.length - w : (p1 ? m.setsPlayer2 : m.setsPlayer1),
      setScores: done || live ? sets : const [],
      done: done,
      live: live,
      isFinal: type == "bracket" && totalRounds != null && m.round == totalRounds,
      headerLeft: "${type == "bracket" && m.round != null ? matchRoundLabel(m.round!, totalRounds) : "Partido ${m.matchNumber}"} · Mejor de ${m.bestOfSets}",
      headerRight: right.isEmpty ? null : right,
      onTap: open ? () => _goMatchTyped(m, type) : null,
      follow: !done && open ? (type, m.idMatch) : null,
    );
  }

  // El detalle de grupos y la llave completa del torneo ya se ven en
  // "Partidos" (con todas las categorías) — desde acá solo saltamos directo
  // a la pestaña correcta en vez de repetir esos datos en esta pantalla.
  void _goViewMore(String phase) {
    final toBracket = phase == "bracket" || phase == "finished";
    Navigator.pushNamed(
      context,
      AppRoutes.tournamentMatches,
      arguments: {
        "tournamentId": widget.tournamentId,
        "tournamentName": widget.tournamentName,
        "initialMode": toBracket ? "bracket" : "groups",
        // Abre en ESTA categoría (antes abría la tuya o la primera).
        "categoryId": widget.categoryId,
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.scorifyBg,
      body: PrismBackground(
        child: SafeArea(
          bottom: false,
          child: Padding(
            padding: EdgeInsets.zero,
            child: ScrollingHeaderPage(
              sidePadding: 16,
              header: [
                const SizedBox(height: 16),
                TapFeedback(
                  onTap: () => Navigator.maybePop(context),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 9),
                    decoration: BoxDecoration(color: AppColors.scorifyInput, borderRadius: BorderRadius.circular(99)),
                    child: Text("‹ Volver",
                        style: TextStyle(fontFamily: AppTypography.body, fontSize: 14, fontWeight: FontWeight.w600, color: AppColors.scorifyText)),
                  ),
                ),
                const SizedBox(height: 16),
                FutureBuilder<_CategoryData>(
                  future: _future,
                  builder: (context, snap) {
                    final phase = snap.data?.view.phase;
                    final label = switch (phase) {
                      "enrollment" => "Inscripciones abiertas",
                      "groups" => "Fase de grupos",
                      "bracket" => "Cuadro eliminatorio",
                      "finished" => "Finalizado",
                      _ => null,
                    };
                    return Row(children: [
                      Expanded(
                        child: Text(widget.categoryLabel,
                            maxLines: 2, overflow: TextOverflow.ellipsis, style: AppTypography.h1.copyWith(fontSize: 21, height: 1.2)),
                      ),
                      if (label != null)
                        PanelChip(
                          label: label,
                          color: phase == "finished" ? AppColors.scorifyMint : phase == "enrollment" ? AppColors.scorifyAccent : AppColors.scorifyLive,
                        ),
                    ]);
                  },
                ),
                const SizedBox(height: 14),
              ],
              body: RefreshIndicator(
                    color: AppColors.scorifyMint,
                    onRefresh: () async {
                      _load();
                      await _future;
                    },
                    child: FutureBuilder<_CategoryData>(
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
                                    "No pudimos cargar la categoría.\n${snap.error}",
                                onRetry: _load,
                              ),
                            ],
                          );
                        }

                        final data = snap.data!;
                        final view = data.view;
                        final generalStandings =
                            data.generalStandings.standings;

                        // Grupo + llave combinados, cada uno con su tipo (para el
                        // link al detalle) — separados por jugado/pendiente en vez
                        // de una sola lista mezclada.
                        final allMatches = [
                          for (final m in view.myGroupMatches)
                            (match: m, type: "group"),
                          for (final m in view.myBracketMatches)
                            (match: m, type: "bracket"),
                        ];
                        // En llave o terminada siempre hay algo que ver ("Ver
                        // llave completa"): sin esto, a un espectador (sin
                        // partidos propios) le decía "Todavía no hay grupos ni
                        // llave" justo debajo del acceso a la llave.
                        final isEmpty = view.phase != "bracket" &&
                            view.phase != "finished" &&
                            generalStandings.isEmpty &&
                            allMatches.isEmpty &&
                            data.allGroups.isEmpty;

                        // Sin recorte a los lados: los grupos van de borde a borde.
                        return BleedClip(child: ListView(
                          clipBehavior: Clip.none,
                          padding: EdgeInsets.only(bottom: EFBottomNav.scrollBottom(context)),
                          children: staggerChildren([
                            // Accesos directos arriba (antes "Ver llave completa"
                            // quedaba al final, después de todos los grupos y la tabla).
                            if (view.phase == "bracket" || view.phase == "finished") _QuickAccess(
                              showGroups: false,
                              groupsLabel: view.isRoundRobin ? "Tabla del grupo" : "Grupos",
                              showBracket: !view.isRoundRobin && (view.phase == "bracket" || view.phase == "finished"),
                              onGroups: () => _goViewMore("groups"),
                              onBracket: () => _goViewMore("bracket"),
                            ),

                            // Mi grupo y mis partidos, calcados de la web.
                            if (data.myGroup != null)
                              GroupCard(
                                group: data.myGroup!,
                                myUserId: data.myUserId,
                                highlightMe: true,
                                qualifiers: data.qualifiersPerGroup,
                                hasSilver: data.hasSilver,
                              ),
                            if (view.myGroupMatches.isNotEmpty) ...[
                              Padding(
                                padding: const EdgeInsets.only(top: 16, bottom: 12),
                                child: Text("Mis partidos",
                                    style: TextStyle(fontFamily: AppTypography.display, fontSize: 14, fontWeight: FontWeight.w700, color: AppColors.scorifyText)),
                              ),
                              for (final m in view.myGroupMatches)
                                Padding(
                                  padding: const EdgeInsets.only(bottom: 16),
                                  child: _proCard(m, "group", data.myUserId, view.bracketTotalRounds),
                                ),
                            ],

                            // Mi recorrido: ronda a ronda por la llave, con el
                            // resultado de cada una (antes había que buscarlo en
                            // el cuadro completo).
                            if (view.myBracketMatches.isNotEmpty) ...[
                              const SizedBox(height: 20),
                              const SectionHeader(
                                title: "Mi recorrido en la llave",
                              ),
                              const SizedBox(height: 10),
                              _JourneyCard(
                                matches: view.myBracketMatches,
                                totalRounds: view.bracketTotalRounds,
                                myUserId: data.myUserId,
                              ),
                            ],

                            if (view.myBracketMatches.isNotEmpty) ...[
                              const SizedBox(height: 16),
                              for (final m in view.myBracketMatches)
                                Padding(
                                  padding: const EdgeInsets.only(bottom: 16),
                                  child: _proCard(m, "bracket", data.myUserId, view.bracketTotalRounds),
                                ),
                            ],

                            if (generalStandings.isNotEmpty) ...[
                              const SizedBox(height: 20),
                              SectionHeader(
                                title: data.generalStandings.source == "bracket"
                                    ? "Posiciones finales"
                                    : "Tabla general",
                              ),
                              const SizedBox(height: 10),
                              _GeneralStandingsList(
                                standings: generalStandings,
                                myUserId: data.myUserId,
                              ),
                            ],

                            if (data.allGroups.isNotEmpty) ...[
                              const _Section("Grupos"),
                              for (final g in data.allGroups)
                                Padding(
                                  padding: const EdgeInsets.only(bottom: 12),
                                  child: GroupCard(group: g, myUserId: data.myUserId, qualifiers: data.qualifiersPerGroup, hasSilver: data.hasSilver),
                                ),
                            ],

                            if (isEmpty)
                              const Padding(
                                padding: EdgeInsets.only(top: 40),
                                child: EmptyState(
                                  icon: Icons.groups_rounded,
                                  message:
                                      "Todavía no hay grupos ni llave para esta categoría.",
                                ),
                              ),
                          ]),
                        ));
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

class _GeneralStandingsList extends StatelessWidget {
  final List<CategoryStandingRow> standings;
  final String? myUserId;
  const _GeneralStandingsList({required this.standings, this.myUserId});

  static const _gold = Color(0xFFE6B94C), _silver = Color(0xFFC0C7CF), _bronze = Color(0xFFCD8B55);

  /// "5.º – 8.º", "9.º – 16.º"… (o "5.º" si es un solo puesto).
  static String _tier(int from, int to) => from == to ? "${from}.º" : "${from}.º – ${to}.º";

  @override
  Widget build(BuildContext context) {
    final sorted = standings.toList()..sort((a, b) => a.position.compareTo(b.position));
    final podium = sorted.where((r) => r.position <= 3).toList();
    final rest = sorted.where((r) => r.position > 3).toList();
    // Tramos por puesto compartido (5.º, 9.º…): cada uno con su encabezado.
    final tiers = <int, List<CategoryStandingRow>>{};
    for (final r in rest) {
      tiers.putIfAbsent(r.position, () => []).add(r);
    }
    final starts = tiers.keys.toList()..sort();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Podio: campeón destacado; 2.º y 3.º compactos con su color de medalla.
        if (podium.isNotEmpty)
          Container(
            color: AppColors.isLight ? const Color(0xFFF4F4F6) : const Color(0xFF0F1620),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final r in podium.where((r) => r.position == 1))
                  Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: AppColors.isLight ? Color(0xFFFFF4DA) : Color(0xFF2A2210),
                      border: Border(left: BorderSide(color: _gold, width: 3)),
                    ),
                    child: Row(
                      children: [
                        Container(
                          width: 42,
                          height: 42,
                          alignment: Alignment.center,
                          decoration: BoxDecoration(shape: BoxShape.circle, color: _gold.withValues(alpha: 0.18)),
                          child: const Icon(Icons.emoji_events_rounded, color: _gold, size: 22),
                        ),
                        const SizedBox(width: 12),
                        Expanded(child: _who(r, champion: true)),
                      ],
                    ),
                  ),
                for (final r in podium.where((r) => r.position != 1))
                  Padding(
                    padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
                    child: Row(
                      children: [
                        Container(
                          width: 28,
                          height: 28,
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: (r.position == 2 ? _silver : _bronze).withValues(alpha: 0.18),
                          ),
                          child: Text("${r.position}",
                              style: TextStyle(
                                fontFamily: AppTypography.body,
                                fontSize: 12.5,
                                fontWeight: FontWeight.w800,
                                color: r.position == 2 ? _silver : _bronze,
                              )),
                        ),
                        const SizedBox(width: 12),
                        Expanded(child: _who(r)),
                      ],
                    ),
                  ),
                const SizedBox(height: 4),
              ],
            ),
          ),
        // El resto, por tramos.
        for (final start in starts) ...[
          Padding(
            padding: const EdgeInsets.fromLTRB(2, 16, 2, 6),
            child: Text(
              _tier(start, start + tiers[start]!.length - 1),
              style: TextStyle(fontFamily: AppTypography.body, fontSize: 11, fontWeight: FontWeight.w800, letterSpacing: 1.1, color: AppColors.scorifyTextFaint),
            ),
          ),
          Container(
            color: AppColors.scorifyCardFill,
            child: Column(
              children: [
                for (var i = 0; i < tiers[start]!.length; i++) ...[
                  if (i > 0) Divider(height: 1, thickness: 1, color: AppColors.scorifySurface2, indent: 14, endIndent: 14),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
                    color: tiers[start]![i].idUser == myUserId ? AppColors.scorifyMint.withValues(alpha: 0.12) : null,
                    child: _who(tiers[start]![i]),
                  ),
                ],
              ],
            ),
          ),
        ],
      ],
    );
  }

  Widget _who(CategoryStandingRow r, {bool champion = false}) {
    final isMe = r.idUser == myUserId;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (champion)
          const Text("CAMPEÓN",
              style: TextStyle(fontFamily: AppTypography.body, fontSize: 11, fontWeight: FontWeight.w800, letterSpacing: 1.4, color: _gold)),
        Text(
          isMe ? "${r.playerName} (tú)" : r.playerName,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            fontFamily: AppTypography.body,
            fontSize: champion ? 16.5 : 14,
            fontWeight: champion || isMe ? FontWeight.w800 : FontWeight.w600,
            color: AppColors.scorifyText,
          ),
        ),
        ClubLine(
          idUser: r.idUser,
          club: r.clubName,
          crestSize: 12,
          style: TextStyle(fontFamily: AppTypography.body, fontSize: 11, color: AppColors.scorifyTextMuted),
        ),
      ],
    );
  }
}

class _JourneyCard extends StatelessWidget {
  final List<PlayerMatch> matches;
  final int? totalRounds;
  final String? myUserId;
  const _JourneyCard({
    required this.matches,
    required this.totalRounds,
    required this.myUserId,
  });

  String _roundLabel(int? round) {
    if (round == null) return "Llave";
    return matchRoundLabel(round, totalRounds);
  }

  @override
  Widget build(BuildContext context) {
    final sorted = [...matches]
      ..sort((a, b) => (a.round ?? 0).compareTo(b.round ?? 0));
    return GlassCard(
      child: Column(
        children: [
          for (var i = 0; i < sorted.length; i++)
            _step(context, sorted[i], i == sorted.length - 1),
        ],
      ),
    );
  }

  Widget _step(BuildContext context, PlayerMatch m, bool last) {
    final done = m.status == "played" || m.status == "walkover";
    final won = done && m.winnerId != null && m.winnerId == myUserId;
    final lost = done && !won;
    final color = won
        ? AppColors.scorifyButterfly
        : lost
        ? AppColors.scorifyNegative
        : AppColors.scorifyMint;
    final mine = m.mySlot == "player1" ? m.setsPlayer1 : m.setsPlayer2;
    final theirs = m.mySlot == "player1" ? m.setsPlayer2 : m.setsPlayer1;
    return InkWell(
      onTap: () => Navigator.pushNamed(
        context,
        AppRoutes.matchDetail,
        arguments: {"matchType": "bracket", "matchId": m.idMatch},
      ),
      child: IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Línea de tiempo: punto de color + conector hacia la siguiente ronda.
            SizedBox(
              width: 22,
              child: Column(
                children: [
                  const SizedBox(height: 6),
                  Container(
                    width: 12,
                    height: 12,
                    decoration: BoxDecoration(
                      color: color,
                      shape: BoxShape.circle,
                    ),
                  ),
                  if (!last)
                    Expanded(
                      child: Container(
                        width: 2,
                        color: AppColors.scorifyTextMuted.withValues(
                          alpha: 0.25,
                        ),
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Padding(
                padding: EdgeInsets.only(bottom: last ? 0 : 14),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            _roundLabel(m.round),
                            style: TextStyle(
                              color: color,
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                              letterSpacing: 0.3,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            "vs ${m.opponentName ?? "Por definir"}",
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: AppColors.scorifyText,
                              fontSize: 14,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                    ),
                    Text(
                      done
                          ? "$mine-$theirs"
                          : (m.tableNumber != null
                                ? "Mesa ${m.tableNumber}"
                                : "Por jugar"),
                      style: TextStyle(
                        color: done ? color : AppColors.scorifyTextMuted,
                        fontSize: done ? 16 : 12,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ── Diseño de "Mi categoría" (mismo estilo que el detalle del campeonato) ──

TextStyle get _muted => TextStyle(
  fontFamily: AppTypography.body,
  fontSize: 12,
  fontWeight: FontWeight.w400,
  color: AppColors.scorifyTextMuted,
);

// "GR-3" → "Grupo 3"; cualquier otro nombre se muestra tal cual con "Grupo".
String _groupLabel(String name) {
  return groupLabel(name);
}

void _openProfile(BuildContext context, String? userId, String? name) {
  if (userId == null || userId.isEmpty) return;
  Navigator.pushNamed(
    context,
    AppRoutes.playerProfile,
    arguments: {"userId": userId, "playerName": name},
  );
}

class _Pill extends StatelessWidget {
  final String label;
  final Color bg;
  final Color fg;
  const _Pill(this.label, {required this.bg, required this.fg});

  // Estilo panel: etiqueta con filete del color (antes píldora teñida).
  @override
  Widget build(BuildContext context) => PanelChip.fromColors(label: label, bg: bg, fg: fg);
}

class _Section extends StatelessWidget {
  final String title;
  final Widget? trailing;
  const _Section(this.title, {this.trailing});

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 24, bottom: 10),
    child: Row(
      children: [
        Expanded(
          // Mismo título de sección que el resto de la app (mayúsculas azul hielo).
          child: Text(
            title.toUpperCase(),
            style: TextStyle(
              fontFamily: AppTypography.body,
              fontSize: 11,
              fontWeight: FontWeight.w800,
              letterSpacing: 1.3,
              color: AppColors.scorifySection,
            ),
          ),
        ),
        if (trailing != null) trailing!,
      ],
    ),
  );
}

class _CategoryHero extends StatelessWidget {
  final String tournamentName;
  final String categoryLabel;
  final PlayerCategoryView view;
  final bool isEnrolled;
  final PlayerStanding? me;
  /// Categoría terminada: tu puesto final y de cuántos (null = no aplica).
  final int? finalPosition;
  final int? totalPlayers;

  const _CategoryHero({
    this.finalPosition,
    this.totalPlayers,
    required this.tournamentName,
    required this.categoryLabel,
    required this.view,
    required this.isEnrolled,
    required this.me,
  });

  @override
  Widget build(BuildContext context) {
    final (phaseBg, phaseFg) = switch (view.phase) {
      "groups" => (AppColors.scorifyLive, AppColors.scorifyOnLive),
      "bracket" => (AppColors.scorifyLive, AppColors.scorifyOnLive),
      "finished" => (AppColors.scorifySurface2, AppColors.scorifyTextMuted),
      _ => (AppColors.scorifyMint, AppColors.scorifyOnMint),
    };
    final phaseText = switch (view.phase) {
      "groups" => "Fase de grupos",
      "bracket" => "Llave",
      "finished" => view.finishedEarly ? "Finalizada antes de tiempo" : "Finalizada",
      _ => "Inscripciones",
    };
    final s = me;
    return GlassCard(
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              _Pill(phaseText, bg: phaseBg, fg: phaseFg),
              if (view.myGroupName != null)
                _Pill(
                  _groupLabel(view.myGroupName!),
                  bg: AppColors.scorifySurface2,
                  fg: AppColors.scorifyText,
                ),
              if (!isEnrolled)
                _Pill(
                  "Viendo como espectador",
                  bg: AppColors.scorifySurface2,
                  fg: AppColors.scorifyTextMuted,
                ),
            ],
          ),
          const SizedBox(height: 12),
          Text(
            categoryLabel,
            style: TextStyle(
              fontFamily: AppTypography.body,
              fontSize: 22,
              fontWeight: FontWeight.w600,
              color: AppColors.scorifyText,
            ),
          ),
          const SizedBox(height: 4),
          Text(tournamentName, style: _muted.copyWith(fontSize: 13)),
          if (view.phase == "finished" && view.finishedEarly) ...[
            const SizedBox(height: 10),
            Text(
              "El organizador terminó esta categoría antes de completarla: no hay podio ni puntos de ranking.",
              style: _muted.copyWith(fontSize: 12),
            ),
          ],
          // Terminada: tu puesto final, grande (antes decía "1° Posición", que
          // era el puesto en el GRUPO y confundía).
          if (finalPosition != null) ...[
            const SizedBox(height: 18),
            Row(
              children: [
                Text("${finalPosition}°",
                    style: TextStyle(
                      fontFamily: AppTypography.display,
                      fontSize: 52,
                      height: 1,
                      fontWeight: FontWeight.w800,
                      letterSpacing: -1.5,
                      color: finalPosition == 1
                          ? const Color(0xFFE6B94C)
                          : finalPosition == 2
                              ? const Color(0xFFC0C7CF)
                              : finalPosition! <= 3
                                  ? const Color(0xFFCD8B55)
                                  : AppColors.scorifyText,
                    )),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(finalPosition == 1 ? "¡CAMPEÓN!" : "PUESTO FINAL",
                          style: TextStyle(fontFamily: AppTypography.body, fontSize: 11, fontWeight: FontWeight.w800, letterSpacing: 1.3, color: AppColors.scorifySection)),
                      if (totalPlayers != null)
                        Text("de $totalPlayers jugadores", style: _muted.copyWith(fontSize: 13)),
                    ],
                  ),
                ),
              ],
            ),
          ],
          if (s != null) ...[
            const SizedBox(height: 16),
            Container(
              padding: const EdgeInsets.symmetric(vertical: 12),
              decoration: panelBox(),
              child: Row(
                children: [
                  _Kpi(
                    value: s.position != null ? "${s.position}°" : "–",
                    label: finalPosition != null ? "En su grupo" : "Posición",
                  ),
                  _Kpi(value: "${s.played}", label: "Jugados"),
                  _Kpi(
                    value: "${s.won}",
                    label: "Ganados",
                    color: AppColors.scorifyButterfly,
                  ),
                  _Kpi(value: "${s.lost}", label: "Perdidos"),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _Kpi extends StatelessWidget {
  final String value;
  final String label;
  final Color? color;
  const _Kpi({
    required this.value,
    required this.label,
    this.color,
  });

  @override
  Widget build(BuildContext context) => Expanded(
    child: Column(
      children: [
        Text(
          value,
          style: TextStyle(
            fontFamily: AppTypography.display, letterSpacing: -0.5,
            fontSize: 20,
            fontWeight: FontWeight.w700,
            height: 1.0,
            color: color ?? AppColors.scorifyText,
          ),
        ),
        const SizedBox(height: 2),
        Text(label, style: _muted.copyWith(fontSize: 11)),
      ],
    ),
  );
}

/// Tabla del grupo del jugador: tocar a alguien abre su perfil.
class _GroupTable extends StatelessWidget {
  final List<PlayerStanding> standings;
  final String? myUserId;
  const _GroupTable({required this.standings, this.myUserId});

  @override
  Widget build(BuildContext context) {
    // Mientras nadie ha jugado, el grupo se muestra en el mismo orden en que
    // se armó (como lo manda el servidor); con partidos jugados, por posición.
    final anyPlayed = standings.any((x) => x.played > 0);
    final rows = standings.toList();
    if (anyPlayed) {
      rows.sort((a, b) => (a.position ?? 99).compareTo(b.position ?? 99));
    }
    final head = TextStyle(
      fontFamily: AppTypography.body,
      fontSize: 11,
      fontWeight: FontWeight.w600,
      color: AppColors.scorifyTextMuted,
    );
    Widget num(String v, {bool strong = false}) => SizedBox(
      width: 30,
      child: Text(
        v,
        textAlign: TextAlign.center,
        style: TextStyle(
          fontFamily: AppTypography.body,
          fontSize: 13,
          fontWeight: strong ? FontWeight.w600 : FontWeight.w400,
          color: strong ? AppColors.scorifyText : AppColors.scorifyTextMuted,
        ),
      ),
    );
    return GlassCard(
      padding: const EdgeInsets.fromLTRB(8, 10, 8, 8),
      child: Column(
        children: [
          Padding(
            padding: EdgeInsets.fromLTRB(8, 0, 8, 6),
            child: Row(
              children: [
                SizedBox(width: 24, child: Text("#", style: head)),
                SizedBox(width: 32),
                Expanded(child: Text("Jugador", style: head)),
                SizedBox(
                  width: 30,
                  child: Text("PJ", textAlign: TextAlign.center, style: head),
                ),
                SizedBox(
                  width: 30,
                  child: Text("G", textAlign: TextAlign.center, style: head),
                ),
                SizedBox(
                  width: 30,
                  child: Text("P", textAlign: TextAlign.center, style: head),
                ),
                const SizedBox(width: 6),
                SizedBox(
                  width: 56,
                  child: Text("Sets", textAlign: TextAlign.center, style: head),
                ),
              ],
            ),
          ),
          for (final s in rows) ...[
            Divider(height: 1, thickness: 1, color: AppColors.scorifyHairline),
            Material(
              color: s.idUser == myUserId
                  ? AppColors.scorifyMint.withValues(alpha: 0.12)
                  : Colors.transparent,
              child: InkWell(
                borderRadius: BorderRadius.circular(Panel.radius),
                onTap: s.idUser == myUserId
                    ? null
                    : () => _openProfile(context, s.idUser, s.playerName),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 8,
                  ),
                  child: Row(
                    children: [
                      SizedBox(
                        width: 24,
                        child: Text(
                          "${s.position ?? "–"}",
                          style: TextStyle(
                            fontFamily: AppTypography.body,
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                            color: s.qualifiedToBracket
                                ? AppColors.scorifyButterfly
                                : AppColors.scorifyText,
                          ),
                        ),
                      ),
                      // Sin avatar con la inicial: basta el escudo del club (abajo).
                      const SizedBox(width: 4),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              s.idUser == myUserId ? "Tú" : s.playerName,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontFamily: AppTypography.body,
                                fontSize: 14,
                                fontWeight: FontWeight.w600,
                                color: AppColors.scorifyText,
                              ),
                            ),
                            // Club con su escudo (como en la web).
                            ClubLine(
                              idUser: s.idUser,
                              club: s.clubName,
                              style: TextStyle(fontFamily: AppTypography.body, fontSize: 11, color: AppColors.scorifyTextMuted),
                            ),
                          ],
                        ),
                      ),
                      num("${s.played}"),
                      num("${s.won}", strong: true),
                      num("${s.lost}"),
                      const SizedBox(width: 6),
                      SizedBox(width: 56, child: Center(child: SetsPill(s.setsFor, s.setsAgainst))),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// Tarjeta de partido "Tú vs rival": tocar la tarjeta abre el partido y
/// tocar al rival abre su perfil.
class _MatchCard extends StatelessWidget {
  final PlayerMatch match;
  final String type;
  final String? myUserId;
  final VoidCallback onTap;

  final int? totalRounds;

  const _MatchCard({
    required this.match,
    required this.type,
    required this.myUserId,
    required this.onTap,
    this.totalRounds,
  });

  @override
  Widget build(BuildContext context) {
    final m = match;
    final played = _playedStatuses.contains(m.status);
    final mySets = m.mySlot == "player1" ? m.setsPlayer1 : m.setsPlayer2;
    final theirSets = m.mySlot == "player1" ? m.setsPlayer2 : m.setsPlayer1;
    final iWon = played && m.winnerId != null && m.winnerId == myUserId;
    final (pillText, pillBg, pillFg) = played
        ? (iWon
              ? (
                  "Ganaste",
                  AppColors.scorifyButterfly,
                  AppColors.scorifyOnButterfly,
                )
              : ("Perdiste", AppColors.scorifyNegative, Colors.white))
        : m.tableNumber != null
        ? (
            "En mesa ${m.tableNumber}",
            AppColors.scorifyLive,
            AppColors.scorifyOnLive,
          )
        : (
            matchStatusText(m.status, m.resultReason),
            AppColors.scorifySurface2,
            AppColors.scorifyTextMuted,
          );
    final meta = [
      type == "bracket" ? "Llave" : "Fase de grupos",
      if (type == "bracket" && m.round != null) matchRoundLabel(m.round!, totalRounds),
      "Partido ${m.matchNumber}",
    ].join(" · ");

    // Compacta (una fila, como "Últimos resultados" del Inicio): antes cada
    // partido ocupaba media pantalla con avatares grandes y "Ver perfil".
    final badgeColor = played ? (iWon ? const Color(0xFF3DDC97) : const Color(0xFFFF6B6B)) : AppColors.scorifyTextMuted;
    return GlassCard(
      onTap: onTap,
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
      child: Row(
        children: [
          Container(
            width: 34,
            height: 34,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: played ? badgeColor.withValues(alpha: 0.16) : AppColors.scorifyInput,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Text(
              played ? (iWon ? "G" : "P") : (m.tableNumber != null ? "${m.tableNumber}" : "–"),
              style: TextStyle(fontFamily: AppTypography.body, fontSize: 13, fontWeight: FontWeight.w800, color: played ? badgeColor : AppColors.scorifyText),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text("vs ${m.opponentName ?? "Por definir"}",
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontFamily: AppTypography.body, fontSize: 14, fontWeight: FontWeight.w700, color: AppColors.scorifyText)),
                const SizedBox(height: 2),
                Text(meta, maxLines: 1, overflow: TextOverflow.ellipsis, style: _muted.copyWith(fontSize: 12)),
              ],
            ),
          ),
          const SizedBox(width: 10),
          // Jugado: el marcador. Por jugar: el estado en una etiqueta
          // ("● En mesa 1" en rojo, "Por jugar" en gris).
          if (played)
            Text(
              "$mySets-$theirSets",
              style: TextStyle(
                fontFamily: AppTypography.display,
                fontSize: 18,
                fontWeight: FontWeight.w800,
                color: iWon ? AppColors.scorifyInk : AppColors.scorifyTextMuted,
              ),
            )
          else
            PanelChip(
              label: m.tableNumber != null ? "● $pillText" : pillText,
              color: m.tableNumber != null ? AppColors.scorifyNegative : null,
            ),
        ],
      ),
    );
  }
}

class _Side extends StatelessWidget {
  final String? userId;
  final String name;
  final String? subtitle;
  final VoidCallback? onTap;
  const _Side({
    required this.userId,
    required this.name,
    this.subtitle,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final id = userId;
    final content = Column(
      children: [
        ClipOval(
          child: id != null
              ? UserAvatar(userId: id, size: 44, name: name == "Tú" ? null : name)
              : Container(
                  width: 44,
                  height: 44,
                  color: AppColors.scorifySurface2,
                  child: Icon(
                    Icons.person_outline_rounded,
                    color: AppColors.scorifyTextMuted,
                  ),
                ),
        ),
        const SizedBox(height: 8),
        Text(
          name,
          textAlign: TextAlign.center,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            fontFamily: AppTypography.body,
            fontSize: 14,
            fontWeight: FontWeight.w600,
            color: AppColors.scorifyText,
            height: 1.25,
          ),
        ),
        // Club con su escudo, centrado bajo el nombre (como en la web).
        if (id != null)
          Padding(
            padding: const EdgeInsets.only(top: 3),
            child: ValueListenableBuilder(
              valueListenable: ClubCrests.map,
              builder: (context, m, _) {
                final club = (m[id]?.club ?? "").trim();
                if (club.isEmpty) return const SizedBox.shrink();
                return Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    ClubCrest(idUser: id, size: 13),
                    Flexible(
                      child: Text(club,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontFamily: AppTypography.body, fontSize: 11, color: AppColors.scorifyTextMuted)),
                    ),
                  ],
                );
              },
            ),
          ),
        if (subtitle != null) ...[
          const SizedBox(height: 4),
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.visibility_rounded,
                size: 14,
                color: AppColors.scorifyMint,
              ),
              const SizedBox(width: 4),
              Text(
                subtitle!,
                style: _muted.copyWith(
                  color: AppColors.scorifyMint,
                  fontWeight: FontWeight.w600,
                  fontSize: 12,
                ),
              ),
            ],
          ),
        ],
      ],
    );
    if (onTap == null) return content;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(Panel.radius),
      child: Padding(padding: const EdgeInsets.all(2), child: content),
    );
  }
}

/// Accesos directos del resumen de la categoría: barra negra con filete
/// (como el botón de Google del login), Grupos y Llave lado a lado.
class _QuickAccess extends StatelessWidget {
  final bool showGroups;
  final String groupsLabel;
  final bool showBracket;
  final VoidCallback onGroups;
  final VoidCallback onBracket;
  const _QuickAccess({
    required this.showGroups,
    required this.groupsLabel,
    required this.showBracket,
    required this.onGroups,
    required this.onBracket,
  });

  @override
  Widget build(BuildContext context) {
    final items = <(IconData, String, VoidCallback)>[
      if (showGroups) (Icons.table_rows_rounded, groupsLabel, onGroups),
      if (showBracket) (Icons.account_tree_rounded, "Llave", onBracket),
    ];
    if (items.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: 14),
      child: Container(
        decoration: BoxDecoration(color: AppColors.scorifyCardFill, border: Border.all(color: AppColors.scorifyHairline), borderRadius: BorderRadius.circular(Panel.radius), boxShadow: lightCardShadow),
        child: Row(
          children: [
            for (var i = 0; i < items.length; i++) ...[
              if (i > 0) Container(width: 1, height: 22, color: AppColors.scorifyHairline),
              Expanded(
                child: InkWell(
                  onTap: items[i].$3,
                  child: SizedBox(
                    height: 48,
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(items[i].$1, size: 18, color: AppColors.scorifyTextMuted),
                        const SizedBox(width: 8),
                        Text(items[i].$2,
                            style: TextStyle(fontFamily: AppTypography.body, fontSize: 14, fontWeight: FontWeight.w700, color: AppColors.scorifyInk)),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
