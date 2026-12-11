import "package:flutter/material.dart";
import "package:myttmi/core/constants/app_colors.dart";
import "package:myttmi/core/constants/app_typography.dart";
import "package:myttmi/core/ui/category_filter.dart";

// Buscador y selector estándar de toda la app (los mismos de la web, el de
// Campeonatos): caja gris de esquinas suaves, sin ícono, del mismo alto.

const double _fieldHeight = 42;
BorderRadius get _radius => BorderRadius.circular(6);

/// Buscador estándar.
class AppSearchField extends StatelessWidget {
  final String hint;
  final ValueChanged<String> onChanged;
  final TextEditingController? controller;
  const AppSearchField({super.key, this.hint = "Buscar jugador...", required this.onChanged, this.controller});

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: _fieldHeight,
      child: TextField(
        controller: controller,
        onChanged: onChanged,
        style: TextStyle(fontFamily: AppTypography.body, fontSize: 14, color: AppColors.scorifyText),
        decoration: InputDecoration(
          hintText: hint,
          hintStyle: TextStyle(fontFamily: AppTypography.body, fontSize: 14, color: AppColors.scorifyTextMuted),
          filled: true,
          fillColor: AppColors.scorifySurface2,
          isDense: true,
          contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          enabledBorder: OutlineInputBorder(borderSide: BorderSide.none, borderRadius: _radius),
          focusedBorder: OutlineInputBorder(borderSide: BorderSide(color: AppColors.scorifyCyan, width: 2), borderRadius: _radius),
        ),
      ),
    );
  }
}

/// Selector estándar: muestra la opción elegida y abre la lista desde abajo.
/// Las bloqueadas ([isDisabled]) se ven en la lista pero no se eligen.
class AppSelectField<T> extends StatelessWidget {
  final String title;
  final List<({T value, String label})> options;
  final T? value;
  final ValueChanged<T> onChanged;
  final bool Function(T value)? isDisabled;
  final String? disabledHint;
  /// Texto cuando no hay nada elegido (p. ej. ninguna habilitada).
  final String placeholder;
  const AppSelectField({
    super.key,
    required this.title,
    required this.options,
    required this.value,
    required this.onChanged,
    this.isDisabled,
    this.disabledHint,
    this.placeholder = "Elige una opción",
  });

  @override
  Widget build(BuildContext context) {
    final current = options.where((o) => o.value == value).firstOrNull;
    return Material(
      color: AppColors.scorifySurface2,
      borderRadius: _radius,
      child: InkWell(
        borderRadius: _radius,
        onTap: () async {
          final picked = await showOptionsSheet<T?>(
            context,
            title: title,
            options: [for (final o in options) (value: o.value, label: o.label)],
            selected: value,
            isDisabled: isDisabled == null ? null : (v) => v != null && isDisabled!(v),
            disabledHint: disabledHint,
          );
          if (picked != null && picked.value != null) onChanged(picked.value as T);
        },
        child: SizedBox(
          height: _fieldHeight,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14),
            child: Row(children: [
              Expanded(
                child: Text(
                  current?.label ?? placeholder,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontFamily: AppTypography.body,
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: current == null ? AppColors.scorifyTextMuted : AppColors.scorifyText,
                  ),
                ),
              ),
              Icon(Icons.expand_more_rounded, size: 20, color: AppColors.scorifyTextMuted),
            ]),
          ),
        ),
      ),
    );
  }
}
