import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:myttmi/core/constants/app_colors.dart';

class EFNavItem {
  /// No se dibuja (la barra es solo íconos): queda para lectores de pantalla
  /// y para el texto al mantener presionado.
  final String label;

  /// Ícono de contorno (pestaña no activa).
  final IconData icon;

  /// Ícono relleno (pestaña activa). Si falta, se usa [icon].
  final IconData? activeIcon;

  const EFNavItem({required this.label, required this.icon, this.activeIcon});
}

/// Barra de navegación inferior flotante: cápsula angosta y centrada, color
/// petróleo un poco más claro que el fondo, solo íconos; la pestaña activa
/// va dentro de una píldora más clara. Se esconde mientras haces scroll.
class EFBottomNav extends StatelessWidget {
  final int currentIndex;
  final ValueChanged<int> onTap;
  final List<EFNavItem> items;

  /// Botón extra al final (tu avatar, que abre tu perfil).
  final Widget? extra;

  /// Alto de la cápsula.
  static const double barHeight = 52;

  /// Ancho de la cápsula: angosta y centrada (no de borde a borde).
  static const double barWidth = 210;

  /// Separación de la cápsula con el borde de abajo.
  static const double bottomGap = 10;

  /// Espacio total que ocupa (sin el margen del teléfono).
  static const double totalHeight = barHeight + bottomGap;

  /// Espacio al final de las listas de las pestañas: el contenido pasa por
  /// detrás de la barra flotante, pero lo último tiene que poder subir
  /// por encima de ella. (MediaQuery ya trae el alto de la barra + el borde
  /// del teléfono, porque el Scaffold usa extendBody.)
  static double scrollBottom(BuildContext context) => MediaQuery.paddingOf(context).bottom + 12;

  /// Se esconde mientras haces scroll y vuelve cuando la pantalla se queda quieta.
  static final hidden = ValueNotifier<bool>(false);
  static Timer? _showTimer;

  /// Escucha el scroll de las pestañas (solo el vertical: los carruseles
  /// de lado no la mueven).
  static bool onScroll(ScrollNotification n) {
    if (n.metrics.axis != Axis.vertical) return false;
    if (n is ScrollUpdateNotification && (n.scrollDelta ?? 0).abs() > 0.5) {
      hidden.value = true;
      // Por si nunca llega el "terminó" (no debería): vuelve igual.
      _showIn(const Duration(milliseconds: 1500));
    } else if (n is ScrollEndNotification) {
      _showIn(const Duration(milliseconds: 250));
    }
    return false;
  }

  static void _showIn(Duration d) {
    _showTimer?.cancel();
    _showTimer = Timer(d, () => hidden.value = false);
  }

  const EFBottomNav({super.key, required this.currentIndex, required this.onTap, required this.items, this.extra});

  @override
  Widget build(BuildContext context) {
    // Se desliza hacia abajo al esconderse (sin cambiar el espacio que ocupa:
    // el contenido no salta).
    return ValueListenableBuilder<bool>(
      valueListenable: hidden,
      builder: (context, isHidden, child) => IgnorePointer(
        ignoring: isHidden,
        child: AnimatedSlide(
          offset: isHidden ? const Offset(0, 1.4) : Offset.zero,
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOutCubic,
          child: AnimatedOpacity(
            opacity: isHidden ? 0 : 1,
            duration: const Duration(milliseconds: 180),
            child: child,
          ),
        ),
      ),
      child: _bar(),
    );
  }

  Widget _bar() {
    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.only(bottom: bottomGap),
        child: Center(
          heightFactor: 1,
          child: Container(
            width: extra == null ? barWidth : barWidth * 4 / 3,
            height: barHeight,
            padding: const EdgeInsets.all(4),
            decoration: BoxDecoration(
              color: AppColors.scorifyInput,
              borderRadius: BorderRadius.circular(barHeight / 2),
              border: Border.all(color: AppColors.scorifyCardBorder),
              boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.35), blurRadius: 24, offset: const Offset(0, 8))],
            ),
            child: Row(
              children: [
                ...List.generate(items.length, (i) {
                  return Expanded(
                    child: _NavTab(
                      item: items[i],
                      isActive: i == currentIndex,
                      onTap: () {
                        if (i != currentIndex) HapticFeedback.selectionClick();
                        onTap(i);
                      },
                    ),
                  );
                }),
                if (extra != null) Expanded(child: Center(child: extra!)),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _NavTab extends StatelessWidget {
  final EFNavItem item;
  final bool isActive;
  final VoidCallback onTap;

  const _NavTab({required this.item, required this.isActive, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: item.label,
      selected: isActive,
      button: true,
      excludeSemantics: true,
      child: Tooltip(
        message: item.label,
        triggerMode: TooltipTriggerMode.longPress,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: onTap,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 200),
            curve: Curves.easeOut,
            decoration: BoxDecoration(
              color: isActive ? AppColors.scorifySurface3 : Colors.transparent,
              borderRadius: BorderRadius.circular(99),
            ),
            // Celeste = marca y navegación (el lima queda para "ganaste").
            child: Center(
              child: Icon(
                isActive ? (item.activeIcon ?? item.icon) : item.icon,
                size: 24,
                color: isActive ? AppColors.scorifyMint : AppColors.scorifyTextMuted,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
