import "package:flutter/rendering.dart" show OverflowBoxFit;
import "package:flutter/widgets.dart";

/// Deja que un bloque ocupe el ancho completo de la pantalla aunque esté
/// dentro de una lista con margen a los lados ([inset] = ese margen).
/// Sirve para las listas "de borde a borde" (filas sin tarjeta).
class EdgeToEdge extends StatelessWidget {
  final double inset;
  final Widget child;
  const EdgeToEdge({super.key, this.inset = 16, required this.child});

  @override
  Widget build(BuildContext context) => LayoutBuilder(
        builder: (context, box) {
          if (!box.hasBoundedWidth) return child;
          final w = box.maxWidth + inset * 2;
          return OverflowBox(
            fit: OverflowBoxFit.deferToChild,
            minWidth: w,
            maxWidth: w,
            child: child,
          );
        },
      );
}

/// Para listas con margen que contienen bloques [EdgeToEdge]: la lista no
/// recorta a los lados (deja ver el bloque hasta el borde de la pantalla)
/// pero sí arriba y abajo. Úsala con `clipBehavior: Clip.none` en la lista.
class BleedClip extends StatelessWidget {
  final double inset;
  final Widget child;
  const BleedClip({super.key, this.inset = 16, required this.child});

  @override
  Widget build(BuildContext context) => ClipRect(clipper: _SideBleed(inset), child: child);
}

class _SideBleed extends CustomClipper<Rect> {
  final double inset;
  const _SideBleed(this.inset);
  @override
  Rect getClip(Size size) => Rect.fromLTRB(-inset, 0, size.width + inset, size.height);
  @override
  bool shouldReclip(_SideBleed old) => old.inset != inset;
}
