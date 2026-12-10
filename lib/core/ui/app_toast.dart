import "package:myttmi/core/helpers/friendly_error.dart";
import "dart:async";
import "dart:ui" show ImageFilter;

import "package:flutter/material.dart";
import "package:myttmi/core/constants/app_colors.dart";
import "package:myttmi/core/constants/app_typography.dart";
import "package:myttmi/core/navigation/deep_links.dart";

/// Aviso de confirmación (✓ lima) o error (✕ rojo) de una acción: una
/// tarjeta de vidrio esmerilado al centro de la pantalla, con el ícono en un
/// halo del color del aviso; aparece creciendo suave desde el centro. Se
/// apilan si hay varios. Las notificaciones lo usan solo con la app abierta,
/// cuando el teléfono no muestra la push.

/// Dónde está la barra de navegación de abajo: AppShell se registra acá y los
/// avisos suben por encima de ella mientras sus pestañas estén al frente.
class ToastLayout {
  ToastLayout._();
  static ModalRoute<dynamic>? shellRoute;
  static const double navBarHeight = 62; // barra de abajo (Inicio · Campeonatos · Mi juego), ver EFBottomNav.barHeight
}

enum PopupTone { good, bad, info, time }

class PopupItem {
  final int id;
  final String title;
  final String? body;
  final IconData? icon;
  final String? emoji;
  final Widget? leading;
  final PopupTone tone;
  final bool highlight;
  final VoidCallback? onTap;
  PopupItem._(this.id, this.title, this.body, this.icon, this.emoji, this.leading, this.tone, this.highlight, this.onTap);
}

class PopupStack {
  PopupStack._();

  static const _maxVisible = 4;
  static const _exit = Duration(milliseconds: 320);
  static final ValueNotifier<List<PopupItem>> _items = ValueNotifier(const []);
  static final ValueNotifier<Set<int>> _leaving = ValueNotifier(const {});
  static OverlayEntry? _host;
  static int _seq = 0;

  // El contexto puede ser el del propio Overlay (DeepLinks.overlayContext):
  // ahí Overlay.maybeOf no lo encuentra, porque busca solo hacia arriba. Si
  // no hay contexto, el Overlay del Navigator.
  static OverlayState? _overlay(BuildContext? context) {
    if (context != null) {
      if (context is StatefulElement && context.state is OverlayState) return context.state as OverlayState;
      final o = Overlay.maybeOf(context, rootOverlay: true);
      if (o != null) return o;
    }
    return DeepLinks.navigatorKey.currentState?.overlay;
  }

  static void show({
    BuildContext? context,
    required String title,
    String? body,
    IconData? icon,
    String? emoji,
    Widget? leading,
    PopupTone tone = PopupTone.info,
    bool highlight = false,
    VoidCallback? onTap,
    Duration lifetime = const Duration(seconds: 8),
  }) {
    final overlay = _overlay(context);
    if (overlay == null) return;
    if (_host == null || !_host!.mounted) {
      _host = OverlayEntry(builder: (_) => _PopupStackView()); // sin const: markNeedsBuild debe reconstruirlo
      overlay.insert(_host!);
    } else {
      // Recalcular la altura: el contenedor pudo crearse en otra pantalla
      // (p. ej. el login, sin barra de navegación).
      _host!.markNeedsBuild();
    }
    final item = PopupItem._(++_seq, title, body, icon, emoji, leading, tone, highlight, onTap);
    final all = [..._items.value, item];
    _items.value = all.length > _maxVisible ? all.sublist(all.length - _maxVisible) : all;
    Timer(lifetime, () => dismiss(item.id));
  }

  static void dismiss(int id) {
    if (_leaving.value.contains(id) || !_items.value.any((n) => n.id == id)) return;
    _leaving.value = {..._leaving.value, id};
    Timer(_exit, () {
      _items.value = _items.value.where((n) => n.id != id).toList();
      _leaving.value = {..._leaving.value}..remove(id);
    });
  }

  static void clear() {
    _items.value = const [];
    _leaving.value = const {};
  }
}

/// Confirmación de una acción ("Perfil guardado", "Quedaste inscrito…") o
/// error: el mismo cuadro que las notificaciones, con ✓ verde / ✕ rojo y más
/// breve (el error dura más porque hay que alcanzar a leerlo).
void showToast(BuildContext context, String message, {bool error = false}) {
  PopupStack.show(
    context: context,
    title: error ? friendlyError(message) : message,
    icon: error ? Icons.close_rounded : Icons.check_rounded,
    tone: error ? PopupTone.bad : PopupTone.good,
    lifetime: Duration(milliseconds: error ? 4500 : 2800),
  );
}

class _PopupStackView extends StatelessWidget {
  // ignore: prefer_const_constructors_in_immutables
  _PopupStackView();

  @override
  Widget build(BuildContext context) {
    final mq = MediaQuery.of(context);
    // Al centro de lo que se ve: si el teclado está abierto, al centro de lo
    // que queda arriba de él. Fuera de las tarjetas los toques pasan a la
    // pantalla de abajo.
    return Positioned.fill(
      child: Padding(
        padding: EdgeInsets.fromLTRB(24, mq.padding.top + 24, 24, mq.viewInsets.bottom + mq.padding.bottom + 24),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 360),
            child: ValueListenableBuilder<Set<int>>(
              valueListenable: PopupStack._leaving,
              builder: (_, leaving, __) => ValueListenableBuilder<List<PopupItem>>(
                valueListenable: PopupStack._items,
                builder: (_, list, __) => Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    for (final n in list)
                      Padding(
                        key: ValueKey(n.id),
                        padding: const EdgeInsets.symmetric(vertical: 5),
                        child: _Popup(item: n, leaving: leaving.contains(n.id)),
                      ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _Popup extends StatefulWidget {
  final PopupItem item;
  final bool leaving;
  const _Popup({required this.item, required this.leaving});

  @override
  State<_Popup> createState() => _PopupState();
}

class _PopupState extends State<_Popup> with SingleTickerProviderStateMixin {
  // Crece suave desde el centro (con un leve rebote) y aparece; al irse se
  // achica un poco y se desvanece.
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 420),
    reverseDuration: const Duration(milliseconds: 240),
  )..forward();

  @override
  void didUpdateWidget(covariant _Popup old) {
    super.didUpdateWidget(old);
    if (widget.leaving && !old.leaving) _c.reverse();
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  // Colores por significado: lima = bien, rojo = error, amarillo = hora,
  // celeste = información.
  static Color _color(PopupTone t) => switch (t) {
        PopupTone.good => AppColors.scorifyButterfly,
        PopupTone.bad => AppColors.scorifyNegative,
        PopupTone.time => AppColors.scorifyPending,
        PopupTone.info => AppColors.scorifyMint,
      };

  @override
  Widget build(BuildContext context) {
    final n = widget.item;
    final curve = CurvedAnimation(parent: _c, curve: Curves.easeOutBack, reverseCurve: Curves.easeInCubic);
    final fade = CurvedAnimation(parent: _c, curve: const Interval(0, 0.6, curve: Curves.easeOut), reverseCurve: Curves.easeIn);
    final size = CurvedAnimation(parent: _c, curve: const Interval(0, 0.4, curve: Curves.easeOut), reverseCurve: const Interval(0.5, 1, curve: Curves.easeIn));
    final accent = _color(n.tone);
    final light = AppColors.isLight;
    // Vidrio: oscuro y traslúcido en modo oscuro, blanco lechoso en claro.
    final glass = light ? Colors.white.withValues(alpha: 0.86) : const Color(0xFF0D1A20).withValues(alpha: 0.82);
    final edge = light ? Colors.black.withValues(alpha: 0.06) : Colors.white.withValues(alpha: 0.10);
    final fg = AppColors.scorifyInk;
    final muted = AppColors.scorifyTextMuted;
    final body = (n.body ?? "").trim();
    final compact = body.isEmpty;

    // Ícono dentro de un halo del color del aviso.
    final Widget leading = n.leading ??
        Container(
          width: 40,
          height: 40,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: accent.withValues(alpha: 0.16),
            border: Border.all(color: accent.withValues(alpha: 0.45), width: 1.2),
            boxShadow: [BoxShadow(color: accent.withValues(alpha: 0.35), blurRadius: 16)],
          ),
          child: n.emoji != null
              ? Text(n.emoji!, style: const TextStyle(fontSize: 19))
              : Icon(n.icon ?? Icons.notifications_rounded, color: accent, size: 22),
        );

    final card = DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(18),
        boxShadow: [
          BoxShadow(color: Colors.black.withValues(alpha: light ? 0.16 : 0.55), blurRadius: 32, offset: const Offset(0, 14)),
          BoxShadow(color: accent.withValues(alpha: 0.10), blurRadius: 24),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(18),
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 18, sigmaY: 18),
          child: Material(
            color: glass,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18), side: BorderSide(color: edge)),
            child: InkWell(
              onTap: () {
                PopupStack.dismiss(n.id);
                n.onTap?.call();
              },
              child: Stack(
                children: [
                  // Brillo fino del color del aviso en el borde de arriba.
                  Positioned(
                    top: 0,
                    left: 24,
                    right: 24,
                    child: Container(
                      height: 1.5,
                      decoration: BoxDecoration(
                        gradient: LinearGradient(colors: [accent.withValues(alpha: 0), accent.withValues(alpha: 0.9), accent.withValues(alpha: 0)]),
                      ),
                    ),
                  ),
                  Padding(
                    padding: EdgeInsets.fromLTRB(14, 14, compact ? 20 : 10, 14),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        leading,
                        const SizedBox(width: 13),
                        Flexible(
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                n.title,
                                maxLines: compact ? 3 : 2,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(fontFamily: AppTypography.body, fontSize: 15, height: 1.3, fontWeight: FontWeight.w700, color: fg),
                              ),
                              if (!compact) ...[
                                const SizedBox(height: 3),
                                Text(
                                  body,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(fontFamily: AppTypography.body, fontSize: 13, height: 1.35, color: muted),
                                ),
                              ],
                            ],
                          ),
                        ),
                        if (!compact)
                          InkResponse(
                            onTap: () => PopupStack.dismiss(n.id),
                            radius: 16,
                            child: Padding(padding: const EdgeInsets.all(4), child: Icon(Icons.close_rounded, size: 17, color: muted)),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );

    return SizeTransition(
      sizeFactor: size,
      axisAlignment: 0,
      // SizeTransition alinea a la izquierda: Center deja la tarjeta al medio.
      child: Center(
        child: FadeTransition(
          opacity: fade,
          child: ScaleTransition(scale: Tween(begin: 0.86, end: 1.0).animate(curve), child: card),
        ),
      ),
    );
  }
}
