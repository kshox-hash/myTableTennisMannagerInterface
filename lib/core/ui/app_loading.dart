import "package:flutter/material.dart";

/// Carga de la app (la misma de la web): si los datos llegan rápido no se ve
/// nada; si demoran, aparece suave el logo animado (la pelota rebota en la
/// M) sobre las luces de la página. Reemplaza los bloques grises, que saltaban en cada pantalla.
class AppLoading extends StatefulWidget {
  const AppLoading({super.key});

  @override
  State<AppLoading> createState() => _AppLoadingState();
}

class _AppLoadingState extends State<AppLoading> {
  static const _delay = Duration(milliseconds: 350);

  // Cuándo se fue el último: si una carga sigue a otra (la pantalla y después
  // un bloque), la segunda parte donde quedó la primera, sin parpadeo.
  static DateTime _shownUntil = DateTime(2000);

  final _start = DateTime.now();
  late final bool _resumed = _start.difference(_shownUntil) < const Duration(milliseconds: 250);
  late bool _visible = _resumed;

  @override
  void initState() {
    super.initState();
    if (!_visible) {
      Future.delayed(_delay, () {
        if (mounted) setState(() => _visible = true);
      });
    }
  }

  @override
  void dispose() {
    if (_visible) _shownUntil = DateTime.now();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Align(
        alignment: Alignment.topCenter,
        child: SizedBox(
          height: MediaQuery.sizeOf(context).height * .55,
          child: Center(
            child: Semantics(
              label: "Cargando",
              child: AnimatedOpacity(
                opacity: _visible ? 1 : 0,
                duration: _resumed ? Duration.zero : const Duration(milliseconds: 300),
                child: Image.asset("assets/images/logo-loading.webp", width: 76, height: 76, filterQuality: FilterQuality.medium),
              ),
            ),
          ),
        ),
      );
}
