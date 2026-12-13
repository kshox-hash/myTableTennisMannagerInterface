import "package:myttmi/routes/app_routes.dart";
import "package:myttmi/core/ui/player_face.dart";
import "package:myttmi/core/ui/page_lights.dart";
import "package:myttmi/features/home/widget/ef_nav_bar.dart";
import "package:myttmi/core/ui/edge_to_edge.dart";
import "package:myttmi/core/ui/effects.dart";
import "package:myttmi/core/ui/motion.dart";
import "package:myttmi/core/ui/stagger_in.dart";
import "package:myttmi/core/ui/panel_style.dart";
import "package:myttmi/core/ui/user_avatar.dart";
import "dart:async";
import "package:myttmi/core/storage/session_storage.dart";
import "package:myttmi/core/ui/app_button.dart";
import "package:myttmi/core/ui/share_card.dart";
import "package:share_plus/share_plus.dart";
import "package:myttmi/core/constants/app_config.dart";
import "package:myttmi/core/helpers/text_format.dart";

import "package:flutter/material.dart";
import "package:myttmi/core/api/api_http.dart";
import "package:myttmi/core/ui/app_toast.dart";
import "package:myttmi/core/constants/app_colors.dart";
import "package:myttmi/core/constants/app_typography.dart";
import "package:myttmi/core/constants/match_status_labels.dart";
import "package:myttmi/core/ui/list_states.dart";
import "package:myttmi/core/ui/prism_background.dart";
import "package:myttmi/core/ui/top_header.dart";
import "package:myttmi/features/player/api/player_api.dart";
import "package:myttmi/features/player/models/tournament_match_model.dart";
import "package:myttmi/features/referee/match_cards.dart";
import "package:myttmi/core/favorites/favorite_matches.dart";

class MatchDetailScreen extends StatefulWidget {
  final String matchType;
  final String matchId;

  const MatchDetailScreen({
    super.key,
    required this.matchType,
    required this.matchId,
  });

  @override
  State<MatchDetailScreen> createState() => _MatchDetailScreenState();
}

class _MatchDetailScreenState extends State<MatchDetailScreen> {
  final _api = PlayerApi();
  late Future<MatchDetail> _future;
  // Mientras el partido se juega (en mesa o con marcador en vivo) se refresca
  // solo cada 4 s: el árbitro manda cada punto y se ve sin tocar nada.
  Timer? _liveTimer;

  @override
  void initState() {
    super.initState();
    _future = InstantLoad.run(() => _api.getMatchDetail(widget.matchType, widget.matchId), (d) {
      if (mounted) setState(() => _future = Future.value(d));
    });
    _liveTimer = Timer.periodic(const Duration(seconds: 2), (_) async {
      try {
        final m = await _future;
        final played = m.status == "played" || m.status == "walkover";
        final playing = (m.setScores?.isNotEmpty ?? false) || m.tableNumber != null;
        if (!played && playing && mounted) {
          // En silencio: se redibuja solo si cambió el marcador.
          final mark = ApiFreshness.mark;
          final next = await _api.getMatchDetail(widget.matchType, widget.matchId);
          if (mounted && ApiFreshness.changedSince(mark)) setState(() => _future = Future.value(next));
        }
      } catch (_) {}
    });
  }

  @override
  void dispose() {
    _liveTimer?.cancel();
    super.dispose();
  }

  Future<void> _shareLink() async {
    final url = "${AppConfig.webBaseUrl}/torneos/partidos/${widget.matchType}/${widget.matchId}";
    String text = "Sigue este partido en vivo en MyTTM:\n$url";
    try {
      final m = await _future;
      final done = m.status == "played" || m.status == "walkover";
      text = "${done ? "Mira el resultado" : "Sigue en vivo"}: ${m.player1Name} vs ${m.player2Name} · ${m.categoryType} (${m.tournamentName})\n$url";
    } catch (_) {}
    await SharePlus.instance.share(ShareParams(text: text, subject: "Partido en MyTTM"));
  }

  void _load() {
    setState(() {
      _future = _api.getMatchDetail(widget.matchType, widget.matchId);
    });
  }

  // Set cerrado = alguien llegó a 11 con 2 de ventaja (el último puede ir a medias).
  static bool _setClosed(int a, int b) =>
      (a >= 11 || b >= 11) && (a - b).abs() >= 2;

  // Quién soy (para "Compartir victoria" si gané).
  String? _myId;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_myId == null) {
      SessionStorage().getUserId().then((id) {
        if (mounted) setState(() => _myId = id);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.scorifyBg,
      body: PrismBackground(
        lights: PageLights.duelo,
        // Sin margen abajo: la barra de navegación flota sobre el contenido.
        child: SafeArea(
          bottom: false,
          child: Padding(
            padding: EdgeInsets.zero,
            child: ScrollingHeaderPage(
              sidePadding: 16,
              header: [
                const SizedBox(height: 16),
                // Encabezado estándar (como la web): flecha, la categoría de
                // título y abajo el campeonato y la fase; ♥ y Compartir a la derecha.
                Row(children: [
                  Expanded(
                    child: FutureBuilder<MatchDetail>(
                      future: _future,
                      builder: (context, snap) {
                        final m = snap.data;
                        return TopHeader(
                          title: m?.categoryLabel ?? "Partido",
                          subtitle: m == null
                              ? null
                              : [
                                  m.tournamentName,
                                  if (m.groupName != null) groupLabel(m.groupName) else if (m.round != null) matchRoundLabel(m.round!, m.totalRounds) else "Partido ${m.matchNumber}",
                                  "Mejor de ${m.bestOfSets}",
                                ].join(" · "),
                          onBack: () => Navigator.maybePop(context),
                        );
                      },
                    ),
                  ),
                  const SizedBox(width: 8),
                  ValueListenableBuilder<List<FavoriteMatch>>(
                    valueListenable: FavoriteMatches.items,
                    builder: (context, favs, _) {
                      final on = FavoriteMatches.contains(widget.matchType, widget.matchId);
                      return _TopPill(
                        icon: on ? Icons.favorite_rounded : Icons.favorite_border_rounded,
                        label: on ? "Siguiendo" : "Seguir",
                        active: on,
                        // Mismo aviso que el corazón de las tarjetas (y que la web):
                        // antes se pintaba rojo sin decir nada.
                        onTap: () async {
                          final ok = await FavoriteMatches.toggle(widget.matchType, widget.matchId);
                          if (!context.mounted) return;
                          if (!ok) {
                            showToast(context, "Puedes guardar hasta ${FavoriteMatches.max} partidos.", error: true);
                          } else if (!on) {
                            showToast(context, "Partido guardado. Síguelo en vivo desde el ♥ del Inicio.");
                          }
                        },
                      );
                    },
                  ),
                  const SizedBox(width: 8),
                  _TopPill(icon: Icons.share_outlined, label: "Compartir", onTap: _shareLink),
                ]),
                const SizedBox(height: 14),
              ],
              body: FutureBuilder<MatchDetail>(
                    future: _future,
                    builder: (context, snap) {
                      if (snap.connectionState == ConnectionState.waiting &&
                          !snap.hasData) {
                        return const LoadingState();
                      }
                      if (snap.hasError) {
                        return ErrorStateView(
                          message:
                              "No pudimos cargar el partido.\n${snap.error}",
                          onRetry: _load,
                        );
                      }

                      final m = snap.data!;
                      final played =
                          m.status == "played" || m.status == "walkover";
                      final live =
                          !played && (m.setScores?.isNotEmpty ?? false);
                      final liveSets1 = live
                          ? m.setScores!
                                .where(
                                  (x) => _setClosed(x.p1, x.p2) && x.p1 > x.p2,
                                )
                                .length
                          : m.setsPlayer1;
                      final liveSets2 = live
                          ? m.setScores!
                                .where(
                                  (x) => _setClosed(x.p1, x.p2) && x.p2 > x.p1,
                                )
                                .length
                          : m.setsPlayer2;

                      return RefreshIndicator(
                        color: AppColors.scorifyMint,
                        onRefresh: () async {
                          _load();
                          await _future;
                        },
                        // Tabla y detalles de borde a borde (estilo lista).
                        child: BleedClip(child: ListView(
                          clipBehavior: Clip.none,
                          physics: const AlwaysScrollableScrollPhysics(),
                          padding: EdgeInsets.only(bottom: EFBottomNav.scrollBottom(context)),
                          children: staggerChildren([
                            // EN VIVO, el marcador grande y los dos jugadores (el
                            // campeonato y la categoría van en el encabezado).
                            const SizedBox(height: 4),
                            if (live)
                              Center(
                                child: Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 3),
                                  decoration: BoxDecoration(color: AppColors.scorifyNegative, borderRadius: BorderRadius.circular(99)),
                                  child: const Row(mainAxisSize: MainAxisSize.min, children: [
                                    LiveDot(color: Colors.white, size: 7),
                                    SizedBox(width: 6),
                                    Text("EN VIVO",
                                        style: TextStyle(fontFamily: AppTypography.body, fontSize: 11, fontWeight: FontWeight.w800, letterSpacing: 0.6, color: Colors.white)),
                                  ]),
                                ),
                              ),
                            if (played || live)
                              ScoreBump(
                                "${played || live ? liveSets1 : 0} - ${played || live ? liveSets2 : 0}",
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  fontFamily: AppTypography.display,
                                  fontSize: 40,
                                  fontWeight: FontWeight.w800,
                                  color: played ? AppColors.scorifyButterfly : AppColors.scorifyText,
                                ),
                              )
                            else
                              Center(child: PanelChip(label: matchStatusText(m.status, m.resultReason), color: AppColors.scorifyAccent)),
                            if (live && m.liveTimeout?.text(m.player1Name, m.player2Name) != null)
                              Center(
                                child: PanelChip(
                                  label: "⏱ ${m.liveTimeout!.text(m.player1Name, m.player2Name)}",
                                  color: AppColors.scorifyPending,
                                ),
                              ),
                            const SizedBox(height: 18),
                            Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                for (final p in [
                                  (id: m.player1Id, name: m.player1Name, club: m.player1Club, seed: m.player1Seed, url: m.player1AvatarUrl, frame: m.player1AvatarFrame, won: played && m.winnerId != null && m.winnerId == m.player1Id),
                                  (id: m.player2Id, name: m.player2Name, club: m.player2Club, seed: m.player2Seed, url: m.player2AvatarUrl, frame: m.player2AvatarFrame, won: played && m.winnerId != null && m.winnerId == m.player2Id),
                                ])
                                  Expanded(
                                    // Tocar al jugador abre su ficha.
                                    child: InkWell(
                                      borderRadius: BorderRadius.circular(Panel.radius),
                                      onTap: p.id == null
                                          ? null
                                          : () => Navigator.pushNamed(context, AppRoutes.playerProfile, arguments: {"userId": p.id, "playerName": p.name}),
                                      child: Padding(
                                        padding: const EdgeInsets.symmetric(horizontal: 6),
                                        child: Column(children: [
                                          maybeHero(
                                            p.id == null ? null : matchAvatarHeroTag(m.idMatch, p.id!),
                                            PlayerFace(userId: p.id, url: p.url, frameId: p.frame, name: p.name),
                                          ),
                                          const SizedBox(height: 8),
                                          Text.rich(
                                            TextSpan(children: [
                                              TextSpan(text: p.name),
                                              if (p.seed != null)
                                                TextSpan(text: " (${p.seed})", style: TextStyle(fontWeight: FontWeight.w400, color: textOnLights)),
                                            ]),
                                            textAlign: TextAlign.center,
                                            maxLines: 2,
                                            overflow: TextOverflow.ellipsis,
                                            style: TextStyle(
                                                fontFamily: AppTypography.body,
                                                fontSize: 14,
                                                height: 1.3,
                                                fontWeight: FontWeight.w600,
                                                color: p.won ? AppColors.scorifyButterfly : AppColors.scorifyText),
                                          ),
                                          if ((p.club ?? "").trim().isNotEmpty) ...[
                                            const SizedBox(height: 3),
                                            Text(p.club!.trim(),
                                                textAlign: TextAlign.center,
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                                style: TextStyle(fontFamily: AppTypography.body, fontSize: 11, color: textOnLights)),
                                          ],
                                        ]),
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                            const SizedBox(height: 22),
                            if ((m.setScores ?? const []).isNotEmpty)
                              _SetsTable(m: m, sets1: liveSets1, sets2: liveSets2, live: live)
                            else
                              Padding(
                                padding: const EdgeInsets.symmetric(vertical: 8),
                                child: Text("No hay detalle de puntos por set para este partido.",
                                    textAlign: TextAlign.center, style: AppTypography.bodyMuted),
                              ),

                            // W.O.: qué significa para cada jugador.
                            if (m.status == "walkover") ...[
                              const SizedBox(height: 16),
                              Container(
                                padding: const EdgeInsets.all(12),
                                decoration: panelBox(color: AppColors.scorifyPending),
                                child: Row(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Icon(Icons.info_rounded, size: 18, color: AppColors.scorifyPending),
                                    const SizedBox(width: 10),
                                    Expanded(
                                      child: Text(
                                        m.winnerId == null
                                            ? walkoverText(m.resultReason)
                                            : walkoverText(
                                                m.resultReason,
                                                loserName: m.winnerId == m.player1Id ? m.player2Name : m.player1Name,
                                                winnerName: m.winnerId == m.player1Id ? m.player1Name : m.player2Name,
                                              ),
                                        style: TextStyle(fontFamily: AppTypography.body, fontSize: 13, height: 1.35, color: AppColors.scorifyText),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                            if (_myId != null && m.winnerId != null && m.winnerId == _myId) ...[
                              const SizedBox(height: 16),
                              Center(
                                child: AppButton(
                                  label: "Compartir victoria",
                                  icon: Icons.ios_share_rounded,
                                  expand: false,
                                  height: 40,
                                  onPressed: () {
                                    final iAm1 = m.player1Id == _myId;
                                    ShareImage.share(
                                      context,
                                      ShareCard(
                                        kicker: "¡Victoria!",
                                        accent: AppColors.scorifyButterfly,
                                        icon: Icons.sports_tennis_rounded,
                                        headline: iAm1 ? "${m.setsPlayer1} - ${m.setsPlayer2}" : "${m.setsPlayer2} - ${m.setsPlayer1}",
                                        subline: "vs. ${iAm1 ? m.player2Name : m.player1Name}",
                                        tournament: m.tournamentName,
                                        date: m.playedAt == null ? null : prettyDateTime(m.playedAt!),
                                        playerName: iAm1 ? m.player1Name : m.player2Name,
                                      ),
                                      text: "Gané en ${m.tournamentName} · MyTTM",
                                    );
                                  },
                                ),
                              ),
                            ],
                            const SizedBox(height: 20),
                            EdgeToEdge(
                              child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                              decoration: BoxDecoration(border: Border.symmetric(horizontal: BorderSide(color: AppColors.scorifyHairline))),
                              child: Column(
                                children: [
                                  _InfoRow(
                                    label: "Estado",
                                    value:
                                        matchStatusText(m.status, m.resultReason),
                                  ),
                                  if (m.tableNumber != null)
                                    _InfoRow(
                                      label: "Mesa asignada",
                                      value: "${m.tableNumber}",
                                    ),
                                  if (m.playedTableNumber != null)
                                    _InfoRow(
                                      label: "Mesa jugada",
                                      value: "${m.playedTableNumber}",
                                    ),
                                  // Sin el "Jugador sin nombre" de cuentas incompletas.
                                  if ((m.refereeName ?? "").trim().isNotEmpty && !m.refereeName!.contains("sin nombre"))
                                    _InfoRow(
                                      label: "Árbitro",
                                      value: m.refereeName!,
                                    ),
                                  if (m.cards.isNotEmpty)
                                    _InfoRow(
                                      label: "Tarjetas",
                                      value: m.cards
                                          .map((c) =>
                                              "${MatchCard.icons[c.kind]} ${(c.player == 1 ? m.player1Name : m.player2Name).trim().split(RegExp(r"\s+")).first}${MatchCard.points[c.kind]! > 0 ? " (+${MatchCard.points[c.kind]} al rival)" : ""}")
                                          .join("  ·  "),
                                    ),
                                  if (m.playedAt != null)
                                    _InfoRow(
                                      label: "Jugado",
                                      value: prettyDateTime(m.playedAt!),
                                      isLast: true,
                                    ),
                                ],
                              ),
                            )),
                          ]),
                        )),
                      );
                    },
                  ),
            ),
          ),
        ),
      ),
    );
  }
}

bool _closed(int a, int b) => (a >= 11 || b >= 11) && (a - b).abs() >= 2;

/// Tabla de sets como la web: JUGADOR · SETS · 1 2 3…; el set ganado en
/// verde y el que se está jugando con fondo rojo suave.
class _SetsTable extends StatelessWidget {
  final MatchDetail m;
  final int sets1;
  final int sets2;
  final bool live;
  const _SetsTable({required this.m, required this.sets1, required this.sets2, required this.live});

  @override
  Widget build(BuildContext context) {
    final sc = m.setScores ?? const [];
    final head = TextStyle(fontFamily: AppTypography.body, fontSize: 11, fontWeight: FontWeight.w700, letterSpacing: 0.8, color: AppColors.scorifyTextMuted);
    Widget cell(Widget child, {Color? bg, double w = 30}) => Container(width: w, height: 46, alignment: Alignment.center, color: bg, child: child);
    bool open(int i) => live && i == sc.length - 1 && !_closed(sc[i].p1, sc[i].p2);
    Widget row(int side, String name, int sets, bool shade) => Container(
          color: shade ? AppColors.scorifyInput.withValues(alpha: 0.5) : null,
          child: Row(children: [
            const SizedBox(width: 16),
            Expanded(
              child: Text(name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontFamily: AppTypography.body, fontSize: 14, fontWeight: FontWeight.w700, color: AppColors.scorifyText)),
            ),
            cell(Text("$sets", style: TextStyle(fontFamily: AppTypography.display, fontSize: 16, fontWeight: FontWeight.w800, color: AppColors.scorifyTextMuted)), w: 44),
            for (var i = 0; i < sc.length; i++)
              Builder(builder: (_) {
                final mine = side == 1 ? sc[i].p1 : sc[i].p2;
                final theirs = side == 1 ? sc[i].p2 : sc[i].p1;
                final won = _closed(sc[i].p1, sc[i].p2) && mine > theirs;
                return cell(
                  Text("$mine",
                      style: TextStyle(
                        fontFamily: AppTypography.body,
                        fontSize: 15,
                        fontWeight: won || open(i) ? FontWeight.w800 : FontWeight.w500,
                        color: open(i) ? AppColors.scorifyNegative : won ? AppColors.scorifyButterfly : AppColors.scorifyTextMuted,
                      )),
                  bg: open(i) ? AppColors.scorifyNegative.withValues(alpha: 0.15) : null,
                );
              }),
            const SizedBox(width: 10),
          ]),
        );
    return EdgeToEdge(
      child: Column(children: [
        Container(
          height: 34,
          color: AppColors.scorifyMint.withValues(alpha: 0.09),
          child: Row(children: [
            const SizedBox(width: 16),
            Expanded(child: Text("JUGADOR", style: head)),
            SizedBox(width: 44, child: Center(child: Text("SETS", style: head))),
            for (var i = 0; i < sc.length; i++) SizedBox(width: 30, child: Center(child: Text("${i + 1}", style: head))),
            const SizedBox(width: 10),
          ]),
        ),
        row(1, m.player1Name, sets1, false),
        row(2, m.player2Name, sets2, true),
      ]),
    );
  }
}

/// Botón píldora de la barra del partido (♥ Seguir, Compartir).
class _TopPill extends StatelessWidget {
  final IconData icon;
  final String label;
  final bool active;
  final VoidCallback onTap;
  const _TopPill({required this.icon, required this.label, required this.onTap, this.active = false});

  @override
  Widget build(BuildContext context) => TapFeedback(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.all(9),
          decoration: BoxDecoration(
            color: active ? AppColors.scorifyNegative : null,
            borderRadius: BorderRadius.circular(99),
            border: active ? null : Border.all(color: AppColors.scorifyCardBorderStrong),
          ),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            Semantics(label: label, child: Icon(icon, size: 17, color: active ? Colors.white : AppColors.scorifyTextMuted)),
          ]),
        ),
      );
}

/// Fila de un jugador con sus puntos en cada set (como un marcador): el set
/// que ganó en verde, el que perdió en gris, y el que se está jugando en
/// blanco con fondo rojo suave. A la derecha, los sets ganados.
class _PlayerRow extends StatelessWidget {
  final String? id;
  final String name;
  final String? club;
  final int? seed;
  /// null = partido sin empezar: no se muestra marcador (antes salía "0 0").
  final int? sets;
  final bool isWinner;
  final List<({int mine, int theirs})> setPoints;
  /// Transición de la foto desde la tarjeta del Inicio.
  final String? heroTag;

  const _PlayerRow({
    this.id,
    this.heroTag,
    required this.name,
    this.club,
    this.seed,
    this.sets,
    required this.isWinner,
    this.setPoints = const [],
  });

  static bool _closed(int a, int b) =>
      (a >= 11 || b >= 11) && (a - b).abs() >= 2;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        maybeHero(heroTag, UserAvatar(userId: id, size: 40)),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                name,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontFamily: AppTypography.body,
                  fontSize: 14,
                  fontWeight: isWinner ? FontWeight.w600 : FontWeight.w600,
                  color: AppColors.scorifyText,
                ),
              ),
              if (club != null) Text(club!, style: AppTypography.bodyMuted),
              if (seed != null)
                Text("Semilla $seed", style: AppTypography.caption),
            ],
          ),
        ),
        for (final sp in setPoints)
          Container(
            width: 30,
            height: 30,
            margin: const EdgeInsets.only(left: 4),
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: _closed(sp.mine, sp.theirs)
                  ? Colors.transparent
                  : AppColors.scorifyNegative.withValues(alpha: 0.18),
              borderRadius: BorderRadius.circular(Panel.radius),
            ),
            child: Text(
              "${sp.mine}",
              style: TextStyle(
                fontFamily: AppTypography.body,
                fontSize: 14,
                fontWeight: FontWeight.w600,
                color: !_closed(sp.mine, sp.theirs)
                    ? AppColors.scorifyText
                    : sp.mine > sp.theirs
                    ? AppColors.scorifyButterfly
                    : AppColors.scorifyTextFaint,
              ),
            ),
          ),
        if (sets != null)
        Container(
          width: 40,
          height: 40,
          margin: const EdgeInsets.only(left: 10),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: isWinner
                ? AppColors.scorifyButterfly
                : AppColors.scorifySurface2,
            borderRadius: BorderRadius.circular(Panel.radius),
          ),
          // Al entrar un set nuevo, el número cambia deslizándose.
          child: AnimatedNumber(
            "${sets ?? 0}",
            style: TextStyle(
              fontFamily: AppTypography.body,
              fontSize: 20,
              fontWeight: FontWeight.w600,
              color: isWinner
                  ? AppColors.scorifyOnButterfly
                  : AppColors.scorifyText,
            ),
          ),
        ),
      ],
    );
  }
}

class _InfoRow extends StatelessWidget {
  final String label;
  final String value;
  final bool isLast;
  const _InfoRow({
    required this.label,
    required this.value,
    this.isLast = false,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(bottom: isLast ? 0 : 10),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label, style: AppTypography.bodyMuted),
          Text(
            value,
            style: AppTypography.bodyText.copyWith(fontWeight: FontWeight.w600),
          ),
        ],
      ),
    );
  }
}
