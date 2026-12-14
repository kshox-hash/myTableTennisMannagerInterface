import 'dart:math' as math;
import 'dart:ui' as ui show Image;

import 'package:flutter/material.dart';
import 'package:myttmi/core/ui/club_frames.dart';

// Marcos de avatar de regalo. Igual que en la web: se muestran en el cartel
// del próximo partido y en el perfil; en listas el avatar sigue plano. Quién
// tiene cada marco lo decide el servidor (users.avatar_frames_owned) y el
// jugador elige cuál lleva puesto (users.avatar_frame) en "Mis marcos".

/// Un marco: su PNG (y, si viene en dos partes, la capa que va DELANTE de la
/// foto, ej. el cóndor), el hueco donde va la foto (fracciones del ancho), un
/// zoom si el PNG trae mucho margen vacío, cuánto agrandar y subir la cara
/// dentro del hueco si algo del marco tapa la parte de abajo, y
/// sus destellos (x, y, retraso s, tamaño relativo, duración s).
class AvatarFrame {
  const AvatarFrame({
    required this.name,
    required this.asset,
    this.front,
    required this.holeW,
    required this.holeH,
    required this.holeY,
    this.zoom = 1,
    this.faceScale = 1,
    this.faceDy = 0,
    required this.sparks,
    this.embers = const [],
    this.gleam,
    this.gleamHalo = const Color(0xFF05B8DB),
    this.gem = false,
    this.gemColors = const [Color(0xFF2FD3F0), Color(0xFFA5E34A)],
    this.sparkHalo = const Color(0xFF05B8DB),
    this.shineTint = const Color(0xFFBFF4FF),
    this.snow = false,
  }) : basic = false;

  /// Básico (los de clubes): solo la imagen, quieto y sin ningún efecto.
  const AvatarFrame.basic({required this.name, required this.asset})
      : basic = true,
        front = asset,
        holeW = .84,
        holeH = .84,
        holeY = .5,
        zoom = 1,
        faceScale = 1,
        faceDy = 0,
        sparks = const [],
        embers = const [],
        gleam = null,
        gleamHalo = const Color(0x00000000),
        gem = false,
        gemColors = const [],
        sparkHalo = const Color(0x00000000),
        shineTint = const Color(0x00000000),
        snow = false;

  final bool basic;
  final String name;
  final String asset;
  final String? front;
  final double holeW, holeH, holeY, zoom, faceScale, faceDy;
  final List<(double, double, double, double, double)> sparks;
  /// Luces que laten (bolitas, gemas): (x, y, tamaño relativo, retraso s, color).
  final List<(double, double, double, double, Color)> embers;
  /// Destello grande de rayos largos (cumbre, escudo, gema): (x, y, tamaño relativo).
  final (double, double, double)? gleam;
  final Color gleamHalo;
  /// Destellos como rombos de color que laten (en vez de estrellas blancas).
  final bool gem;
  final List<Color> gemColors;
  /// Halo de las estrellas y tinte de la franja de brillo.
  final Color sparkHalo, shineTint;
  /// Nieve fina que cae sobre el aro (Cordillera).
  final bool snow;
}

// Interclubes Cordillera, en dos capas (igual que la web): aro con zafiros
// rojos detrás y cóndor + letrero delante de la foto. Hueco redondo (69 %, al
// medio); la cara va un poco más grande y arriba para quedar sobre el cóndor.
const _cordillera = AvatarFrame(
  name: 'Interclubes Cordillera',
  asset: 'assets/images/frame_cordillera.webp',
  front: 'assets/images/frame_cordillera_front.webp',
  holeW: 0.69,
  holeH: 0.69,
  holeY: 0.5,
  // El cóndor va arriba, delante del aro: la cara queda un poco más abajo.
  faceScale: 1.08,
  faceDy: 0.04,
  gleam: (0.50, 0.03, 0.30),
  snow: true,
  sparks: [
    (0.50, 0.04, 0.2, 0.14, 3), // cumbre: el más grande
    (0.83, 0.29, 1.4, 0.06, 2), // joyas del aro
    (0.17, 0.29, 3.2, 0.07, 4),
    (0.08, 0.50, 2.1, 0.10, 4), // paleta roja izquierda
    (0.544, 0.145, 0.9, 0.05, 1.5), // ojo del cóndor: chispa rápida
    (0.92, 0.50, 2.6, 0.08, 3), // paleta roja derecha
    (0.15, 0.67, 0.5, 0.045, 2),
    (0.50, 0.78, 1.0, 0.08, 3), // diamante del cartel
  ],
);

// Interclubes Gran Amistoso (igual que la web): aro plateado con escudo
// arriba y cartel con los anillos abajo; escudo, puños y cartel van delante
// de la foto. Resplandor dorado y destellos en rombos, laurel y cartel.
const _granAmistoso = AvatarFrame(
  name: 'Gran Amistoso',
  asset: 'assets/images/frame_gran_amistoso.webp',
  front: 'assets/images/frame_gran_amistoso_front.webp',
  holeW: 0.66,
  holeH: 0.66,
  holeY: 0.5,
  zoom: 1.15,
  gleam: (0.50, 0.08, 0.26),
  gleamHalo: Color(0xFFF2C14E),
  sparkHalo: Color(0xFFF2C14E),
  shineTint: Color(0xFFFFE08A),
  embers: [
    (0.228, 0.342, 0.035, 0.0, Color(0xFFFF4B4B)), // bolitas izquierdas
    (0.211, 0.374, 0.035, 0.4, Color(0xFF3FD36B)),
    (0.199, 0.408, 0.035, 0.8, Color(0xFFFFD23F)),
    (0.190, 0.442, 0.035, 1.2, Color(0xFFFF5AD6)),
    (0.186, 0.479, 0.035, 1.6, Color(0xFFFF4B4B)),
    (0.771, 0.342, 0.035, 0.2, Color(0xFFBFBFBF)), // bolitas derechas
    (0.787, 0.374, 0.035, 0.6, Color(0xFFE6E6E6)),
    (0.801, 0.408, 0.035, 1.0, Color(0xFFB77BFF)),
    (0.809, 0.442, 0.035, 1.4, Color(0xFFFF9A3F)),
    (0.813, 0.479, 0.035, 1.8, Color(0xFF3FD0F0)),
  ],
  sparks: [
    (0.153, 0.501, 0.3, 0.05, 3), // rombo morado
    (0.846, 0.50, 1.8, 0.05, 3), // rombo celeste
    (0.17, 0.62, 1.1, 0.05, 3), // laurel izquierdo
    (0.83, 0.62, 2.6, 0.05, 3), // laurel derecho
    (0.41, 0.13, 0.7, 0.05, 2), // laurel del escudo
    (0.59, 0.13, 2.2, 0.05, 2),
    (0.50, 0.84, 1.5, 0.06, 3), // cartel
  ],
);

// MYTTM Oficial (igual que la web): la M arriba, paletas a los costados,
// flechas y cristales. Marco libre: todos lo tienen.
const _myttmPaletas = AvatarFrame(
  name: 'MYTTM Oficial',
  asset: 'assets/images/frame_myttm_paletas.webp',
  front: 'assets/images/frame_myttm_paletas_front.webp',
  holeW: 0.63,
  holeH: 0.63,
  holeY: 0.503,
  gleam: (0.50, 0.852, 0.24),
  gem: true,
  embers: [
    (0.12, 0.605, 0.09, 0.0, Color(0xFFBFF4FF)), // pelotitas con luz
    (0.907, 0.548, 0.09, 1.5, Color(0xFFBFF4FF)),
  ],
  sparks: [
    (0.80, 0.22, 0.2, 0.06, 3), // cristales de arriba a la derecha
    (0.89, 0.33, 1.5, 0.05, 3),
    (0.08, 0.38, 0.9, 0.05, 3), // cristales izquierdos
    (0.16, 0.77, 2.3, 0.06, 3), // cristales de abajo
    (0.85, 0.63, 1.1, 0.05, 2),
    (0.20, 0.18, 2.8, 0.05, 2), // flechas
    (0.86, 0.80, 0.5, 0.05, 2),
  ],
);

/// Marcos por id (el mismo id que guarda el servidor).
const _frames = <String, AvatarFrame>{
  'cordillera': _cordillera,
  'gran_amistoso': _granAmistoso,
  'myttm_paletas': _myttmPaletas,
};

final _basic = {
  for (final e in clubFrames.entries) e.key: AvatarFrame.basic(name: e.value, asset: "assets/images/frame_${e.key}.webp"),
};

/// El marco con ese id, o null si no hay marco o la app no lo conoce.
AvatarFrame? avatarFrameOf(String? frameId) => frameId == null ? null : _frames[frameId] ?? _basic[frameId];

// 12 s: múltiplo de todas las duraciones (1,5 · 2 · 3 · 4 s), así ningún
// destello salta al reiniciar. Resplandor y brillo repiten cada 3 s.
const _loop = Duration(seconds: 12);

/// Avatar dentro del marco, animado como carta de juego (loop de 3 s):
/// brillo metálico que cruza solo sobre el marco y destellos sueltos. [size] es el ancho del marco; [avatar] arma
/// la foto al tamaño pedido: va sobre el aro y bajo la capa de adelante.
class FramedAvatar extends StatefulWidget {
  const FramedAvatar({super.key, required this.frame, required this.avatar, this.size = 100});

  final AvatarFrame frame;
  final Widget Function(double size) avatar;
  final double size;

  @override
  State<FramedAvatar> createState() => _FramedAvatarState();
}

class _FramedAvatarState extends State<FramedAvatar> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: _loop);
  // Las capas ya decodificadas, para recortar el brillo con su silueta.
  final _streams = <ImageStream?>[null, null];
  final _imgs = <ui.Image?>[null, null];
  late final _listeners = [
    ImageStreamListener((info, _) {
      if (mounted) setState(() => _imgs[0] = info.image);
    }),
    ImageStreamListener((info, _) {
      if (mounted) setState(() => _imgs[1] = info.image);
    }),
  ];

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _sync();
  }

  @override
  void didUpdateWidget(FramedAvatar old) {
    super.didUpdateWidget(old);
    if (old.frame != widget.frame) _sync();
  }

  void _sync() {
    // Los básicos no se mueven: sin animación ni capas que recortar.
    if (widget.frame.basic) return _c.stop();
    final assets = [widget.frame.asset, widget.frame.front];
    for (var i = 0; i < 2; i++) {
      final a = assets[i];
      if (a == null) continue;
      final stream = AssetImage(a).resolve(createLocalImageConfiguration(context));
      if (stream.key != _streams[i]?.key) {
        _streams[i]?.removeListener(_listeners[i]);
        _streams[i] = stream..addListener(_listeners[i]);
      }
    }
    // Respeta "reducir movimiento" del sistema.
    if (MediaQuery.of(context).disableAnimations) {
      _c.stop();
    } else if (!_c.isAnimating) {
      _c.repeat();
    }
  }

  @override
  void dispose() {
    for (var i = 0; i < 2; i++) {
      _streams[i]?.removeListener(_listeners[i]);
    }
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final size = widget.size;
    final f = widget.frame;
    final inner = size * f.holeW;
    Image layer(String asset) => Image.asset(asset, width: size, height: size, fit: BoxFit.contain, filterQuality: FilterQuality.medium);
    final back = layer(f.asset);
    final front = f.front == null ? null : layer(f.front!);

    // La foto, plana y sin borde, recortada en el hueco sobre un fondo sólido
    // (el aro y su brillo no se ven a través de la inicial).
    final photo = Positioned(
      left: (size - inner) / 2,
      top: size * f.holeY - size * f.holeH / 2,
      width: inner,
      height: size * f.holeH,
      child: ClipOval(
        child: ColoredBox(
          color: const Color(0xFF0B1C22),
          child: OverflowBox(
            maxWidth: inner * f.faceScale,
            maxHeight: inner * f.faceScale,
            child: Transform.translate(offset: Offset(0, inner * f.faceDy), child: widget.avatar(inner * f.faceScale)),
          ),
        ),
      ),
    );

    if (f.basic) {
      final px = (size * MediaQuery.devicePixelRatioOf(context)).round();
      final ring = Image.asset(f.asset, width: size, height: size, filterQuality: FilterQuality.medium, cacheWidth: px, gaplessPlayback: true);
      return SizedBox.square(dimension: size, child: Stack(children: [photo, IgnorePointer(child: ring)]));
    }

    return SizedBox(
      width: size,
      height: size,
      child: Transform.scale(
        scale: f.zoom,
        child: RepaintBoundary(
          child: AnimatedBuilder(
            animation: _c,
            child: photo,
            builder: (context, photo) {
              final secs = _c.value * 12;
              final t = (secs % 3) / 3; // 0..1 cada 3 s
              // Brillo: cruza entre el 15 % y el 45 % del loop.
              final sweep = ((t - 0.15) / 0.30).clamp(0.0, 1.0);
              final center = -0.3 + 1.6 * Curves.easeInOut.transform(sweep);
              final shine = t > 0.15 && t < 0.45;

              return Stack(
                clipBehavior: Clip.none,
                children: [
                  back,
                  if (shine && _imgs[0] != null) CustomPaint(size: Size(size, size), painter: _ShinePainter(_imgs[0]!, center, f.shineTint)),
                  photo!,
                  if (front != null) IgnorePointer(child: front),
                  if (shine && front != null && _imgs[1] != null) CustomPaint(size: Size(size, size), painter: _ShinePainter(_imgs[1]!, center, f.shineTint)),
                  for (final (x, y, k, delay, color) in f.embers) _ember(size, x, y, k, color, ((secs - delay) % 3) / 3),
                  if (f.snow)
                    for (final (i, (x, y)) in _snowPoints.indexed) _flake(size, x, y, i, secs),
                  if (f.gleam != null) _gleam(size, f.gleam!, f.gleamHalo, (secs % 4) / 4),
                  for (final (i, (x, y, delay, k, dur)) in f.sparks.indexed)
                    f.gem
                        ? _gem(size, x, y, k, f.gemColors[i % f.gemColors.length], ((secs - delay) % dur) / dur)
                        : _spark(size, x, y, k, f.sparkHalo, ((secs - delay) % dur) / dur),
                ],
              );
            },
          ),
        ),
      ),
    );
  }

  /// Destello de 4 puntas con halo: crece de golpe, se queda un instante y
  /// se apaga girando, en el primer 20 % de su ciclo (igual que la web).
  Widget _spark(double size, double x, double y, double k, Color halo, double p) {
    final s = size * k;
    double scale;
    if (p < 0.07) {
      scale = 1.1 * p / 0.07;
    } else if (p < 0.13) {
      scale = 1.1 - 0.25 * (p - 0.07) / 0.06;
    } else if (p < 0.20) {
      scale = 0.85 * (1 - (p - 0.13) / 0.07);
    } else {
      return const SizedBox.shrink();
    }
    return Positioned(
      left: size * x - s / 2,
      top: size * y - s / 2,
      width: s,
      height: s,
      child: Transform.rotate(
        angle: p / 0.20 * math.pi * 0.55,
        child: Transform.scale(scale: scale, child: CustomPaint(painter: _SparkPainter(halo))),
      ),
    );
  }

  /// Luz propia que late (como la web: de 15 % a 90 % y de 0,7 a 1,15).
  Widget _ember(double size, double x, double y, double k, Color color, double p) {
    final w = 0.5 - 0.5 * math.cos(p * 2 * math.pi);
    final d = size * k * (0.7 + 0.45 * w);
    return Positioned(
      left: size * x - d / 2,
      top: size * y - d / 2,
      width: d,
      height: d,
      child: IgnorePointer(
        child: Opacity(
          opacity: 0.15 + 0.75 * w,
          child: DecoratedBox(
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: RadialGradient(colors: [color, color.withValues(alpha: 0.6), color.withValues(alpha: 0)], stops: const [0, 0.35, 0.7]),
            ),
          ),
        ),
      ),
    );
  }

  /// Destello grande: aparece, gira un poco y se apaga (55 %–85 % del ciclo de 4 s).
  Widget _gleam(double size, (double, double, double) g, Color halo, double p) {
    double scale, angle;
    if (p < 0.55 || p > 0.85) return const SizedBox.shrink();
    if (p < 0.65) {
      final q = (p - 0.55) / 0.10;
      scale = q;
      angle = 20 * q;
    } else if (p < 0.75) {
      final q = (p - 0.65) / 0.10;
      scale = 1 - 0.2 * q;
      angle = 20 + 15 * q;
    } else {
      final q = (p - 0.75) / 0.10;
      scale = 0.8 * (1 - q);
      angle = 35 + 15 * q;
    }
    final s = size * g.$3;
    return Positioned(
      left: size * g.$1 - s / 2,
      top: size * g.$2 - s / 2,
      width: s,
      height: s,
      child: IgnorePointer(
        child: Transform.rotate(
          angle: angle * math.pi / 180,
          child: Transform.scale(scale: scale, child: CustomPaint(painter: _GleamPainter(halo))),
        ),
      ),
    );
  }

  /// Rombo de color que late sin girar (10 %–40 % de su ciclo).
  Widget _gem(double size, double x, double y, double k, Color color, double p) {
    double scale;
    if (p < 0.10) {
      scale = p / 0.10;
    } else if (p < 0.18) {
      scale = 1 - 0.3 * (p - 0.10) / 0.08;
    } else if (p < 0.26) {
      scale = 0.7 + 0.35 * (p - 0.18) / 0.08;
    } else if (p < 0.40) {
      scale = 1.05 * (1 - (p - 0.26) / 0.14);
    } else {
      return const SizedBox.shrink();
    }
    final s = size * k;
    return Positioned(
      left: size * x - s / 2,
      top: size * y - s / 2,
      width: s,
      height: s,
      child: IgnorePointer(child: Transform.scale(scale: scale, child: CustomPaint(painter: _GemPainter(color)))),
    );
  }

  /// Copo de nieve que cae un poquito y se apaga.
  Widget _flake(double size, double x, double y, int i, double secs) {
    const durs = [3.0, 4.0, 3.0, 6.0];
    final dur = durs[i % 4];
    final p = ((secs - (i * 0.37) % 4) % dur) / dur;
    final fall = size * (0.09 + (i % 4) * 0.02);
    final d = math.max(1.5, size * const [0.009, 0.013, 0.016][i % 3]);
    final o = p < 0.1 ? p / 0.1 : (p < 0.8 ? 1 - 0.15 * (p - 0.1) / 0.7 : 0.85 * (1 - (p - 0.8) / 0.2));
    final dx = p < 0.5 ? 3 * p / 0.5 : 3 - 5 * (p - 0.5) / 0.5;
    return Positioned(
      left: size * x + dx - d / 2,
      top: size * y + fall * p,
      width: d,
      height: d,
      child: IgnorePointer(
        child: Opacity(
          opacity: o.clamp(0.0, 1.0),
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: Colors.white,
              shape: BoxShape.circle,
              boxShadow: [BoxShadow(color: Colors.white.withValues(alpha: 0.8), blurRadius: 2), BoxShadow(color: const Color(0xFF05B8DB).withValues(alpha: 0.35), blurRadius: 3)],
            ),
          ),
        ),
      ),
    );
  }
}

/// Franja de brillo diagonal recortada con la silueta del marco (sumando luz).
class _ShinePainter extends CustomPainter {
  _ShinePainter(this.image, this.center, this.tint);
  final ui.Image image;
  final Color tint;
  final double center; // posición de la franja, 0 = izquierda, 1 = derecha

  @override
  void paint(Canvas canvas, Size s) {
    final rect = Offset.zero & s;
    canvas.saveLayer(rect, Paint()..blendMode = BlendMode.plus);
    // Primero la silueta del marco y después la luz SOLO donde hay silueta
    // (srcIn). Al revés (luz en todo el cuadrado y recortarla) quedaba un resto
    // de luz en los bordes: se iluminaba el cuadrado que rodea al marco.
    canvas.drawImageRect(
      image,
      Rect.fromLTWH(0, 0, image.width.toDouble(), image.height.toDouble()),
      rect,
      Paint()..filterQuality = FilterQuality.medium,
    );
    canvas.drawRect(
      rect.inflate(2),
      Paint()
        ..blendMode = BlendMode.srcIn
        ..shader = LinearGradient(
          begin: const Alignment(-1, -1),
          end: const Alignment(1, 1),
          colors: [tint.withValues(alpha: 0), tint.withValues(alpha: 0.4), const Color(0xD9FFFFFF), tint.withValues(alpha: 0.4), tint.withValues(alpha: 0)],
          stops: [
            (center - 0.16).clamp(0.0, 1.0),
            (center - 0.05).clamp(0.0, 1.0),
            center.clamp(0.0, 1.0),
            (center + 0.05).clamp(0.0, 1.0),
            (center + 0.16).clamp(0.0, 1.0),
          ],
        ).createShader(rect),
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(_ShinePainter old) => old.center != center || old.image != image || old.tint != tint;
}

class _SparkPainter extends CustomPainter {
  _SparkPainter(this.halo);
  final Color halo;
  @override
  void paint(Canvas canvas, Size s) {
    final w = s.width, h = s.height;
    // Halo celeste y blanco detrás de la estrella.
    canvas.drawCircle(
      Offset(w / 2, h / 2),
      w * 0.5,
      Paint()
        ..shader = RadialGradient(colors: [const Color(0x99FFFFFF), halo.withValues(alpha: 0.2), halo.withValues(alpha: 0)], stops: const [0, 0.2, 0.6])
            .createShader(Rect.fromLTWH(0, 0, w, h)),
    );
    final path = Path()
      ..moveTo(w * 0.5, 0)
      ..lineTo(w * 0.545, h * 0.455)
      ..lineTo(w, h * 0.5)
      ..lineTo(w * 0.545, h * 0.545)
      ..lineTo(w * 0.5, h)
      ..lineTo(w * 0.455, h * 0.545)
      ..lineTo(0, h * 0.5)
      ..lineTo(w * 0.455, h * 0.455)
      ..close();
    canvas.drawPath(path, Paint()..color = Colors.white);
    canvas.drawCircle(Offset(w / 2, h / 2), w * 0.065, Paint()..color = Colors.white);
  }

  @override
  bool shouldRepaint(_SparkPainter old) => old.halo != halo;
}

/// Destello grande de la web: estrella de 4 rayos largos, otra girada 45°
/// más chica y un centro, con halo de color.
class _GleamPainter extends CustomPainter {
  _GleamPainter(this.halo);
  final Color halo;
  @override
  void paint(Canvas canvas, Size s) {
    final k = s.width / 40;
    canvas.scale(k);
    canvas.drawCircle(
      const Offset(20, 20),
      16,
      Paint()
        ..shader = RadialGradient(colors: [Colors.white.withValues(alpha: 0.7), halo.withValues(alpha: 0.35), halo.withValues(alpha: 0)], stops: const [0, 0.25, 1])
            .createShader(const Rect.fromLTWH(4, 4, 32, 32)),
    );
    final big = Path()
      ..moveTo(20, 0)
      ..lineTo(21, 19)
      ..lineTo(40, 20)
      ..lineTo(21, 21)
      ..lineTo(20, 40)
      ..lineTo(19, 21)
      ..lineTo(0, 20)
      ..lineTo(19, 19)
      ..close();
    canvas.drawPath(big, Paint()..color = Colors.white);
    canvas.save();
    canvas.translate(20, 20);
    canvas.rotate(math.pi / 4);
    canvas.translate(-20, -20);
    final small = Path()
      ..moveTo(20, 8)
      ..lineTo(20.6, 19.4)
      ..lineTo(32, 20)
      ..lineTo(20.6, 20.6)
      ..lineTo(20, 32)
      ..lineTo(19.4, 20.6)
      ..lineTo(8, 20)
      ..lineTo(19.4, 19.4)
      ..close();
    canvas.drawPath(small, Paint()..color = Colors.white.withValues(alpha: 0.7));
    canvas.restore();
    canvas.drawCircle(const Offset(20, 20), 2.2, Paint()..color = Colors.white);
  }

  @override
  bool shouldRepaint(_GleamPainter old) => old.halo != halo;
}

/// Rombo facetado de color con centro blanco y halo del mismo color.
class _GemPainter extends CustomPainter {
  _GemPainter(this.color);
  final Color color;
  @override
  void paint(Canvas canvas, Size s) {
    final k = s.width / 20;
    canvas.scale(k);
    canvas.drawCircle(
      const Offset(10, 10),
      10,
      Paint()..shader = RadialGradient(colors: [color.withValues(alpha: 0.55), color.withValues(alpha: 0)]).createShader(const Rect.fromLTWH(0, 0, 20, 20)),
    );
    canvas.drawPath(Path()..moveTo(10, 1)..lineTo(17, 10)..lineTo(10, 19)..lineTo(3, 10)..close(), Paint()..color = color);
    canvas.drawPath(Path()..moveTo(10, 1)..lineTo(12.5, 10)..lineTo(10, 19)..lineTo(7.5, 10)..close(), Paint()..color = Colors.white.withValues(alpha: 0.75));
  }

  @override
  bool shouldRepaint(_GemPainter old) => old.color != color;
}

/// Nieve de Cordillera repartida por el aro (igual que ringSnow de la web):
/// 40 puntos, sin los que caen sobre el cóndor.
final List<(double, double)> _snowPoints = () {
  final out = <(double, double)>[];
  const count = 40;
  for (var i = 0; i < count; i++) {
    final t = i / (count - 1);
    final eased = 0.5 + (t - 0.5).sign * math.pow((t - 0.5).abs() * 2, 1.4) / 2;
    final ang = (150 + eased * 240) * math.pi / 180;
    final r = 39 + ((i * 7) % 5) - 2;
    final x = 50 + r * math.cos(ang);
    final y = 50 + r * math.sin(ang);
    if (x > 24 && x < 76 && y < 28) continue;
    out.add((x / 100, y / 100));
  }
  return out;
}();
