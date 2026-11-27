import 'package:flutter/material.dart';
import 'package:myttmi/core/ui/page_skeleton.dart';

/// Timings compartidos por CyberPageRoute (push/pop entre pantallas) y por
/// el pulso de cambio de pestaña del shell (ver app_shell.dart), para que
/// las dos transiciones se sientan iguales.
class CyberTransition {
  /// Punto de corte: la pantalla que se va termina de desvanecerse ANTES
  /// de que empiece a aparecer la que entra — evita el "doble exposición"
  /// de dos pantallas completas cruzándose a la vez.
  static const double crossoverAt = 0.45;

  /// Curva "premium": arranca decidida y frena muy suave al final.
  static const Curve premium = Cubic(0.22, 1, 0.36, 1);

  static Animation<double> fadeOut(Animation<double> parent) {
    final curved = CurvedAnimation(parent: parent, curve: Curves.easeInOutCubic);
    return TweenSequence<double>([
      TweenSequenceItem(tween: Tween(begin: 1.0, end: 0.0), weight: (crossoverAt * 100)),
      TweenSequenceItem(tween: ConstantTween(0.0), weight: ((1 - crossoverAt) * 100)),
    ]).animate(curved);
  }

  static Animation<double> fadeIn(Animation<double> parent) {
    final curved = CurvedAnimation(parent: parent, curve: Curves.easeInOutCubic);
    return TweenSequence<double>([
      TweenSequenceItem(tween: ConstantTween(0.0), weight: (crossoverAt * 100)),
      TweenSequenceItem(tween: Tween(begin: 0.0, end: 1.0), weight: ((1 - crossoverAt) * 100)),
    ]).animate(curved);
  }

  static Animation<double> scaleOut(Animation<double> parent) {
    final curved = CurvedAnimation(parent: parent, curve: Curves.easeInOutCubic);
    return TweenSequence<double>([
      TweenSequenceItem(tween: Tween(begin: 1.0, end: 0.97), weight: (crossoverAt * 100)),
      TweenSequenceItem(tween: ConstantTween(0.97), weight: ((1 - crossoverAt) * 100)),
    ]).animate(curved);
  }

  static Animation<double> scaleIn(Animation<double> parent) {
    final curved = CurvedAnimation(parent: parent, curve: Curves.easeInOutCubic);
    return TweenSequence<double>([
      TweenSequenceItem(tween: ConstantTween(0.97), weight: (crossoverAt * 100)),
      TweenSequenceItem(tween: Tween(begin: 0.97, end: 1.0), weight: ((1 - crossoverAt) * 100)),
    ]).animate(curved);
  }

  /// Brillo mint que marca el "corte" entre una pantalla y la otra.
  static Animation<double> glow(Animation<double> parent) {
    final curved = CurvedAnimation(parent: parent, curve: Curves.easeInOutCubic);
    final at = (crossoverAt * 100);
    return TweenSequence<double>([
      TweenSequenceItem(tween: Tween(begin: 0.0, end: 0.22), weight: at),
      TweenSequenceItem(tween: Tween(begin: 0.22, end: 0.0), weight: 100 - at),
    ]).animate(curved);
  }

  /// Versión "un solo widget" de la transición, para cuando el contenido
  /// no son dos rutas distintas sino el mismo lugar en el árbol cambiando
  /// de contenido (p.ej. el IndexedStack del shell al cambiar de pestaña):
  /// una curva en V — se apaga, en el fondo (mitad del recorrido) se
  /// reemplaza el contenido, y se vuelve a encender.
  static Animation<double> contentOpacity(Animation<double> parent) {
    final curved = CurvedAnimation(parent: parent, curve: Curves.easeInOutCubic);
    final at = (crossoverAt * 100);
    return TweenSequence<double>([
      TweenSequenceItem(tween: Tween(begin: 1.0, end: 0.0), weight: at),
      TweenSequenceItem(tween: Tween(begin: 0.0, end: 1.0), weight: 100 - at),
    ]).animate(curved);
  }

  static Animation<double> contentScale(Animation<double> parent) {
    final curved = CurvedAnimation(parent: parent, curve: Curves.easeInOutCubic);
    final at = (crossoverAt * 100);
    return TweenSequence<double>([
      TweenSequenceItem(tween: Tween(begin: 1.0, end: 0.97), weight: at),
      TweenSequenceItem(tween: Tween(begin: 0.97, end: 1.0), weight: 100 - at),
    ]).animate(curved);
  }

  /// Antes era un destello celeste en el corte; se quitó (recargaba la
  /// transición). Queda para no tocar a quien lo usa.
  static Widget glowOverlay(Animation<double> glowAnim) => const SizedBox.shrink();
}

/// Transición de navegación: la pantalla nueva entra subiendo un poco,
/// desvaneciéndose y asentándose (escala 0.98 → 1) con una curva suave; la
/// de atrás se oscurece y se aleja apenas. Al volver, lo mismo al revés.
/// Se usa en TODAS las rutas con nombre (ver app_routes.dart).
class CyberPageRoute<T> extends PageRouteBuilder<T> {
  /// Mostrar un esqueleto de página completa hasta que la pantalla termine
  /// de traer sus datos (ver LoadingCurtain). false en pantallas sin datos
  /// del servidor (login, splash).
  final bool waitForData;

  // La transición parte al instante (antes esperaba hasta ~0,35 s los
  // datos y se sentía como un retraso en cada toque): entra el esqueleto
  // de página completa y, cuando llegan los datos, la pantalla entera.
  CyberPageRoute({required WidgetBuilder builder, super.settings, this.waitForData = true})
      : super(
          // Estilo "premium" (como Nike Run Club): la pantalla que se va baja
          // un poco mientras se desvanece; la nueva aparece desde abajo,
          // subiendo y apareciendo, con una curva muy suave al final.
          // Más corta (antes 460/380 ms): navegar se sentía lento.
          transitionDuration: const Duration(milliseconds: 300),
          reverseTransitionDuration: const Duration(milliseconds: 240),
          pageBuilder: (context, animation, secondaryAnimation) =>
              waitForData ? LoadingCurtain(child: builder(context)) : builder(context),
        );

  // Las curvas se crean UNA vez por ruta (y se sueltan al cerrarla). Antes se
  // creaban en cada reconstrucción de la transición: cada CurvedAnimation se
  // cuelga de la animación de la ruta y no se suelta nunca, así que la ruta
  // base (el shell, que vive toda la sesión) acumulaba una más en cada
  // navegación y la app se iba poniendo más lenta con el uso.
  CurvedAnimation? _enter;
  CurvedAnimation? _leave;

  @override
  Widget buildTransitions(BuildContext context, Animation<double> animation, Animation<double> secondaryAnimation, Widget child) {
    // Entra: arranca un poco después (la otra ya se está yendo).
    final enter = _enter ??= CurvedAnimation(
      parent: animation,
      curve: const Interval(0.08, 1, curve: CyberTransition.premium),
      reverseCurve: const Interval(0, 0.8, curve: Curves.easeInCubic),
    );
    // Se va: la de atrás baja y se apaga en la primera mitad.
    final leave = _leave ??= CurvedAnimation(
      parent: secondaryAnimation,
      curve: const Interval(0, 0.55, curve: Curves.easeInCubic),
      reverseCurve: const Interval(0.2, 1, curve: CyberTransition.premium),
    );
    return FadeTransition(
      opacity: Tween(begin: 1.0, end: 0.0).animate(leave),
      child: SlideTransition(
        position: Tween(begin: Offset.zero, end: const Offset(0, 0.035)).animate(leave),
        child: FadeTransition(
          opacity: enter,
          child: SlideTransition(
            position: Tween(begin: const Offset(0, 0.06), end: Offset.zero).animate(enter),
            child: child,
          ),
        ),
      ),
    );
  }

  @override
  void dispose() {
    _enter?.dispose();
    _leave?.dispose();
    super.dispose();
  }
}
