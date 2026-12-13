import "package:myttmi/core/ui/effects.dart";
import "package:flutter/material.dart";
import "package:myttmi/core/constants/app_colors.dart";
import "package:myttmi/core/constants/app_typography.dart";
import "package:myttmi/features/notifications/notification_popups.dart";

/// Barra de arriba: ☰ a la izquierda, el logo con "MYTTM" al centro y, a la
/// derecha, la campana de notificaciones con su punto rojo. Va encima de todas
/// las pantallas (pestañas y las que se abren desde ellas) y es transparente,
/// como la web: las luces del fondo llegan hasta el borde de la pantalla. Al
/// bajar toma color ([solid]) para que el contenido no se corte en el aire.
class WebTopBar extends StatelessWidget {
  /// Alto sin contar la barra de estado del teléfono.
  static const double height = 58;

  final VoidCallback? onMenu;
  final VoidCallback? onNotifications;
  final double topInset;
  final bool solid;
  const WebTopBar({super.key, this.onMenu, this.onNotifications, this.topInset = 0, this.solid = false});

  @override
  Widget build(BuildContext context) {
    return AnimatedContainer(
      duration: const Duration(milliseconds: 180),
      padding: EdgeInsets.only(top: topInset),
      color: solid ? const Color(0xFF04080C) : const Color(0x0004080C),
      // Material propio: la barra va encima del fondo, fuera del Scaffold.
      child: Material(
        type: MaterialType.transparency,
        child: SizedBox(
          height: height,
          child: Row(
            children: [
              const SizedBox(width: 8),
              _BarIcon(icon: Icons.menu_rounded, label: "Menú", onTap: onMenu),
              Expanded(
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Image.asset(
                      "assets/images/logo-mark.png",
                      height: 28,
                      filterQuality: FilterQuality.medium,
                      isAntiAlias: true,
                    ),
                    const SizedBox(width: 8),
                    Text(
                      "MYTTM",
                      style: TextStyle(
                        fontFamily: AppTypography.display,
                        fontSize: 21,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 0.4,
                        color: AppColors.scorifyText,
                      ),
                    ),
                  ],
                ),
              ),
              // Campana con un punto rojo si hay notificaciones sin leer.
              ValueListenableBuilder<int>(
                valueListenable: NotificationPopups.unread,
                builder: (context, unread, _) => Stack(clipBehavior: Clip.none, children: [
                  // Se sacude una vez cuando llega una notificación nueva.
                  ShakeOnIncrease(
                    count: unread,
                    child: _BarIcon(
                      icon: unread > 0 ? Icons.notifications_rounded : Icons.notifications_none_rounded,
                      label: unread > 0 ? "Notificaciones ($unread sin leer)" : "Notificaciones",
                      onTap: onNotifications,
                    ),
                  ),
                  if (unread > 0)
                    Positioned(
                      right: 9,
                      top: 9,
                      child: Container(width: 9, height: 9, decoration: BoxDecoration(color: AppColors.scorifyBadge, shape: BoxShape.circle)),
                    ),
                ]),
              ),
              const SizedBox(width: 8),
            ],
          ),
        ),
      ),
    );
  }
}

class _BarIcon extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback? onTap;
  const _BarIcon({required this.icon, required this.label, this.onTap});

  @override
  Widget build(BuildContext context) => Semantics(
        button: true,
        label: label,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(8),
          child: SizedBox(
            width: 44,
            height: 44,
            child: Icon(icon, size: 23, color: AppColors.scorifyTextMuted),
          ),
        ),
      );
}
