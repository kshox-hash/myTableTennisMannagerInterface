import "package:myttmi/core/ui/page_lights.dart";
import "package:myttmi/features/profile/presentation/player_search_dialog.dart";
import "package:myttmi/features/player/presentation/account_link_dialog.dart";
import "package:myttmi/features/player/presentation/gift_inbox.dart";
import "package:myttmi/features/shell/settings_screen.dart";
import "package:myttmi/features/referee/referee_scan_screen.dart";
import "package:myttmi/features/shell/section_hubs.dart";
import "package:myttmi/features/home/widget/ef_nav_bar.dart";
import 'package:flutter/foundation.dart';
import 'package:myttmi/core/app_update.dart';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:myttmi/core/constants/app_config.dart';
import 'package:myttmi/features/shell/splash_gate.dart';
import 'package:myttmi/core/storage/session_storage.dart';
import 'package:myttmi/core/ui/user_avatar.dart';
import 'package:myttmi/core/ui/confirm_dialog.dart';
import 'package:myttmi/features/profile/models/profile_model.dart';
import 'package:myttmi/features/profile/api/profile_api.dart';
import 'package:myttmi/routes/app_routes.dart';
import 'package:myttmi/features/shell/app_drawer.dart';
import 'package:myttmi/core/constants/app_colors.dart';
import 'package:myttmi/core/navigation/deep_links.dart';
import 'package:myttmi/core/push/push_service.dart';
import 'package:myttmi/features/notifications/notification_popups.dart';
import 'package:myttmi/core/ui/app_toast.dart';
import 'package:myttmi/core/ui/page_skeleton.dart';
import 'package:myttmi/core/ui/prism_background.dart';
import 'package:myttmi/features/home/presentation/home_screen.dart';
import 'package:myttmi/features/ranking/presentation/ranking_screen.dart';
import "package:myttmi/features/player/presentation/celebration_dialog.dart";
import 'package:myttmi/routes/cyber_page_route.dart';
import "package:myttmi/core/ui/web_top_bar.dart";
import "package:myttmi/features/notifications/presentation/notifications_screen.dart";
import "package:myttmi/core/ui/side_panel_route.dart";

/// Shell de navegación persistente: Inicio/Calendario/Mi rendimiento/
/// Campeonatos viven como pestañas de un mismo IndexedStack en vez de pushes
/// independientes — así la barra flotante no desaparece al cambiar de sección
/// y cada pestaña conserva su estado (scroll, filtros, mes elegido) al volver.
/// "Mi rendimiento" (estadísticas) y "Ranking" son pestañas separadas. Ranking
/// va al final del IndexedStack para no cambiar el índice de Campeonatos (3),
/// al que saltan los enlaces del Inicio.
class AppShell extends StatefulWidget {
  const AppShell({super.key});

  @override
  State<AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<AppShell>
    with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  // Al volver a la app (desde WhatsApp, etc.): ¿terminó algún campeonato
  // mientras tanto? Se muestra la celebración sin tener que reiniciarla.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && mounted) {
      Celebrations.check(context);
      _checkPrompts();
    }
  }

  int _index = 0;
  // Pestañas ya abiertas al menos una vez. Antes las 5 se armaban al abrir
  // la app y todas pedían sus datos a la vez (~10 consultas extra que
  // competían con las del Inicio y lo hacían tardar). Ahora cada una carga
  // recién la primera vez que se visita y después queda viva (IndexedStack).
  final Set<int> _opened = {0};

  // Índices fijos (otras pantallas llaman switchTab(3) para Campeonatos):
  // 0 Inicio · 1 (antes Calendario: ahora redirige a Campeonatos › Míos) ·
  // 2 Mi juego · 3 Campeonatos · 4 Ranking.
  static const _tabs = [
    HomeScreen(),
    SizedBox.shrink(),
    MyGameHub(),
    CompetitionsHub(),
    RankingScreen(),
  ];

  /// Barra de abajo: Inicio · Campeonatos · Mi juego. Sin "Ranking"
  /// (2026-11-26): el ranking lo ve cada administrador en su panel; los
  /// jugadores no tienen ranking general por ahora. (El índice 4 queda por
  /// si se vuelve a activar.)
  static const _navTabs = [0, 3, 2];

  // Mismo lenguaje que CyberPageRoute (ver cyber_page_route.dart) pero para
  // un solo widget: el IndexedStack se apaga, en el punto más bajo se
  // cambia el índice (no se ve, así que no hay salto brusco) y se vuelve
  // a encender — en vez de un cambio instantáneo sin transición.
  // Cambio de pestaña más ágil (antes 420 ms).
  static const _pulseDuration = Duration(milliseconds: 260);
  late final AnimationController _pulse = AnimationController(
    vsync: this,
    duration: _pulseDuration,
  );

  // Se crean UNA vez: cada CurvedAnimation se cuelga del controlador y no se
  // suelta nunca; creadas en build() se acumulaban en cada cambio de pestaña
  // o pantalla y la app se iba poniendo más lenta con el uso.
  late final Animation<double> _contentOpacity = CyberTransition.contentOpacity(_pulse);

  // Pestaña a la que vuelve la flecha ← cuando se llegó con un enlace
  // ("Ver estadísticas" en el Inicio). Tocando la barra de abajo no hay.
  int? _returnTab;
  final _scaffoldKey = GlobalKey<ScaffoldState>();
  /// Navegador de las pestañas: lo que se abre desde una pestaña (campeonato,
  /// perfil, partido…) va acá adentro, así la barra de abajo no desaparece.
  final _tabNav = GlobalKey<NavigatorState>();
  bool _nestedCanPop = false;
  late final _nestedObserver = _NestedObserver(onDepth: _onDepth, onChange: () {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final can = _tabNav.currentState?.canPop() ?? false;
      if (can != _nestedCanPop) setState(() => _nestedCanPop = can);
    });
  });

  // La barra de arriba es transparente al inicio de una pantalla y toma color
  // al bajar. Se recuerda por pantalla abierta (la primera es la pestaña): al
  // volver a una que estaba más abajo, la barra sigue con color.
  final _barSolid = ValueNotifier<bool>(false);
  final List<bool> _scrolled = [false];
  DateTime _depthAt = DateTime(2000);

  void _onDepth(int change, {bool page = true}) {
    _depthAt = DateTime.now();
    if (change > 0) {
      // Un menú o una hoja encima no cambia la barra de la pantalla de abajo.
      _scrolled.add(page ? false : _scrolled.last);
    } else if (_scrolled.length > 1) {
      _scrolled.removeLast();
    }
    // Después del cuadro: el aviso llega mientras el navegador se arma.
    WidgetsBinding.instance.addPostFrameCallback((_) => _syncBar());
  }

  void _syncBar() {
    if (!mounted) return;
    // Campeonatos y Mi juego: su título y pestañas quedan fijos arriba (la
    // lista pasa por debajo de ellos, no de la barra).
    _barSolid.value = _scrolled.last && (_scrolled.length > 1 || _index == 0);
  }

  bool _onScroll(ScrollNotification n) {
    // Recién abierta otra pantalla, la de atrás puede seguir deslizándose sola:
    // ese movimiento no es de la que se está viendo.
    final settling = DateTime.now().difference(_depthAt) < const Duration(milliseconds: 400);
    if (!settling && n.depth == 0 && n.metrics.axis == Axis.vertical) {
      _scrolled.last = n.metrics.pixels > 4;
      _syncBar();
    }
    return EFBottomNav.onScroll(n);
  }

  Future<void> _loadMe() async {
    try {
      CurrentUser.me.value = await ProfileApi().getMe();
    } catch (_) {}
  }

  late final Future<String?> _myIdFuture = SessionStorage().getUserId();

  Future<void> _openProfile() async {
    await _tabNav.currentState?.pushNamed(AppRoutes.profile);
    _loadMe();
  }

  /// Ajustes: pantalla con Arbitraje, Ayuda y Cuenta (antes una hoja).
  Future<void> _openSettings() async {
    await _tabNav.currentState?.push(CyberPageRoute(
      builder: (_) => SettingsScreen(
        versionLabel: AppUpdate.label,
        sections: [
          ("Arbitraje", [
            SettingsOption(
              icon: Icons.qr_code_scanner_rounded,
              title: "Arbitrar con QR",
              subtitle: "Escanea el código de la mesa para anotar el partido",
              onTap: () => _tabNav.currentState?.push(CyberPageRoute(builder: (_) => const RefereeScanScreen())),
            ),
          ]),
          ("Ayuda", [
            SettingsOption(
              icon: Icons.help_outline_rounded,
              title: "Ayuda y contacto",
              subtitle: "Reportar un problema o hacer una consulta",
              onTap: _contactSupport,
            ),
            SettingsOption(
              icon: Icons.privacy_tip_outlined,
              title: "Política de privacidad",
              external: true,
              onTap: () => launchUrl(Uri.parse(AppConfig.privacyUrl), mode: LaunchMode.externalApplication),
            ),
          ]),
          ("Cuenta", [
            SettingsOption(icon: Icons.logout_rounded, title: "Cerrar sesión", onTap: _logout),
            SettingsOption(icon: Icons.delete_forever_rounded, title: "Eliminar cuenta", danger: true, onTap: _deleteAccount),
          ]),
        ],
      ),
    ));
  }

  // Correo a soporte con la versión y el celular ya escritos (lo primero que
  // hay que saber para revisar un problema).
  Future<void> _contactSupport() async {
    final body = "\n\n—\nVersión de la app: ${AppUpdate.label}\nCelular: ${defaultTargetPlatform.name}";
    final uri = Uri(
      scheme: "mailto",
      path: AppConfig.supportEmail,
      query: "subject=${Uri.encodeComponent("Ayuda MyTTM")}&body=${Uri.encodeComponent(body)}",
    );
    final opened = await launchUrl(uri);
    if (!opened && mounted) {
      showToast(context, "Escríbenos a ${AppConfig.supportEmail}");
    }
  }

  // Exigido por Google Play: la cuenta se puede borrar desde la app. Doble
  // confirmación porque no se puede deshacer.
  Future<void> _deleteAccount() async {
    final ok = await confirmAction(
      context,
      title: "Eliminar cuenta",
      message:
          "Se borrarán tu nombre, email, foto y ficha de jugador. Tus resultados de partidos quedarán como \"Jugador eliminado\". Esto no se puede deshacer.",
      confirmLabel: "Continuar",
      danger: true,
    );
    if (!ok || !mounted) return;
    final sure = await confirmAction(
      context,
      title: "¿Seguro?",
      message: "Tu cuenta se eliminará ahora y no podrás recuperarla.",
      confirmLabel: "Eliminar mi cuenta",
      danger: true,
    );
    if (!sure) return;
    try {
      await ProfileApi().deleteAccount();
    } catch (e) {
      if (mounted) showToast(context, e.toString(), error: true);
      return;
    }
    await PushService.unregister();
    await SessionStorage().clearAll();
    if (!mounted) return;
    showToast(context, "Tu cuenta fue eliminada.");
    Navigator.pushAndRemoveUntil(context, CyberPageRoute(builder: (_) => const SplashGate()), (route) => false);
  }

  Future<void> _logout() async {
    final ok = await confirmAction(
      context,
      title: "Cerrar sesión",
      message: "¿Quieres cerrar sesión y volver al inicio de sesión?",
      confirmLabel: "Cerrar sesión",
      danger: true,
      icon: Icons.logout_rounded,
    );
    if (!ok) return;
    await PushService.unregister();
    await SessionStorage().clearAll();
    if (!mounted) return;
    Navigator.pushAndRemoveUntil(context, CyberPageRoute(builder: (_) => const SplashGate()), (route) => false);
  }

  void _switchTab(int index, {bool link = false}) {
    // "Calendario" ya no es pestaña propia: es "Míos" dentro de Campeonatos.
    if (index == 1) {
      CompetitionsHub.segment.value = 1;
      index = 3;
    }
    _tabNav.currentState?.popUntil((r) => r.isFirst);
    if (index == _index) return;
    final from = _index;
    // Al Inicio no se "vuelve": es la raíz.
    setState(() => _returnTab = link && index != 0 ? from : null);
    _pulse.forward(from: 0);
    final delay = Duration(
      milliseconds:
          (_pulseDuration.inMilliseconds * CyberTransition.crossoverAt).round(),
    );
    Future.delayed(delay, () {
      if (mounted) {
        setState(() {
          _opened.add(index);
          _index = index;
        });
        _syncBar();
      }
    });
  }

  // Llegó un aviso con la app abierta: puede ser que la mesa pida confirmar.
  int _lastUnread = 0;
  void _onUnread() {
    final now = NotificationPopups.unread.value;
    final grew = now > _lastUnread;
    _lastUnread = now;
    if (grew && mounted) _checkPrompts();
  }

  /// "¿Eres tú?" y después los regalos: de a una ventana.
  Future<void> _checkPrompts() async {
    await AccountLinks.check(context);
    if (mounted) await GiftInbox.check(context);
  }

  @override
  void initState() {
    super.initState();
    // Link de campeonato que llegó antes de tener sesión (o con la app
    // cerrada): se abre ahora, encima de las pestañas.
    WidgetsBinding.instance.addPostFrameCallback((_) => DeepLinks.shellReady());
    // Con sesión: permiso de notificaciones y registro del celular. Después
    // (para no encimar ventanas), si hay una versión nueva publicada se
    // sugiere una vez.
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      await PushService.register();
      if (mounted) await AppUpdate.suggest(context);
    });
    // Avisos tipo Facebook de las notificaciones nuevas (abajo a la izquierda).
    AccountLinks.reset();
    NotificationPopups.unread.addListener(_onUnread);
    NotificationPopups.start();
    // Posición final de un campeonato recién terminado (aparece sola).
    WidgetsBinding.instance.addPostFrameCallback((_) {
      Future.delayed(const Duration(milliseconds: 1200), () {
        if (mounted) Celebrations.check(context);
        if (mounted) _checkPrompts();
      });
    });
    _loadMe();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // El toast sube por encima de la barra de abajo mientras esta ruta esté al frente.
    ToastLayout.shellRoute = ModalRoute.of(context);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    if (ToastLayout.shellRoute == ModalRoute.of(context)) ToastLayout.shellRoute = null;
    DeepLinks.shellGone();
    NotificationPopups.unread.removeListener(_onUnread);
    NotificationPopups.stop();
    _pulse.dispose();
    _barSolid.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {

    return PopScope(
      canPop: _index == 0 && !_nestedCanPop,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        final nav = _tabNav.currentState;
        if (nav != null && nav.canPop()) {
          nav.pop();
        } else if (_index != 0) {
          _switchTab(_returnTab ?? 0);
        }
      },
      child: Scaffold(
      key: _scaffoldKey,
      backgroundColor: AppColors.scorifyBg,
      // La barra de abajo flota sobre el fondo (el contenido termina arriba
      // de ella por el SafeArea del cuerpo).
      extendBody: true,
      // Secciones en la barra de abajo; el menú (☰) queda para lo que no
      // es una sección: arbitrar, ajustes y cerrar sesión.
      // Menú como la web: tu cuenta, las secciones (la actual marcada) y Mi perfil.
      drawer: AppDrawer(
        onAccount: _openProfile,
        main: [
          DrawerItem("Inicio", () => _switchTab(0), selected: _index == 0),
          DrawerItem("Campeonatos", () => _switchTab(3), selected: _index == 3),
          DrawerItem("Mi juego", () => _switchTab(2), selected: _index == 2),
          DrawerItem("Mi perfil", _openProfile),
        ],
        more: [
          DrawerItem("Buscar jugador",
              () => _tabNav.currentState?.push(CyberPageRoute(builder: (_) => const PlayerSearchScreen()))),
          DrawerItem("Arbitrar con QR",
              () => _tabNav.currentState?.push(CyberPageRoute(builder: (_) => const RefereeScanScreen()))),
        ],
        // Ajustes abajo, encima de "Cerrar sesión".
        bottom: [DrawerItem("Ajustes", _openSettings)],
        onLogout: _logout,
      ),
      bottomNavigationBar: EFBottomNav(
        currentIndex: _navTabs.contains(_index) ? _navTabs.indexOf(_index) : 0,
        onTap: (i) => _switchTab(_navTabs[i]),
        items: const [
          EFNavItem(label: "Inicio", icon: Icons.home_outlined, activeIcon: Icons.home_rounded),
          EFNavItem(label: "Campeonatos", icon: Icons.emoji_events_outlined, activeIcon: Icons.emoji_events_rounded),
          EFNavItem(label: "Mi juego", icon: Icons.leaderboard_outlined, activeIcon: Icons.leaderboard_rounded),
        ],
        // Tu avatar al final: directo a tu perfil (como la web).
        extra: FutureBuilder<String?>(
          future: _myIdFuture,
          builder: (context, snap) => Semantics(
            button: true,
            label: "Mi perfil",
            child: InkWell(
              customBorder: const CircleBorder(),
              onTap: _openProfile,
              child: Padding(padding: const EdgeInsets.all(4), child: UserAvatar(userId: snap.data, size: 32)),
            ),
          ),
        ),
      ),
      body: Builder(builder: (context) {
        final mq = MediaQuery.of(context);
        // La barra de arriba flota transparente: cada pantalla ocupa todo el
        // alto (sus luces llegan al borde) y su SafeArea deja libre la barra.
        final top = mq.padding.top + WebTopBar.height;
        return Stack(fit: StackFit.expand, children: [
          // Detrás de todo, para que los cambios de pantalla no pasen por negro.
          const PageLightsBackground(PageLights.tenue),
          MediaQuery(
            data: mq.copyWith(
              padding: mq.padding.copyWith(top: top),
              viewPadding: mq.viewPadding.copyWith(top: mq.viewPadding.top + WebTopBar.height),
            ),
          child: FadeTransition(
            opacity: _contentOpacity,
            // La pestaña que se va sube un poco al apagarse; la que entra
            // llega desde abajo y se asienta (mismo lenguaje que las rutas).
            child: AnimatedBuilder(
              animation: _pulse,
              builder: (context, inner) {
                const cut = CyberTransition.crossoverAt;
                final t = _pulse.value;
                final dy = t == 0 || t == 1
                    ? 0.0
                    : t < cut
                        // La que se va baja un poco; la que entra sube desde abajo.
                        ? 14 * Curves.easeInCubic.transform(t / cut)
                        : 22 * (1 - CyberTransition.premium.transform((t - cut) / (1 - cut)));
                return Transform.translate(offset: Offset(0, dy), child: inner);
              },
              child: Stack(
                children: [
                  AppShellScope(
                    switchTab: _switchTab,
                    currentIndex: _index,
                    returnTab: _returnTab,
                    openMenu: () => _scaffoldKey.currentState?.openDrawer(),
                    openProfile: _openProfile,
                    // La barra de abajo se esconde al hacer scroll en cualquier
                    // pantalla (pestañas y las que se abren encima).
                    child: NotificationListener<ScrollNotification>(
                      onNotification: _onScroll,
                      child: Navigator(
                      key: _tabNav,
                      observers: [_nestedObserver],
                      onGenerateRoute: (settings) {
                        if (settings.name == Navigator.defaultRouteName) {
                          return PageRouteBuilder(
                            settings: settings,
                            pageBuilder: (_, __, ___) => _TabsHost(tabs: _tabs, opened: _opened),
                          );
                        }
                        return AppRoutes.onGenerateRoute(settings);
                      },
                    )),
                  ),
                ],
              ),
            ),
          ),
          ),
          Positioned(
            left: 0,
            right: 0,
            top: 0,
            child: ValueListenableBuilder<bool>(
              valueListenable: _barSolid,
              builder: (context, solid, _) => WebTopBar(
                solid: solid,
                onMenu: () => _scaffoldKey.currentState?.openDrawer(),
                onNotifications: () => Navigator.of(context, rootNavigator: true).push(SidePanelRoute(child: const NotificationsScreen())),
                topInset: mq.padding.top,
              ),
            ),
          ),
        ]);
      }),
    ),
    );
  }
}

/// Permite que cualquier pestaña (p.ej. el botón "Ver todos" del banner de
/// campeonatos en Home) le pida al shell que cambie de pestaña sin tener que
/// empujar una segunda instancia de esa pantalla por encima. También expone
/// qué pestaña está activa — como el IndexedStack mantiene todas las
/// pestañas vivas (no las recrea al volver), esto es lo que le permite a
/// cada una recargar sus datos sola cuando el usuario vuelve a ella, en vez
/// de necesitar un botón de actualizar manual.
/// Tu perfil, cargado una vez por el shell y compartido: el avatar del
/// encabezado (al lado de la campana) lo lee de acá en vez de pedirlo de
/// nuevo en cada pantalla.
class CurrentUser {
  CurrentUser._();
  static final me = ValueNotifier<UserProfile?>(null);
}

class AppShellScope extends InheritedWidget {
  final void Function(int index, {bool link}) switchTab;
  final int currentIndex;
  /// Pestaña de la que se vino con un enlace (para la flecha ←), o null.
  final int? returnTab;
  /// Abre el menú lateral (☰).
  final VoidCallback? openMenu;
  /// Abre tu perfil (avatar del encabezado) y al volver lo recarga.
  final VoidCallback? openProfile;

  const AppShellScope({
    super.key,
    required this.switchTab,
    required this.currentIndex,
    this.returnTab,
    this.openMenu,
    this.openProfile,
    required super.child,
  });

  static AppShellScope? of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<AppShellScope>();

  @override
  bool updateShouldNotify(AppShellScope oldWidget) =>
      switchTab != oldWidget.switchTab ||
      currentIndex != oldWidget.currentIndex ||
      returnTab != oldWidget.returnTab;
}

/// Raíz del navegador interno: las pestañas (vivas una vez abiertas). Lee la
/// pestaña activa de AppShellScope, así se redibuja al cambiar.
class _TabsHost extends StatelessWidget {
  final List<Widget> tabs;
  final Set<int> opened;
  const _TabsHost({required this.tabs, required this.opened});

  /// Cada pestaña con las luces de su sección. El Inicio trae su propio fondo.
  Widget _page(int i) => i == 0
      ? tabs[0]
      // La primera vez entra completa, con sus datos y fotos.
      : LoadingCurtain(
          child: PrismBackground(
            lights: switch (i) { 2 => PageLights.juego, 3 => PageLights.campeonatos, _ => PageLights.copa },
            child: SafeArea(bottom: false, child: tabs[i]),
          ),
        );

  @override
  Widget build(BuildContext context) {
    final index = AppShellScope.of(context)?.currentIndex ?? 0;
    return IndexedStack(
      index: index,
      children: [
        for (var i = 0; i < tabs.length; i++) opened.contains(i) ? _page(i) : const SizedBox.shrink(),
      ],
    );
  }
}

/// Avisa al shell cuando se abre o cierra algo en el navegador interno
/// (para que "volver" sepa si cierra una pantalla o cambia de pestaña).
class _NestedObserver extends NavigatorObserver {
  final VoidCallback onChange;
  /// Se abrió (+1) o se cerró (−1) algo encima; page = pantalla completa.
  final void Function(int change, {bool page}) onDepth;
  _NestedObserver({required this.onChange, required this.onDepth});
  @override
  void didPush(Route route, Route? previousRoute) {
    if (previousRoute != null) onDepth(1, page: route is PageRoute);
    onChange();
  }

  @override
  void didPop(Route route, Route? previousRoute) {
    onDepth(-1);
    onChange();
  }

  @override
  void didRemove(Route route, Route? previousRoute) {
    onDepth(-1);
    onChange();
  }

  @override
  void didReplace({Route? newRoute, Route? oldRoute}) => onChange();
}
