import "package:myttmi/core/ui/motion.dart";
import "package:flutter/material.dart";
import "package:myttmi/core/constants/app_colors.dart";
import "package:myttmi/core/constants/app_typography.dart";
import "package:myttmi/core/ui/card_border.dart";
import "package:myttmi/core/ui/panel_style.dart";
import "package:myttmi/core/ui/edge_to_edge.dart";

/// Tarjeta con título: ícono y nombre de la sección en mayúsculas de color ("Sets", "ÚLTIMOS PARTIDOS"),
/// opcionalmente con un ícono y una acción a la derecha ("Ver historial").
/// Se usa en toda la app para que las tarjetas con título se vean iguales.
class SectionCard extends StatelessWidget {
  final String title;
  final Widget child;
  final Widget? trailing;
  final IconData? icon;
  final Color? titleColor;
  final EdgeInsetsGeometry padding;
  final VoidCallback? onTap;

  /// Fondo; por defecto el degradado tenue de tarjeta.
  final Gradient? gradient;

  /// El contenido ocupa todo el alto que le den a la tarjeta (centrado).
  final bool fill;

  /// Estilo lista: de borde a borde, sin tarjeta; el título va en una banda
  /// celeste (como los grupos y las categorías). La lista que la contiene
  /// debe dejar dibujar fuera (BleedClip + Clip.none).
  final bool flat;
  /// Estilo lista: con la franja de color detrás del título (false = solo
  /// el título celeste, como las secciones de Mi perfil en la web).
  final bool band;

  const SectionCard({
    super.key,
    required this.title,
    required this.child,
    this.trailing,
    this.icon,
    this.titleColor,
    this.padding = const EdgeInsets.all(16),
    this.onTap,
    this.gradient,
    this.fill = false,
    this.flat = false,
    this.band = true,
  });

  static const _radius = Panel.radius;

  @override
  Widget build(BuildContext context) {
    // Estilo panel: franja de título gris en mayúsculas espaciadas, con la
    // línea encendida debajo; ícono de color y acción a la derecha.
    // Ícono del título en gris: el verde queda para lo que se toca o
    // importa (botones, enlaces, estados), no para decorar cada tarjeta.
    final color = titleColor ?? AppColors.scorifyTextMuted;
    final header = PanelTitleBar(title: title, icon: icon, iconColor: color, trailing: trailing);
    final body = Padding(padding: padding, child: child);
    if (flat) {
      return EdgeToEdge(
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: onTap,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Container(
                  color: band ? AppColors.scorifyMint.withValues(alpha: 0.09) : null,
                  padding: EdgeInsets.only(bottom: band ? 12 : 4),
                  child: header,
                ),
                body,
              ],
            ),
          ),
        ),
      );
    }
    // Tocable: se hunde apenas al presionar, como los botones.
    return PressScale(enabled: onTap != null, child: CardBorder(
      radius: _radius,
      highlight: gradient == AppColors.featuredGradient,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(_radius),
        child: Material(
          color: Colors.transparent,
          child: Ink(
            decoration: BoxDecoration(gradient: gradient ?? AppColors.cardGradient),
            child: InkWell(
              onTap: onTap,
              child: Column(
                mainAxisSize: fill ? MainAxisSize.max : MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  header,
                  if (fill) Expanded(child: Center(child: body)) else body,
                ],
              ),
            ),
          ),
        ),
      ),
    ));
  }
}

/// Filas de una lista dentro de una tarjeta, separadas por una línea fina
/// (en vez de una tarjeta por fila).
List<Widget> dividedRows(Iterable<Widget> rows) {
  final out = <Widget>[];
  for (final r in rows) {
    if (out.isNotEmpty) out.add(Divider(height: 1, thickness: 1, color: AppColors.scorifySelected));
    out.add(r);
  }
  return out;
}

/// Título de sección suelto (sobre una lista): mismo estilo que el título de
/// las tarjetas — ícono + mayúsculas turquesa.
class SectionLabel extends StatelessWidget {
  final String text;
  final IconData? icon;
  const SectionLabel(this.text, {super.key, this.icon});

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        // Igual que los títulos de sección del Inicio (mayúsculas azul hielo, sin ícono).
        Text(text.toUpperCase(),
            style: TextStyle(fontFamily: AppTypography.body, fontSize: 11, fontWeight: FontWeight.w800, letterSpacing: 1.3, color: AppColors.scorifySection)),
      ],
    );
  }
}
