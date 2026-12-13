import "dart:async";
import "dart:math" as math;
import "dart:ui" show ImageFilter;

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
  final String message;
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
    required this.message,
    required this.item,
    this.onOpen,
    required this.primaryLabel,
    required this.onPrimary,
    required this.secondaryLabel,
    required this.onSecondary,
  });

  static const _closed = AssetImage("assets/images/gift-closed.webp");
  static const _movie = AssetImage("assets/images/gift-open.webp");

  static Future<void> show(
    BuildContext context, {
    required String title,
    required String message,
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
    await precacheImage(_closed, context);
    if (!context.mounted) return;
    await showGeneralDialog<void>(
      context: context,
      barrierColor: Colors.transparent,
      transitionDuration: const Duration(milliseconds: 260),
      pageBuilder: (_, __, ___) => GiftReveal(
        title: title,
        message: message,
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
  late final _loop = AnimationController(vsync: this, duration: const Duration(seconds: 26));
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
    _loop.repeat();
  }

  @override
  void dispose() {
    _stalled?.cancel();
    _idle.dispose();
    _open.dispose();
    _loop.dispose();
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
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 10, sigmaY: 10),
          child: DecoratedBox(
            decoration: const BoxDecoration(
              gradient: RadialGradient(center: Alignment(0, -.16), radius: 1, colors: [Color(0xE60A3D52), Color(0xF503090D)], stops: [0, .75]),
            ),
            child: Center(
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
                    height: 250,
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
                        const SizedBox(height: 8),
                        Text(widget.message, textAlign: TextAlign.center, style: muted),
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
          ),
        ),
      ),
    );
  }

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
    final rays = _part(600, 1500);
    return Stack(clipBehavior: Clip.none, fit: StackFit.expand, children: [
      if (rays > 0)
        Positioned(
          left: -s * .25,
          top: -s * .40,
          width: s * 1.5,
          height: s * 1.5,
          child: Opacity(
            opacity: rays,
            child: Transform.scale(scale: .4 + .6 * rays, child: RotationTransition(turns: _loop, child: const CustomPaint(painter: _RaysPainter()))),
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

/// Rayos suaves que giran lento detrás del premio.
class _RaysPainter extends CustomPainter {
  const _RaysPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final r = size.width / 2;
    for (var i = 0; i < 16; i++) {
      final color = i.isEven ? const Color(0xFF50D2F0) : const Color(0xFFA6D32D);
      final a = i * math.pi / 8;
      final half = i.isEven ? .085 : .055;
      final path = Path()
        ..moveTo(c.dx, c.dy)
        ..lineTo(c.dx + r * math.cos(a - half), c.dy + r * math.sin(a - half))
        ..lineTo(c.dx + r * math.cos(a + half), c.dy + r * math.sin(a + half))
        ..close();
      canvas.drawPath(
        path,
        Paint()
          ..shader = RadialGradient(
            colors: [color.withValues(alpha: 0), color.withValues(alpha: .2), color.withValues(alpha: 0)],
            stops: const [.2, .36, .94],
          ).createShader(Rect.fromCircle(center: c, radius: r)),
      );
    }
  }

  @override
  bool shouldRepaint(_RaysPainter old) => false;
}
