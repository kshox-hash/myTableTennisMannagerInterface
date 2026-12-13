import 'package:flutter/material.dart';
import 'package:myttmi/core/constants/app_colors.dart';
import 'package:myttmi/core/ui/page_lights.dart';
import 'package:myttmi/core/ui/page_skeleton.dart';

/// Fondo de las pantallas: oscuro profundo con las luces de su sección (ver
/// PageLights), igual que la web del jugador. Mientras la pantalla trae sus
/// datos (LoadingCurtain) muestra el fondo con el logo y el contenido entra
/// completo, de una vez.
class PrismBackground extends StatelessWidget {
  final Widget child;
  final PageLights lights;

  const PrismBackground({super.key, required this.child, this.lights = PageLights.tenue});

  static Color get color => AppColors.scorifyBg;

  @override
  Widget build(BuildContext context) => ColoredBox(
        color: color,
        child: Stack(
          fit: StackFit.expand,
          children: [
            PageLightsBackground(lights),
            RepaintBoundary(child: CurtainReveal(child: child)),
          ],
        ),
      );
}
