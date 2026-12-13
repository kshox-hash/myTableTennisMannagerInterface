import "package:myttmi/core/ui/page_lights.dart";
import "package:myttmi/core/ui/effects.dart";
import "package:myttmi/core/constants/match_status_labels.dart";
import "package:myttmi/core/ui/motion.dart";
import "package:myttmi/core/ui/app_button.dart";
import "package:myttmi/core/ui/card_border.dart";
import "package:myttmi/core/ui/panel_style.dart";
import "dart:async";

import "package:flutter/material.dart";
import "package:myttmi/core/constants/app_colors.dart";
import "package:myttmi/core/constants/app_typography.dart";
import "package:myttmi/core/favorites/favorite_matches.dart";
import "package:myttmi/core/ui/prism_background.dart";
import "package:myttmi/core/ui/top_header.dart";
import "package:myttmi/features/player/api/player_api.dart";
import "package:myttmi/features/player/models/tournament_match_model.dart";
import "package:myttmi/routes/app_routes.dart";

/// "Partidos guardados": los partidos marcados con ♥, como marcadores en
/// vivo. Se actualiza cada 4 s: el árbitro manda cada punto (punto a punto),
/// así se ve el set en juego, los sets ganados y la mesa. Se elige cuántos ver a la vez (2, 4 o 6: las tarjetas se achican
/// para que entren en la pantalla). Cuando un partido termina, muestra el
/// resultado final unos segundos y se saca solo de la lista.
class FavoritesScreen extends StatefulWidget {
  const FavoritesScreen({super.key});

  @override
  State<FavoritesScreen> createState() => _FavoritesScreenState();
}

class _FavoritesScreenState extends State<FavoritesScreen> {
  static const _refresh = Duration(seconds: 3);
  static const _finishedLinger = Duration(seconds: 8);

  final _api = PlayerApi();
  final Map<FavoriteMatch, MatchDetail> _data = {};
  final Set<FavoriteMatch> _failed = {};
  // Partidos que ya terminaron: se muestran un rato con el resultado final y
  // después se sacan de la lista.
  final Set<FavoriteMatch> _leaving = {};
  Timer? _timer;
  int _view = 2;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    FavoriteMatches.getView().then((v) {
      if (mounted) setState(() => _view = v);
    });
    FavoriteMatches.items.addListener(_onListChanged);
    _loadAll();
    _timer = Timer.periodic(_refresh, (_) => _loadAll());
  }

  @override
  void dispose() {
    _timer?.cancel();
    FavoriteMatches.items.removeListener(_onListChanged);
    super.dispose();
  }

  void _onListChanged() {
    if (mounted) setState(() {});
  }

  Future<void> _loadAll() async {
    final favs = FavoriteMatches.items.value;
    // Todos los guardados en una sola consulta (antes: una por partido).
    Map<String, MatchDetail>? all;
    try {
      all = await _api.getMatchDetails([for (final f in favs) (f.matchType, f.matchId)]);
    } catch (_) {}
    for (final f in favs) {
      try {
        final d = all?["${f.matchType}:${f.matchId}"];
        if (d == null) throw Exception("sin datos");
        _data[f] = d;
        _failed.remove(f);
        final done = d.status == "played" || d.status == "walkover";
        if (done && !_leaving.contains(f)) {
          _leaving.add(f);
          Future.delayed(_finishedLinger, () {
            FavoriteMatches.remove(f);
            _leaving.remove(f);
            _data.remove(f);
          });
        }
      } catch (_) {
        _failed.add(f);
      }
    }
    if (mounted) setState(() => _loading = false);
  }

  void _setView(int v) {
    setState(() => _view = v);
    FavoriteMatches.setView(v);
  }

  @override
  Widget build(BuildContext context) {
    final favs = FavoriteMatches.items.value;
    return Scaffold(
      backgroundColor: AppColors.scorifyBg,
      body: PrismBackground(
        lights: PageLights.arena,
        child: SafeArea(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: ScrollingHeaderPage(
              header: [
                const SizedBox(height: 16),
                TopHeader(
                  title: "Partidos guardados",
                  subtitle: "En vivo, punto a punto. Al terminar, se quita de la lista.",
                  actions: favs.isEmpty ? null : [_ViewSelector(value: _view, onChanged: _setView)],
                ),
                const SizedBox(height: 16),
              ],
              crossAxisAlignment: CrossAxisAlignment.stretch,
              body: favs.isEmpty
                      ? const _Empty()
                      : LayoutBuilder(
                          builder: (context, box) {
                            // 2 → una columna, dos filas; 4 → 2×2; 6 → 2×3.
                            final cols = _view == 2 ? 1 : 2;
                            final rows = _view == 6 ? 3 : 2;
                            const gap = 10.0;
                            final w = (box.maxWidth - gap * (cols - 1)) / cols;
                            // Alto propio de cada vista, con techo: antes era
                            // "pantalla ÷ filas" y con 1 o 2 partidos guardados
                            // las tarjetas quedaban enormes y vacías.
                            final fill = ((box.maxHeight - 12) - gap * (rows - 1)) / rows;
                            final h = fill.clamp(_view == 2 ? 190.0 : 130.0, _view == 2 ? 200.0 : 160.0); // mínimos con la letra de 11
                            final compact = _view != 2;
                            return RefreshIndicator(
                              color: AppColors.scorifyMint,
                              onRefresh: _loadAll,
                              child: GridView.builder(
                                physics: const AlwaysScrollableScrollPhysics(),
                                padding: const EdgeInsets.only(bottom: 12),
                                itemCount: favs.length,
                                gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                                  crossAxisCount: cols,
                                  mainAxisSpacing: gap,
                                  crossAxisSpacing: gap,
                                  childAspectRatio: w / h.clamp(120, 1000),
                                ),
                                itemBuilder: (context, i) {
                                  final f = favs[i];
                                  return FavoriteLiveCard(
                                    detail: _data[f],
                                    loading: _loading && _data[f] == null,
                                    failed: _failed.contains(f) && _data[f] == null,
                                    leaving: _leaving.contains(f),
                                    compact: compact,
                                    onRemove: () => FavoriteMatches.remove(f),
                                    onOpen: () => Navigator.pushNamed(
                                      context,
                                      AppRoutes.matchDetail,
                                      arguments: {"matchType": f.matchType, "matchId": f.matchId},
                                    ),
                                  );
                                },
                              ),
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

class _ViewSelector extends StatelessWidget {
  final int value;
  final ValueChanged<int> onChanged;
  const _ViewSelector({required this.value, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(3),
      decoration: panelBox(),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final v in const [2, 4, 6])
            TapFeedback(
              onTap: () {
                onChanged(v);
              },
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                decoration: selectedPillDecoration(v == value),
                child: Text(
                  "$v",
                  style: TextStyle(
                    fontFamily: AppTypography.body,
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: v == value ? AppColors.scorifyText : AppColors.scorifyTextMuted,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _Empty extends StatelessWidget {
  const _Empty();

  @override
  Widget build(BuildContext context) {
    // Sin tarjeta, entre dos líneas (como la web).
    return Align(
      alignment: Alignment.topCenter,
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 40),
        decoration: BoxDecoration(border: Border.symmetric(horizontal: BorderSide(color: AppColors.scorifyHairline))),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 48,
              height: 48,
              decoration: BoxDecoration(color: AppColors.scorifyNegative.withValues(alpha: 0.12), shape: BoxShape.circle),
              child: Icon(Icons.favorite_rounded, size: 22, color: AppColors.scorifyNegative),
            ),
            const SizedBox(height: 12),
            Text("Todavía no sigues partidos", style: AppTypography.sectionTitle),
            const SizedBox(height: 6),
            Text(
              "Abre un partido y toca ♥ para verlo en vivo aquí.",
              textAlign: TextAlign.center,
              style: TextStyle(fontFamily: AppTypography.body, fontSize: 14, color: AppColors.scorifyTextMuted),
            ),
          ],
        ),
      ),
    );
  }
}

/// Marcador de un partido guardado.
class FavoriteLiveCard extends StatelessWidget {
  final MatchDetail? detail;
  final bool loading;
  final bool failed;
  final bool leaving;
  final bool compact;
  final VoidCallback onRemove;
  final VoidCallback onOpen;

  const FavoriteLiveCard({
    required this.detail,
    required this.loading,
    required this.failed,
    required this.leaving,
    required this.compact,
    required this.onRemove,
    required this.onOpen,
  });

  @override
  Widget build(BuildContext context) {
    final d = detail;
    return CardBorder(child: DecoratedBox(decoration: BoxDecoration(gradient: AppColors.cardGradient, borderRadius: BorderRadius.circular(Panel.radius)), child: Material(
      color: Colors.transparent,
      borderRadius: BorderRadius.circular(Panel.radius),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: d == null ? null : onOpen,
        child: Padding(
          padding: EdgeInsets.all(compact ? 10 : 14),
          child: d == null
              ? Center(
                  child: loading
                      ? SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2, color: AppColors.scorifyMint))
                      : Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(failed ? "No se pudo cargar" : "", style: AppTypography.bodyMuted.copyWith(fontSize: 12)),
                            TextButton(onPressed: onRemove, child: const Text("Quitar")),
                          ],
                        ),
                )
              : _content(d),
        ),
      ),
    )));
  }

  /// Set terminado: alguien llegó a 11 (o 21) con 2 de diferencia.
  static bool _closed(MatchDetail d, int x, int y) {
    final pts = d.pointsPerSet == 21 ? 21 : 11;
    return (x >= pts || y >= pts) && (x - y).abs() >= 2;
  }

  Widget _content(MatchDetail d) {
    final done = d.status == "played" || d.status == "walkover";
    final sets = d.setScores ?? const [];
    final closed = [for (final x in sets) if (_closed(d, x.p1, x.p2)) x];
    final open = sets.isNotEmpty && !_closed(d, sets.last.p1, sets.last.p2) ? sets.last : null;
    // En juego = en mesa o con marcador en vivo (el árbitro ya anotó algo).
    final live = !done && (d.tableNumber != null || sets.isNotEmpty);
    final w1 = closed.where((x) => x.p1 > x.p2).length, w2 = closed.length - w1;
    final setNo = closed.length + 1;
    final (pill, pillBg, pillFg) = done
        ? ("Final", AppColors.scorifySurface2, AppColors.scorifyText)
        : live
            ? (d.tableNumber != null ? "EN VIVO · MESA ${d.tableNumber}" : "EN VIVO", AppColors.scorifyNegative, Colors.white)
            : ("Por jugar", AppColors.scorifySurface2, AppColors.scorifyTextMuted);
    final stage = [
      d.categoryType,
      if (d.groupName != null) groupLabel(d.groupName) else if (d.round != null) matchRoundLabel(d.round!, d.totalRounds),
    ].join(" · ");
    final winner = !done ? null : (d.winnerId == d.player1Id ? 1 : (d.winnerId == d.player2Id ? 2 : null));

    // Qué está pasando, en palabras: "Set 2 · Thiago gana 4-2", "Comienza el set 3"…
    String? status;
    if (live) {
      // Solo qué set se juega: el marcador ya dice quién va ganando (antes
      // "Set 2 · Thiago va 4-2" repetía lo mismo que los números).
      status = open == null
          ? (closed.isEmpty ? "Por comenzar · Mejor de ${d.bestOfSets}" : "Comienza el set $setNo")
          : "Set $setNo en juego";
      final to = d.liveTimeout?.text(d.player1Name, d.player2Name);
      if (to != null) status = "⏱ $to · $status";
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Align(
                alignment: Alignment.centerLeft,
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(color: pillBg, borderRadius: BorderRadius.circular(Panel.radius)),
                  child: Row(mainAxisSize: MainAxisSize.min, children: [
                    if (live) ...[LiveDot(color: pillFg, size: 6), const SizedBox(width: 5)],
                    Flexible(
                      child: Text(
                        pill,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontFamily: AppTypography.body, fontSize: 11, fontWeight: FontWeight.w700, letterSpacing: 0.3, color: pillFg),
                      ),
                    ),
                  ]),
                ),
              ),
            ),
            InkResponse(
              onTap: onRemove,
              radius: 16,
              child: Icon(Icons.favorite_rounded, size: 18, color: AppColors.scorifyNegative),
            ),
          ],
        ),
        SizedBox(height: compact ? 5 : 8),
        // Campeonato en negrita y categoría · fase en la misma línea (dos
        // líneas no cabían en la vista de 2 y el marcador se cortaba abajo).
        Text.rich(
          TextSpan(children: [
            if (!compact)
              TextSpan(
                text: "${d.tournamentName} · ",
                style: TextStyle(fontWeight: FontWeight.w700, color: AppColors.scorifyInk),
              ),
            TextSpan(text: stage),
          ]),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: AppTypography.bodyMuted.copyWith(fontSize: compact ? 11 : 12.5),
        ),
        SizedBox(height: compact ? 4 : 6),
        Expanded(
          child: Center(
            child: live
                ? _LiveScore(
            p1: d.player1Name,
            p2: d.player2Name,
            sets1: w1,
            sets2: w2,
            open: open == null ? null : (open.p1, open.p2),
            setNo: setNo,
            compact: compact,
          )
                : _ResultBoard(
                    p1: d.player1Name,
                    p2: d.player2Name,
                    sets1: done ? d.setsPlayer1 : null,
                    sets2: done ? d.setsPlayer2 : null,
                    winner: winner,
                    wo: d.status == "walkover",
                    // En la vista de 4 o 6 no caben los puntos de cada set.
                    setScores: compact || !done ? const [] : [for (final x in sets) (x.p1, x.p2)],
                    compact: compact,
                  ),
          ),
        ),
        if (status != null) ...[
          SizedBox(height: compact ? 4 : 8),
          Row(
            children: [
              Container(
                width: 6,
                height: 6,
                decoration: BoxDecoration(color: AppColors.scorifyNegative, shape: BoxShape.circle),
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  status,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontFamily: AppTypography.body, fontSize: compact ? 11 : 12.5, fontWeight: FontWeight.w600, color: AppColors.scorifyText),
                ),
              ),
            ],
          ),
        ],
        if (leaving) ...[
          const SizedBox(height: 4),
          Text(
            "Terminó · se quitará en unos segundos",
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: AppTypography.bodyMuted.copyWith(fontSize: 11, color: AppColors.scorifyButterfly),
          ),
        ],
      ],
    );
  }
}

/// Marcador en vivo: un renglón por jugador con sus sets ganados (cuadrito)
/// y los puntos del set en juego en grande (el que va ganando, resaltado).
class _LiveScore extends StatelessWidget {
  final String p1, p2;
  final int sets1, sets2;
  final (int, int)? open;
  final int setNo;
  final bool compact;
  const _LiveScore({
    required this.p1,
    required this.p2,
    required this.sets1,
    required this.sets2,
    required this.open,
    required this.setNo,
    required this.compact,
  });

  @override
  Widget build(BuildContext context) {
    final box = compact ? 22.0 : 28.0;
    final ptsW = compact ? 34.0 : 46.0;
    // Columna angosta: en una sola línea; si no cabe, se achica solo aquí
    // (antes "SETS" se partía en "SET / S" y la tarjeta se desbordaba).
    Widget head(String t, double w) => SizedBox(
          width: w,
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(t,
                maxLines: 1,
                softWrap: false,
                textAlign: TextAlign.center,
                style: TextStyle(fontFamily: AppTypography.body, fontSize: 11, letterSpacing: 0.3, fontWeight: FontWeight.w700, color: AppColors.scorifyTextMuted)),
          ),
        );
    Widget row(String name, int sets, int? pts, bool leads) => Padding(
          padding: EdgeInsets.symmetric(vertical: compact ? 2 : 3),
          child: Row(
            children: [
              Expanded(
                child: Text(name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontFamily: AppTypography.body,
                      fontSize: compact ? 12 : 14.5,
                      fontWeight: leads ? FontWeight.w800 : FontWeight.w600,
                      color: AppColors.scorifyText,
                    )),
              ),
              Container(
                width: box,
                height: box,
                alignment: Alignment.center,
                decoration: BoxDecoration(color: AppColors.scorifySurface3, borderRadius: BorderRadius.circular(6)),
                child: ScoreBump("$sets",
                    style: TextStyle(fontFamily: AppTypography.display, fontSize: compact ? 12 : 14, fontWeight: FontWeight.w800, color: AppColors.scorifyText)),
              ),
              const SizedBox(width: 8),
              SizedBox(
                width: ptsW,
                child: ScoreBump(pts == null ? "–" : "$pts",
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontFamily: AppTypography.display,
                      fontSize: compact ? 18 : 26,
                      height: 1.05,
                      fontWeight: FontWeight.w800,
                      color: leads ? AppColors.scorifyButterfly : AppColors.scorifyText, // lima = va ganando (rojo era "perder")
                    )),
              ),
            ],
          ),
        );
    final o = open;
    // Mismo panel que el resultado final (las dos tarjetas se ven iguales).
    return Container(
      padding: EdgeInsets.symmetric(horizontal: compact ? 8 : 12, vertical: compact ? 3 : 5),
      decoration: BoxDecoration(color: AppColors.scorifySurface2.withValues(alpha: 0.6), borderRadius: BorderRadius.circular(12)),
      child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(children: [const Spacer(), head("SETS", box), const SizedBox(width: 8), head("PUNTOS", ptsW)]),
        row(p1, sets1, o?.$1, o != null && o.$1 > o.$2),
        row(p2, sets2, o?.$2, o != null && o.$2 > o.$1),
      ],
      ),
    );
  }
}

/// Inicio: los partidos guardados (♥) en vivo, a la vista sin entrar a
/// "Partidos guardados". Muestra hasta [max] tarjetas y se refresca cada 4 s.
class SavedMatchesLive extends StatefulWidget {
  final List<FavoriteMatch> favs;
  final int max;
  const SavedMatchesLive({super.key, required this.favs, this.max = 2});

  @override
  State<SavedMatchesLive> createState() => _SavedMatchesLiveState();
}

class _SavedMatchesLiveState extends State<SavedMatchesLive> {
  final _api = PlayerApi();
  final Map<FavoriteMatch, MatchDetail> _data = {};
  Timer? _timer;

  List<FavoriteMatch> get _shown => widget.favs.reversed.take(widget.max).toList();

  @override
  void initState() {
    super.initState();
    _load();
    _timer = Timer.periodic(const Duration(seconds: 3), (_) => _load());
  }

  @override
  void didUpdateWidget(covariant SavedMatchesLive old) {
    super.didUpdateWidget(old);
    if (old.favs != widget.favs) _load();
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _load() async {
    final shown = _shown;
    try {
      final all = await _api.getMatchDetails([for (final f in shown) (f.matchType, f.matchId)]);
      for (final f in shown) {
        final d = all["${f.matchType}:${f.matchId}"];
        if (d != null) _data[f] = d;
      }
    } catch (_) {}
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        for (final f in _shown) ...[
          SizedBox(
            // 190: con la letra mínima de 11 ya no cabía en 178 (se desbordaba 6 px).
            height: 204, // el marcador en vivo (sets + puntos) necesita algo más que el final
            child: FavoriteLiveCard(
              detail: _data[f],
              loading: _data[f] == null,
              failed: false,
              leaving: false,
              compact: false,
              onRemove: () => FavoriteMatches.remove(f),
              onOpen: () => Navigator.pushNamed(
                context,
                AppRoutes.matchDetail,
                arguments: {"matchType": f.matchType, "matchId": f.matchId},
              ),
            ),
          ),
          const SizedBox(height: 10),
        ],
      ],
    );
  }
}

/// Resultado (o "por jugar") en un panel propio: el ganador con su cuadro de
/// sets en lima y el nombre fuerte; el otro apagado. Los puntos de cada set
/// en columnas, resaltando quién ganó cada uno.
class _ResultBoard extends StatelessWidget {
  final String p1, p2;
  final int? sets1, sets2;
  final int? winner;
  final bool wo;
  final List<(int, int)> setScores;
  final bool compact;
  const _ResultBoard({
    required this.p1,
    required this.p2,
    required this.sets1,
    required this.sets2,
    required this.winner,
    required this.wo,
    required this.setScores,
    required this.compact,
  });

  @override
  Widget build(BuildContext context) {
    Widget row(int side) {
      final name = side == 1 ? p1 : p2;
      final sets = side == 1 ? sets1 : sets2;
      final won = winner == side;
      final lost = winner != null && !won;
      final chip = compact ? 22.0 : 28.0;
      return Padding(
        padding: EdgeInsets.symmetric(vertical: compact ? 4 : 6),
        child: Row(children: [
          Expanded(
            child: Text(
              name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontFamily: AppTypography.body,
                fontSize: compact ? 12.5 : 14.5,
                fontWeight: won ? FontWeight.w800 : FontWeight.w600,
                color: lost ? AppColors.scorifyTextMuted : AppColors.scorifyInk,
              ),
            ),
          ),
          for (final s in setScores)
            SizedBox(
              width: 26,
              child: Text(
                "${side == 1 ? s.$1 : s.$2}",
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontFamily: AppTypography.body,
                  fontSize: 13,
                  fontWeight: (side == 1 ? s.$1 > s.$2 : s.$2 > s.$1) ? FontWeight.w800 : FontWeight.w500,
                  color: (side == 1 ? s.$1 > s.$2 : s.$2 > s.$1) ? AppColors.scorifyInk : AppColors.scorifyTextFaint,
                ),
              ),
            ),
          if (sets != null) ...[
          SizedBox(width: setScores.isEmpty ? 8 : 10),
          Container(
            width: chip,
            height: chip,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: won ? AppColors.scorifyButterfly : AppColors.scorifySurface3,
              borderRadius: BorderRadius.circular(8),
            ),
            child: Text(
              wo && won ? "W.O." : "$sets",
              style: TextStyle(
                fontFamily: AppTypography.display,
                fontSize: wo && won ? 9 : (compact ? 13 : 16),
                fontWeight: FontWeight.w800,
                color: won ? AppColors.scorifyOnButterfly : (lost ? AppColors.scorifyTextMuted : AppColors.scorifyInk),
              ),
            ),
          ),
          ],
        ]),
      );
    }

    return Container(
      padding: EdgeInsets.symmetric(horizontal: compact ? 8 : 12, vertical: compact ? 2 : 4),
      decoration: BoxDecoration(
        color: AppColors.scorifySurface2.withValues(alpha: 0.6),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        row(1),
        // Sin empezar: "vs" entre los dos (antes cuadritos con "–" que no decían nada).
        if (sets1 == null && sets2 == null)
          Row(children: [
            Expanded(child: Divider(height: 1, thickness: 1, color: AppColors.scorifyHairline)),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8),
              child: Text("VS", style: TextStyle(fontFamily: AppTypography.body, fontSize: 10.5, fontWeight: FontWeight.w800, letterSpacing: 1, color: AppColors.scorifyTextFaint)),
            ),
            Expanded(child: Divider(height: 1, thickness: 1, color: AppColors.scorifyHairline)),
          ])
        else
          Divider(height: 1, thickness: 1, color: AppColors.scorifyHairline),
        row(2),
      ]),
    );
  }
}
