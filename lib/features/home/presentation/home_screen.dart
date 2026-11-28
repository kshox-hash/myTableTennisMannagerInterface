import "package:myttmi/features/shell/section_hubs.dart";
import "package:myttmi/features/favorites/favorites_screen.dart";
import "package:myttmi/core/ui/section_label.dart";
import "package:myttmi/core/favorites/favorite_matches.dart";
import "package:myttmi/core/ui/list_states.dart";
import "package:myttmi/core/constants/match_status_labels.dart";
import "dart:async";
import "package:myttmi/features/home/widget/home_live_card.dart";
import "package:myttmi/features/player/models/live_summary_model.dart";
import "package:myttmi/core/api/api_http.dart";
import "package:myttmi/features/player/presentation/celebration_dialog.dart";
import 'package:myttmi/core/storage/session_storage.dart';
import "package:myttmi/core/ui/panel_style.dart";
import "package:myttmi/core/ui/app_button.dart";
import "package:myttmi/features/home/presentation/my_matches_screen.dart";
import "package:myttmi/core/constants/app_typography.dart";
import "package:myttmi/core/ui/motion.dart";
import "package:myttmi/core/ui/top_header.dart";
import "package:myttmi/features/shell/shell_preload.dart";
import "package:myttmi/features/tournament/models/tournament_model.dart";
import "package:myttmi/features/home/widget/home_v2.dart";
import "package:myttmi/features/home/widget/home_player_sections.dart";
import "package:myttmi/core/clubs/club_crests.dart";
import "package:myttmi/features/player/models/tournament_match_model.dart";
import "package:myttmi/features/calendar/api/calendar_api.dart";
import "package:myttmi/features/calendar/models/calendar_event.dart";
import "package:myttmi/features/tournament/api/tournament_api.dart";
import "package:myttmi/features/tournament/presentation/following_screen.dart";
import "package:myttmi/core/ui/stagger_in.dart";
import 'package:flutter/material.dart';
import "package:myttmi/features/home/widget/home_layout.dart";
import "package:myttmi/routes/cyber_page_route.dart";

import 'package:myttmi/core/constants/app_colors.dart';
import 'package:myttmi/features/shell/app_shell.dart';
import 'package:myttmi/features/shell/tab_auto_refresh.dart';
import 'package:myttmi/features/player/api/player_api.dart';
import 'package:myttmi/features/player/models/player_dashboard_model.dart';
import 'package:myttmi/features/player/models/player_category_view_model.dart';
import 'package:myttmi/features/profile/api/profile_api.dart';
import 'package:myttmi/features/profile/models/profile_model.dart';
import 'package:myttmi/features/notifications/api/notifications_api.dart';

import '../../../routes/app_routes.dart';

import "package:myttmi/features/referee/referee_api.dart";
import "package:myttmi/features/referee/referee_screen.dart";
import "package:myttmi/features/notifications/notification_popups.dart";

/// Pestaña "Inicio" del shell — ya no arma su propio Scaffold/fondo/nav, eso
/// lo maneja AppShell. Cambiar a otra pestaña se pide vía AppShellScope en
/// vez de empujar una segunda pantalla encima.
class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen>
    with TabAutoRefreshMixin<HomeScreen> {
  @override
  int get tabIndex => 0;

  @override
  void onTabActivated() => _load();

  final _playerApi = PlayerApi();
  final _profileApi = ProfileApi();
  final _notificationsApi = NotificationsApi();

  UserProfile? _profile;
  PlayerDashboard? _dashboard;
  // Racha: resultado de los últimos partidos terminados, del más antiguo al
  // más reciente (true = ganado). Vacío si todavía no jugó.
  int _unreadCount = 0;
  // Modo día de torneo: mi fila en la tabla de mi grupo (del próximo
  // partido de grupo) y cuántos son en el grupo.
  // Mi fila en la tabla de CADA categoría donde estoy jugando grupos (antes
  // solo la del próximo partido destacado: con 3 categorías se veía una).
  List<({PlayerNextMatch match, PlayerStanding standing, int size, List<PlayerStanding> all, bool silver, int qualifiers})> _myGroups = const [];
  /// Cuál de mis grupos se ve en "Mis grupos" (con varias categorías hay chips).
  int _groupIdx = 0;
  // Partidos que me toca arbitrar (asignados por el organizador o por QR).
  List<RefereeMatch> _refMatches = const [];
  // "En vivo": cómo va cada categoría que estoy jugando (líderes,
  // clasificados, eliminados, ronda de la llave).
  List<LiveSummary> _liveSummaries = const [];
  // Sin partido asignado: el próximo campeonato en que estás inscrito, o
  // cuántos campeonatos tienen la inscripción abierta.
  // Inicio "hacia adelante": campeonatos con inscripción abierta, tus
  // eventos de esta semana y un logro positivo (último podio).
  List<CalendarEvent> _week = const [];
  List<CalendarEvent> _mine = const [];
  // Campeonatos que sigo como visita (sin jugar), aún no terminados.
  List<FollowedTournament> _following = const [];

  /// El que sigo y se juega hoy: va como tarjeta principal
  /// del Inicio cuando no tengo partidos propios.
  FollowedTournament? get _liveFollow {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    for (final f in _following) {
      final d = f.eventDate;
      if (d != null && DateTime(d.year, d.month, d.day) == today) return f;
    }
    return null;
  }

  /// Los demás que sigo (sin el que ya está arriba como principal).
  List<FollowedTournament> get _followingRest {
    final live = (_dashboard?.nextMatch == null && _live == null) ? _liveFollow : null;
    return live == null ? _following : _following.where((f) => f.idTournament != live.idTournament).toList();
  }
  Tournament? _challenge;
  /// Torneos con inscripción abierta (para la card "Tu próximo desafío").
  int _openCount = 0;
  DateTime? _nextOpen;
  /// Hasta 4 campeonatos con inscripción abierta (Inicio sin campeonatos).
  List<Tournament> _openList = const [];
  // Partidos jugados, del más reciente al más antiguo.
  List<PlayerMatchHistoryItem> _history = const [];

  // Centrado del bloque del Inicio en la PANTALLA (ahí se centra el hexágono
  // del fondo). Se mide dónde quedó entre los dos Spacer y se corrige el
  // relleno de abajo: un alto fijo no sirve porque la barra de estado y el
  // área segura cambian según el celular.
  final _gapTop = GlobalKey();
  final _gapBottom = GlobalKey();
  double _bottomPad = 16; // hueco bajo las tarjetas (antes 58)
  int _centerTries = 0;
  double _centerForHeight = 0;

  void _recenter() {
    // Ya no se centra (ver _gapTop): el bloque va arriba.
    return;
    // ignore: dead_code
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final top = _gapTop.currentContext?.findRenderObject() as RenderBox?;
      final bottom = _gapBottom.currentContext?.findRenderObject() as RenderBox?;
      if (top == null || bottom == null || !top.hasSize || !bottom.hasSize) return;
      final screenH = MediaQuery.sizeOf(context).height;
      if (screenH != _centerForHeight) {
        _centerForHeight = screenH;
        _centerTries = 0;
      }
      // Sin espacio libre (contenido largo) no hay nada que centrar.
      if (_centerTries >= 3 || top.size.height + bottom.size.height < 1) return;
      final blockTop = top.localToGlobal(Offset(0, top.size.height)).dy;
      final blockBottom = bottom.localToGlobal(Offset.zero).dy;
      final delta = (blockTop + blockBottom) / 2 - screenH / 2;
      if (delta.abs() < 1) return;
      _centerTries++;
      setState(() => _bottomPad = (_bottomPad + 2 * delta).clamp(0.0, 300.0));
    });
  }

  @override
  void initState() {
    super.initState();
    _load();
    // "En vivo" y tu próximo partido se actualizan solos cada 30 s mientras
    // miras el Inicio con un campeonato (cada resultado aparece sin tener que
    // volver a entrar, y tu rival apenas se confirman los grupos, no recién al
    // asignar la mesa). Con la app de fondo u otra pestaña, no.
    _liveTimer = Timer.periodic(const Duration(seconds: 30), (_) {
      if (!mounted || (_liveSummaries.isEmpty && _mine.isEmpty)) return;
      if (WidgetsBinding.instance.lifecycleState != AppLifecycleState.resumed) return;
      if ((AppShellScope.of(context)?.currentIndex ?? 0) != 0) return;
      ResponseCache.store(() async {
        await _loadLiveSummary();
        await _loadDashboard();
      });
    });
    NotificationPopups.unread.addListener(_onUnreadChanged);
    TournamentApi.enrollmentsChanged.addListener(_onEnrollmentsChanged);
  }

  // Te inscribiste o anulaste una inscripción (en cualquier pantalla): el
  // Inicio se recarga entero — "Mis campeonatos", próximo desafío, eventos.
  // Sin esto, inscribirse desde un campeonato abierto encima del Inicio no
  // se veía al volver (la pestaña no cambió, así que no se recargaba).
  void _onEnrollmentsChanged() {
    if (mounted && !_firstLoad) _load();
  }

  // Llegó un aviso nuevo (te tocó arbitrar, tu mesa): el Inicio se pone al día
  // sin esperar a que vuelvas a la pestaña. La campana se revisa cada 20 s,
  // así funciona también si la push no llega.
  int _lastUnread = 0;
  void _onUnreadChanged() {
    final now = NotificationPopups.unread.value;
    final grew = now > _lastUnread;
    _lastUnread = now;
    if (!grew || !mounted || _firstLoad) return;
    ResponseCache.store(() async {
      await _loadReferee();
      await _loadDashboard();
    });
  }

  Future<void> _loadDashboard() async {
    try {
      final d = await _playerApi.getDashboard();
      if (!mounted) return;
      setState(() => _dashboard = d);
      await _loadGroups();
    } catch (_) {}
  }

  Timer? _liveTimer;

  @override
  void dispose() {
    _liveTimer?.cancel();
    NotificationPopups.unread.removeListener(_onUnreadChanged);
    TournamentApi.enrollmentsChanged.removeListener(_onEnrollmentsChanged);
    super.dispose();
  }

  // La primera carga avisa a la pantalla de carga (ShellPreload): esta se
  // quita recién cuando el Inicio tiene TODO, para que aparezca completo.
  bool _firstLoad = true;

  // La última carga no pudo traer el perfil ni el dashboard (sin red, servidor
  // caído, sesión vencida). Sin datos guardados, el Inicio muestra el error con
  // "Reintentar" en vez de "No estás inscrito en ningún campeonato", que
  // confundía: parecía que se habían perdido las inscripciones.
  bool _loadFailed = false;

  /// Primera carga: con lo guardado de la vez anterior (al tiro, sin
  /// esperar al servidor) y enseguida se actualiza en silencio. Después,
  /// siempre del servidor (y se guarda para la próxima apertura).
  Future<void> _load({bool silent = false}) async {
    if (!_firstLoad) return ResponseCache.store(_fetch);
    final hitsBefore = ResponseCache.hits;
    await ResponseCache.read(_fetch);
    if (ResponseCache.hits > hitsBefore && mounted) unawaited(ResponseCache.store(_fetch));
  }

  Future<void> _fetch() async {
    try {
      // Lo que no depende del perfil arranca YA, en paralelo con él (antes
      // esperaba a que llegaran perfil + dashboard: dos vueltas al servidor
      // una detrás de otra). El id sale de la sesión guardada en el teléfono.
      final myId = await SessionStorage().getUserId();
      final side = Future.wait([
        _loadForm(myId),
        _loadReferee(),
        _loadUpcoming(),
        _loadLiveSummary(),
        _loadFollowing(),
      ]);
      final results = await Future.wait([
        _profileApi.getMe(),
        _playerApi.getDashboard(),
        _notificationsApi.getUnreadCount(),
      ]);
      if (!mounted) return;
      setState(() {
        _loadFailed = false;
        _profile = results[0] as UserProfile;
        _dashboard = results[1] as PlayerDashboard;
        _unreadCount = results[2] as int;
        NotificationPopups.unread.value = _unreadCount;
      });
      if (_firstLoad) ShellPreload.report(0.6);
      // El grupo necesita el dashboard; el resto ya venía corriendo. Se
      // espera todo para que el Inicio se muestre completo de una vez.
      await Future.wait([_loadGroups(), side]);
      // Al refrescar el Inicio (volver a la pestaña o deslizar): si terminó
      // un campeonato, su celebración aparece sin reiniciar la app. La
      // primera carga la revisa el shell.
      if (!_firstLoad && mounted) Celebrations.check(context);
    } catch (_) {
      // Con datos de antes (guardados o de la carga anterior) se siguen
      // mostrando; sin nada, el Inicio avisa el error (ver _loadFailed).
      if (mounted) setState(() => _loadFailed = true);
    } finally {
      if (_firstLoad) {
        _firstLoad = false;
        ShellPreload.done();
      }
    }
  }

  /// Tu próximo campeonato (inscrito y sin empezar) y tus eventos de los
  /// próximos 7 días.
  // Campeonatos que sigo como visita: los que no terminaron ni se cancelaron
  // (los viejos quedan en "Campeonatos que sigo" del menú). Si falla, el
  // Inicio sigue igual, sin la tarjeta.
  Future<void> _loadFollowing() async {
    try {
      final list = await TournamentApi().getFollowing();
      final today = DateTime.now();
      final day = DateTime(today.year, today.month, today.day);
      final active = list
          .where((f) => f.status == "active" && (f.eventDate == null || !f.eventDate!.isBefore(day.subtract(const Duration(days: 3)))))
          .toList()
        ..sort((a, b) => (a.eventDate ?? DateTime(2100)).compareTo(b.eventDate ?? DateTime(2100)));
      if (mounted) setState(() => _following = active);
    } catch (_) {}
  }

  Future<void> _openFollowing() async {
    await Navigator.push(context, CyberPageRoute(builder: (_) => const FollowingScreen()));
    if (mounted) _load(silent: true);
  }

  Future<void> _loadUpcoming() async {
    final today = DateTime.now();
    final day = DateTime(today.year, today.month, today.day);
    var week = <CalendarEvent>[];
    var mineList = <CalendarEvent>[];
    final mine = <String>{};
    // Calendario y campeonatos a la vez (antes uno detrás del otro).
    final eventsF = CalendarApi().myEvents(from: day.subtract(const Duration(days: 30)), to: day.add(const Duration(days: 180)));
    final pageF = TournamentApi().fetchTournaments(limit: 50);
    // Que un error en uno no deje al otro sin esperar (y sin error suelto).
    eventsF.ignore();
    pageF.ignore();
    try {
      final events = await eventsF;
      for (final e in events) {
        mine.add(e.tournamentId);
      }
      final pending = events.where((e) => !e.finished && !e.date.isBefore(day)).toList()
        ..sort((a, b) => a.date.compareTo(b.date));
      // Un evento por campeonato en los próximos 14 días, sin tope: antes
      // tenía take(4) (con 5 campeonatos decía 4) y contaba cada categoría
      // aparte (un campeonato con 2 categorías sumaba 2).
      final weekSeen = <String>{};
      week = [
        for (final e in pending.where((e) => e.date.isBefore(day.add(const Duration(days: 14)))))
          if (weekSeen.add(e.tournamentId)) e,
      ];
      // Una entrada por categoría (las filas del Inicio las agrupan por campeonato).
      final seen = <String>{};
      final current = events.where((e) => !e.finished && (e.inProgress || !e.date.isBefore(day))).toList()
        ..sort((a, b) => a.inProgress == b.inProgress ? a.date.compareTo(b.date) : (a.inProgress ? -1 : 1));
      mineList = [for (final e in current) if (seen.add("${e.tournamentId}|${e.categoryId}")) e];
    } catch (_) {}
    Tournament? challenge;
    var openCount = 0;
    DateTime? nextOpen;
    var openList = <Tournament>[];
    try {
      final page = await pageF;
      final upcoming = page.items.where((t) {
        if (t.isCancelled) return false;
        final d = DateTime.tryParse(t.eventDate ?? "");
        return d == null || !d.isBefore(day);
      }).toList()
        ..sort((a, b) => (a.eventDate ?? "9").compareTo(b.eventDate ?? "9"));
      // Solo un campeonato en que estés inscrito. Antes, sin ninguno, se
      // sugería el primero con inscripción abierta, y al organizador le
      // aparecía su propia copa como "Próximo desafío": confundía.
      final mineT = upcoming.where((t) => t.categories.any((c) => c.isEnrolled && c.phase != "finished"));
      challenge = mineT.isNotEmpty ? mineT.first : null;
      final open = upcoming.where((t) => t.categories.any((c) => c.phase == "enrollment" && !c.isEnrolled)).toList();
      openCount = open.length;
      openList = open.take(4).toList();
      nextOpen = open.isEmpty ? null : DateTime.tryParse(open.first.eventDate ?? "");
    } catch (_) {}
    if (!mounted) return;
    setState(() {
      _challenge = challenge;
      _openCount = openCount;
      _nextOpen = nextOpen;
      _openList = openList;
      _week = week;
      _mine = mineList;
    });
  }


  /// Mis inscripciones en filas: una por campeonato (no por categoría), los
  /// que se juegan hoy o están en juego primero, 3 como máximo.
  List<HomeOpenItem> _myRows() {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final byT = <String, List<CalendarEvent>>{};
    for (final e in _mine) {
      byT.putIfAbsent(e.tournamentId, () => []).add(e);
    }
    final groups = byT.values.toList()
      ..sort((a, b) {
        bool hot(List<CalendarEvent> g) => g.any((e) => e.inProgress || e.date == today);
        if (hot(a) != hot(b)) return hot(a) ? -1 : 1;
        return a.first.date.compareTo(b.first.date);
      });
    final nm = _dashboard?.nextMatch;
    return [
      for (final g in groups.take(3))
        () {
          final first = g.first;
          final playing = g.any((e) => e.inProgress);
          final isToday = g.any((e) => e.date == today);
          // Hoy: tu mesa o tu turno si tu próximo partido es de este campeonato.
          String? where;
          if (nm != null && nm.idTournament == first.tournamentId) {
            if (nm.tableNumber != null) {
              where = "Mesa ${nm.tableNumber}";
            } else if (nm.queuePosition != null) {
              where = "Turno ${nm.queuePosition}";
            }
          }
          return HomeOpenItem(
            name: first.tournamentName,
            // "En juego"/"Hoy" ya va como etiqueta: abajo, tu mesa o turno, o la fecha.
            when: where ?? (playing || isToday ? "Hoy" : _whenShort(first.date)),
            place: g.length == 1 ? first.categoryName : "${g.length} categorías",
            icon: Icons.how_to_reg_rounded,
            tags: [
              if (playing || isToday) (playing ? "EN JUEGO" : "HOY", playing ? AppColors.scorifyLive : AppColors.scorifyButterfly),
              if (g.any((e) => e.needsPayment)) ("FALTA PAGAR", AppColors.scorifyPending),
            ],
            onTap: () => _openTournament(first.tournamentId),
          );
        }(),
    ];
  }

  int get _myTournamentCount => {for (final e in _mine) e.tournamentId}.length;

  /// "Sáb. 27 Sep".
  String _whenShort(DateTime d) {
    const days = ["Lun.", "Mar.", "Mié.", "Jue.", "Vie.", "Sáb.", "Dom."];
    const months = ["Ene", "Feb", "Mar", "Abr", "May", "Jun", "Jul", "Ago", "Sep", "Oct", "Nov", "Dic"];
    return "${days[d.weekday - 1]} ${d.day} ${months[d.month - 1]}";
  }

  /// "Domingo, 1 Jun 2025".
  static String _dateLong(String? iso) {
    final d = DateTime.tryParse(iso ?? "");
    if (d == null) return "Fecha por definir";
    const days = ["Lunes", "Martes", "Miércoles", "Jueves", "Viernes", "Sábado", "Domingo"];
    const months = ["Ene", "Feb", "Mar", "Abr", "May", "Jun", "Jul", "Ago", "Sep", "Oct", "Nov", "Dic"];
    return "${days[d.weekday - 1]}, ${d.day} ${months[d.month - 1]} ${d.year}";
  }

  /// "Vs. este rival": cuántas veces se enfrentaron y cómo les fue.
  String? _h2h(String? rival) {
    if (rival == null || _profile == null) return null;
    final me = _profile!.idUser;
    final games = _history.where((m) => m.player1Id == rival || m.player2Id == rival).toList();
    if (games.isEmpty) return "Primer enfrentamiento entre ustedes";
    final w = games.where((m) => m.winnerId == me).length;
    final l = games.length - w;
    return "Se han enfrentado ${games.length} ${games.length == 1 ? "vez" : "veces"} · ${w == 1 ? "1 ganado" : "$w ganados"}, ${l == 1 ? "1 perdido" : "$l perdidos"}";
  }

  /// Estoy jugando ahora: alguno de mis próximos partidos ya tiene mesa.
  bool get _playingNow {
    final d = _dashboard;
    if (d == null) return false;
    return [if (d.nextMatch != null) d.nextMatch!, ...d.otherNextMatches].any((m) => m.tableNumber != null);
  }

  /// Lista de los partidos que me toca arbitrar, para elegir uno.
  Future<RefereeMatch?> _pickRefereeMatch() {
    return showModalBottomSheet<RefereeMatch>(
      context: context,
      backgroundColor: Panel.sheetColor,
      shape: Panel.sheetShape,
      builder: (sheet) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const PanelTitleBar(title: "Partidos para arbitrar"),
            const SizedBox(height: 6),
            for (final r in _refMatches)
              ListTile(
                leading: Icon(Icons.scoreboard_rounded, color: r.tableNumber != null ? AppColors.scorifyLive : AppColors.scorifyMint),
                title: Text("${r.player1Name} vs ${r.player2Name}",
                    style: TextStyle(color: AppColors.scorifyText, fontWeight: FontWeight.w600)),
                subtitle: Text(
                  [r.tableNumber != null ? "Mesa ${r.tableNumber}" : "Esperando mesa", r.categoryDisplay].join(" · "),
                  style: TextStyle(color: AppColors.scorifyTextMuted),
                ),
                trailing: Icon(Icons.chevron_right_rounded, color: AppColors.scorifyTextFaint),
                onTap: () => Navigator.pop(sheet, r),
              ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
  }

  /// Mi campeonato en curso (grupos o llave), si hay — aunque ya no me
  /// quede partido por jugar.
  CalendarEvent? get _live {
    for (final e in _mine) {
      if (e.inProgress) return e;
    }
    return null;
  }

  /// Con varios campeonatos inscritos, "Ver" deja elegir cuál abrir (antes
  /// abría siempre el primero y el resto no se podía ver).
  Future<void> _pickTournament() async {
    final id = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: Panel.sheetColor,
      shape: Panel.sheetShape,
      builder: (sheet) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const PanelTitleBar(title: "Mis campeonatos"),
            const SizedBox(height: 6),
            for (final e in _mine)
              ListTile(
                leading: Icon(
                  e.inProgress ? Icons.sports_tennis_rounded : Icons.event_rounded,
                  color: e.inProgress ? AppColors.scorifyLive : AppColors.scorifyMint,
                ),
                title: Text(e.tournamentName, style: TextStyle(color: AppColors.scorifyText, fontWeight: FontWeight.w600)),
                subtitle: Text(e.inProgress ? "En juego" : "Por jugar", style: TextStyle(color: AppColors.scorifyTextMuted)),
                trailing: Icon(Icons.chevron_right_rounded, color: AppColors.scorifyTextFaint),
                onTap: () => Navigator.pop(sheet, e.tournamentId),
              ),
            // Los que sigo de visita, después de los míos.
            for (final f in _following)
              ListTile(
                leading: Icon(Icons.notifications_active_rounded, color: AppColors.scorifyMint),
                title: Text(f.name, style: TextStyle(color: AppColors.scorifyText, fontWeight: FontWeight.w600)),
                subtitle: Text("De visita", style: TextStyle(color: AppColors.scorifyTextMuted)),
                trailing: Icon(Icons.chevron_right_rounded, color: AppColors.scorifyTextFaint),
                onTap: () => Navigator.pop(sheet, f.idTournament),
              ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
    if (id != null && mounted) _openTournament(id);
  }

  Future<void> _openTournament(String id) async {
    try {
      final t = await TournamentApi().getTournamentById(id);
      if (!mounted) return;
      await Navigator.pushNamed(context, AppRoutes.tournamentDetail, arguments: t);
      if (mounted) _load(silent: true);
    } catch (_) {}
  }

  Future<void> _loadLiveSummary() async {
    try {
      final r = await _playerApi.getLiveSummary();
      if (mounted) setState(() => _liveSummaries = r);
    } catch (_) {}
  }

  Future<void> _loadReferee() async {
    try {
      final r = await RefereeApi().myMatches();
      if (mounted) setState(() => _refMatches = r);
    } catch (_) {}
  }

  // Aparte del Future.wait principal: necesita el id del perfil, y si falla
  // el Inicio igual se muestra (solo sin la racha).
  Future<void> _loadForm(String? userId) async {
    if (userId == null || userId.isEmpty) return;
    try {
      final history = await _playerApi.getPlayerMatchHistory(userId, limit: 40);
      if (mounted) {
        setState(() => _history = history.where((m) => m.status == "played" || m.status == "walkover").toList());
      }
    } catch (_) {}
  }

  // Aparte del Future.wait principal (como la racha): si falla, el Inicio se
  // muestra igual, solo sin la tarjeta del grupo.
  Future<void> _loadGroups() async {
    final me = _profile?.idUser;
    final d = _dashboard;
    if (me == null || d == null) return;
    // Un partido de grupo por categoría (próximo + los de las otras).
    final seen = <String>{};
    final groupMatches = [if (d.nextMatch != null) d.nextMatch!, ...d.otherNextMatches]
        .where((m) => m.matchType == "group" && seen.add(m.idCategory))
        .toList();
    // Escudos de los clubes de esas categorías (para la tabla "Mi grupo").
    for (final m in groupMatches) {
      ClubCrests.load(m.idTournament, m.idCategory);
    }
    try {
      final views = await Future.wait(groupMatches.map((m) => _playerApi.getCategoryView(m.idTournament, m.idCategory)));
      final out = <({PlayerNextMatch match, PlayerStanding standing, int size, List<PlayerStanding> all, bool silver, int qualifiers})>[];
      for (var i = 0; i < groupMatches.length; i++) {
        final mine = views[i].standings.where((r) => r.idUser == me);
        if (mine.isNotEmpty) out.add((match: groupMatches[i], standing: mine.first, size: views[i].standings.length, all: views[i].standings, silver: views[i].hasSilver, qualifiers: views[i].qualifiersPerGroup ?? 2));
      }
      if (mounted) setState(() => _myGroups = out);
    } catch (_) {}
  }

  void _openCategory(PlayerNextMatch m) => Navigator.pushNamed(
        context,
        AppRoutes.myCategory,
        arguments: {
          "tournamentId": m.idTournament,
          "tournamentName": m.tournamentName,
          "categoryId": m.idCategory,
          "categoryLabel": m.categoryDisplay,
        },
      );

  Widget _panelFor(PlayerNextMatch? m) {
    final stage = m == null
        ? ""
        : [
            m.categoryDisplay,
            if (m.groupName != null)
              groupLabel(m.groupName)
            else if (m.round != null)
              matchRoundLabel(m.round!),
          ].where((s) => s.trim().isNotEmpty).join(" · ");
    if (m == null) return const SizedBox.shrink();
    final when = m.scheduledStartAt == null
        ? "Por definir"
        : "${_whenShort(m.scheduledStartAt!)}\n${m.scheduledStartAt!.hour.toString().padLeft(2, "0")}:${m.scheduledStartAt!.minute.toString().padLeft(2, "0")}";
    return HomeMatchCard(
      tournamentName: [m.tournamentName, if (stage.isNotEmpty) stage].join(" · "),
      myId: _profile?.idUser,
      myAvatarUrl: _profile?.avatarUrl,
      myClub: _profile?.club,
      opponentId: m.opponentId,
      opponentName: m.opponentName ?? "Por definir",
      opponentAvatarUrl: m.opponentAvatarUrl,
      opponentClub: m.opponentClub,
      when: when,
      // "¿Cuánto me falta?": el servidor ya manda la posición en la cola y
      // la mesa que bloquea al rival — antes se mostraba solo "En cola".
      // Sin mesa asignada: "Por definir" (antes "Faltan 1" / "Tras mesa 3",
      // que no se entendía).
      table: m.tableNumber != null ? "Mesa ${m.tableNumber}" : "Por definir",
      place: m.address,
      h2h: _h2h(m.opponentId),
      startsAt: m.scheduledStartAt,
      tableNumber: m.tableNumber,
      matchId: m.idMatch,
      onDetail: () => Navigator.pushNamed(
        context,
        AppRoutes.matchDetail,
        arguments: {"matchType": m.matchType, "matchId": m.idMatch},
      ),
      onOpponent: m.opponentId == null
          ? null
          : () => Navigator.pushNamed(
                context,
                AppRoutes.playerProfile,
                arguments: {"userId": m.opponentId, "playerName": m.opponentName ?? "Jugador"},
              ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final nm = _dashboard?.nextMatch;
    // Sin nada propio (ni partido, grupo, resultados, campeonatos ni en vivo):
    // el contenido va centrado en la pantalla en vez de quedar pegado arriba.
    // Inicio sin nada: la foto con "Buscar campeonatos" (mismas condiciones
    // que eligen HomeEmptyCard con esa acción más abajo).
    final heroHome = !(_loadFailed && _dashboard == null) &&
        // Con un partido por arbitrar también: la tarjeta de arbitrar va
        // arriba y debajo el Inicio de siempre (antes quedaba sola).
        nm == null && _live == null && _challenge == null && _liveFollow == null;
    final homeEmpty = nm == null && _myGroups.isEmpty && _history.isEmpty && _mine.isEmpty && _liveSummaries.isEmpty && _refMatches.isEmpty;
    _recenter();


    final matches = nm == null
        ? const SizedBox.shrink()
        : _MatchesCarousel(
            pages: [
              for (final m in [nm, ...?_dashboard?.otherNextMatches]) _panelFor(m),
            ],
          );

    return Stack(
      children: [
        Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
          // Un solo scroll con el encabezado adentro (sube con el contenido).
          // El contenido llena exactamente la pantalla (alto mínimo =
          // pantalla), así que solo se desplaza si de verdad no cabe; antes,
          // con el encabezado en un scroll aparte, siempre se podía subir
          // la pantalla aunque sobrara espacio.
          child: LayoutBuilder(
              // Deslizar hacia abajo recarga el inicio.
              builder: (context, box) => RefreshIndicator(
                color: AppColors.scorifyMint,
                onRefresh: _load,
                child: SingleChildScrollView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.only(top: 16, bottom: 12),
                child: ConstrainedBox(
                  constraints: BoxConstraints(minHeight: box.maxHeight - 28),
                  // Separación pareja de 12 px entre bloques (antes se
                  // repartían para llenar la pantalla y quedaban huecos
                  // grandes); sin partido, el alto que sobra lo toma la
                  // tarjeta de abajo. Con partido no hace falta (el
                  // contenido ya llena) y el carrusel —que usa
                  // LayoutBuilder— no admite IntrinsicHeight.
                  // La tarjeta de partido (o la de sin partido) toma el alto
                  // que sobra, así llega hasta abajo en cualquier caso.
                  child: IntrinsicHeight(
                    child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      // Con la foto de "Buscar campeonatos" el encabezado va
                      // encima de la foto (como en Campeonato), no arriba suelto.
                      // Menú, logo, ☀ y campana: en la barra fija de arriba (como la web).
                      const SizedBox(height: 4),
                      // 2026-11-08: el contenido va ARRIBA (donde llega el
                      // pulgar y mira el ojo); el espacio que sobra queda al
                      // final. Centrado dejaba un hueco grande bajo el
                      // encabezado, más notorio con el fondo plano.
                      SizedBox(key: _gapTop, height: 0),
                      ...staggerChildren([
                      // Sin saludo grande arriba ("Buenas noches, Ignacio"): ocupaba
                      // un tercio de la pantalla y empujaba los partidos hacia abajo.
                      // Mientras juego en una mesa no se ofrece arbitrar: primero
                      // mi partido (el servidor tampoco deja estar en dos mesas).
                      // Orden del Inicio por importancia: arbitrar (solo si te
                      // toca: es lo urgente) → tu próximo partido, o el próximo
                      // campeonato, o UN solo panel de bienvenida → tus grupos
                      // (si estás en fase de grupos) → accesos. Antes cada
                      // sección estaba siempre y alguien sin torneo veía tres
                      // paneles vacíos seguidos.
                      if (!_playingNow && _refMatches.isNotEmpty) ...[
                        HomeRefereeCard(
                          title: "${_refMatches.first.player1Name} vs ${_refMatches.first.player2Name}",
                          subtitle: [
                            _refMatches.first.tableNumber != null ? "Mesa ${_refMatches.first.tableNumber}" : "Esperando mesa",
                            _refMatches.first.categoryDisplay,
                            if (_refMatches.length > 1) "+${_refMatches.length - 1} más",
                          ].join(" · "),
                          // Con varios partidos por arbitrar se elige cuál (antes
                          // abría siempre el primero y "+N más" no se podía tocar).
                          onTap: () async {
                            final r = _refMatches.length == 1 ? _refMatches.first : await _pickRefereeMatch();
                            if (r == null || !context.mounted) return;
                            await Navigator.push(
                              context,
                              CyberPageRoute(builder: (_) => RefereeScreen(matchType: r.matchType, matchId: r.idMatch)),
                            );
                            if (mounted) _load(silent: true);
                          },
                        ),
                        const SizedBox(height: 12),
                      ],
                      if (_loadFailed && _dashboard == null) ...[
                        ErrorStateView(
                          message: "No pudimos cargar tu Inicio.\nRevisa tu conexión e inténtalo de nuevo.",
                          onRetry: () => _load(),
                        ),
                      ] else if (nm == null && _live == null && _challenge != null) ...[
                        HomeChallengeCard(
                          name: _challenge!.tournamentName,
                          date: _dateLong(_challenge!.eventDate),
                          place: _challenge!.address ?? _challenge!.region,
                          players: _challenge!.categories.fold<int>(0, (n, c) => n + c.enrolledCount),
                          chip: "Inscrito",
                          onTap: () async {
                            await Navigator.pushNamed(context, AppRoutes.tournamentDetail, arguments: _challenge);
                            if (mounted) _load(silent: true);
                          },
                        ),
                      ] else if (nm == null && _live == null && _liveFollow != null) ...[
                        // Sigo (de visita) un campeonato que se juega hoy: es
                        // lo más relevante del Inicio, no "Bienvenido".
                        _FollowLiveHero(
                          item: _liveFollow!,
                          onOpen: () => _openTournament(_liveFollow!.idTournament),
                        ),
                      ] else if (nm == null) ...[
                        if (!heroHome) HomeEmptyCard(
                          title: _live != null ? "Próximo partido" : "Bienvenido a MyTTM",
                          icon: _live != null ? Icons.calendar_month_rounded : Icons.emoji_events_rounded,
                          message: _live != null ? "Todavía no tienes partido programado" : "No estás inscrito en ningún campeonato",
                          hint: _live != null
                              ? "Tu campeonato está en curso: tu próximo partido aparecerá apenas lo programen."
                              : "Inscríbete en uno y aquí verás tu próximo partido, la mesa, tu rival y tu grupo.",
                          action: _live == null ? "Buscar campeonatos" : null,
                          detail: _openCount == 0
                              ? "Pronto se abren nuevos torneos"
                              : "$_openCount ${_openCount == 1 ? "torneo abierto" : "torneos abiertos"}${_nextOpen != null ? " · el próximo el ${_whenShort(_nextOpen!)}" : ""}",
                          onAction: () => AppShellScope.of(context)?.switchTab(3, link: true),
                          header: null,
                        ),
                        // Sin campeonatos en juego: tus partidos programados, tus
                        // inscripciones, lo que sigues y, al final, buscar campeonatos.
                        if (heroHome) ...[
                          HomeOpenRows(
                            title: "Próximos partidos",
                            emptyIcon: Icons.sports_tennis_rounded,
                            emptyText: "Cuando te programen un partido, aparecerá aquí con su mesa y tu rival.",
                            actionLabel: "Mis partidos",
                            items: [
                              for (final m in [?_dashboard?.nextMatch, ...?_dashboard?.otherNextMatches].take(3))
                                HomeOpenItem(
                                  name: "vs ${m.opponentName ?? "Por definir"}",
                                  when: m.tableNumber != null
                                      ? "Mesa ${m.tableNumber}"
                                      : (m.queuePosition != null ? "Turno ${m.queuePosition}" : "Por programar"),
                                  place: "${m.tournamentName} · ${m.categoryDisplay}",
                                  icon: Icons.sports_tennis_rounded,
                                  onTap: () => Navigator.pushNamed(context, AppRoutes.matchDetail,
                                      arguments: {"matchType": m.matchType, "matchId": m.idMatch}),
                                ),
                            ],
                            onAll: () {
                              MyGameHub.segment.value = 1;
                              AppShellScope.of(context)?.switchTab(2, link: true);
                            },
                          ),
                          const SizedBox(height: 16),
                          HomeOpenRows(
                            title: "Mis inscripciones",
                            emptyIcon: Icons.emoji_events_outlined,
                            total: _myTournamentCount,
                            emptyText: "No tienes inscripciones activas.",
                            actionLabel: "Ver todas",
                            items: _myRows(),
                            onAll: () => AppShellScope.of(context)?.switchTab(1, link: true),
                          ),
                          const SizedBox(height: 16),
                          ValueListenableBuilder<List<FavoriteMatch>>(
                            valueListenable: FavoriteMatches.items,
                            builder: (context, favs, _) => Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                            // Partidos guardados en vivo, con su propio título (antes salían
                            // pegados a "Mis inscripciones" sin decir qué eran).
                            if (favs.isNotEmpty) ...[
                              WebSectionLabel(
                                "Partidos guardados",
                                icon: Icons.favorite_rounded,
                                count: favs.length,
                                action: "Ver todos",
                                onAction: () => Navigator.push(context, CyberPageRoute(builder: (_) => const FavoritesScreen())),
                              ),
                              const SizedBox(height: 10),
                              SavedMatchesLive(favs: favs),
                              const SizedBox(height: 6),
                            ],
                            HomeOpenRows(
                              title: "Siguiendo",
                              emptyIcon: Icons.visibility_outlined,
                              total: _following.length,
                              emptyText: "Todavía no sigues campeonatos ni partidos.",
                              items: [
                                for (final f in _following.take(3))
                                  HomeOpenItem(
                                    name: f.name,
                                    when: f.eventDate != null ? _whenShort(f.eventDate!) : "Fecha por definir",
                                    place: f.address,
                                    icon: Icons.notifications_active_rounded,
                                    tags: [
                                      if (f.idTournament == _liveFollow?.idTournament) ("EN JUEGO", AppColors.scorifyLive),
                                    ],
                                    onTap: () => _openTournament(f.idTournament),
                                  ),
                              ],
                              onAll: () {
                                CompetitionsHub.segment.value = 2;
                                AppShellScope.of(context)?.switchTab(3, link: true);
                              },
                            ),
                              ],
                            ),
                          ),
                        ],
                      ] else ...[
                        matches,
                        // Más de un partido por jugar: acceso a la lista completa.
                        if ((_dashboard?.otherNextMatches.length ?? 0) > 0) ...[
                          const SizedBox(height: 8),
                          AppButton.outline(
                            label: "Ver todos mis partidos",
                            icon: Icons.format_list_bulleted_rounded,
                            onPressed: () async {
                              final d = _dashboard!;
                              final ids = {d.nextMatch!.idTournament, ...d.otherNextMatches.map((m) => m.idTournament)}.toList();
                              await Navigator.push(
                                context,
                                CyberPageRoute(builder: (_) => MyMatchesScreen(myUserId: _profile?.idUser ?? "", tournamentIds: ids)),
                              );
                              if (mounted) _load(silent: true);
                            },
                          ),
                        ],
                      ],
                      // Mis grupos: UNA tarjeta; con varias categorías, chips arriba
                      // para cambiar (antes una tabla completa por categoría, una
                      // tras otra, y el Inicio quedaba larguísimo).
                      if (_myGroups.isNotEmpty)
                        Builder(builder: (context) {
                          final idx = _groupIdx.clamp(0, _myGroups.length - 1);
                          final g = _myGroups[idx];
                          final manyTournaments = _myGroups.map((x) => x.match.idTournament).toSet().length > 1;
                          String chipLabel(PlayerNextMatch m) => manyTournaments ? "${m.categoryDisplay} · ${m.tournamentName}" : m.categoryDisplay;
                          return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                            HomeSectionTitle(_myGroups.length > 1 ? "Mis grupos" : "Mi grupo",
                                icon: Icons.groups_rounded, action: "Ver categoría", onAction: () => _openCategory(g.match)),
                            if (_myGroups.length > 1) ...[
                              SizedBox(
                                height: 40,
                                child: ListView.separated(
                                  scrollDirection: Axis.horizontal,
                                  itemCount: _myGroups.length,
                                  separatorBuilder: (_, __) => const SizedBox(width: 6),
                                  itemBuilder: (_, i) {
                                    final on = i == idx;
                                    return TapFeedback(
                                      onTap: () => setState(() => _groupIdx = i),
                                      child: AnimatedContainer(
                                        duration: const Duration(milliseconds: 200),
                                        padding: const EdgeInsets.symmetric(horizontal: 14),
                                        alignment: Alignment.center,
                                        decoration: BoxDecoration(
                                          color: on ? AppColors.scorifyMint : AppColors.scorifyInput,
                                          borderRadius: BorderRadius.circular(99),
                                        ),
                                        child: Text(chipLabel(_myGroups[i].match),
                                            style: TextStyle(
                                                fontFamily: AppTypography.body,
                                                fontSize: 13,
                                                fontWeight: FontWeight.w700,
                                                color: on ? AppColors.scorifyOnMint : AppColors.scorifyTextMuted)),
                                      ),
                                    );
                                  },
                                ),
                              ),
                              const SizedBox(height: 10),
                            ],
                            AnimatedSwitcher(
                              duration: const Duration(milliseconds: 220),
                              child: HomeGroupTable(
                                key: ValueKey(g.match.idCategory),
                                groupName: g.match.groupName ?? "",
                                category: g.match.categoryDisplay,
                                standings: g.all,
                                myId: _profile?.idUser ?? "",
                                hasSilver: g.silver,
                                qualifiers: g.qualifiers,
                                onTap: () => _openCategory(g.match),
                              ),
                            ),
                          ]);
                        }),
                      // Últimos resultados (3).
                      if (_history.isNotEmpty) ...[
                        HomeSectionTitle("Últimos resultados", icon: Icons.show_chart_rounded,
                            action: "Historial", onAction: () => Navigator.pushNamed(context, AppRoutes.history)),
                        HomeRecentResults(
                          items: _history.take(3).toList(),
                          myId: _profile?.idUser ?? "",
                          onOpen: (m) => Navigator.pushNamed(context, AppRoutes.matchDetail,
                              arguments: {"matchType": m.matchType, "matchId": m.idMatch}),
                        ),
                      ],
                      const SizedBox(height: 12),
                      // Antes "En vivo": repetía "Mis inscripciones" (mismo
                      // campeonato, "EN JUEGO"). Ahora solo aparece cuando ya
                      // hay clasificados, con un nombre que dice qué muestra.
                      if (_liveSummaries.any((x) => x.classified.isNotEmpty || x.eliminated.isNotEmpty || x.movedToSilver.isNotEmpty)) ...[
                        const HomeSectionTitle("Clasificados de tu categoría", icon: Icons.emoji_events_rounded),
                        HomeLiveCard(summaries: _liveSummaries),
                        const SizedBox(height: 12),
                      ],
                      // Campeonatos que sigo como visita (sin jugar).
                      if (!heroHome && _followingRest.isNotEmpty) ...[
                        _FollowingCard(
                          items: _followingRest,
                          onOpen: (f) => _openTournament(f.idTournament),
                          onSeeAll: _openFollowing,
                        ),
                        const SizedBox(height: 12),
                      ],
                    ]),
                    // Mis campeonatos: lista compacta (fecha, nombre, categoría, en curso).
                    if (!heroHome && _mine.isNotEmpty) ...[
                      const SizedBox(height: 12),
                      HomeOpenRows(
                        title: "Mis inscripciones",
                            emptyIcon: Icons.emoji_events_outlined,
                        total: _myTournamentCount,
                        emptyText: "No tienes inscripciones activas.",
                        actionLabel: "Ver todas",
                        items: _myRows(),
                        onAll: () => AppShellScope.of(context)?.switchTab(1, link: true),
                      ),
                    ],
                    if (homeEmpty) Spacer(key: _gapBottom) else SizedBox(key: _gapBottom, height: 0),
                    // Relleno medido en _recenter: deja el bloque centrado en la
                    // pantalla, con el hexágono del fondo.
                    SizedBox(height: _bottomPad),
                    ],
                  ),
                  ),
                ),
              ),
              ),
            ),
    ),
      ],
    );
  }
}

/// Foto del Inicio (estilo FIFA): jugador a la izquierda, líneas hacia la
/// derecha. Oscurecida arriba (encabezado y saludo) y abajo (tarjetas y
/// barra de navegación) para que todo se lea.
/// Carrusel horizontal de tarjetas de partido: se desliza de a una, con
/// puntitos que indican cuántas hay. Con una sola tarjeta no muestra puntos.
class _MatchesCarousel extends StatefulWidget {
  final List<Widget> pages;
  const _MatchesCarousel({required this.pages});

  @override
  State<_MatchesCarousel> createState() => _MatchesCarouselState();
}

class _MatchesCarouselState extends State<_MatchesCarousel> {
  final _controller = ScrollController();
  int _page = 0;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _go(int page, double w) {
    _controller.animateTo(page * w, duration: const Duration(milliseconds: 320), curve: Curves.easeOutCubic);
  }

  @override
  Widget build(BuildContext context) {
    final pages = widget.pages;
    if (pages.length == 1) return pages.first;
    final w = MediaQuery.sizeOf(context).width - 32;
    return Builder(
      builder: (context) {
        return Column(
          children: [
            NotificationListener<ScrollNotification>(
              onNotification: (_) {
                final p = (_controller.offset / w).round().clamp(
                  0,
                  pages.length - 1,
                );
                if (p != _page) setState(() => _page = p);
                return false;
              },
              child: SingleChildScrollView(
                controller: _controller,
                scrollDirection: Axis.horizontal,
                physics: const PageScrollPhysics(),
                child: IntrinsicHeight(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      for (final page in pages) SizedBox(width: w, child: page),
                    ],
                  ),
                ),
              ),
            ),
            const SizedBox(height: 12),
            // ‹ puntitos › (con muchos partidos, "3 / 12" en vez de puntitos).
            Row(
              children: [
                PagerButton(next: false, onTap: _page > 0 ? () => _go(_page - 1, w) : null),
                Expanded(
                  child: pages.length > 6
                      ? Center(
                          child: Text(
                            "${_page + 1} / ${pages.length}",
                            style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: AppColors.scorifyTextMuted),
                          ),
                        )
                      : Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            for (var i = 0; i < pages.length; i++)
                              AnimatedContainer(
                                duration: const Duration(milliseconds: 200),
                                margin: const EdgeInsets.symmetric(horizontal: 3),
                                width: i == _page ? 18 : 6,
                                height: 6,
                                decoration: BoxDecoration(
                                  color: i == _page ? AppColors.scorifyMint : AppColors.scorifySurface2,
                                  borderRadius: BorderRadius.circular(Panel.buttonRadius),
                                ),
                              ),
                          ],
                        ),
                ),
                PagerButton(next: true, onTap: _page < pages.length - 1 ? () => _go(_page + 1, w) : null),
              ],
            ),
          ],
        );
      },
    );
  }
}

/// "Tus grupos": una fila por categoría en la que juego grupos — grupo,
/// posición y partidos ganados/perdidos. Tocando la fila se abre esa categoría.
class _MyGroupsCard extends StatelessWidget {
  final List<({PlayerNextMatch match, PlayerStanding standing, int size, List<PlayerStanding> all, bool silver, int qualifiers})> groups;
  final ValueChanged<PlayerNextMatch> onOpen;
  const _MyGroupsCard({required this.groups, required this.onOpen});

  @override
  Widget build(BuildContext context) {
    return HomeCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const HomeCardTitle(icon: Icons.groups_rounded, title: "Tus grupos"),
          const SizedBox(height: 10),
          for (final g in groups)
            InkWell(
              borderRadius: BorderRadius.circular(Panel.radius),
              onTap: () => onOpen(g.match),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 9),
                child: Row(
                  children: [
                    Container(
                      width: 40,
                      alignment: Alignment.center,
                      padding: const EdgeInsets.symmetric(vertical: 6),
                      decoration: panelBox(),
                      child: Text(
                        g.standing.played == 0 || g.standing.position == null ? "–" : "${g.standing.position}°",
                        style: TextStyle(fontFamily: AppTypography.display, letterSpacing: -0.5, fontSize: 16, fontWeight: FontWeight.w700, color: AppColors.scorifyText, height: 1),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(g.match.categoryDisplay,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: AppTypography.bodyText.copyWith(fontWeight: FontWeight.w700)),
                          Text(
                            "${groupLabel(g.match.groupName)} · de ${g.size}",
                            style: AppTypography.bodyMuted,
                          ),
                        ],
                      ),
                    ),
                    Text("${g.standing.won}G · ${g.standing.lost}P",
                        style: AppTypography.bodyText.copyWith(fontWeight: FontWeight.w600)),
                    const SizedBox(width: 6),
                    Icon(Icons.chevron_right_rounded, color: AppColors.scorifyTextFaint),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// Campeonatos que sigo como visita (sin jugarlos): hasta 3 renglones con
/// la fecha y "Ver todos" a la lista completa.
class _FollowingCard extends StatelessWidget {
  final List<FollowedTournament> items;
  final void Function(FollowedTournament) onOpen;
  final VoidCallback onSeeAll;
  const _FollowingCard({required this.items, required this.onOpen, required this.onSeeAll});

  static const _months = ["ene", "feb", "mar", "abr", "may", "jun", "jul", "ago", "sep", "oct", "nov", "dic"];

  String _when(DateTime? d) {
    if (d == null) return "Sin fecha";
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final day = DateTime(d.year, d.month, d.day);
    final diff = day.difference(today).inDays;
    if (diff == 0) return "Hoy";
    if (diff == 1) return "Mañana";
    if (diff < 0) return "En curso";
    return "${d.day} ${_months[d.month - 1]}";
  }

  @override
  Widget build(BuildContext context) {
    return HomeCard(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          HomeCardTitle(
            icon: Icons.notifications_active_rounded,
            title: items.length == 1 ? "Campeonato que sigues" : "Campeonatos que sigues",
            action: items.length > 3 ? "Ver todos" : null,
            onAction: onSeeAll,
          ),
          const SizedBox(height: 4),
          for (final f in items.take(3))
            InkWell(
              onTap: () => onOpen(f),
              borderRadius: BorderRadius.circular(Panel.buttonRadius),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 10),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        f.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontFamily: AppTypography.body, fontSize: 14, fontWeight: FontWeight.w600, color: AppColors.scorifyText),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Text(
                      _when(f.eventDate),
                      style: TextStyle(fontFamily: AppTypography.body, fontSize: 12, fontWeight: FontWeight.w600, color: AppColors.scorifyMint),
                    ),
                    Icon(Icons.chevron_right_rounded, color: AppColors.scorifyTextFaint, size: 20),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// Tarjeta principal del Inicio cuando sigo (de visita) un campeonato que se
/// juega hoy y no tengo partidos propios: "EN JUEGO HOY", el nombre grande y
/// un solo botón a los grupos y resultados. Es la destacada (borde verde).
class _FollowLiveHero extends StatelessWidget {
  final FollowedTournament item;
  final VoidCallback onOpen;
  const _FollowLiveHero({required this.item, required this.onOpen});

  @override
  Widget build(BuildContext context) {
    return HomeCard(
      gradient: homeGradientMain,
      padding: const EdgeInsets.fromLTRB(18, 18, 18, 18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 8,
                height: 8,
                decoration: BoxDecoration(color: AppColors.scorifyLive, shape: BoxShape.circle),
              ),
              const SizedBox(width: 8),
              Text(
                "EN JUEGO HOY",
                style: TextStyle(fontFamily: AppTypography.body, fontSize: 11, fontWeight: FontWeight.w800, letterSpacing: 1.4, color: AppColors.scorifyLive),
              ),
              const Spacer(),
              Text(
                "Lo sigues",
                style: TextStyle(fontFamily: AppTypography.body, fontSize: 11, fontWeight: FontWeight.w600, color: AppColors.scorifyTextMuted),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Text(
            item.name,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(fontFamily: AppTypography.body, fontSize: 22, fontWeight: FontWeight.w800, height: 1.15, color: AppColors.scorifyText),
          ),
          if (item.address != null && item.address!.trim().isNotEmpty) ...[
            const SizedBox(height: 6),
            Row(
              children: [
                Icon(Icons.place_rounded, size: 15, color: AppColors.scorifyTextMuted),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    item.address!,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppTypography.bodyMuted.copyWith(fontSize: 13),
                  ),
                ),
              ],
            ),
          ],
          const SizedBox(height: 16),
          AppButton(label: "Ver grupos y resultados", icon: Icons.scoreboard_rounded, onPressed: onOpen),
        ],
      ),
    );
  }
}
