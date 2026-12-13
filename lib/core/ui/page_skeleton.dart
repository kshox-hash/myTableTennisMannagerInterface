import "package:flutter/material.dart";
import "package:myttmi/core/api/api_http.dart";
import "package:myttmi/core/ui/app_loading.dart";
import "package:myttmi/core/ui/top_header.dart";

/// Espera a que las fotos ya armadas bajo [context] terminen de bajar (una que
/// falla no bloquea), con un tope corto.
Future<void> waitForImages(BuildContext context, {Duration max = const Duration(seconds: 3)}) async {
  final waits = <ImageProvider, Future<void>>{};
  void visit(Element e) {
    final w = e.widget;
    if (w is Image) waits[w.image] ??= precacheImage(w.image, e, onError: (_, __) {});
    e.visitChildren(visit);
  }

  context.visitChildElements(visit);
  if (waits.isEmpty) return;
  await Future.wait(waits.values).timeout(max, onTimeout: () => const []);
}

/// Cortina de carga de una pantalla entera (la usa CyberPageRoute).
///
/// La pantalla real se arma —y pide sus datos— con su contenido escondido:
/// mientras tanto se ve su fondo con las luces y, si demora, el logo. Cuando
/// terminan SUS pedidos (ApiActivity.settle) y sus fotos (waitForImages) el
/// contenido aparece todo junto. Tope: [maxWait] (sin señal, entra con lo que tenga).
/// Quien esconde y muestra es el fondo de la pantalla (PrismBackground).
class LoadingCurtain extends StatefulWidget {
  final Widget child;
  final Duration maxWait;
  const LoadingCurtain({super.key, required this.child, this.maxWait = const Duration(seconds: 10)});

  @override
  State<LoadingCurtain> createState() => _LoadingCurtainState();
}

class _LoadingCurtainState extends State<LoadingCurtain> {
  bool _ready = false;

  @override
  void initState() {
    super.initState();
    _wait();
  }

  Future<void> _wait() async {
    await ApiActivity.settle(max: widget.maxWait);
    if (!mounted) return;
    await waitForImages(context);
    if (mounted) setState(() => _ready = true);
  }

  @override
  Widget build(BuildContext context) => _CurtainScope(ready: _ready, child: widget.child);
}

class _CurtainScope extends InheritedWidget {
  final bool ready;
  const _CurtainScope({required this.ready, required super.child});

  @override
  bool updateShouldNotify(_CurtainScope old) => old.ready != ready;
}

/// Contenido de una pantalla: escondido mientras carga, con el logo y la
/// flecha de volver (que funciona) en su lugar.
class CurtainReveal extends StatelessWidget {
  final Widget child;
  /// La flecha de volver mientras carga (no en las pestañas).
  final bool back;
  const CurtainReveal({super.key, required this.child, this.back = true});

  @override
  Widget build(BuildContext context) {
    final ready = context.dependOnInheritedWidgetOfExactType<_CurtainScope>()?.ready ?? true;
    return Stack(
      fit: StackFit.expand,
      children: [
        IgnorePointer(
          ignoring: !ready,
          child: AnimatedOpacity(
            opacity: ready ? 1 : 0,
            duration: const Duration(milliseconds: 220),
            curve: Curves.easeOut,
            child: child,
          ),
        ),
        if (!ready)
          SafeArea(
            child: Stack(
              children: [
                const Positioned.fill(child: AppLoading()),
                if (back && Navigator.canPop(context))
                  Positioned(
                    left: 8,
                    top: 16,
                    child: BackCircleButton(onTap: () => Navigator.maybePop(context)),
                  ),
              ],
            ),
          ),
      ],
    );
  }
}
