import "package:flutter/material.dart";
import "package:myttmi/features/shell/shell_preload.dart";

/// Entrada en cascada: cada bloque aparece subiendo un poco y
/// desvaneciéndose, uno tras otro (el primero de inmediato, cada siguiente
/// 25 ms después). Se anima una sola vez, al aparecer en pantalla; no en
/// cada recarga. Corta a propósito: el último bloque queda quieto a los
/// ~0,3 s (antes 0,62 s, y se sentía que la pantalla tardaba en llegar).
class StaggerIn extends StatefulWidget {
  final int index;
  final Widget child;
  const StaggerIn({super.key, required this.index, required this.child});

  static const _step = Duration(milliseconds: 40);
  static const _maxDelayed = 6; // después del 6.º bloque ya no se espera más
  static const _duration = Duration(milliseconds: 320);
  static const animate = true; // entrada en cascada estilo Nike Run Club

  @override
  State<StaggerIn> createState() => _StaggerInState();
}

class _StaggerInState extends State<StaggerIn> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: StaggerIn._duration);
  late final Animation<double> _t = CurvedAnimation(parent: _c, curve: const Cubic(0.22, 1, 0.36, 1));

  @override
  void initState() {
    super.initState();
    // Armada debajo de la pantalla de carga: espera a que esta se quite (si
    // no, la animación se reproduciría escondida).
    if (ShellPreload.revealed.value) {
      _start();
    } else {
      ShellPreload.revealed.addListener(_onRevealed);
    }
  }

  void _onRevealed() {
    if (!ShellPreload.revealed.value) return;
    ShellPreload.revealed.removeListener(_onRevealed);
    _start();
  }

  void _start() {
    if (!StaggerIn.animate) return;
    final i = widget.index.clamp(0, StaggerIn._maxDelayed);
    Future.delayed(StaggerIn._step * i, () {
      if (mounted) _c.forward();
    });
  }

  @override
  void dispose() {
    ShellPreload.revealed.removeListener(_onRevealed);
    _c.dispose();
    super.dispose();
  }

  bool _checkedScroll = false;
  // true = este bloque nació con la lista ya desplazada: se dibuja siempre
  // sin animación (decisión fija, para no cambiar la estructura y perder estado).
  bool _static = false;

  @override
  Widget build(BuildContext context) {
    // Estilo flat: sin animación de entrada, la pantalla aparece de una
    // (más rápido). Para volver a animar, poner [animate] en true.
    if (!StaggerIn.animate) return RepaintBoundary(child: widget.child);
    // Solo se anima al abrir la pantalla. Los bloques que la lista crea
    // mientras uno se desplaza (listas perezosas) salen ya quietos: antes
    // cada uno volvía a animarse al aparecer y el scroll se sentía trabado.
    if (!_checkedScroll) {
      _checkedScroll = true;
      final pos = Scrollable.maybeOf(context)?.position;
      if (pos != null && pos.hasPixels && pos.pixels > 1) {
        _c.value = 1;
        _static = true;
      }
    }
    // RepaintBoundary por bloque: al desplazar, cada bloque se reutiliza ya
    // pintado en vez de repintar la pantalla entera en cada cuadro (el Inicio
    // es un solo scroll largo sin lista perezosa).
    if (_static) return RepaintBoundary(child: widget.child);
    // FadeTransition (no Opacity): más liviano de pintar en cada cuadro.
    return FadeTransition(
      opacity: _t,
      child: AnimatedBuilder(
        animation: _t,
        builder: (_, child) => Transform.translate(offset: Offset(0, 22 * (1 - _t.value)), child: child),
        child: RepaintBoundary(child: widget.child),
      ),
    );
  }
}

/// Envuelve los bloques de una lista/columna con [StaggerIn] en orden. Los
/// separadores (SizedBox vacíos) quedan igual y los Expanded/Flexible se
/// animan por dentro, para no romper el layout.
List<Widget> staggerChildren(List<Widget> children) {
  var i = 0;
  return [
    for (final w in children)
      if (w is SizedBox && w.child == null)
        w
      else if (w is Expanded)
        Expanded(flex: w.flex, child: StaggerIn(index: i++, child: w.child))
      else if (w is Flexible)
        Flexible(flex: w.flex, fit: w.fit, child: StaggerIn(index: i++, child: w.child))
      else
        StaggerIn(index: i++, child: w),
  ];
}
