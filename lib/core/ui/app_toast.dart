import "package:myttmi/core/helpers/friendly_error.dart";
import "dart:async";

import "package:flutter/material.dart";
import "package:myttmi/core/constants/app_colors.dart";
import "package:myttmi/core/constants/app_typography.dart";
import "package:myttmi/core/navigation/deep_links.dart";

/// Aviso de confirmación (✓ verde) o error (✕ rojo) de una acción: una
/// píldora centrada abajo, sobre la barra de navegación, con contraste
/// invertido (blanca en oscuro, negra en claro); se apilan si hay varias. Las notificaciones lo usan
/// solo con la app abierta, cuando el teléfono no muestra la push.

/// Dónde está la barra de navegación de abajo: AppShell se registra acá y los
/// avisos suben por encima de ella mientras sus pestañas estén al frente.
class ToastLayout {
  ToastLayout._();
  static ModalRoute<dynamic>? shellRoute;
  static const double navBarHeight = 62; // barra de abajo (Inicio · Campeonatos · Mi juego)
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
    final onShell = ToastLayout.shellRoute?.isCurrent ?? false;
    // Píldora centrada abajo: sobre el teclado si está abierto; si no, justo
    // encima de la barra de navegación (o a 20 px del borde fuera del shell).
    final bottom = mq.viewInsets.bottom > 0
        ? mq.viewInsets.bottom + 12
        : mq.padding.bottom + (onShell ? ToastLayout.navBarHeight + 12 : 20);
    return Positioned(
      left: 16,
      right: 16,
      bottom: bottom,
      child: ValueListenableBuilder<Set<int>>(
        valueListenable: PopupStack._leaving,
        builder: (_, leaving, __) => ValueListenableBuilder<List<PopupItem>>(
          valueListenable: PopupStack._items,
          builder: (_, list, __) => Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              // El más nuevo queda abajo (más cerca del dedo).
              for (final n in list)
                Padding(
                  key: ValueKey(n.id),
                  padding: const EdgeInsets.only(top: 8),
                  child: _Popup(item: n, leaving: leaving.contains(n.id)),
                ),
            ],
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
  // Sube un poco desde abajo y aparece; al irse baja y se desvanece.
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 380),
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

  static Color _color(PopupTone t) => switch (t) {
        PopupTone.good => const Color(0xFF22C55E),
        PopupTone.bad => const Color(0xFFEF4444),
        PopupTone.time => const Color(0xFFEAB308),
        PopupTone.info => AppColors.scorifyMint,
      };

  @override
  Widget build(BuildContext context) {
    final n = widget.item;
    final curve = CurvedAnimation(parent: _c, curve: Curves.easeOutCubic, reverseCurve: Curves.easeInCubic);
    final size = CurvedAnimation(parent: _c, curve: const Interval(0, 0.5, curve: Curves.easeOut), reverseCurve: const Interval(0.4, 1, curve: Curves.easeIn));
    final accent = _color(n.tone);
    // Contraste invertido respecto de la pantalla: blanca en modo oscuro y
    // casi negra en modo claro. Así se nota sin colores chillones.
    final light = AppColors.isLight;
    final bg = light ? const Color(0xFF14181F) : const Color(0xFFF7F8FA);
    final fg = light ? Colors.white : const Color(0xFF0E1116);
    final muted = light ? const Color(0xB3FFFFFF) : const Color(0xFF5B6472);
    final body = (n.body ?? "").trim();
    final compact = body.isEmpty;

    final Widget leading = n.leading ??
        (n.emoji != null
            ? Text(n.emoji!, style: const TextStyle(fontSize: 18))
            : Container(
                width: 24,
                height: 24,
                alignment: Alignment.center,
                decoration: BoxDecoration(color: accent, shape: BoxShape.circle),
                child: Icon(n.icon ?? Icons.notifications_rounded, color: Colors.white, size: 16),
              ));

    final pill = Material(
      color: bg,
      elevation: 10,
      shadowColor: Colors.black.withValues(alpha: 0.5),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(compact ? 999 : 20)),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () {
          PopupStack.dismiss(n.id);
          n.onTap?.call();
        },
        child: Padding(
          padding: EdgeInsets.fromLTRB(14, compact ? 11 : 12, compact ? 18 : 8, compact ? 11 : 12),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: compact ? CrossAxisAlignment.center : CrossAxisAlignment.start,
            children: [
              leading,
              const SizedBox(width: 10),
              Flexible(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      n.title,
                      maxLines: compact ? 3 : 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontFamily: AppTypography.body, fontSize: 14, height: 1.3, fontWeight: FontWeight.w600, color: fg),
                    ),
                    if (!compact) ...[
                      const SizedBox(height: 2),
                      Text(
                        body,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontFamily: AppTypography.body, fontSize: 12.5, height: 1.3, color: muted),
                      ),
                    ],
                  ],
                ),
              ),
              if (!compact)
                InkResponse(
                  onTap: () => PopupStack.dismiss(n.id),
                  radius: 16,
                  child: Padding(padding: const EdgeInsets.all(4), child: Icon(Icons.close_rounded, size: 16, color: muted)),
                ),
            ],
          ),
        ),
      ),
    );

    return SizeTransition(
      sizeFactor: size,
      axisAlignment: 1,
      child: FadeTransition(
        opacity: curve,
        child: SlideTransition(
          position: Tween(begin: const Offset(0, 0.6), end: Offset.zero).animate(curve),
          child: ScaleTransition(scale: Tween(begin: 0.94, end: 1.0).animate(curve), child: pill),
        ),
      ),
    );
  }
}
