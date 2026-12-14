import "dart:async";
import "dart:math" as math;

import "package:flutter/material.dart";
import "package:flutter/services.dart";
import "package:myttmi/core/constants/app_colors.dart";
import "package:myttmi/core/constants/app_typography.dart";
import "package:myttmi/core/ui/app_button.dart";
import "package:myttmi/core/ui/app_toast.dart";

/// Regalo a pantalla completa (igual que la web): la caja cerrada espera que la
/// toquen; al abrirla salta la tapa, sale la luz y sube el premio ([item], lo
/// que sea: un marco, una medalla…). La caja es un render 3D (gift-open.webp)
/// y el premio se anima aparte, calzado con el salto de la tapa.
class GiftReveal extends StatefulWidget {
  final String title;
  final Widget Function(double size) item;
  /// Se tocó la caja.
  final VoidCallback? onOpen;
  /// Botones: si fallan se queda abierta y muestra el motivo.
  final String primaryLabel;
  final Future<void> Function() onPrimary;
  final String secondaryLabel;
  final Future<void> Function() onSecondary;
  const GiftReveal({
    super.key,
    required this.title,
    required this.item,
    this.onOpen,
    required this.primaryLabel,
    required this.onPrimary,
    required this.secondaryLabel,
    required this.onSecondary,
  });

  static const _closed = AssetImage("assets/images/gift-closed.webp");
  static const _end = AssetImage("assets/images/gift-end.webp");
  static const _movie = AssetImage("assets/images/gift-open.webp");

  static Future<void> show(
    BuildContext context, {
    required String title,
    required Widget Function(double size) item,
    VoidCallback? onOpen,
    required String primaryLabel,
    required Future<void> Function() onPrimary,
    required String secondaryLabel,
    required Future<void> Function() onSecondary,
  }) async {
    // La animación va una sola vez: se olvida la anterior para que parta de cero.
    await _movie.evict();
    if (!context.mounted) return;
    await Future.wait([precacheImage(_closed, context), precacheImage(_end, context)]);
    if (!context.mounted) return;
    await showGeneralDialog<void>(
      context: context,
      barrierColor: Colors.transparent,
      transitionDuration: const Duration(milliseconds: 260),
      pageBuilder: (_, __, ___) => GiftReveal(
        title: title,
        item: item,
        onOpen: onOpen,
        primaryLabel: primaryLabel,
        onPrimary: onPrimary,
        secondaryLabel: secondaryLabel,
        onSecondary: onSecondary,
      ),
      transitionBuilder: (_, anim, __, child) => FadeTransition(opacity: anim, child: child),
    );
  }

  @override
  State<GiftReveal> createState() => _GiftRevealState();
}

class _GiftRevealState extends State<GiftReveal> with TickerProviderStateMixin {
  late final _idle = AnimationController(vsync: this, duration: const Duration(milliseconds: 2600))..repeat();
  // Desde el primer cuadro de la caja abriéndose; el texto entra al final.
  late final _open = AnimationController(vsync: this, duration: const Duration(milliseconds: 1800));
  // Cuadro de la caja que se está viendo: en un celular lento el premio espera a
  // la tapa en vez de adelantarse.
  final _frame = ValueNotifier<int>(0);
  static const _lastFrame = 47;
  Timer? _stalled;
  bool _opening = false;

  void _tap() {
    if (_opening) return;
    HapticFeedback.mediumImpact();
    setState(() => _opening = true);
    widget.onOpen?.call();
  }

  // Botón que está guardando (0 = ninguno, 1 = principal, 2 = el otro).
  int _busy = 0;

  Future<void> _finish(int which) async {
    if (_busy != 0) return;
    setState(() => _busy = which);
    try {
      await (which == 1 ? widget.onPrimary() : widget.onSecondary());
      if (mounted) Navigator.pop(context);
    } catch (e) {
      if (!mounted) return;
      setState(() => _busy = 0);
      final m = e.toString();
      showToast(context, m.startsWith("Exception: ") ? m.substring(11) : "No se pudo guardar el regalo. Intenta de nuevo.", error: true);
    }
  }

  void _started(int frame) {
    if (frame > _frame.value) {
      _frame.value = frame;
      // Si el celular se salta los últimos cuadros, igual se termina.
      _stalled?.cancel();
      _stalled = Timer(const Duration(milliseconds: 400), () => _frame.value = _lastFrame);
    }
    if (_open.isAnimating || _open.value > 0) return;
    _idle.stop();
    _open.forward();
  }

  @override
  void dispose() {
    _stalled?.cancel();
    _idle.dispose();
    _open.dispose();
    _frame.dispose();
    super.dispose();
  }

  double get _ms {
    final ms = _open.value * 1800;
    return _frame.value >= _lastFrame - 1 ? ms : math.min(ms, (_frame.value + 2) * 33.0);
  }

  double _part(double fromMs, double toMs, [Curve curve = Curves.easeOut]) =>
      curve.transform(((_ms - fromMs) / (toMs - fromMs)).clamp(0.0, 1.0));

  /// Sacudida de la caja cerrada: se agacha, salta y se balancea.
  Matrix4 _shake() {
    final t = _idle.value;
    if (t < .5 || t > .92) return Matrix4.identity();
    final u = (t - .5) / .42;
    final hop = math.sin(math.pi * ((u - .18) / .32).clamp(0.0, 1.0));
    final squash = math.sin(math.pi * (u / .2).clamp(0.0, 1.0)) * .06 - hop * .03;
    final tilt = math.sin(u * math.pi * 5) * .055 * (1 - u);
    return Matrix4.identity()
      ..translateByDouble(0, -hop * 18, 0, 1)
      ..rotateZ(tilt)
      ..scaleByDouble(1 + squash * .7, 1 - squash, 1, 1);
  }

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    final s = [size.width * .92, 420.0, size.height * .56].reduce(math.min);
    final muted = TextStyle(fontFamily: AppTypography.body, fontSize: 14, height: 1.45, color: AppColors.scorifyTextMuted);
    final item = widget.item(s * .5);
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        // Atrás: primero lo abre, después lo cierra.
        if (!_opening) {
          _tap();
        } else if (_open.isCompleted) {
          _finish(2);
        }
      },
      child: Material(
        type: MaterialType.transparency,
        child: ColoredBox(
          color: const Color(0xFF03080C),
          child: Stack(fit: StackFit.expand, children: [
            _lights(),
            Center(
              child: SingleChildScrollView(
                clipBehavior: Clip.none,
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  SizedBox.square(
                    dimension: s,
                    child: AnimatedBuilder(
                      animation: Listenable.merge([_open, _idle, _frame]),
                      builder: (context, _) => _stage(s, item),
                    ),
                  ),
                  const SizedBox(height: 8),
                  // Mismo alto siempre: la caja no se corre al abrirse.
                  SizedBox(
                    height: 210,
                    width: math.min(size.width - 48, 384),
                    child: AnimatedBuilder(
                      animation: Listenable.merge([_open, _frame]),
                      builder: (context, child) {
                        if (!_opening) {
                          return Column(children: [
                            _title("¡Tienes un regalo!", 24),
                            const SizedBox(height: 6),
                            Text("Toca la caja para abrirla", style: muted),
                          ]);
                        }
                        final t = _part(1350, 1800);
                        if (t == 0) return const SizedBox.shrink();
                        return Opacity(opacity: t, child: Transform.translate(offset: Offset(0, 14 * (1 - t)), child: child));
                      },
                      child: Column(children: [
                        _title(widget.title, 20),
                        const SizedBox(height: 18),
                        AppButton(label: widget.primaryLabel, loading: _busy == 1, onPressed: _busy == 0 ? () => _finish(1) : null),
                        const SizedBox(height: 8),
                        AppButton.outline(label: widget.secondaryLabel, loading: _busy == 2, onPressed: _busy == 0 ? () => _finish(2) : null),
                      ]),
                    ),
                  ),
                ]),
              ),
            ),
          ]),
        ),
      ),
    );
  }

  /// Luces del fondo: tenues con la caja cerrada, se encienden al abrirla.
  Widget _lights() => AnimatedBuilder(
        animation: _open,
        child: const RepaintBoundary(child: CustomPaint(painter: _LightsPainter())),
        builder: (_, child) => Opacity(opacity: .45 + .55 * Curves.easeOut.transform(((_open.value * 1800 - 200) / 900).clamp(0.0, 1.0)), child: child),
      );

  Widget _title(String text, double size) => Text(
        text,
        textAlign: TextAlign.center,
        style: TextStyle(fontFamily: AppTypography.body, fontSize: size, height: 1.2, fontWeight: FontWeight.w800, color: AppColors.scorifyText),
      );

  Widget _stage(double s, Widget item) {
    // Cerrada, la caja se acerca y se centra; al abrirse vuelve a su lugar para
    // dejarle espacio al premio.
    final settle = _part(0, 300);
    final zoom = 1.22 - .22 * settle;
    final lift = -.12 * s * (1 - settle);
    Widget box(Widget child) => Transform.translate(offset: Offset(0, lift), child: Transform.scale(scale: zoom, child: child));
    final rise = _part(380, 1380, const Cubic(.22, 1.25, .36, 1));
    final bright = 1 - _part(380, 1200, Curves.easeInOut);
    final flash = _part(270, 890);
    return Stack(clipBehavior: Clip.none, fit: StackFit.expand, children: [
      // Sombra de la caja en el piso.
      Positioned(
        left: s * (.04 + .07 * settle),
        top: s * (.785 - .02 * settle),
        width: s * (.92 - .14 * settle),
        height: s * .15,
        child: const DecoratedBox(
          decoration: ShapeDecoration(
            shape: OvalBorder(),
            gradient: _shadow,
          ),
        ),
      ),
      // La caja cerrada sigue debajo hasta el primer cuadro de la animación.
      if (_open.value == 0)
        GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: _tap,
          child: Semantics(
            button: true,
            label: "Abrir el regalo",
            child: box(Transform(
              alignment: const Alignment(0, .84),
              transform: _opening ? Matrix4.identity() : _shake(),
              child: const Image(image: GiftReveal._closed, gaplessPlayback: true),
            )),
          ),
        ),
      if (_opening)
        IgnorePointer(
          child: box(Image(
            image: GiftReveal._movie,
            gaplessPlayback: true,
            frameBuilder: (_, child, frame, __) {
              // Al terminar queda el último cuadro en alta.
              if (_frame.value >= _lastFrame) return const Image(image: GiftReveal._end, gaplessPlayback: true);
              if (frame != null) WidgetsBinding.instance.addPostFrameCallback((_) => mounted ? _started(frame) : null);
              return child;
            },
            errorBuilder: (_, __, ___) {
              WidgetsBinding.instance.addPostFrameCallback((_) => mounted ? _started(_lastFrame) : null);
              return const SizedBox.shrink();
            },
          )),
        ),
      if (flash > 0 && flash < 1)
        Positioned(
          left: -s * .1,
          top: -s * .02,
          width: s * 1.2,
          height: s * 1.2,
          child: IgnorePointer(
            child: Opacity(
              opacity: (flash < .3 ? flash / .3 : (1 - flash) / .7) * .9,
              child: Transform.scale(
                scale: .15 + .85 * flash,
                child: const DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: RadialGradient(colors: [Color(0xF2E2FCFF), Color(0x733CCDF0), Color(0x003CCDF0)], stops: [0, .35, 1]),
                  ),
                ),
              ),
            ),
          ),
        ),
      // El premio nace chico en la boca de la caja y sube al centro.
      if (_open.value > 0)
        Positioned(
          left: s * .25,
          top: s * .10 + s * .22 * (1 - rise),
          width: s * .5,
          height: s * .5,
          child: Opacity(
            opacity: _part(380, 560),
            child: Transform.rotate(
              angle: -.24 * (1 - rise),
              child: Transform.scale(
                scale: math.max(.08, .08 + .92 * rise),
                child: ColorFiltered(
                  // Sale encandilado por la luz y toma su color al subir.
                  colorFilter: ColorFilter.matrix([
                    for (var r = 0; r < 3; r++) ...[for (var c = 0; c < 4; c++) c == r ? 1 + bright * 1.6 : 0.0, bright * 30],
                    0, 0, 0, 1, 0, //
                  ]),
                  child: item,
                ),
              ),
            ),
          ),
        ),
    ]);
  }
}

/// Sombra ovalada: un degradado redondo aplastado al alto del piso.
const _shadow = RadialGradient(
  colors: [Color(0xD901080E), Color(0x8001080E), Color(0x0001080E)],
  stops: [0, .55, 1],
  radius: .5,
  transform: _Squash(),
);

class _Squash extends GradientTransform {
  const _Squash();

  @override
  Matrix4 transform(Rect bounds, {TextDirection? textDirection}) {
    final c = bounds.center;
    // RadialGradient mide contra el lado corto: se estira al ancho.
    return Matrix4.identity()
      ..translateByDouble(c.dx, c.dy, 0, 1)
      ..scaleByDouble(bounds.width / bounds.height, 1, 1, 1)
      ..translateByDouble(-c.dx, -c.dy, 0, 1);
  }
}

/// Degradado con las luces del área del jugador (igual que .gift-lights en la
/// web): centro y radios en proporción a la pantalla.
class _LightsPainter extends CustomPainter {
  const _LightsPainter();

  static const _spots = [
    (.12, .66, .52, .34, Color(0x3306B6D4)),
    (.88, .62, .52, .34, Color(0x3822BE78)),
    (.92, .22, .60, .42, Color(0x4D1C46E6)),
    (.08, .18, .60, .42, Color(0x5C1C46E6)),
    (.50, .36, .46, .30, Color(0x5706B6D4)),
  ];

  @override
  void paint(Canvas canvas, Size size) {
    final all = Offset.zero & size;
    canvas.drawRect(
      all,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFF050D18), Color(0xFF04131A), Color(0xFF03080C)],
          stops: [0, .45, .85],
        ).createShader(all),
    );
    for (final (x, y, rx, ry, color) in _spots) {
      canvas.save();
      canvas.translate(x * size.width, y * size.height);
      canvas.scale(rx * size.width, ry * size.height);
      final unit = Rect.fromCircle(center: Offset.zero, radius: 1);
      canvas.drawRect(unit, Paint()..shader = RadialGradient(colors: [color, color.withValues(alpha: 0)]).createShader(unit));
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(_LightsPainter old) => false;
}
