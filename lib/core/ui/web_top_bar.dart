import "package:myttmi/core/ui/effects.dart";
import "package:flutter/material.dart";
import "package:myttmi/core/constants/app_colors.dart";
import "package:myttmi/core/constants/app_typography.dart";
import "package:myttmi/features/notifications/notification_popups.dart";

/// Barra de arriba: ☰ a la izquierda, el logo con "MYTTM" al centro y, a la
/// derecha, el modo claro/oscuro (sol/luna) y la campana de notificaciones
/// con su punto rojo. Va fija sobre todas las pantallas de la app (pestañas y las que
/// se abren desde ellas).
class WebTopBar extends StatelessWidget {
  final VoidCallback? onMenu;
  final VoidCallback? onNotifications;
  final double topInset;
  const WebTopBar({super.key, this.onMenu, this.onNotifications, this.topInset = 0});

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<bool>(
      valueListenable: AppColors.light,
      builder: (context, light, _) => Container(
        padding: EdgeInsets.only(top: topInset),
        decoration: BoxDecoration(
          color: AppColors.scorifyNavbar,
        ),
        child: SizedBox(
          height: 58,
          child: Row(
            children: [
              const SizedBox(width: 8),
              _BarIcon(icon: Icons.menu_rounded, label: "Menú", onTap: onMenu),
              // Mismo ancho que el ícono de tema de la derecha: el logo queda al medio.
              const SizedBox(width: 44),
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
              _BarIcon(
                icon: light ? Icons.dark_mode_outlined : Icons.light_mode_outlined,
                label: light ? "Modo oscuro" : "Modo claro",
                onTap: () => AppColors.setLight(!light),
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
