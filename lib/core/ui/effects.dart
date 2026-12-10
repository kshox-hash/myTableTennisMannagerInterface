import "package:myttmi/core/ui/flat_tabs.dart";
import "dart:math" as math;

import "package:flutter/material.dart";
import "package:flutter/services.dart";
import "package:myttmi/core/constants/app_colors.dart";

/// Efectos chicos que COMUNICAN algo (un punto nuevo, algo en vivo, un
/// logro). Cortos (≤ 300 ms salvo el confeti) y nunca atados al scroll.
/// Si el sistema pide "reducir animaciones", se dibujan quietos.
bool _reduced(BuildContext context) => MediaQuery.maybeOf(context)?.disableAnimations ?? false;

/// Punto de "EN VIVO" que late suave (como en la web).
class LiveDot extends StatefulWidget {
  final Color? color;
  final double size;
  const LiveDot({super.key, this.color, this.size = 7});

  @override
  State<LiveDot> createState() => _LiveDotState();
}

class _LiveDotState extends State<LiveDot> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 1100))..repeat(reverse: true);

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final color = widget.color ?? AppColors.scorifyNegative;
    final dot = Container(width: widget.size, height: widget.size, decoration: BoxDecoration(color: color, shape: BoxShape.circle));
    if (_reduced(context)) return dot;
    // RepaintBoundary: el latido se repinta 60 veces por segundo; sin esto
    // arrastraba a repintarse toda la pantalla de alrededor (y el scroll).
    return RepaintBoundary(child: SizedBox(
      width: widget.size,
      height: widget.size,
      child: AnimatedBuilder(
        animation: _c,
        builder: (_, child) => Stack(clipBehavior: Clip.none, alignment: Alignment.center, children: [
          // Halo que se expande y se apaga.
          Transform.scale(
            scale: 1 + _c.value * 1.4,
            child: Container(
              width: widget.size,
              height: widget.size,
              decoration: BoxDecoration(color: color.withValues(alpha: 0.35 * (1 - _c.value)), shape: BoxShape.circle),
            ),
          ),
          child!,
        ]),
        child: dot,
      ),
    ));
  }
}

/// Número de marcador que "salta" y destella cuando cambia (entró un punto).
class ScoreBump extends StatefulWidget {
  final String value;
  final TextStyle style;
  final TextAlign? textAlign;
  const ScoreBump(this.value, {super.key, required this.style, this.textAlign});

  @override
  State<ScoreBump> createState() => _ScoreBumpState();
}

class _ScoreBumpState extends State<ScoreBump> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 420));

  @override
  void didUpdateWidget(covariant ScoreBump old) {
    super.didUpdateWidget(old);
    if (old.value != widget.value) _c.forward(from: 0);
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final text = Text(widget.value, textAlign: widget.textAlign, style: widget.style);
    if (_reduced(context)) return text;
    return AnimatedBuilder(
      animation: _c,
      builder: (_, __) {
        // Sube a 1.35 y vuelve; el color pasa por lima y regresa.
        final t = _c.value;
        final bump = t == 0 ? 0.0 : math.sin(t * math.pi);
        final base = widget.style.color ?? AppColors.scorifyInk;
        return Transform.scale(
          scale: 1 + 0.35 * bump,
          child: Text(widget.value,
              textAlign: widget.textAlign, style: widget.style.copyWith(color: Color.lerp(base, AppColors.scorifyButterfly, bump))),
        );
      },
    );
  }
}

/// Destello celeste que aparece y se apaga al mostrarse (para "aterrizar"
/// en algo: el grupo elegido, una fila recién cambiada).
class FlashOnMount extends StatefulWidget {
  final Widget child;
  final double radius;
  const FlashOnMount({super.key, required this.child, this.radius = 16});

  @override
  State<FlashOnMount> createState() => _FlashOnMountState();
}

class _FlashOnMountState extends State<FlashOnMount> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 900))..forward();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_reduced(context)) return widget.child;
    return AnimatedBuilder(
      animation: _c,
      child: widget.child,
      builder: (_, child) {
        final a = (1 - _c.value).clamp(0.0, 1.0);
        return Container(
          foregroundDecoration: BoxDecoration(
            borderRadius: BorderRadius.circular(widget.radius),
            border: Border.all(color: AppColors.scorifyMint.withValues(alpha: a), width: 2.5),
            boxShadow: [BoxShadow(color: AppColors.scorifyMint.withValues(alpha: 0.35 * a), blurRadius: 18 * a)],
          ),
          child: child,
        );
      },
    );
  }
}

/// Número que cuenta desde 0 hasta su valor la primera vez que aparece.
class CountUp extends StatelessWidget {
  final int value;
  final TextStyle style;
  final TextAlign? textAlign;
  final String suffix;
  const CountUp(this.value, {super.key, required this.style, this.textAlign, this.suffix = ""});

  @override
  Widget build(BuildContext context) {
    if (_reduced(context)) return Text("$value$suffix", textAlign: textAlign, style: style);
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: value.toDouble()),
      duration: const Duration(milliseconds: 700),
      curve: Curves.easeOutCubic,
      builder: (_, v, __) => Text("${v.round()}$suffix", textAlign: textAlign, style: style),
    );
  }
}

/// Ráfaga de confeti (una vez) sobre lo que envuelve. [colors] = los del
/// logro (oro, plata, bronce…).
class ConfettiBurst extends StatefulWidget {
  final Widget child;
  final List<Color> colors;
  final bool active;
  const ConfettiBurst({super.key, required this.child, required this.colors, this.active = true});

  @override
  State<ConfettiBurst> createState() => _ConfettiBurstState();
}

class _ConfettiBurstState extends State<ConfettiBurst> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 2200));
  late final List<_Piece> _pieces;

  @override
  void initState() {
    super.initState();
    final r = math.Random();
    _pieces = List.generate(90, (i) {
      final angle = -math.pi / 2 + (r.nextDouble() - 0.5) * math.pi * 1.1; // hacia arriba, abierto
      final speed = 380 + r.nextDouble() * 520;
      return _Piece(
        vx: math.cos(angle) * speed,
        vy: math.sin(angle) * speed,
        spin: (r.nextDouble() - 0.5) * 14,
        size: 5 + r.nextDouble() * 6,
        color: widget.colors[i % widget.colors.length],
        round: r.nextBool(),
      );
    });
    if (widget.active) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || _reduced(context)) return;
        HapticFeedback.mediumImpact();
        _c.forward();
      });
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Stack(clipBehavior: Clip.none, children: [
      widget.child,
      Positioned.fill(
        child: IgnorePointer(
          child: AnimatedBuilder(
            animation: _c,
            builder: (_, __) => _c.value == 0 || _c.isCompleted
                ? const SizedBox.shrink()
                : CustomPaint(painter: _ConfettiPainter(_pieces, _c.value * 2.2)),
          ),
        ),
      ),
    ]);
  }
}

class _Piece {
  final double vx, vy, spin, size;
  final Color color;
  final bool round;
  _Piece({required this.vx, required this.vy, required this.spin, required this.size, required this.color, required this.round});
}

class _ConfettiPainter extends CustomPainter {
  final List<_Piece> pieces;
  final double t; // segundos
  _ConfettiPainter(this.pieces, this.t);

  @override
  void paint(Canvas canvas, Size size) {
    // Sale desde el centro-arriba de lo que envuelve, con gravedad.
    final origin = Offset(size.width / 2, size.height * 0.28);
    const g = 900.0;
    final fade = t < 1.6 ? 1.0 : (1 - (t - 1.6) / 0.6).clamp(0.0, 1.0);
    final paint = Paint();
    for (final p in pieces) {
      final x = origin.dx + p.vx * t * 0.55;
      final y = origin.dy + p.vy * t * 0.55 + 0.5 * g * t * t * 0.55;
      paint.color = p.color.withValues(alpha: fade);
      canvas.save();
      canvas.translate(x, y);
      canvas.rotate(p.spin * t);
      if (p.round) {
        canvas.drawCircle(Offset.zero, p.size / 2.4, paint);
      } else {
        canvas.drawRect(Rect.fromCenter(center: Offset.zero, width: p.size, height: p.size * 0.45), paint);
      }
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(covariant _ConfettiPainter old) => old.t != t;
}

/// Control de pestañas con la pastilla elegida que SE DESLIZA hasta la nueva
/// opción (antes saltaba). Mismo aspecto que los de Campeonatos / Mi juego.
class SlidingSegmented extends StatelessWidget {
  final List<String> labels;
  final int selected;
  final ValueChanged<int> onTap;
  final double height;
  const SlidingSegmented({super.key, required this.labels, required this.selected, required this.onTap, this.height = 38});

  // Ahora pestañas planas (texto + raya celeste), como las listas sin tarjetas.
  @override
  Widget build(BuildContext context) => FlatTabs(labels: labels, selected: selected, onTap: onTap);
}

/// Envuelve un ícono (la campana) y lo sacude una vez cada vez que [count]
/// sube (llegó algo nuevo).
class ShakeOnIncrease extends StatefulWidget {
  final int count;
  final Widget child;
  const ShakeOnIncrease({super.key, required this.count, required this.child});

  @override
  State<ShakeOnIncrease> createState() => _ShakeOnIncreaseState();
}

class _ShakeOnIncreaseState extends State<ShakeOnIncrease> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 700));

  @override
  void didUpdateWidget(covariant ShakeOnIncrease old) {
    super.didUpdateWidget(old);
    if (widget.count > old.count && !_reduced(context)) _c.forward(from: 0);
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
        animation: _c,
        child: widget.child,
        builder: (_, child) {
          // Vaivén que se amortigua (como una campana).
          final t = _c.value;
          final angle = t == 0 ? 0.0 : math.sin(t * math.pi * 6) * 0.35 * (1 - t);
          return Transform.rotate(angle: angle, alignment: const Alignment(0, -0.8), child: child);
        },
      );
}
