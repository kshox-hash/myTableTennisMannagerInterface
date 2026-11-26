import "package:flutter/material.dart";
import "package:myttmi/core/constants/app_colors.dart";
import "package:myttmi/core/constants/app_typography.dart";

/// Estilo flat de toda la app (rediseño 2026-11): tarjetas gris oscuro
/// lisas con esquinas redondeadas, sin filete, sin líneas encendidas ni
/// degradados. Los nombres se mantienen del estilo "panel" anterior para no
/// tocar los call sites.
abstract final class Panel {
  static const double radius = 16; // tarjetas redondeadas para que se vea moderna (la app NO copia las esquinas cuadradas de la web)

  /// Filete (casi no se usa: las tarjetas van sin borde).
  static Color get edge => AppColors.scorifyCardBorder;
  static Color get edgeStrong => AppColors.scorifyCardBorderStrong;

  /// Antes era la línea encendida; ahora un separador apenas visible.
  static Color get topLine => AppColors.scorifySelected;

  /// Antes la franja gris del título; ahora transparente (título suelto).
  static const titleStrip = Colors.transparent;

  static LinearGradient get gradient => AppColors.cardGradient;
  static LinearGradient get featuredGradient => AppColors.featuredGradient;

  /// Cajas de dato / campos de texto: un gris más claro que la tarjeta.
  static Color get field => AppColors.scorifySurface2;
  static const fieldBorder = Colors.transparent;

  static const double buttonRadius = 12; // botones y cajas internas redondeados
  static const buttonBorder = Colors.transparent;

  /// Botón secundario: gris liso.
  static LinearGradient get buttonGradient => LinearGradient(colors: [AppColors.scorifyHairline, AppColors.scorifyHairline]);

  /// "Elegido / activo" (pestaña, filtro, opción del menú): celeste muy
  /// tenue, liso. El botón principal NO usa esto: es celeste sólido.
  static LinearGradient get primaryButtonGradient {
    final c = AppColors.isLight ? const Color(0xFFE3F2F6) : const Color(0xFF12293A);
    return LinearGradient(colors: [c, c]);
  }
  static const primaryButtonBorder = Colors.transparent;

  /// Botón de peligro: rojo tenue, liso.
  static LinearGradient get dangerButtonGradient {
    final c = AppColors.isLight ? const Color(0xFFFBE7E7) : const Color(0xFF3A1D20);
    return LinearGradient(colors: [c, c]);
  }
  static const dangerButtonBorder = Colors.transparent;

  /// Ventanas emergentes y paneles que suben desde abajo.
  static Color get sheetColor => AppColors.scorifyDeep;
  static const ShapeBorder sheetShape = RoundedRectangleBorder(
    borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
  );
  static const dialogShape = RoundedRectangleBorder(
    borderRadius: BorderRadius.all(Radius.circular(20)),
  );
}

/// Antes: línea encendida bajo los títulos. En el estilo flat no se pinta
/// nada (se deja el widget para no tocar los call sites).
class PanelGlowLine extends StatelessWidget {
  const PanelGlowLine({super.key});

  @override
  Widget build(BuildContext context) => const SizedBox.shrink();
}

/// Título de tarjeta: ícono chico + nombre en gris claro, como las etiquetas
/// de las tarjetas de un dashboard ("Geo", "Demographic"). Acción a la
/// derecha.
class PanelTitleBar extends StatelessWidget {
  final String title;
  final IconData? icon;
  final Color? iconColor;
  final Widget? trailing;
  const PanelTitleBar({super.key, required this.title, this.icon, this.iconColor, this.trailing});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.fromLTRB(16, trailing == null ? 14 : 8, trailing == null ? 16 : 8, 0),
      child: Row(
        children: [
          // Título de tarjeta como la web: ícono y mayúsculas espaciadas en celeste.
          if (icon != null) ...[
            Icon(icon, size: 16, color: AppColors.scorifySection),
            const SizedBox(width: 8),
          ],
          Expanded(
            child: Text(
              title.toUpperCase(),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontFamily: AppTypography.body, fontSize: 12, fontWeight: FontWeight.w800, letterSpacing: 1.1, color: AppColors.scorifySection),
            ),
          ),
          if (trailing != null) trailing!,
        ],
      ),
    );
  }
}


/// Etiqueta de estado: fondo teñido del color, texto del color, sin borde,
/// esquinas redondeadas. El color sigue diciendo lo mismo (lima =
/// victoria/inscrito, ámbar = pendiente, rojo = derrota…); `null` = neutra.
class PanelChip extends StatelessWidget {
  final String label;
  final Color? color;
  final IconData? icon;
  final double fontSize;
  const PanelChip({super.key, required this.label, this.color, this.icon, this.fontSize = 12});

  /// Para las etiquetas viejas que venían como (fondo, texto): si el texto
  /// es oscuro (iba sobre un fondo sólido) el color es el del fondo; si el
  /// fondo era neutro, queda neutra.
  factory PanelChip.fromColors({Key? key, required String label, required Color bg, required Color fg, IconData? icon}) {
    final Color? c;
    final fgLum = fg.computeLuminance();
    final bgSolid = bg.a > 0.5 && bg != AppColors.scorifySurface2 && bg != AppColors.scorifyInput;
    if (bgSolid && (fgLum < 0.08 || fgLum > 0.85)) {
      c = bg.withValues(alpha: 1);
    } else if (fg == AppColors.scorifyTextMuted || fg == AppColors.scorifyTextFaint || fg == AppColors.scorifyText || fgLum > 0.85) {
      c = null;
    } else {
      c = fg;
    }
    return PanelChip(key: key, label: label, color: c, icon: icon);
  }

  @override
  Widget build(BuildContext context) {
    // Como los chips de la web: color sólido con texto que contraste (oscuro
    // sobre lima/celeste/ámbar, blanco sobre tonos oscuros); sin color, gris.
    final c = color?.withValues(alpha: 1);
    final fg = c == null
        ? AppColors.scorifyTextMuted
        : (c.computeLuminance() > 0.3 ? const Color(0xFF041016) : Colors.white);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: c ?? AppColors.scorifySurface3,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[Icon(icon, size: fontSize + 2, color: fg), const SizedBox(width: 4)],
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontFamily: AppTypography.body, fontSize: fontSize, fontWeight: FontWeight.w600, color: fg),
            ),
          ),
        ],
      ),
    );
  }
}

/// Caja de ícono / marcador: fondo teñido del color (o gris si no tiene).
/// Con `selected` lleva el celeste tenue de "elegido / ganado".
BoxDecoration panelBox({Color? color, bool selected = false, bool circle = false}) => BoxDecoration(
      color: selected ? null : (color?.withValues(alpha: 0.14) ?? Panel.field),
      gradient: selected ? Panel.primaryButtonGradient : null,
      shape: circle ? BoxShape.circle : BoxShape.rectangle,
      borderRadius: circle ? null : BorderRadius.circular(Panel.buttonRadius),
    );
