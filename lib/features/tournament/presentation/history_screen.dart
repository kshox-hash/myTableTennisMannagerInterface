import "package:myttmi/core/ui/page_lights.dart";
import "package:myttmi/core/ui/edge_to_edge.dart";
import "package:myttmi/features/shell/app_shell.dart";
import "package:myttmi/features/home/widget/ef_nav_bar.dart";
import "package:flutter/material.dart";
import "package:myttmi/core/ui/stagger_in.dart";
import "package:myttmi/core/constants/app_colors.dart";
import "package:myttmi/core/storage/session_storage.dart";
import "package:myttmi/core/ui/list_states.dart";
import "package:myttmi/core/ui/match_list.dart";
import "package:myttmi/core/constants/app_typography.dart";
import "package:myttmi/features/stats/models/performance_model.dart";
import "package:myttmi/core/ui/prism_background.dart";
import "package:myttmi/core/ui/top_header.dart";
import "package:myttmi/features/player/api/player_api.dart";
import "package:myttmi/features/player/models/tournament_match_model.dart";

class HistoryScreen extends StatefulWidget {
  /// Dentro de la sección "Mi juego" (sin pantalla propia ni título).
  final bool embedded;
  const HistoryScreen({super.key, this.embedded = false});

  @override
  State<HistoryScreen> createState() => _HistoryScreenState();
}

// Historial con scroll infinito: de a 30 partidos, los siguientes al llegar
// al final. Antes pedía los últimos 50 y no había forma de ver más atrás
// (quien juega todos los fines de semana los junta en un par de meses).
class _HistoryScreenState extends State<HistoryScreen> {
  static const _pageSize = 30;
  final _api = PlayerApi();
  final List<PlayerMatchHistoryItem> _items = [];
  String? _myId;
  bool _loading = false;
  bool _hasMore = true;
  String? _error;
  // Totales para el resumen de arriba (no dependen de cuántos se cargaron).
  WonLost? _stats;

  @override
  void initState() {
    super.initState();
    _refresh();
    // Los mismos números que Rendimiento (todos los partidos reales).
    _api.getPerformance().then((p) {
      if (mounted) setState(() => _stats = p.matches);
    }).catchError((_) {});
  }

  // La lista usa el scroll del NestedScrollView (el título sube con ella):
  // el "cerca del final" se detecta con la notificación de scroll.
  bool _onScroll(ScrollNotification n) {
    if (n.depth == 0 && n.metrics.axis == Axis.vertical && n.metrics.pixels >= n.metrics.maxScrollExtent - 400) _loadMore();
    return false;
  }

  Future<void> _refresh() async {
    _myId ??= await SessionStorage().getUserId();
    setState(() {
      _items.clear();
      _hasMore = true;
      _error = null;
    });
    await _loadMore();
  }

  Future<void> _loadMore() async {
    final id = _myId;
    if (_loading || !_hasMore || id == null || id.isEmpty) {
      if (id == null || id.isEmpty) setState(() => _hasMore = false);
      return;
    }
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final page = await _api.getPlayerMatchHistory(id, limit: _pageSize, offset: _items.length);
      if (!mounted) return;
      setState(() {
        _items.addAll(page);
        _hasMore = page.length == _pageSize;
      });
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (widget.embedded) {
      return Padding(
        padding: EdgeInsets.zero,
        child: ScrollingHeaderPage(sidePadding: 16, header: const [SizedBox(height: 14)], body: _body()),
      );
    }
    return Scaffold(
      backgroundColor: AppColors.scorifyBg,
      body: PrismBackground(
        lights: PageLights.juego,
        child: SafeArea(
          bottom: false,
          child: Padding(
            padding: EdgeInsets.zero,
            child: ScrollingHeaderPage(
              sidePadding: 16,
              header: const [SizedBox(height: 16), TopHeader(title: "Historial"), SizedBox(height: 14)],
              body: _body(),
            ),
          ),
        ),
      ),
    );
  }

  Widget _body() {
    if (_items.isEmpty && _loading) return const LoadingState();
    if (_items.isEmpty && _error != null) {
      return ListView(children: [ErrorStateView(message: "No pudimos cargar tu historial.\n$_error", onRetry: _refresh)]);
    }
    if (_items.isEmpty) {
      return ListView(
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 40),
            child: EmptyState(
              icon: Icons.history_rounded,
              message: "Todavía no has jugado ningún partido.",
              actionLabel: "Buscar campeonatos",
              onAction: () => AppShellScope.of(context)?.switchTab(3, link: true),
            ),
          ),
        ],
      );
    }
    final st = _stats;
    Widget stat(String v, String l, Color c) => Expanded(
          child: Column(
            children: [
              Text(v, style: TextStyle(fontFamily: AppTypography.body, fontSize: 24, fontWeight: FontWeight.w600, color: c)),
              Text(l,
                  style: TextStyle(fontFamily: AppTypography.body, fontSize: 11, fontWeight: FontWeight.w500, letterSpacing: 0.3, color: AppColors.scorifyTextMuted)),
            ],
          ),
        );
    Widget sep() => Container(width: 1, height: 36, color: AppColors.scorifyInk.withValues(alpha: 0.10));
    return RefreshIndicator(
      color: AppColors.scorifyMint,
      onRefresh: _refresh,
      child: NotificationListener<ScrollNotification>(
        onNotification: _onScroll,
        // Meses de borde a borde (estilo lista).
        child: BleedClip(child: ListView(
        clipBehavior: Clip.none,
        physics: const AlwaysScrollableScrollPhysics(),
        padding: EdgeInsets.only(bottom: EFBottomNav.scrollBottom(context)),
        children: staggerChildren([
          // Resumen: datos neutros en blanco; verde solo ganados, rojo perdidos.
          if (st != null) ...[
            Row(
              children: [
                stat("${st.total}", "Partidos", AppColors.scorifyText),
                sep(),
                stat("${st.won}", "Ganados", AppColors.scorifyButterfly),
                sep(),
                stat("${st.lost}", "Perdidos", AppColors.scorifyNegative),
              ],
            ),
            const SizedBox(height: 16),
          ],
          ...matchesByMonth(context, _items, _myId, flat: true),
          if (_loading)
            Padding(
              padding: EdgeInsets.symmetric(vertical: 16),
              child: Center(child: SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2.4, color: AppColors.scorifyMint))),
            )
          else if (_error != null)
            TextButton(onPressed: _loadMore, child: const Text("No se pudieron cargar más. Reintentar")),
        ]),
        )),
      ),
    );
  }
}
