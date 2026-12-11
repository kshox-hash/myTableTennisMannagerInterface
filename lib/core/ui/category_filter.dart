import "package:myttmi/core/ui/panel_style.dart";
import "package:flutter/material.dart";
import "package:myttmi/core/constants/app_colors.dart";
import "package:myttmi/core/constants/app_typography.dart";
import "package:myttmi/features/tournament/models/tournament_model.dart";

/// Una categoría para [CategoryFilterBar]: id (o la etiqueta, donde no hay
/// id) y el texto del chip.
typedef CategoryOption = ({String id, String label});

/// Selector de categoría del campeonato (Partidos, Jugadores, Mesas): se ve
/// una categoría a la vez — mezclar las de todas en una lista no se
/// entendía. Es UN botón compacto ("Libre ▾") que abre la lista, con
/// "Todas" al final; antes era una fila de chips que, sumada a las otras
/// filas de filtros, amontonaba la pantalla. [trailing] va a la derecha en
/// la misma línea (p. ej. el filtro Todos / Por jugar / Jugados).
/// Con una sola categoría solo se muestra [trailing].
class CategoryFilterBar extends StatelessWidget {
  final List<CategoryOption> options;
  /// null = "Todas".
  final String? selected;
  final ValueChanged<String?> onChanged;
  final Widget? trailing;
  const CategoryFilterBar({super.key, required this.options, required this.selected, required this.onChanged, this.trailing});

  /// Categoría inicial: la mía si estoy en alguna, si no la primera.
  static String? initial(List<CategoryOption> options, Iterable<String> mine) {
    if (options.isEmpty) return null;
    for (final o in options) {
      if (mine.contains(o.id)) return o.id;
    }
    return options.first.id;
  }

  @override
  Widget build(BuildContext context) {
    final showCategory = options.length >= 2;
    if (!showCategory && trailing == null) return const SizedBox.shrink();
    final current = selected == null
        ? "Todas las categorías"
        : options.firstWhere((o) => o.id == selected, orElse: () => (id: "", label: "Categoría")).label;
    return Row(
      children: [
        if (showCategory)
          Flexible(
            child: FilterDropdown(
              icon: Icons.sell_outlined,
              label: current,
              onTap: () async {
                final picked = await showOptionsSheet<String?>(
                  context,
                  title: "Categoría",
                  options: [for (final o in options) (value: o.id, label: o.label), (value: null, label: "Todas")],
                  selected: selected,
                );
                if (picked != null) onChanged(picked.value);
              },
            ),
          ),
        // Con filtros a la derecha se reparten el ancho (en celulares chicos
        // el texto se corta con "…" en vez de desbordar la fila).
        if (trailing != null) ...[
          const SizedBox(width: 8),
          Flexible(child: Align(alignment: Alignment.centerRight, child: trailing!)),
        ] else
          const Spacer(),
      ],
    );
  }
}

/// Botón compacto de filtro: ícono + valor actual + ▾.
class FilterDropdown extends StatelessWidget {
  final IconData? icon;
  final String label;
  final VoidCallback onTap;
  const FilterDropdown({super.key, this.icon, required this.label, required this.onTap});

  @override
  Widget build(BuildContext context) {
    // Plano (estilo lista): sin caja redondeada, solo ícono, texto y ▾.
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 9),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (icon != null) ...[
                Icon(icon, size: 16, color: AppColors.scorifyMint),
                const SizedBox(width: 8),
              ],
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontFamily: AppTypography.body, fontSize: 14, fontWeight: FontWeight.w700, color: AppColors.scorifyInk),
                ),
              ),
              const SizedBox(width: 4),
              Icon(Icons.expand_more_rounded, size: 20, color: AppColors.scorifyMint),
            ],
          ),
        ),
      ),
    );
  }
}

/// Lista de opciones desde abajo; devuelve la elegida envuelta (así "Todas"
/// —valor null— se distingue de cerrar sin elegir).
Future<({T value})?> showOptionsSheet<T>(
  BuildContext context, {
  required String title,
  required List<({T value, String label})> options,
  required T selected,
  /// Opciones bloqueadas: se ven en gris con candado y [disabledHint], no se eligen.
  bool Function(T value)? isDisabled,
  String? disabledHint,
}) {
  return showModalBottomSheet<({T value})>(
    context: context,
    backgroundColor: Panel.sheetColor,
    shape: Panel.sheetShape,
    // Con muchas categorías la lista se desplaza (antes se salía de la
    // pantalla: "BOTTOM OVERFLOWED"); como mucho ocupa el 80 % del alto.
    isScrollControlled: true,
    builder: (sheet) => SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(sheet).height * 0.8),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: PanelTitleBar(title: title),
            ),
            const SizedBox(height: 6),
            Flexible(
              child: ListView(
                shrinkWrap: true,
                padding: const EdgeInsets.only(bottom: 8),
                children: [
                  for (final o in options)
                    if (isDisabled?.call(o.value) ?? false)
                      ListTile(
                        contentPadding: const EdgeInsets.symmetric(horizontal: 20),
                        enabled: false,
                        title: Text(o.label, style: TextStyle(fontSize: 16, color: AppColors.scorifyTextFaint, fontWeight: FontWeight.w500)),
                        trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                          Icon(Icons.lock_outline_rounded, size: 14, color: AppColors.scorifyTextFaint),
                          if (disabledHint != null) ...[
                            const SizedBox(width: 4),
                            Text(disabledHint, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: AppColors.scorifyTextFaint)),
                          ],
                        ]),
                      )
                    else
                    ListTile(
                      contentPadding: const EdgeInsets.symmetric(horizontal: 20),
                      selected: o.value == selected,
                      selectedTileColor: AppColors.scorifySelected,
                      title: Text(o.label,
                          style: TextStyle(
                            fontSize: 16,
                            color: AppColors.scorifyText,
                            fontWeight: o.value == selected ? FontWeight.w700 : FontWeight.w500,
                          )),
                      trailing: o.value == selected ? Icon(Icons.check_rounded, color: AppColors.scorifyMint) : null,
                      onTap: () => Navigator.pop(sheet, (value: o.value)),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

/// Opciones a partir de las categorías del campeonato. Si dos comparten
/// nombre (p. ej. "Todo competidor" masculino y femenino), se agrega el
/// género para distinguirlas.
List<CategoryOption> categoryOptions(List<TournamentCategory> cats) {
  final count = <String, int>{};
  for (final c in cats) {
    count[c.categoryLabel] = (count[c.categoryLabel] ?? 0) + 1;
  }
  String gender(String g) => switch (g) {
        "male" => "Masc.",
        "female" => "Fem.",
        _ => "Mixto",
      };
  return [
    for (final c in cats)
      (id: c.idCategory, label: (count[c.categoryLabel] ?? 0) > 1 ? "${c.categoryLabel} · ${gender(c.gender)}" : c.categoryLabel),
  ];
}
