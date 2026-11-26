import 'package:flutter/material.dart';

/// Fondo de Inicio: imagen de pantalla completa (marino con arcos azules y
/// líneas verdes en las esquinas). Se decodifica al tamaño de la
/// pantalla (no a 1080×1920) para gastar menos memoria, y RepaintBoundary la
/// deja en caché al hacer scroll.
class HomeImageBackground extends StatelessWidget {
  const HomeImageBackground({super.key});

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    final dpr = MediaQuery.devicePixelRatioOf(context);
    return RepaintBoundary(
      child: IgnorePointer(
        child: Image(
          image: ResizeImage(
            const AssetImage("assets/images/home_bg.jpg"),
            width: (size.width * dpr).round(),
          ),
          fit: BoxFit.cover,
          alignment: Alignment.center,
          width: size.width,
          height: size.height,
          // Sin parpadeo blanco mientras carga: se ve el fondo normal.
          gaplessPlayback: true,
        ),
      ),
    );
  }
}
