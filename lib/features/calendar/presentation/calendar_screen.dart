import "package:myttmi/core/ui/panel_style.dart";
import "package:myttmi/features/home/widget/ef_nav_bar.dart";
import "package:myttmi/core/ui/motion.dart";
import "package:myttmi/core/ui/page_skeleton.dart";
import "package:myttmi/core/ui/stagger_in.dart";
import "package:flutter/material.dart";
import "package:myttmi/core/ui/app_toast.dart";
import "package:myttmi/core/constants/app_colors.dart";
import "package:myttmi/core/constants/app_typography.dart";
import "package:myttmi/core/ui/list_states.dart";
import "package:myttmi/core/ui/top_header.dart";
import "package:myttmi/features/calendar/api/calendar_api.dart";
import "package:myttmi/features/calendar/models/calendar_event.dart";
import "package:myttmi/features/shell/tab_auto_refresh.dart";
import "package:myttmi/features/tournament/api/tournament_api.dart";
import "package:myttmi/features/tournament/presentation/tournament_detail_screen.dart";
import "package:myttmi/routes/cyber_page_route.dart";

const _months = ["Enero", "Febrero", "Marzo", "Abril", "Mayo", "Junio", "Julio", "Agosto", "Septiembre", "Octubre", "Noviembre", "Diciembre"];
const _monthsShort = ["ENE", "FEB", "MAR", "ABR", "MAY", "JUN", "JUL", "AGO", "SEP", "OCT", "NOV", "DIC"];
const _weekdays = ["lunes", "martes", "miércoles", "jueves", "viernes", "sábado", "domingo"];

TextStyle get _muted => TextStyle(
  fontFamily: AppTypography.body,
  fontSize: 12,
  fontWeight: FontWeight.w400,
  color: AppColors.scorifyTextMuted,
);

String _genderLabel(String g) => switch (g) {
      "male" => "Masculino",
      "female" => "Femenino",
      "mixed" => "Mixto",
      _ => g,
    };

class CalendarScreen extends StatefulWidget {
  /// Dentro de la sección "Campeonatos" como "Míos" (sin su título).
  final bool embedded;
  const CalendarScreen({super.key, this.embedded = false});

  @override
  State<CalendarScreen> createState() => _CalendarScreenState();
}

class _CalendarScreenState extends State<CalendarScreen> with TabAutoRefreshMixin<CalendarScreen> {
  @override
  int get tabIndex => 1;

  @override
  // Al volver a la pestaña se actualiza en silencio (sin esqueleto).
  void onTabActivated() => _reloadAll(silent: true);

  DateTime _focusedMonth = DateTime(DateTime.now().year, DateTime.now().month, 1);
  DateTime _selectedDay = DateTime.now();

  final CalendarApi _api = CalendarApi();
  final _tournamentApi = TournamentApi();

  bool _loading = false;
  // Primera carga: esqueleto de la pestaña entera (no solo del día).
  bool _loadedOnce = false;
  String? _error;
  final Map<DateTime, List<CalendarEvent>> _itemsByDay = {};

  // "Tus próximos campeonatos": desde hoy hasta 6 meses — siempre visible,
  // aunque el campeonato no caiga en el mes que se está mirando.
  List<CalendarEvent> _upcoming = [];

  @override
  void initState() {
    super.initState();
    _reloadAll();
    // Te inscribiste / anulaste en otra pantalla: el calendario se pone al día.
    TournamentApi.enrollmentsChanged.addListener(_onEnrollmentsChanged);
  }

  void _onEnrollmentsChanged() {
    if (mounted) _reloadAll(silent: true);
  }

  @override
  void dispose() {
    TournamentApi.enrollmentsChanged.removeListener(_onEnrollmentsChanged);
    super.dispose();
  }

  void _reloadAll({bool silent = false}) {
    _loadMonth(_focusedMonth, silent: silent);
    _loadUpcoming();
  }

  /// Agrupa las inscripciones por campeonato (en el orden de fecha): el
  /// primer evento de cada uno + los nombres de todas sus categorías.
  static List<(CalendarEvent, List<String>)> _byTournament(List<CalendarEvent> events) {
    final order = <String>[];
    final first = <String, CalendarEvent>{};
    final cats = <String, List<String>>{};
    for (final e in events) {
      if (!first.containsKey(e.tournamentId)) {
        order.add(e.tournamentId);
        first[e.tournamentId] = e;
      }
      final label = e.gender == "mixed" ? e.categoryName : "${e.categoryName} (${_genderLabel(e.gender)})";
      final list = cats.putIfAbsent(e.tournamentId, () => []);
      if (!list.contains(label)) list.add(label);
    }
    return [for (final id in order) (first[id]!, cats[id]!)];
  }

  Future<void> _loadUpcoming() async {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    try {
      // Desde 30 días atrás: un campeonato que se sigue jugando después de su
      // fecha (se alargó o dura más de un día) no debe desaparecer de acá.
      final events = (await _api.myEvents(from: today.subtract(const Duration(days: 30)), to: today.add(const Duration(days: 180))))
          .where((e) => !e.finished && (!e.date.isBefore(today) || e.inProgress))
          .toList();
      events.sort((a, b) => a.date.compareTo(b.date));
      if (mounted) setState(() => _upcoming = events);
    } catch (_) {
      // El error se muestra en la sección del mes; esta lista es un extra.
    }
  }

  Future<void> _loadMonth(DateTime month, {bool silent = false}) async {
    setState(() {
      if (!silent) _loading = true;
      _error = null;
    });
    final first = DateTime(month.year, month.month, 1);
    final last = DateTime(month.year, month.month + 1, 0);
    try {
      final events = await _api.myEvents(from: first, to: last);
      final map = <DateTime, List<CalendarEvent>>{};
      for (final e in events) {
        map.putIfAbsent(_dayKey(e.date), () => []).add(e);
      }
      if (!mounted) return;
      setState(() {
        _itemsByDay
          ..clear()
          ..addAll(map);
      });
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    } finally {
      if (mounted) {
        setState(() {
          _loading = false;
          _loadedOnce = true;
        });
      }
    }
  }

  void _goMonth(int delta) {
    setState(() {
      _focusedMonth = DateTime(_focusedMonth.year, _focusedMonth.month + delta, 1);
      _selectedDay = _clampSelectedToMonth(_selectedDay, _focusedMonth);
    });
    _loadMonth(_focusedMonth);
  }

  // Tocar un próximo campeonato lleva el calendario a ese día.
  void _jumpTo(DateTime day) {
    final month = DateTime(day.year, day.month, 1);
    final changed = month != _focusedMonth;
    setState(() {
      _focusedMonth = month;
      _selectedDay = day;
    });
    if (changed) _loadMonth(month);
  }

  @override
  Widget build(BuildContext context) {
    if (!_loadedOnce) return const PageSkeleton();
    final dayItems = _itemsByDay[_dayKey(_selectedDay)] ?? const <CalendarEvent>[];

    // Deslizar hacia abajo recarga el mes y los próximos campeonatos.
    return RefreshIndicator(
      color: AppColors.scorifyMint,
      onRefresh: () => Future.wait([_loadMonth(_focusedMonth), _loadUpcoming()]),
      child: ListView(
      physics: const AlwaysScrollableScrollPhysics(parent: BouncingScrollPhysics()),
      // Sin márgenes a los lados: los campeonatos son filas de lista de borde
      // a borde; títulos y calendario llevan su propio margen.
      padding: EdgeInsets.fromLTRB(0, 16, 0, EFBottomNav.scrollBottom(context)),
      children: staggerChildren([
        if (!widget.embedded) ...[
          const Padding(padding: EdgeInsets.symmetric(horizontal: 16), child: TopHeader(title: "Calendario", subtitle: "Tus campeonatos inscritos, día a día.", showBack: false)),
          const SizedBox(height: 14),
        ],

        if (_upcoming.isNotEmpty) ...[
          _Section(_upcoming.any((e) => e.inProgress) ? "Tus campeonatos" : "Tus próximos campeonatos"),
          // UNA fila por campeonato con todas sus categorías (antes una fila
          // por categoría y solo las 3 primeras: con 3 categorías en un
          // campeonato, el mismo aparecía repetido y otra quedaba fuera).
          for (final (i, (e, cats)) in _byTournament(_upcoming).take(4).indexed) ...[
            _EventCard(
              first: i == 0,
              event: e,
              categories: cats,
              onTap: () => _openTournament(e.tournamentId),
              onDateTap: () => _jumpTo(e.date),
            ),
          ],
        ],

        // Solo separa del bloque de próximos campeonatos; sin ese bloque
        // repetía el título del encabezado.
        if (_upcoming.isNotEmpty) const _Section("Calendario"),
        // Sin tarjeta: el calendario va suelto sobre el fondo.
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 4),
          child: Column(
            children: [
              Row(
                children: [
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      "${_months[_focusedMonth.month - 1]} ${_focusedMonth.year}",
                      style: TextStyle(fontFamily: AppTypography.body, fontSize: 16, fontWeight: FontWeight.w600, color: AppColors.scorifyText),
                    ),
                  ),
                  _RoundIcon(icon: Icons.chevron_left_rounded, onTap: () => _goMonth(-1)),
                  const SizedBox(width: 6),
                  _RoundIcon(
                    icon: Icons.today_rounded,
                    onTap: () {
                      final now = DateTime.now();
                      _jumpTo(DateTime(now.year, now.month, now.day));
                    },
                  ),
                  const SizedBox(width: 6),
                  _RoundIcon(icon: Icons.chevron_right_rounded, onTap: () => _goMonth(1)),
                ],
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  for (final w in const ["L", "M", "M", "J", "V", "S", "D"])
                    Expanded(child: Center(child: Text(w, style: _muted.copyWith(fontSize: 11, fontWeight: FontWeight.w600)))),
                ],
              ),
              const SizedBox(height: 6),
              _CalendarMonthGrid(
                month: _focusedMonth,
                selectedDay: _selectedDay,
                hasItems: (d) => (_itemsByDay[_dayKey(d)]?.isNotEmpty ?? false),
                onSelectDay: (d) => setState(() => _selectedDay = d),
              ),
            ],
          ),
        ),

        _Section(_dayTitle(_selectedDay)),
        if (_error != null)
          Padding(padding: const EdgeInsets.symmetric(horizontal: 16), child: ErrorStateView(message: "No pudimos cargar tu calendario.\n$_error", onRetry: () => _loadMonth(_focusedMonth)))
        else if (_loading)
          const Padding(padding: EdgeInsets.only(top: 12), child: LoadingState())
        else if (dayItems.isEmpty)
          _ListRow(
            first: true,
            child: Row(
              children: [
                Icon(Icons.event_available_rounded, color: AppColors.scorifyTextMuted, size: 20),
                const SizedBox(width: 10),
                Expanded(child: Text("No tienes campeonatos este día.", style: _muted)),
              ],
            ),
          )
        else
          for (final (i, e) in dayItems.indexed)
            _EventCard(first: i == 0, event: e, onTap: () => _openTournament(e.tournamentId)),
      ]),
      ),
    );
  }

  static DateTime _dayKey(DateTime d) => DateTime(d.year, d.month, d.day);

  String _dayTitle(DateTime d) {
    final w = _weekdays[(d.weekday - 1).clamp(0, 6)];
    return "${w[0].toUpperCase()}${w.substring(1)} ${d.day} de ${_months[d.month - 1].toLowerCase()}";
  }

  Future<void> _openTournament(String tournamentId) async {
    try {
      final tournament = await _tournamentApi.getTournamentById(tournamentId);
      if (!mounted) return;
      Navigator.push(context, CyberPageRoute(builder: (_) => TournamentDetailScreen(tournament: tournament)));
    } catch (e) {
      if (!mounted) return;
      showToast(context, "No pudimos abrir el campeonato.", error: true);
    }
  }

  DateTime _clampSelectedToMonth(DateTime selected, DateTime month) {
    final first = DateTime(month.year, month.month, 1);
    final last = DateTime(month.year, month.month + 1, 0);
    if (selected.isBefore(first)) return first;
    if (selected.isAfter(last)) return last;
    return selected;
  }
}

/// Fila de lista de borde a borde (sin tarjeta), separada por una línea fina.
class _ListRow extends StatelessWidget {
  final bool first;
  final VoidCallback? onTap;
  final Widget child;
  const _ListRow({required this.child, this.onTap, this.first = false});

  @override
  Widget build(BuildContext context) {
    final line = BorderSide(color: AppColors.scorifyHairline);
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        child: Ink(
          decoration: BoxDecoration(border: Border(top: first ? line : BorderSide.none, bottom: line)),
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
          child: child,
        ),
      ),
    );
  }
}

class _Section extends StatelessWidget {
  final String title;
  const _Section(this.title);

  @override
  Widget build(BuildContext context) => Padding(
        // Mismo título de sección que el resto de la app (mayúsculas azul hielo).
        padding: const EdgeInsets.fromLTRB(16, 24, 16, 10),
        child: Text(title.toUpperCase(),
            style: TextStyle(fontFamily: AppTypography.body, fontSize: 11, fontWeight: FontWeight.w800, letterSpacing: 1.3, color: AppColors.scorifySection)),
      );
}

class _RoundIcon extends StatelessWidget {
  final IconData icon;
  final VoidCallback onTap;
  const _RoundIcon({required this.icon, required this.onTap});

  @override
  Widget build(BuildContext context) => Material(
        color: AppColors.scorifyInput,
        shape: const CircleBorder(),
        child: InkWell(
          onTap: onTap,
          customBorder: const CircleBorder(),
          child: SizedBox(width: 36, height: 36, child: Icon(icon, color: AppColors.scorifyText, size: 20)),
        ),
      );
}

/// Campeonato inscrito: bloque de fecha a la izquierda (como un calendario
/// de pared) y datos a la derecha.
class _EventCard extends StatelessWidget {
  final CalendarEvent event;
  /// Todas las categorías del campeonato en que estás (si viene, reemplaza a la de [event]).
  final List<String>? categories;
  final VoidCallback onTap;
  final VoidCallback? onDateTap;
  /// La primera fila lleva también la línea de arriba.
  final bool first;
  const _EventCard({required this.event, required this.onTap, this.onDateTap, this.categories, this.first = false});

  @override
  Widget build(BuildContext context) {
    final e = event;
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final days = DateTime(e.date.year, e.date.month, e.date.day).difference(today).inDays;
    final when = e.finished
        ? "Finalizado"
        : e.inProgress
        ? "En curso"
        : days == 0
        ? "Hoy"
        : days == 1
            ? "Mañana"
            : days > 1
                ? "En $days días"
                : null;
    final loc = (e.location ?? "").trim();

    return _ListRow(
      first: first,
      onTap: onTap,
      child: Row(
        children: [
          TapFeedback(
            onTap: onDateTap,
            child: Container(
              width: 58,
              padding: const EdgeInsets.symmetric(vertical: 8),
              decoration: panelBox(),
              child: Column(
                children: [
                  Text(_monthsShort[e.date.month - 1],
                      style: TextStyle(fontFamily: AppTypography.body, fontSize: 11, fontWeight: FontWeight.w600, color: AppColors.scorifyMint, letterSpacing: 0.3)),
                  Text("${e.date.day}",
                      style: TextStyle(fontFamily: AppTypography.body, fontSize: 24, fontWeight: FontWeight.w600, color: AppColors.scorifyText, height: 1.15)),
                ],
              ),
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(e.tournamentName,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontFamily: AppTypography.body, fontSize: 14, fontWeight: FontWeight.w600, color: AppColors.scorifyText, height: 1.25)),
                const SizedBox(height: 4),
                Text(
                  (categories != null && categories!.isNotEmpty) ? categories!.join("  ·  ") : "${e.categoryName} · ${_genderLabel(e.gender)}",
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: _muted,
                ),
                if (loc.isNotEmpty) ...[
                  const SizedBox(height: 4),
                  Row(
                    children: [
                      Icon(Icons.place_rounded, size: 14, color: AppColors.scorifyTextMuted),
                      const SizedBox(width: 4),
                      Expanded(child: Text(loc, maxLines: 1, overflow: TextOverflow.ellipsis, style: _muted)),
                    ],
                  ),
                ],
              ],
            ),
          ),
          if (when != null) ...[
            const SizedBox(width: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(
                color: !e.finished && (e.inProgress || days <= 1) ? (e.inProgress ? AppColors.scorifyLive : AppColors.scorifyPending).withValues(alpha: 0.16) : AppColors.scorifySurface2,
                borderRadius: BorderRadius.circular(Panel.radius),
              ),
              child: Text(
                when,
                style: TextStyle(
                  fontFamily: AppTypography.body,
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: !e.finished && (e.inProgress || days <= 1) ? (e.inProgress ? AppColors.scorifyLive : AppColors.scorifyPending) : AppColors.scorifyTextMuted,
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/* ------------------------------ GRID MES ------------------------------ */

class _CalendarMonthGrid extends StatelessWidget {
  final DateTime month;
  final DateTime selectedDay;
  final bool Function(DateTime day) hasItems;
  final ValueChanged<DateTime> onSelectDay;

  const _CalendarMonthGrid({required this.month, required this.selectedDay, required this.hasItems, required this.onSelectDay});

  @override
  Widget build(BuildContext context) {
    final firstOfMonth = DateTime(month.year, month.month, 1);
    final daysInMonth = DateTime(month.year, month.month + 1, 0).day;
    final leadingEmpty = (firstOfMonth.weekday - 1) % 7;
    final rows = ((leadingEmpty + daysInMonth) / 7).ceil();

    return Column(
      children: List.generate(rows, (r) {
        return Row(
          children: List.generate(7, (c) {
            final dayNum = r * 7 + c - leadingEmpty + 1;
            if (dayNum < 1 || dayNum > daysInMonth) {
              return const Expanded(child: SizedBox(height: 46));
            }
            final date = DateTime(month.year, month.month, dayNum);
            return Expanded(
              child: _DayCell(
                day: dayNum,
                isSelected: _sameDay(date, selectedDay),
                isToday: _sameDay(date, DateTime.now()),
                hasItems: hasItems(date),
                onTap: () => onSelectDay(date),
              ),
            );
          }),
        );
      }),
    );
  }

  bool _sameDay(DateTime a, DateTime b) => a.year == b.year && a.month == b.month && a.day == b.day;
}

/// Día del mes: seleccionado = círculo celeste, hoy = anillo, con
/// campeonato = punto verde debajo del número.
class _DayCell extends StatelessWidget {
  final int day;
  final bool isSelected;
  final bool isToday;
  final bool hasItems;
  final VoidCallback onTap;

  const _DayCell({required this.day, required this.isSelected, required this.isToday, required this.hasItems, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 46,
      child: InkWell(
        onTap: onTap,
        customBorder: const CircleBorder(),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              width: 34,
              height: 34,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: isSelected ? AppColors.scorifyMint : Colors.transparent,
                border: !isSelected && isToday ? Border.all(color: AppColors.scorifyMint, width: 1.5) : null,
              ),
              child: Text(
                "$day",
                style: TextStyle(
                  fontFamily: AppTypography.body,
                  fontSize: 14,
                  fontWeight: isSelected || isToday || hasItems ? FontWeight.w600 : FontWeight.w400,
                  color: isSelected ? AppColors.scorifyOnMint : AppColors.scorifyText,
                ),
              ),
            ),
            const SizedBox(height: 2),
            Container(
              width: 5,
              height: 5,
              decoration: BoxDecoration(shape: BoxShape.circle, color: hasItems ? AppColors.scorifyMint : Colors.transparent),
            ),
          ],
        ),
      ),
    );
  }
}
