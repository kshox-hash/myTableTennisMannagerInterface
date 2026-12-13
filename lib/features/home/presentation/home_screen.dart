import "package:myttmi/features/player/presentation/gift_inbox.dart";
import "package:myttmi/core/ui/prism_background.dart";
import "package:myttmi/core/ui/page_lights.dart";
import "package:myttmi/features/shell/section_hubs.dart";
import "package:myttmi/features/home/widget/ef_nav_bar.dart";
import "package:myttmi/features/favorites/favorites_screen.dart";
import "package:myttmi/core/ui/section_label.dart";
import "package:myttmi/core/favorites/favorite_matches.dart";
import "package:myttmi/core/ui/list_states.dart";
import "package:myttmi/core/constants/match_status_labels.dart";
import "dart:async";
import "package:myttmi/core/api/api_http.dart";
import "package:myttmi/features/player/presentation/celebration_dialog.dart";
import "package:myttmi/core/ui/panel_style.dart";
import "package:myttmi/core/ui/top_header.dart";
import "package:myttmi/features/shell/shell_preload.dart";
import "package:myttmi/features/home/widget/home_v2.dart";
import "package:myttmi/features/calendar/api/calendar_api.dart";
import "package:myttmi/features/calendar/models/calendar_event.dart";
import "package:myttmi/features/tournament/api/tournament_api.dart";
import "package:myttmi/core/ui/stagger_in.dart";
import 'package:flutter/material.dart';
import "package:myttmi/features/home/widget/home_layout.dart";
import "package:myttmi/routes/cyber_page_route.dart";

import 'package:myttmi/core/constants/app_colors.dart';
import 'package:myttmi/features/shell/app_shell.dart';
import 'package:myttmi/features/shell/tab_auto_refresh.dart';
import 'package:myttmi/features/player/api/player_api.dart';
import 'package:myttmi/features/player/models/player_dashboard_model.dart';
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
  // Partidos que me toca arbitrar (asignados por el organizador o por QR).
  List<RefereeMatch> _refMatches = const [];
  // Mis inscripciones vigentes (una entrada por categoría).
  List<CalendarEvent> _mine = const [];
  // Campeonatos que sigo como visita (sin jugar), aún no terminados.
  List<FollowedTournament> _following = const [];

  /// El que sigo y se juega hoy: lleva la etiqueta "EN JUEGO" en Siguiendo.
  FollowedTournament? get _liveFollow {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    for (final f in _following) {
      final d = f.eventDate;
      if (d != null && DateTime(d.year, d.month, d.day) == today) return f;
    }
    return null;
  }

  @override
  void initState() {
    super.initState();
    _load();
    // Tu próximo partido se actualiza solo cada 30 s mientras miras el Inicio
    // con un campeonato (tu rival aparece apenas se confirman los grupos, no
    // recién al asignar la mesa). Con la app de fondo u otra pestaña, no.
    _liveTimer = Timer.periodic(const Duration(seconds: 30), (_) {
      if (!mounted || _mine.isEmpty) return;
      if (WidgetsBinding.instance.lifecycleState != AppLifecycleState.resumed) return;
      if ((AppShellScope.of(context)?.currentIndex ?? 0) != 0) return;
      ResponseCache.store(_loadDashboard);
    });
    NotificationPopups.unread.addListener(_onUnreadChanged);
    TournamentApi.enrollmentsChanged.addListener(_onEnrollmentsChanged);
    GiftInbox.framesChanged.addListener(_onFramesChanged);
  }

  // Se puso un marco que le regalaron: se ve al tiro en el cartel.
  void _onFramesChanged() {
    final me = CurrentUser.me.value;
    if (mounted && me != null) setState(() => _profile = me);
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
    } catch (_) {}
  }

  Timer? _liveTimer;

  @override
  void dispose() {
    _liveTimer?.cancel();
    NotificationPopups.unread.removeListener(_onUnreadChanged);
    TournamentApi.enrollmentsChanged.removeListener(_onEnrollmentsChanged);
    GiftInbox.framesChanged.removeListener(_onFramesChanged);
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
      // una detrás de otra).
      final side = Future.wait([
        _loadReferee(),
        _loadUpcoming(),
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
      // Se espera todo para que el Inicio se muestre completo de una vez.
      await side;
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

  Future<void> _loadUpcoming() async {
    final today = DateTime.now();
    final day = DateTime(today.year, today.month, today.day);
    try {
      final events = await CalendarApi().myEvents(from: day.subtract(const Duration(days: 30)), to: day.add(const Duration(days: 180)));
      // Una entrada por categoría (las filas del Inicio las agrupan por campeonato).
      final seen = <String>{};
      final current = events.where((e) => !e.finished && (e.inProgress || !e.date.isBefore(day))).toList()
        ..sort((a, b) => a.inProgress == b.inProgress ? a.date.compareTo(b.date) : (a.inProgress ? -1 : 1));
      final mine = [for (final e in current) if (seen.add("${e.tournamentId}|${e.categoryId}")) e];
      if (mounted) setState(() => _mine = mine);
    } catch (_) {}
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
              if (playing || isToday) (playing ? "EN JUEGO" : "HOY", playing ? AppColors.scorifyLive : AppColors.scorifyPending),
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

  /// "Vs. este rival": cuántas veces se enfrentaron y cómo les fue (lo trae
  /// el resumen del próximo partido).
  String? _h2h(PlayerNextMatch m) {
    if (m.opponentId == null) return null;
    if (m.h2hPlayed == 0) return "Primer enfrentamiento entre ustedes";
    final w = m.h2hWon;
    final l = m.h2hPlayed - w;
    return "Se han enfrentado ${m.h2hPlayed} ${m.h2hPlayed == 1 ? "vez" : "veces"} · ${w == 1 ? "1 ganado" : "$w ganados"}, ${l == 1 ? "1 perdido" : "$l perdidos"}";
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

  Future<void> _openTournament(String id) async {
    try {
      final t = await TournamentApi().getTournamentById(id);
      if (!mounted) return;
      await Navigator.pushNamed(context, AppRoutes.tournamentDetail, arguments: t);
      if (mounted) _load(silent: true);
    } catch (_) {}
  }

  Future<void> _loadReferee() async {
    try {
      final r = await RefereeApi().myMatches();
      if (mounted) setState(() => _refMatches = r);
    } catch (_) {}
  }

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
      myName: _profile?.displayName,
      myAvatarUrl: _profile?.avatarUrl,
      myClub: _profile?.club,
      opponentId: m.opponentId,
      opponentName: m.opponentName ?? "Por definir",
      opponentAvatarUrl: m.opponentAvatarUrl,
      opponentClub: m.opponentClub,
      myFrame: _profile?.avatarFrame,
      opponentFrame: m.opponentAvatarFrame,
      when: when,
      // "¿Cuánto me falta?": el servidor ya manda la posición en la cola y
      // la mesa que bloquea al rival — antes se mostraba solo "En cola".
      // Sin mesa asignada: "Por definir" (antes "Faltan 1" / "Tras mesa 3",
      // que no se entendía).
      table: m.tableNumber != null ? "Mesa ${m.tableNumber}" : "Por definir",
      place: m.address,
      h2h: _h2h(m),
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
                arguments: {"userId": m.opponentId, "playerName": m.opponentName ?? "Jugador", "h2h": _h2h(m)},
              ),
    );
  }

  void _openMyMatches() {
    MyGameHub.segment.value = 1;
    AppShellScope.of(context)?.switchTab(2, link: true);
  }

  /// "Próximos partidos" sobre la arena. [first]: es lo primero del Inicio, la
  /// foto llega hasta el borde de la pantalla, por detrás de la barra.
  Widget _matchesSection(List<PlayerNextMatch> matches, {required bool first}) {
    // Desde el borde de la pantalla hasta esta sección: la barra y el margen.
    final rise = first ? MediaQuery.paddingOf(context).top + _topGap : 20.0;
    // Con flechas abajo (más de un partido) la foto termina más arriba.
    final cut = matches.length > 1 ? 116.0 : 72.0;
    return Stack(
      clipBehavior: Clip.none,
      children: [
        Positioned(left: -16, right: -16, top: -rise, bottom: cut, child: HomeArena(first: first)),
        // Reflejo en el piso: sigue por detrás de las listas de abajo.
        Positioned(left: -16, right: -16, bottom: cut + 90 - _reflectHeight, height: _reflectHeight, child: const HomeArenaReflect()),
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            WebSectionLabel("Próximos partidos", icon: Icons.sports_tennis_rounded, action: "Mis partidos", strong: true, onAction: _openMyMatches),
            const SizedBox(height: 10),
            if (matches.isEmpty)
              HomeEmptyHero(
                me: HomeVsSide(
                  userId: _profile?.idUser,
                  url: _profile?.avatarUrl,
                  frameId: _profile?.avatarFrame,
                  name: _profile?.displayName ?? "Tú",
                  club: _profile?.club,
                ),
              )
            else
              _MatchesCarousel(pages: [for (final m in matches) _panelFor(m)]),
          ],
        ),
      ],
    );
  }

  static const _topGap = 20.0;
  static const _reflectHeight = 460.0;

  @override
  Widget build(BuildContext context) {
    final nm = _dashboard?.nextMatch;
    final matches = [if (nm != null) ...[nm, ...?_dashboard?.otherNextMatches]];
    // Mientras juego en una mesa no se ofrece arbitrar: primero mi partido (el
    // servidor tampoco deja estar en dos mesas).
    final showReferee = !_playingNow && _refMatches.isNotEmpty;
    final failed = _loadFailed && _dashboard == null;

    return PrismBackground(
      // La arena hace de luces; si no se pudo cargar, las de siempre.
      lights: failed ? PageLights.arena : PageLights.none,
      child: SafeArea(
        bottom: false,
        child: RefreshIndicator(
          color: AppColors.scorifyMint,
          onRefresh: _load,
          child: SingleChildScrollView(
            physics: const AlwaysScrollableScrollPhysics(),
            // La arena sube por detrás de la barra de arriba, fuera de la lista.
            clipBehavior: Clip.none,
            padding: EdgeInsets.fromLTRB(16, _topGap, 16, EFBottomNav.scrollBottom(context) + 16),
            // Orden (igual que la web): arbitrar (solo si te toca: es lo
            // urgente) → próximos partidos → mis inscripciones → partidos
            // guardados → siguiendo. Los grupos y los clasificados se ven al
            // entrar a la categoría, desde Mis inscripciones.
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: staggerChildren([
                if (showReferee) ...[
                  HomeRefereeCard(
                    title: "${_refMatches.first.player1Name} vs ${_refMatches.first.player2Name}",
                    subtitle: [
                      _refMatches.first.tableNumber != null ? "Mesa ${_refMatches.first.tableNumber}" : "Esperando mesa",
                      _refMatches.first.categoryDisplay,
                      if (_refMatches.length > 1) "+${_refMatches.length - 1} más",
                    ].join(" · "),
                    // Con varios partidos por arbitrar se elige cuál.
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
                  const HomeSectionDivider(),
                ],
                if (failed)
                  ErrorStateView(
                    message: "No pudimos cargar tu Inicio.\nRevisa tu conexión e inténtalo de nuevo.",
                    onRetry: () => _load(),
                  )
                else
                  _matchesSection(matches, first: !showReferee),
                const HomeSectionDivider(),
                HomeOpenRows(
                  title: "Mis inscripciones",
                  emptyIcon: Icons.emoji_events_outlined,
                  total: _myTournamentCount,
                  emptyText: "No tienes inscripciones activas.",
                  actionLabel: "Ver todas",
                  items: _myRows(),
                  onAll: () => AppShellScope.of(context)?.switchTab(1, link: true),
                ),
                const HomeSectionDivider(),
                ValueListenableBuilder<List<FavoriteMatch>>(
                  valueListenable: FavoriteMatches.items,
                  builder: (context, favs, _) => Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      // Partidos guardados en vivo, con su propio título.
                      if (favs.isNotEmpty) ...[
                        WebSectionLabel(
                          "Partidos guardados",
                          strong: true,
                          icon: Icons.favorite_rounded,
                          count: favs.length,
                          action: "Ver todos",
                          onAction: () => Navigator.push(context, CyberPageRoute(builder: (_) => const FavoritesScreen())),
                        ),
                        const SizedBox(height: 10),
                        SavedMatchesLive(favs: favs),
                        const HomeSectionDivider(),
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
              ]),
            ),
          ),
        ),
      ),
    );
  }
}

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

