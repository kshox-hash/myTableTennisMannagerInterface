import "package:flutter/material.dart";
import "package:myttmi/core/constants/app_colors.dart";
import "package:myttmi/core/ui/panel_style.dart";

/// Sombra de las tarjetas en modo claro: suave, para que las tarjetas
/// blancas se despeguen del fondo casi blanco (sin ella "desaparecían").
/// En oscuro no hace falta: el salto de color alcanza.
List<BoxShadow>? get lightCardShadow => AppColors.isLight
    ? const [
        BoxShadow(color: Color(0x0F101828), blurRadius: 12, offset: Offset(0, 3)),
        BoxShadow(color: Color(0x0A101828), blurRadius: 2, offset: Offset(0, 1)),
      ]
    : null;

/// Envuelve las tarjetas (GlassCard, SectionCard, HomeCard…): en oscuro van
/// planas; en claro llevan un filete fino gris y la sombra suave.
class CardBorder extends StatelessWidget {
  final Widget child;
  final double radius;
  final bool highlight;
  const CardBorder({super.key, required this.child, this.radius = Panel.radius, this.highlight = false});

  @override
  Widget build(BuildContext context) {
    if (!AppColors.isLight) return child;
    final r = BorderRadius.circular(radius);
    return Container(
      decoration: BoxDecoration(borderRadius: r, boxShadow: lightCardShadow),
      foregroundDecoration: BoxDecoration(borderRadius: r, border: Border.all(color: AppColors.scorifyCardBorder)),
      child: child,
    );
  }
}
