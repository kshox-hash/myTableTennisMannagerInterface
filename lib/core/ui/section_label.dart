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
  const WebSectionLabel(this.title, {super.key, this.icon, this.count, this.action, this.onAction});

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Container(width: 4, height: 17, decoration: BoxDecoration(color: AppColors.scorifyMint, borderRadius: BorderRadius.circular(99))),
        const SizedBox(width: 8),
        if (icon != null) ...[
          Icon(icon, size: 16, color: AppColors.scorifyMint),
          const SizedBox(width: 7),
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
              fontSize: 12,
              fontWeight: FontWeight.w800,
              letterSpacing: 1.1,
              color: AppColors.scorifyTextMuted,
            ),
          ),
        ),
        if (action != null)
          InkWell(
            onTap: onAction,
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 2),
              child: Text(action!,
                  style: TextStyle(fontFamily: AppTypography.body, fontSize: 14, fontWeight: FontWeight.w600, color: AppColors.scorifyMint)),
            ),
          ),
      ],
    );
  }
}
