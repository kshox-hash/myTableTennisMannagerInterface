import "package:myttmi/features/notifications/notification_nav.dart";
import "package:myttmi/core/ui/motion.dart";
import "package:flutter/material.dart";
import "package:myttmi/core/api/api_http.dart";
import "package:myttmi/core/constants/app_colors.dart";
import "package:myttmi/core/constants/app_typography.dart";
import "package:myttmi/core/ui/list_states.dart";
import "package:myttmi/core/ui/prism_background.dart";
import "package:myttmi/core/ui/top_header.dart";
import "package:myttmi/features/notifications/api/notifications_api.dart";
import "package:myttmi/features/notifications/models/notification_model.dart";

class NotificationsScreen extends StatefulWidget {
  const NotificationsScreen({super.key});

  @override
  State<NotificationsScreen> createState() => _NotificationsScreenState();
}

class _NotificationsScreenState extends State<NotificationsScreen> {
  final _api = NotificationsApi();
  Future<NotificationsSnapshot>? _future;
  // Filtro como la web: Todas / No leídas.
  bool _unreadOnly = false;

  // Ícono y color de cada aviso (como la web).
  (IconData, Color) _look(String type) {
    if (type.startsWith("referee")) return (Icons.gavel_rounded, AppColors.scorifyMint);
    if (type == "match_up_soon" || type == "match_on_table" || type == "next_match_ready") return (Icons.schedule_rounded, AppColors.scorifyPending);
    if (type.startsWith("group") || type == "groups_started" || type == "groups_ending") return (Icons.groups_outlined, AppColors.scorifyMint);
    if (type.startsWith("bracket") || type == "final_position" || type == "tournament_finished") return (Icons.emoji_events_outlined, AppColors.scorifyMint);
    if (type.startsWith("enrollment")) return (Icons.how_to_reg_outlined, AppColors.scorifyMint);
    if (type.startsWith("club")) return (Icons.shield_outlined, AppColors.scorifyMint);
    if (type == "tournament_cancelled") return (Icons.event_busy_outlined, AppColors.scorifyNegative);
    return (Icons.notifications_none_rounded, AppColors.scorifyMint);
  }

  String _when(String iso) {
    final d = DateTime.tryParse(iso)?.toLocal();
    if (d == null) return "";
    final h = d.hour % 12 == 0 ? 12 : d.hour % 12;
    return "${d.day}/${d.month} $h:${d.minute.toString().padLeft(2, "0")} ${d.hour < 12 ? "a. m." : "p. m."}";
  }

  @override
  void initState() {
    super.initState();
    _future = InstantLoad.run(() => _api.list(), (d) {
      if (mounted) setState(() => _future = Future.value(d));
    });
  }

  void _load() {
    setState(() {
      _future = _api.list();
    });
  }

  Future<void> _markRead(AppNotification n) async {
    if (!n.isRead) {
      try {
        await _api.markRead(n.idNotification);
        _load();
      } catch (_) {}
    }
    if (!mounted) return;
    _open(n);
  }

  void _open(AppNotification n) => openNotification(Navigator.of(context), n);

  Future<void> _markAllRead() async {
    try {
      await _api.markAllRead();
      _load();
    } catch (_) {}
  }

  String _timeAgo(String iso) {
    final d = DateTime.tryParse(iso);
    if (d == null) return "";
    final diff = DateTime.now().difference(d);
    if (diff.inMinutes < 1) return "ahora";
    if (diff.inMinutes < 60) return "hace ${diff.inMinutes} min";
    if (diff.inHours < 24) return "hace ${diff.inHours} h";
    return "hace ${diff.inDays} d";
  }

  // Agrupa por "Hoy" / "Ayer" / "Esta semana" / "Más antiguo" para que la
  // lista se lea como una línea de tiempo en vez de un bloque plano.
  String _dayBucket(String iso) {
    final d = DateTime.tryParse(iso)?.toLocal();
    if (d == null) return "Más antiguo";
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final day = DateTime(d.year, d.month, d.day);
    final diffDays = today.difference(day).inDays;
    if (diffDays == 0) return "Hoy";
    if (diffDays == 1) return "Ayer";
    if (diffDays < 7) return "Esta semana";
    return "Más antiguo";
  }

  List<Object> _groupByDay(List<AppNotification> items) {
    const order = ["Hoy", "Ayer", "Esta semana", "Más antiguo"];
    final buckets = <String, List<AppNotification>>{};
    for (final n in items) {
      buckets.putIfAbsent(_dayBucket(n.createdAt), () => []).add(n);
    }
    final result = <Object>[];
    for (final label in order) {
      final group = buckets[label];
      if (group == null || group.isEmpty) continue;
      result.add(label);
      result.addAll(group);
    }
    return result;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.scorifyBg,
      body: PrismBackground(
        child: SafeArea(
          child: ScrollingHeaderPage(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              header: [
                const SizedBox(height: 16),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Row(children: [
                      Expanded(child: Text("Notificaciones", style: AppTypography.h1.copyWith(fontSize: 27))),
                      // Se abre como panel: se cierra con la X.
                      HeaderIconButton(icon: Icons.close_rounded, onTap: () => Navigator.pop(context)),
                    ]),
                    const SizedBox(height: 6),
                    TapFeedback(
                      onTap: _markAllRead,
                      child: Text("Marcar todas como leídas",
                          style: TextStyle(fontFamily: AppTypography.body, fontSize: 14.5, fontWeight: FontWeight.w600, color: AppColors.scorifyMint)),
                    ),
                    const SizedBox(height: 12),
                    FutureBuilder<NotificationsSnapshot>(
                      future: _future,
                      builder: (context, snap) {
                        final unread = (snap.data?.items ?? const <AppNotification>[]).where((n) => !n.isRead).length;
                        Widget pill(String label, bool on, VoidCallback tap) => TapFeedback(
                              onTap: tap,
                              child: Container(
                                padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 8),
                                decoration: BoxDecoration(color: on ? AppColors.scorifyMint : AppColors.scorifyInput, borderRadius: BorderRadius.circular(99)),
                                child: Text(label,
                                    style: TextStyle(
                                        fontFamily: AppTypography.body,
                                        fontSize: 13.5,
                                        fontWeight: FontWeight.w700,
                                        color: on ? AppColors.scorifyOnMint : AppColors.scorifyTextMuted)),
                              ),
                            );
                        return Row(children: [
                          pill("Todas", !_unreadOnly, () => setState(() => _unreadOnly = false)),
                          const SizedBox(width: 8),
                          pill(unread > 0 ? "No leídas ($unread)" : "No leídas", _unreadOnly, () => setState(() => _unreadOnly = true)),
                        ]);
                      },
                    ),
                  ]),
                ),
                const SizedBox(height: 10),
              ],
              body: RefreshIndicator(
                    color: AppColors.scorifyMint,
                    onRefresh: () async {
                      _load();
                      await _future;
                    },
                    child: FutureBuilder<NotificationsSnapshot>(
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
                                    "No pudimos cargar tus notificaciones.\n${snap.error}",
                                onRetry: _load,
                              ),
                            ],
                          );
                        }

                        final items = (snap.data?.items ?? []).where((n) => !_unreadOnly || !n.isRead).toList();
                        if (items.isEmpty) {
                          return ListView(
                            children: const [
                              Padding(
                                padding: EdgeInsets.only(top: 40),
                                child: EmptyState(
                                  icon: Icons.notifications_none_rounded,
                                  message: "No tienes notificaciones.",
                                ),
                              ),
                            ],
                          );
                        }

                        // Estilo Facebook: filas a todo el ancho separadas por una
                        // línea fina, sin íconos (carga más liviana); las no leídas
                        // con fondo destacado y un punto celeste.
                        final grouped = _groupByDay(items);
                        return ListView.builder(
                          itemCount: grouped.length,
                          itemBuilder: (context, i) {
                            final entry = grouped[i];
                            if (entry is String) {
                              return Padding(
                                padding: EdgeInsets.fromLTRB(
                                  16,
                                  i == 0 ? 4 : 18,
                                  16,
                                  8,
                                ),
                                child: Text(
                                  entry.toUpperCase(),
                                  style: TextStyle(
                                    fontFamily: AppTypography.body,
                                    fontSize: 12,
                                    fontWeight: FontWeight.w800,
                                    letterSpacing: 1.1,
                                    color: AppColors.scorifyTextMuted,
                                  ),
                                ),
                              );
                            }
                            final n = entry as AppNotification;
                            final (icon, tone) = _look(n.type);
                            return Padding(
                              padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                              child: Material(
                                color: n.isRead ? AppColors.scorifyCardFill : AppColors.scorifyMint.withValues(alpha: 0.08),
                                borderRadius: BorderRadius.circular(12),
                                child: InkWell(
                                  borderRadius: BorderRadius.circular(12),
                                  onTap: () => _markRead(n),
                                  child: Padding(
                                    padding: const EdgeInsets.fromLTRB(12, 12, 14, 12),
                                    child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                      Container(
                                        width: 44,
                                        height: 44,
                                        decoration: BoxDecoration(shape: BoxShape.circle, color: tone.withValues(alpha: 0.15)),
                                        child: Icon(icon, size: 21, color: tone),
                                      ),
                                      const SizedBox(width: 12),
                                      Expanded(
                                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                          Text(n.title,
                                              style: TextStyle(fontFamily: AppTypography.body, fontSize: 14.5, fontWeight: FontWeight.w700, color: AppColors.scorifyText)),
                                          const SizedBox(height: 3),
                                          Text(n.message,
                                              style: TextStyle(fontFamily: AppTypography.body, fontSize: 14, height: 1.35, color: AppColors.scorifyTextMuted)),
                                          const SizedBox(height: 5),
                                          Text(_when(n.createdAt),
                                              style: TextStyle(
                                                  fontFamily: AppTypography.body,
                                                  fontSize: 12,
                                                  fontWeight: FontWeight.w700,
                                                  color: n.isRead ? AppColors.scorifyTextFaint : AppColors.scorifyMint)),
                                        ]),
                                      ),
                                      if (!n.isRead)
                                        Container(
                                          width: 9,
                                          height: 9,
                                          margin: const EdgeInsets.only(left: 10, top: 18),
                                          decoration: BoxDecoration(color: AppColors.scorifyMint, shape: BoxShape.circle),
                                        ),
                                    ]),
                                  ),
                                ),
                              ),
                            );
                          },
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
