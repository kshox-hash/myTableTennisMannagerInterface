import "package:myttmi/core/ui/effects.dart";
import "package:myttmi/features/home/widget/ef_nav_bar.dart";
import "package:myttmi/core/ui/panel_style.dart";
import "package:myttmi/core/ui/page_skeleton.dart";
import "package:myttmi/core/ui/stagger_in.dart";
import "package:myttmi/core/ui/app_button.dart";
import "package:flutter/material.dart";
import "package:myttmi/routes/cyber_page_route.dart";
import "package:myttmi/core/constants/app_colors.dart";
import "package:myttmi/core/constants/app_typography.dart";
import "package:myttmi/core/ui/list_states.dart";
import "package:myttmi/core/ui/top_header.dart";
import "package:myttmi/features/tournament/api/tournament_api.dart";
import "package:myttmi/features/tournament/presentation/tournament_detail_screen.dart";
import "package:myttmi/features/tournament/models/tournament_model.dart";
import "package:myttmi/features/shell/tab_auto_refresh.dart";

// Misma estructura que /tournaments de la web: buscador + región + "Buscar",
// chips Todos/Activos/No activos y tarjetas con estado, lugar y datos.

// Regiones (no ciudades): el torneo guarda la región ("Metropolitana de
// Santiago"), así que filtrar por ciudad nunca encontraba nada.
const List<String> _chileRegions = [
  "Arica y Parinacota",
  "Tarapacá",
  "Antofagasta",
  "Atacama",
  "Coquimbo",
  "Valparaíso",
  "Metropolitana de Santiago",
  "O'Higgins",
  "Maule",
  "Ñuble",
  "Biobío",
  "La Araucanía",
  "Los Ríos",
  "Los Lagos",
  "Aysén",
  "Magallanes",
];

enum _Status { upcoming, ongoing, finished, unknown }

// Primero manda el avance real de las categorías: si alguna ya salió de
// inscripciones está "En curso", y si todas terminaron está "Finalizado".
// Sin avance, se decide por la fecha.
_Status _statusOf(Tournament t) {
  final cats = t.categories;
  if (cats.isNotEmpty && cats.every((c) => c.phase == "finished")) return _Status.finished;
  if (cats.any((c) => c.phase != "enrollment")) return _Status.ongoing;
  final d = DateTime.tryParse(t.eventDate ?? "");
  if (d == null) return _Status.unknown;
  final now = DateTime.now();
  final today = DateTime(now.year, now.month, now.day);
  final event = DateTime(d.year, d.month, d.day);
  if (event == today) return _Status.ongoing;
  return event.isAfter(today) ? _Status.upcoming : _Status.finished;
}

// Los filtros son los mismos estados del chip de cada tarjeta; "Sin fecha"
// cuenta como próximo.
enum _ActiveFilter { all, upcoming, ongoing, finished }

// "Sáb 21 nov" (más legible que "21-11-2026"); el año solo si no es el actual.
const _wd = ["Lun", "Mar", "Mié", "Jue", "Vie", "Sáb", "Dom"];
const _mo = ["ene", "feb", "mar", "abr", "may", "jun", "jul", "ago", "sep", "oct", "nov", "dic"];
String _formatDate(String date) {
  final d = DateTime.tryParse(date);
  if (d == null) return date;
  final year = d.year == DateTime.now().year ? "" : " ${d.year}";
  return "${_wd[d.weekday - 1]} ${d.day} ${_mo[d.month - 1]}$year";
}

/// Campeonato de varios días: "Sáb 14 al Dom 15 nov".
String _formatRange(String start, String? end) {
  if (end == null || end == start) return _formatDate(start);
  final a = DateTime.tryParse(start), b = DateTime.tryParse(end);
  if (a == null || b == null) return _formatDate(start);
  if (a.month == b.month && a.year == b.year) return "${_wd[a.weekday - 1]} ${a.day} al ${_formatDate(end)}";
  return "${_formatDate(start)} al ${_formatDate(end)}";
}

class TournamentsScreen extends StatefulWidget {
  /// Dentro de la sección "Campeonatos" (el título lo pone la sección).
  final bool embedded;
  const TournamentsScreen({super.key, this.embedded = false});

  @override
  State<TournamentsScreen> createState() => _TournamentsScreenState();
}

class _TournamentsScreenState extends State<TournamentsScreen>
    with TabAutoRefreshMixin<TournamentsScreen> {
  @override
  int get tabIndex => 3;

  @override
  // Al volver a la pestaña se actualiza en silencio (sin esqueleto): se ve lo
  // que había y se reemplaza cuando llegan los datos nuevos.
  void onTabActivated() => _reload(silent: true);

  late final TournamentApi api;
  final ScrollController _scrollController = ScrollController();
  final TextEditingController _searchCtrl = TextEditingController();

  String? _region; // null = todas
  String _query = "";
  _ActiveFilter _activeFilter = _ActiveFilter.all;

  List<Tournament> _items = [];
  int _page = 1;
  int _totalPages = 1;
  bool _loading = true;
  // Primera carga: esqueleto de la pestaña entera (no solo de la lista).
  bool _loadedOnce = false;
  bool _loadingMore = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    api = TournamentApi();
    _scrollController.addListener(_onScroll);
    _reload();
  }

  @override
  void dispose() {
    _scrollController.removeListener(_onScroll);
    _scrollController.dispose();
    _searchCtrl.dispose();
    super.dispose();
  }

  void _onScroll() {
    if (!_scrollController.hasClients) return;
    final threshold = _scrollController.position.maxScrollExtent - 300;
    if (_scrollController.position.pixels >= threshold) {
      _loadMore();
    }
  }

  Future<void> _reload({bool silent = false}) async {
    setState(() {
      if (!silent) _loading = true;
      _error = null;
    });
    try {
      final result = await api.fetchTournaments(
        q: _query,
        city: _region,
        page: 1,
      );
      if (!mounted) return;
      setState(() {
        _items = result.items;
        _page = result.page;
        _totalPages = result.totalPages;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = e.toString());
    } finally {
      if (mounted) {
        setState(() {
          _loading = false;
          _loadedOnce = true;
        });
      }
    }
  }

  Future<void> _loadMore() async {
    if (_loadingMore || _loading || _page >= _totalPages) return;
    setState(() => _loadingMore = true);
    try {
      final result = await api.fetchTournaments(
        q: _query,
        city: _region,
        page: _page + 1,
      );
      if (!mounted) return;
      setState(() {
        _items = [..._items, ...result.items];
        _page = result.page;
        _totalPages = result.totalPages;
      });
    } catch (_) {
      // Silencioso: si falla cargar la próxima página, el usuario sigue
      // viendo lo que ya tiene y puede reintentar haciendo scroll de nuevo.
    } finally {
      if (mounted) setState(() => _loadingMore = false);
    }
  }

  Future<void> _loadAll() async {
    for (var guard = 0; guard < 20 && mounted && _page < _totalPages; guard++) {
      await _loadMore();
    }
  }

  void _search() {
    FocusScope.of(context).unfocus();
    _query = _searchCtrl.text.trim();
    _reload();
  }

  void _onSelectRegion(String? region) {
    setState(
      () => _region = (region == null || region.isEmpty) ? null : region,
    );
    _reload();
  }

  List<Tournament> get _visible => _items.where((t) {
    final s = _statusOf(t);
    return switch (_activeFilter) {
      _ActiveFilter.all => true,
      _ActiveFilter.upcoming => s == _Status.upcoming || s == _Status.unknown,
      _ActiveFilter.ongoing => s == _Status.ongoing,
      _ActiveFilter.finished => s == _Status.finished,
    };
  }).toList();

  @override
  Widget build(BuildContext context) {
    if (!_loadedOnce) return const PageSkeleton();
    final visible = _visible;
    // El título va dentro de la lista: sube con el contenido al hacer scroll.
    // Encabezado y filtros con margen; los campeonatos son filas de lista de
    // borde a borde (sin tarjetas).
    Widget pad(Widget w) => Padding(padding: const EdgeInsets.symmetric(horizontal: 16), child: w);
    return Padding(
      padding: EdgeInsets.zero,
      child: RefreshIndicator(
              color: AppColors.scorifyMint,
              onRefresh: _reload,
              child: ListView(
                controller: _scrollController,
                physics: const AlwaysScrollableScrollPhysics(),
                padding: EdgeInsets.only(top: 16, bottom: EFBottomNav.scrollBottom(context)),
                children: [
                  if (!widget.embedded) ...[
                    pad(const TopHeader(title: "Campeonatos", showBack: false)),
                    const SizedBox(height: 14),
                  ],
                  ...staggerChildren([
                  // Sin la frase "Descubre tu próximo campeonato…" y sin la
                  // segunda fila de pestañas (Todos/Próximos/…): el estado va
                  // en un selector junto a la región (como la web).
                  pad(_filtersCard()),
                  const SizedBox(height: 14),
                  if (_loading)
                    const Padding(
                      padding: EdgeInsets.only(top: 40),
                      child: LoadingState(),
                    )
                  else if (_error != null)
                    pad(ErrorStateView(
                      message: "No pudimos cargar los campeonatos.\n$_error",
                      onRetry: _reload,
                    ))
                  else if (visible.isEmpty)
                    pad(const Padding(
                      padding: EdgeInsets.only(top: 24),
                      child: EmptyState(
                        icon: Icons.emoji_events_rounded,
                        message: "No hay campeonatos con ese filtro.",
                      ),
                    ))
                  else
                    for (final (i, t) in visible.indexed) ...[
                      _TournamentCard(
                        first: i == 0,
                        tournament: t,
                        onTap: () => Navigator.push(
                          context,
                          CyberPageRoute(
                            builder: (_) =>
                                TournamentDetailScreen(tournament: t),
                          ),
                        ),
                      ),
                    ],
                  if (_loadingMore)
                    Padding(
                      padding: EdgeInsets.symmetric(vertical: 20),
                      child: Center(
                        child: CircularProgressIndicator(
                          color: AppColors.scorifyMint,
                        ),
                      ),
                    ),
                  ]),
                ],
              ),
      ),
    );
  }

  // Sin tarjeta: el buscador va suelto, como el resto de la lista.
  Widget _filtersCard() {
    return Padding(
      padding: EdgeInsets.zero,
      child: Column(
        children: [
          Row(children: [
            Expanded(
              child: TextField(
                controller: _searchCtrl,
                textInputAction: TextInputAction.search,
                onSubmitted: (_) => _search(),
                style: AppTypography.bodyText,
                decoration: _inputDeco(
                  hint: "Buscar por nombre, región o categoría…",
                ),
              ),
            ),
            const SizedBox(width: 10),
            AppButton(label: "Buscar", onPressed: _search, height: 46, expand: false),
          ]),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: DropdownButtonFormField<String>(
                  initialValue: _region ?? "",
                  isExpanded: true,
                  dropdownColor: AppColors.scorifyDeep,
                  borderRadius: BorderRadius.circular(Panel.radius),
                  icon: Icon(
                    Icons.keyboard_arrow_down_rounded,
                    color: AppColors.scorifyTextMuted,
                  ),
                  style: AppTypography.bodyText,
                  decoration: _inputDeco(),
                  items: [
                    // Una sola línea: en celulares angostos "Todas las regiones"
                    // bajaba a una segunda línea y quedaba cortada.
                    const DropdownMenuItem(
                      value: "",
                      // Se achica un poco si no cabe, en vez de cortarse ("Todas las regio…").
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerLeft,
                        child: Text("Todas las regiones", maxLines: 1),
                      ),
                    ),
                    ..._chileRegions.map(
                      (r) => DropdownMenuItem(
                        value: r,
                        child: Text(r, maxLines: 1, overflow: TextOverflow.ellipsis),
                      ),
                    ),
                  ],
                  onChanged: _onSelectRegion,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: DropdownButtonFormField<_ActiveFilter>(
                  initialValue: _activeFilter,
                  isExpanded: true,
                  dropdownColor: AppColors.scorifyDeep,
                  borderRadius: BorderRadius.circular(Panel.radius),
                  icon: Icon(Icons.keyboard_arrow_down_rounded, color: AppColors.scorifyTextMuted),
                  style: AppTypography.bodyText,
                  decoration: _inputDeco(),
                  items: [
                    for (final e in _filterLabels.entries)
                      DropdownMenuItem(value: e.key, child: Text(e.value, maxLines: 1, overflow: TextOverflow.ellipsis)),
                  ],
                  onChanged: (k) {
                    if (k != null) _setFilter(k);
                  },
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  static const _filterLabels = {
    _ActiveFilter.all: "Todos los estados",
    _ActiveFilter.upcoming: "Próximos",
    _ActiveFilter.ongoing: "En curso",
    _ActiveFilter.finished: "Finalizados",
  };

  void _setFilter(_ActiveFilter k) {
    setState(() => _activeFilter = k);
    // El filtro trabaja sobre lo cargado: con un filtro, se traen
    // todas las páginas (si no, "Finalizados" salía vacío porque
    // los terminados quedan al final de la lista).
    if (k != _ActiveFilter.all) _loadAll();
  }

  InputDecoration _inputDeco({String? hint}) {
    final border = OutlineInputBorder(
      borderRadius: BorderRadius.circular(Panel.radius),
      borderSide: BorderSide.none,
    );
    return InputDecoration(
      hintText: hint,
      hintStyle: AppTypography.bodyMuted,
      isDense: true,
      filled: true,
      fillColor: AppColors.scorifyInput,
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
      border: border,
      enabledBorder: border,
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(Panel.radius),
        borderSide: BorderSide(color: AppColors.scorifyMint, width: 1.4),
      ),
    );
  }
}


class _TournamentCard extends StatelessWidget {
  final Tournament tournament;
  final VoidCallback onTap;

  /// La primera fila lleva también la línea de arriba.
  final bool first;
  const _TournamentCard({required this.tournament, required this.onTap, this.first = false});

  @override
  Widget build(BuildContext context) {
    final t = tournament;
    final status = _statusOf(t);
    final enrolled = t.categories.fold<int>(0, (s, c) => s + c.enrolledCount);
    final allFinite =
        t.categories.isNotEmpty && t.categories.every((c) => c.quotas != null);
    final quota = allFinite
        ? t.categories.fold<int>(0, (s, c) => s + (c.quotas ?? 0))
        : null;
    final place = [
      (t.region ?? "").trim().isEmpty ? "Región sin especificar" : t.region!,
      if ((t.address ?? "").trim().isNotEmpty) t.address!,
    ].join(" · ");

    final date = DateTime.tryParse(t.eventDate ?? "");
    String day(String? d) => (d ?? "").length >= 10 ? d!.substring(0, 10) : (d ?? "");
    final multiDay = day(t.endDate).isNotEmpty && day(t.endDate) != day(t.eventDate);
    const months = ["ENE", "FEB", "MAR", "ABR", "MAY", "JUN", "JUL", "AGO", "SEP", "OCT", "NOV", "DIC"];
    final faded = status == _Status.finished;

    // Más contraste que antes (todo era gris sobre gris): bloque de fecha a
    // la izquierda, nombre en blanco fuerte, datos con ícono y el estado en
    // un chip tenue de su color en vez de celeste sólido.
    // Fila de lista de borde a borde: sin tarjeta, separada por una línea fina.
    final line = BorderSide(color: AppColors.scorifyHairline);
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        child: Ink(
          decoration: BoxDecoration(border: Border(top: first ? line : BorderSide.none, bottom: line)),
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
          child: _row(context, t, status, date, months, faded, place, multiDay, enrolled, quota),
        ),
      ),
    );
  }

  Widget _row(BuildContext context, Tournament t, _Status status, DateTime? date, List<String> months, bool faded, String place, bool multiDay, int enrolled, int? quota) {
    return Padding(
      padding: EdgeInsets.zero,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 54,
            padding: const EdgeInsets.symmetric(vertical: 8),
            decoration: BoxDecoration(
              color: AppColors.scorifySurface2,
              border: Border.all(color: AppColors.scorifyCardBorder),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Column(children: [
              Text(date != null ? months[date.month - 1] : "—",
                  style: TextStyle(
                      fontFamily: AppTypography.body,
                      fontSize: 11,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 0.8,
                      color: faded ? AppColors.scorifyTextMuted : AppColors.scorifyMint)),
              const SizedBox(height: 1),
              Text(date != null ? "${date.day}" : "?",
                  style: TextStyle(fontFamily: AppTypography.display, fontSize: 22, fontWeight: FontWeight.w800, height: 1.1, color: AppColors.scorifyInk)),
            ]),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Text(
                        t.tournamentName,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontFamily: AppTypography.display, fontSize: 16, fontWeight: FontWeight.w800, height: 1.25, color: AppColors.scorifyInk),
                      ),
                    ),
                    const SizedBox(width: 8),
                    _StatusChip(status: status),
                  ],
                ),
                const SizedBox(height: 5),
                Row(children: [
                  Icon(Icons.place_outlined, size: 14, color: AppColors.scorifyMint),
                  const SizedBox(width: 4),
                  Expanded(
                    child: Text(place,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontFamily: AppTypography.body, fontSize: 13, fontWeight: FontWeight.w500, color: AppColors.scorifyText)),
                  ),
                ]),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 14,
                  runSpacing: 4,
                  children: [
                    if (multiDay && t.eventDate != null) _Meta(icon: Icons.calendar_today_rounded, text: _formatRange(t.eventDate!, t.endDate)),
                    _Meta(icon: Icons.category_outlined, text: "${t.categories.length} ${t.categories.length == 1 ? "categoría" : "categorías"}"),
                    _Meta(icon: Icons.people_alt_outlined, text: quota != null ? "$enrolled / $quota inscritos" : "$enrolled inscritos"),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _StatusChip extends StatelessWidget {
  final _Status status;
  const _StatusChip({required this.status});

  @override
  Widget build(BuildContext context) {
    // En curso = coral (en juego, igual en toda la app), próximo = amarillo,
    // finalizado = rojo; sin fecha, gris.
    // Colores sólidos (sin transparencias).
    final (label, bg, fg, dot) = switch (status) {
      _Status.ongoing => ("En curso", AppColors.scorifyLive, AppColors.scorifyOnLive, true),
      _Status.upcoming => ("Próximo", AppColors.scorifyPending, const Color(0xFF1A1400), false),
      _Status.finished => ("Finalizado", AppColors.scorifyNegative, Colors.white, false),
      _Status.unknown => ("Sin fecha", AppColors.scorifySurface3, AppColors.scorifyText, false),
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(99)),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        if (dot) ...[
          LiveDot(color: fg, size: 6),
          const SizedBox(width: 5),
        ],
        Text(label, style: TextStyle(fontFamily: AppTypography.body, fontSize: 11.5, fontWeight: FontWeight.w800, color: fg)),
      ]),
    );
  }
}

class _Meta extends StatelessWidget {
  final String text;
  final IconData icon;
  const _Meta({required this.text, required this.icon});

  @override
  Widget build(BuildContext context) => Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: AppColors.scorifyTextMuted),
          const SizedBox(width: 4),
          Text(text, style: TextStyle(fontFamily: AppTypography.body, fontSize: 12.5, fontWeight: FontWeight.w600, color: AppColors.scorifyText)),
        ],
      );
}
