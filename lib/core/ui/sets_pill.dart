import "package:flutter/material.dart";
import "package:myttmi/core/constants/app_colors.dart";
import "package:myttmi/core/constants/app_typography.dart";

/// Sets a favor y en contra en las tablas de posiciones ("3 : 1"): en una
/// cajita propia, separada de PJ/PG, con el número que manda más marcado.
class SetsPill extends StatelessWidget {
  final int f;
  final int a;
  /// Verde si va arriba en sets y rojo si va abajo (como la web del jugador).
  final bool colored;
  const SetsPill(this.f, this.a, {super.key, this.colored = false});

  @override
  Widget build(BuildContext context) {
    final none = f == 0 && a == 0;
    if (colored && !none && f != a) {
      final c = f > a ? AppColors.scorifyButterfly : AppColors.scorifyNegative;
      final t = TextStyle(
        fontFamily: AppTypography.body,
        fontSize: 12.5,
        fontWeight: FontWeight.w800,
        fontFeatures: const [FontFeature.tabularFigures()],
        color: c,
      );
      return Container(
        constraints: const BoxConstraints(minWidth: 50),
        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
        decoration: BoxDecoration(color: c.withValues(alpha: f > a ? 0.15 : 0.10), borderRadius: BorderRadius.circular(6)),
        child: Row(mainAxisSize: MainAxisSize.min, mainAxisAlignment: MainAxisAlignment.center, children: [
          Text("$f", style: t),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 3),
            child: Text(":", style: t.copyWith(fontSize: 11, fontWeight: FontWeight.w500, color: c.withValues(alpha: 0.6))),
          ),
          Text("$a", style: t),
        ]),
      );
    }
    TextStyle n(bool strong) => TextStyle(
          fontFamily: AppTypography.body,
          fontSize: 12.5,
          fontWeight: strong ? FontWeight.w800 : FontWeight.w500,
          fontFeatures: const [FontFeature.tabularFigures()],
          color: none ? AppColors.scorifyTextMuted : AppColors.scorifyText,
        );
    return Container(
      constraints: const BoxConstraints(minWidth: 50),
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
      decoration: BoxDecoration(
        color: AppColors.scorifyText.withValues(alpha: none ? 0.04 : 0.07),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Text("$f", style: n(!none && f >= a)),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 3),
            child: Text(":", style: TextStyle(fontFamily: AppTypography.body, fontSize: 11, color: AppColors.scorifyTextMuted)),
          ),
          Text("$a", style: n(!none && a > f)),
        ],
      ),
    );
  }
}
