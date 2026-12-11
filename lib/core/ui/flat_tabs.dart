import "package:flutter/material.dart";
import "package:flutter/services.dart";
import "package:myttmi/core/constants/app_colors.dart";
import "package:myttmi/core/constants/app_typography.dart";

/// Pestañas / filtros planos (estilo lista): solo texto, la opción elegida en
/// blanco y negrita con una raya celeste debajo, y una línea fina abajo.
/// Reemplaza a los chips y pastillas redondeadas, que no combinaban con las
/// listas de borde a borde.
///
/// [scrollable] false: opciones de igual ancho que llenan la fila (pocas
/// opciones: General/Oro/Plata). true: fila que se desliza de lado (muchas
/// opciones: grupos, categorías); la elegida se lleva a la vista sola.
class FlatTabs extends StatefulWidget {
  final List<String> labels;
  final int selected;
  final ValueChanged<int> onTap;
  final bool scrollable;
  /// Número al lado del texto ("Grupos 8"), opcional por opción.
  final List<int?>? counts;
  /// Línea fina de abajo (sin ella queda solo la raya de la elegida).
  final bool baseline;
  final double height;
  /// Fondo de la barra (null = transparente) y margen interno a los lados
  /// (para barras de borde a borde: la primera opción queda alineada).
  final Color? background;
  final EdgeInsetsGeometry padding;

  const FlatTabs({
    super.key,
    required this.labels,
    required this.selected,
    required this.onTap,
    this.scrollable = false,
    this.counts,
    this.baseline = true,
    this.height = 44,
    this.background,
    this.padding = EdgeInsets.zero,
  });

  @override
  State<FlatTabs> createState() => _FlatTabsState();
}

class _FlatTabsState extends State<FlatTabs> {
  List<GlobalKey> _keys = [];

  @override
  void initState() {
    super.initState();
    _keys = [for (final _ in widget.labels) GlobalKey()];
    if (widget.scrollable) WidgetsBinding.instance.addPostFrameCallback((_) => _reveal(animate: false));
  }

  @override
  void didUpdateWidget(covariant FlatTabs old) {
    super.didUpdateWidget(old);
    if (old.labels.length != widget.labels.length) _keys = [for (final _ in widget.labels) GlobalKey()];
    if (widget.scrollable && old.selected != widget.selected) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _reveal());
    }
  }

  /// Lleva la opción elegida a la vista (fila deslizable).
  void _reveal({bool animate = true}) {
    if (!mounted || widget.selected < 0 || widget.selected >= _keys.length) return;
    final c = _keys[widget.selected].currentContext;
    final ro = c?.findRenderObject();
    if (c == null || ro == null) return;
    // Solo la fila de pestañas: Scrollable.ensureVisible movía también las
    // listas de más arriba y la pantalla volvía al principio (Grupo 1).
    Scrollable.of(c).position.ensureVisible(ro, alignment: 0.5, duration: animate ? const Duration(milliseconds: 220) : Duration.zero);
  }

  Widget _tab(int i) {
    final on = i == widget.selected;
    final count = widget.counts != null && i < widget.counts!.length ? widget.counts![i] : null;
    return Semantics(
      key: _keys[i],
      button: true,
      selected: on,
      child: InkWell(
        onTap: () {
          if (!on) HapticFeedback.selectionClick();
          widget.onTap(i);
        },
        child: Container(
          height: widget.height,
          padding: EdgeInsets.symmetric(horizontal: widget.scrollable ? 14 : 6),
          decoration: BoxDecoration(
            border: Border(bottom: BorderSide(color: on ? AppColors.scorifyMint : Colors.transparent, width: 3)),
          ),
          alignment: Alignment.center,
          child: AnimatedDefaultTextStyle(
            duration: const Duration(milliseconds: 200),
            style: TextStyle(
              fontFamily: AppTypography.body,
              fontSize: 14,
              fontWeight: on ? FontWeight.w800 : FontWeight.w600,
              color: on ? AppColors.scorifyInk : AppColors.scorifyTextMuted,
            ),
            // Si no cabe en su espacio (la elegida va en negrita), se achica un
            // poco en vez de cortarse con "…".
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text.rich(
              TextSpan(children: [
                TextSpan(text: widget.labels[i]),
                if (count != null)
                  TextSpan(
                    text: "  $count",
                    style: TextStyle(fontWeight: FontWeight.w600, color: AppColors.scorifyTextFaint),
                  ),
              ]),
              maxLines: 1,
            ),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final row = widget.scrollable
        ? SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: widget.padding,
            child: Row(children: [for (var i = 0; i < widget.labels.length; i++) _tab(i)]),
          )
        : Padding(
            padding: widget.padding,
            child: Row(children: [for (var i = 0; i < widget.labels.length; i++) Expanded(child: _tab(i))]),
          );
    return DecoratedBox(
      decoration: BoxDecoration(
        color: widget.background,
        border: widget.baseline ? Border(bottom: BorderSide(color: AppColors.scorifyHairline)) : null,
      ),
      child: row,
    );
  }
}
