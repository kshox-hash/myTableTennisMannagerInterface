import "dart:math" as math;
import "dart:ui" as ui;

import "package:flutter/material.dart";
import "package:myttmi/core/constants/app_colors.dart";

/// Luces de fondo de cada página (las mismas de la web del jugador, ver
/// ".page-lights" en index.css): la arena del Inicio hecha con degradados,
/// con colores propios según la sección.
enum PageLights {
  /// Solo el fondo base (el Inicio pone su propia arena).
  none(null),

  /// Páginas sin color propio (avisos, ajustes, buscar jugador…).
  tenue(_Lights(
    l1: Color(0x521E5096), l2: Color(0x2E0696B2), l3: Color(0x3D18468C), l4: Color(0x3D103C6E),
    y1: .08, y2: .42, y3: .72,
    r1: Color(0x1406B6D4), r2: Color(0x242864BE), r3: Color(0x1206B6D4),
  )),

  /// Listas de partidos.
  arena(_Lights(
    l1: Color(0x6B183CDC), l2: Color(0x521ED682), l3: Color(0x6B1C3CF0), l4: Color(0x4D1634D2),
    y1: .14, y2: .42, y3: .66,
  )),
  campeonatos(_Lights(
    l1: Color(0x660696CD), l2: Color(0x662260FF), l3: Color(0x4706B6D4), l4: Color(0x4D085CAA),
    y1: .10, y2: .40, y3: .70,
    r1: Color(0x332260FF), r2: Color(0x3306B6D4), r3: Color(0x242260FF),
  )),
  torneo(_Lights(
    l1: Color(0x6B0A8C8C), l2: Color(0x661850E6), l3: Color(0x4216B48C), l4: Color(0x4D086478),
    y1: .20, y2: .52, y3: .78,
    r1: Color(0x331850E6), r2: Color(0x3314B8A6), r3: Color(0x1F06B6D4),
  )),

  /// Llaves.
  copa(_Lights(
    l1: Color(0x66183CDC), l2: Color(0x4D5AAAFF), l3: Color(0x421446D2), l4: Color(0x4D0E38AA),
    y1: .08, y2: .44, y3: .78,
    r1: Color(0x246EB9FF), r2: Color(0x3D2260FF), r3: Color(0x1F2260FF),
  )),
  juego(_Lights(
    l1: Color(0x6614965A), l2: Color(0x4532CD73), l3: Color(0x4D0696AA), l4: Color(0x470C7850),
    y1: .14, y2: .46, y3: .72,
    r1: Color(0x2906B6D4), r2: Color(0x332ED68C), r3: Color(0x1A2ED68C),
  )),
  perfil(_Lights(
    l1: Color(0x70183CDC), l2: Color(0x5706B6D4), l3: Color(0x661C3CF0), l4: Color(0x4D066EBE),
    y1: .16, y2: .48, y3: .74,
    r1: Color(0x2E06B6D4),
  )),

  /// Ver rival y Ver detalle: las luces van a los lados de los jugadores.
  duelo(_Lights(
    l1: Color(0x6B183CDC), l2: Color(0x5C1ED682), l3: Color(0x6B1C3CF0), l4: Color(0x4D1634D2),
    y1: .14, y2: .42, y3: .66,
    s1: Size(.44, .34), s2: Size(.30, .15), s3: Size(.40, .24), s4: Size(.75, .24),
    fadeFrom: .72, reflectTop: 327, reflectHeight: 440,
  ));

  const PageLights(this._lights);
  final _Lights? _lights;
}

class _Lights {
  const _Lights({
    required this.l1,
    required this.l2,
    required this.l3,
    required this.l4,
    required this.y1,
    required this.y2,
    required this.y3,
    this.r1 = const Color(0x332ED68C),
    this.r2 = const Color(0x422260FF),
    this.r3 = const Color(0x2606B6D4),
    this.s1 = const Size(.46, .34),
    this.s2 = const Size(.32, .17),
    this.s3 = const Size(.42, .25),
    this.s4 = const Size(.75, .26),
    this.fadeFrom = .68,
    this.reflectTop = 250,
    this.reflectHeight = 480,
  });

  /// Luces de los lados (de arriba abajo) y la del piso, al centro.
  final Color l1, l2, l3, l4;

  /// Altura de cada par de luces (fracción del bloque).
  final double y1, y2, y3;

  /// Reflejo en el piso: puntas, jugadores y centro.
  final Color r1, r2, r3;

  /// Radios de cada luz (fracción del ancho y del alto).
  final Size s1, s2, s3, s4;
  final double fadeFrom, reflectTop, reflectHeight;
}

const _night = Color(0xFF04080C);
const _glowHeight = 430.0;

/// Luz elíptica: del color al centro a transparente en el borde.
void _glow(Canvas canvas, Rect box, double x, double y, Size radius, Color color) {
  canvas.save();
  canvas.translate(box.left + box.width * x, box.top + box.height * y);
  canvas.scale(box.width * radius.width, box.height * radius.height);
  canvas.drawCircle(
    Offset.zero,
    1,
    Paint()..shader = ui.Gradient.radial(Offset.zero, 1, [color, color.withValues(alpha: 0)]),
  );
  canvas.restore();
}

/// Reflejo en el piso: haces verticales quietos que se apagan hacia abajo.
void _reflect(Canvas canvas, Rect box, Color r1, Color r2, Color r3) {
  canvas.saveLayer(box, Paint());
  canvas.clipRect(box);
  _glow(canvas, box, .14, .12, const Size(.09, .78), r1);
  _glow(canvas, box, .27, .08, const Size(.13, .92), r2);
  _glow(canvas, box, .50, .06, const Size(.22, .62), r3);
  _glow(canvas, box, .73, .08, const Size(.13, .92), r2);
  _glow(canvas, box, .86, .12, const Size(.09, .78), r1);
  canvas.drawRect(
    box,
    Paint()
      ..blendMode = BlendMode.dstIn
      ..shader = ui.Gradient.linear(box.topCenter, box.bottomCenter, const [Color(0x00000000), Color(0xFF000000), Color(0x00000000)], const [0, .22, 1]),
  );
  canvas.restore();
}

void _paintPage(Canvas canvas, Size size, double topInset, PageLights kind) {
  final page = Offset.zero & size;
  final bg = AppColors.scorifyBg;
  canvas.drawRect(page, Paint()..color = bg);

  // Celeste muy suave abajo a la derecha (en diagonal, 160°).
  const angle = 160 * math.pi / 180;
  final dir = Offset(math.sin(angle), -math.cos(angle));
  final half = dir * ((size.width * dir.dx.abs() + size.height * dir.dy.abs()) / 2);
  canvas.drawRect(
    page,
    Paint()
      ..shader = ui.Gradient.linear(
        page.center - half,
        page.center + half,
        const [Color(0x000096B2), Color(0x120096B2), Color(0x2E0096B2)],
        const [.55, .82, 1],
      ),
  );

  final l = kind._lights;
  if (l == null) return;
  // El teléfono suma la barra de estado arriba: las luces bajan lo mismo.
  final glow = Rect.fromLTWH(0, 0, size.width, _glowHeight + topInset);
  canvas.save();
  canvas.clipRect(glow);
  canvas.drawRect(glow, Paint()..color = _night);
  for (final x in const [0.0, 1.0]) {
    _glow(canvas, glow, x, l.y1, l.s1, l.l1);
    _glow(canvas, glow, x, l.y2, l.s2, l.l2);
    _glow(canvas, glow, x, l.y3, l.s3, l.l3);
  }
  _glow(canvas, glow, .5, .84, l.s4, l.l4);
  // Se funde con el fondo hacia abajo.
  canvas.drawRect(
    glow,
    Paint()..shader = ui.Gradient.linear(Offset(0, glow.height * l.fadeFrom), Offset(0, glow.height), [bg.withValues(alpha: 0), bg]),
  );
  canvas.restore();
  _reflect(canvas, Rect.fromLTWH(0, l.reflectTop + topInset, size.width, l.reflectHeight), l.r1, l.r2, l.r3);
}

/// Fondo completo de una página, quieto detrás del contenido. Son unos quince
/// degradados: se pintan UNA vez a media resolución (son manchas suaves, no se
/// nota) y después es solo una imagen, para que el scroll y las transiciones
/// no los vuelvan a calcular en cada cuadro.
class PageLightsBackground extends StatefulWidget {
  final PageLights kind;
  const PageLightsBackground(this.kind, {super.key});

  @override
  State<PageLightsBackground> createState() => _PageLightsBackgroundState();
}

class _PageLightsBackgroundState extends State<PageLightsBackground> {
  static const _scale = .5;
  static final _ready = <String, ui.Image>{};

  String _key = "";
  Size _size = Size.zero;
  double _top = 0;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Tamaño de la PANTALLA (no el del espacio disponible): con el teclado
    // abierto el fondo no cambia.
    _size = MediaQuery.sizeOf(context);
    _top = View.of(context).padding.top / View.of(context).devicePixelRatio;
    _prepare();
  }

  @override
  void didUpdateWidget(PageLightsBackground old) {
    super.didUpdateWidget(old);
    if (old.kind != widget.kind) _prepare();
  }

  Future<void> _prepare() async {
    final key = _key = "${widget.kind.name}|${_size.width}x${_size.height}|$_top";
    if (_ready.containsKey(key) || _size.isEmpty) return;
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder)..scale(_scale);
    _paintPage(canvas, _size, _top, widget.kind);
    final picture = recorder.endRecording();
    try {
      final image = await picture.toImage((_size.width * _scale).ceil(), (_size.height * _scale).ceil());
      // Al girar o cambiar de tamaño quedan medidas viejas: no se acumulan.
      if (_ready.length >= 24) _ready.clear();
      _ready[key] = image;
      if (mounted) setState(() {});
    } catch (_) {
      // Sin imagen se sigue pintando directo.
    } finally {
      picture.dispose();
    }
  }

  @override
  Widget build(BuildContext context) => IgnorePointer(
        child: RepaintBoundary(
          child: CustomPaint(
            size: Size.infinite,
            painter: _PagePainter(widget.kind, _size, _top, _ready[_key]),
          ),
        ),
      );
}

class _PagePainter extends CustomPainter {
  final PageLights kind;
  final Size screen;
  final double topInset;
  final ui.Image? image;
  const _PagePainter(this.kind, this.screen, this.topInset, this.image);

  @override
  void paint(Canvas canvas, Size size) {
    canvas.clipRect(Offset.zero & size);
    final img = image;
    if (img == null) {
      _paintPage(canvas, screen, topInset, kind);
    } else {
      canvas.drawImageRect(
        img,
        Offset.zero & Size(img.width.toDouble(), img.height.toDouble()),
        Offset.zero & screen,
        Paint()..filterQuality = FilterQuality.low,
      );
    }
  }

  @override
  bool shouldRepaint(_PagePainter old) => old.kind != kind || old.screen != screen || old.topInset != topInset || old.image != image;
}

/// Arena del Inicio: foto de la mesa con las luces detrás de los dos
/// jugadores. Va dentro de la sección "Próximos partidos" y sube con ella.
class HomeArena extends StatelessWidget {
  /// Lo primero de la pantalla: la foto llega al borde de arriba y pasa por
  /// detrás de la barra. Si no, aparece de a poco.
  final bool first;
  const HomeArena({super.key, required this.first});

  static const asset = "assets/images/vs_bg_soft.webp";

  @override
  Widget build(BuildContext context) => IgnorePointer(
        child: RepaintBoundary(
          child: CustomPaint(
            foregroundPainter: _ArenaShade(first),
            child: Image.asset(asset, fit: BoxFit.cover, gaplessPlayback: true),
          ),
        ),
      );
}

class _ArenaShade extends CustomPainter {
  final bool first;
  const _ArenaShade(this.first);

  @override
  void paint(Canvas canvas, Size size) {
    final box = Offset.zero & size;
    final bg = AppColors.scorifyBg;
    final clear = bg.withValues(alpha: 0);
    void fade(Offset from, Offset to, List<Color> colors, List<double> stops) =>
        canvas.drawRect(box, Paint()..shader = ui.Gradient.linear(from, to, colors, stops));

    canvas.clipRect(box);
    fade(box.topCenter, box.bottomCenter, const [Color(0x5204090B), Color(0x2904090B)], const [.55, .78]);
    // Penumbra detrás de cada jugador: el brillo queda para los marcos.
    for (final x in const [.27, .73]) {
      canvas.save();
      canvas.translate(size.width * x, size.height * (first ? .46 : .38));
      canvas.scale(size.width * .30, size.height * .34);
      canvas.drawCircle(
        Offset.zero,
        1,
        Paint()..shader = ui.Gradient.radial(Offset.zero, 1, const [Color(0xB804090B), Color(0x0004090B)], const [.35, 1]),
      );
      canvas.restore();
    }
    // Bordes fundidos con el fondo.
    fade(box.topCenter, box.bottomCenter, [first ? clear : bg, clear, clear, bg], const [0, .14, .80, 1]);
    fade(box.centerLeft, box.centerRight, [bg, clear, clear, bg], const [0, .12, .88, 1]);
  }

  @override
  bool shouldRepaint(_ArenaShade old) => old.first != first;
}

/// Reflejo de la arena en el piso: sigue por detrás de las listas de abajo.
class HomeArenaReflect extends StatelessWidget {
  const HomeArenaReflect({super.key});

  @override
  Widget build(BuildContext context) => const IgnorePointer(
        child: RepaintBoundary(child: CustomPaint(size: Size.infinite, painter: _ReflectPainter())),
      );
}

class _ReflectPainter extends CustomPainter {
  const _ReflectPainter();

  @override
  void paint(Canvas canvas, Size size) =>
      _reflect(canvas, Offset.zero & size, const Color(0x332ED68C), const Color(0x422260FF), const Color(0x2606B6D4));

  @override
  bool shouldRepaint(_ReflectPainter old) => false;
}
