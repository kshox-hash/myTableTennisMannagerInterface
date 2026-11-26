import "package:myttmi/core/constants/app_colors.dart";
import "package:flutter/material.dart";
import "package:myttmi/core/ui/avatar_cache.dart";

/// Avatar por defecto de alguien sin foto: círculo plano (sin degradado ni
/// colores por persona) con borde fino y sus iniciales en gris; sin nombre
/// conocido, la silueta de una persona.
///
/// Antes: grilla 5×5 tipo identicon, y después círculos con degradado azul por
/// persona (2026-11-26: se veían recargados). Se mantiene el nombre de la
/// clase para no tocar los lugares donde se usa.
class Identicon extends StatelessWidget {
  final String seed;
  final double size;

  const Identicon({super.key, required this.seed, this.size = 40});

  @override
  Widget build(BuildContext context) {
    final name = AvatarCache.nameFor(seed);
    final parts = (name ?? "").split(RegExp(r"\s+")).where((w) => w.isNotEmpty).toList();
    final initials = parts.isEmpty ? null : (parts.first[0] + (parts.length > 1 ? parts[1][0] : "")).toUpperCase();
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: AppColors.scorifySurface2,
        border: Border.all(color: AppColors.scorifyCardBorderStrong, width: size >= 56 ? 1.5 : 1),
      ),
      clipBehavior: Clip.antiAlias,
      child: initials != null
          ? Center(
              child: Text(initials,
                  style: TextStyle(
                    fontFamily: "Manrope",
                    fontSize: size * 0.36,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.2,
                    color: AppColors.scorifyTextMuted,
                  )),
            )
          : Align(
              alignment: const Alignment(0, 0.55),
              child: Icon(Icons.person_rounded, size: size * 0.86, color: AppColors.scorifyTextFaint),
            ),
    );
  }
}
