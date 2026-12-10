import "package:flutter/material.dart";
import "package:myttmi/core/constants/app_colors.dart";
import "package:myttmi/core/constants/app_typography.dart";

/// Título de sección igual al de la web del jugador: rayita celeste, ícono,
/// texto en mayúscula gris y, a la derecha, el enlace ("Ver todos").
class WebSectionLabel extends StatelessWidget {
  final String title;
  final IconData? icon;
  final int? count;
  final String? action;
  final VoidCallback? onAction;
  /// Título fuerte (Inicio, campeonato): celeste en negrita, sin rayita, y
  /// el enlace en gris para que no compita (como la web).
  final bool strong;
  const WebSectionLabel(this.title, {super.key, this.icon, this.count, this.action, this.onAction, this.strong = false});

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        if (!strong) ...[
          Container(width: 4, height: 17, decoration: BoxDecoration(color: AppColors.scorifyMint, borderRadius: BorderRadius.circular(99))),
          const SizedBox(width: 8),
        ],
        if (icon != null) ...[
          Icon(icon, size: strong ? 17 : 16, color: AppColors.scorifyMint),
          SizedBox(width: strong ? 8 : 7),
        ],
        Expanded(
          child: Text.rich(
            TextSpan(children: [
              TextSpan(text: title.toUpperCase()),
              if (count != null && count! > 0) TextSpan(text: " · $count"),
            ]),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontFamily: AppTypography.body,
              fontSize: strong ? 13 : 12,
              fontWeight: FontWeight.w800,
              letterSpacing: 1.1,
              color: strong ? AppColors.scorifyMint : AppColors.scorifyTextMuted,
            ),
          ),
        ),
        if (action != null)
          InkWell(
            onTap: onAction,
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 2),
              child: Text(action!,
                  style: TextStyle(
                      fontFamily: AppTypography.body,
                      fontSize: strong ? 13 : 14,
                      fontWeight: strong ? FontWeight.w500 : FontWeight.w600,
                      color: strong ? AppColors.scorifyTextMuted : AppColors.scorifyMint)),
            ),
          ),
      ],
    );
  }
}

/// Línea fina entre secciones del Inicio (como la web), con aire arriba y abajo.
class HomeSectionDivider extends StatelessWidget {
  const HomeSectionDivider({super.key});

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 20),
        child: Divider(height: 1, thickness: 1, color: AppColors.scorifyHairline),
      );
}
