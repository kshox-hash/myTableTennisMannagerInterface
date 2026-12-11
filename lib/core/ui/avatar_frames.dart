import 'dart:math' as math;
import 'dart:ui' as ui show Image;
import 'dart:ui' show ImageFilter;

import 'package:flutter/material.dart';

// Marcos de avatar de regalo. Igual que en la web: se muestran en el cartel
// del próximo partido y en el perfil; en listas el avatar sigue plano. Quién
// tiene cada marco lo decide el servidor (users.avatar_frames_owned) y el
// jugador elige cuál lleva puesto (users.avatar_frame) en "Mis marcos".

/// Un marco: su PNG (y, si viene en dos partes, la capa que va DELANTE de la
/// foto, ej. el cóndor), el hueco donde va la foto (fracciones del ancho), un
/// zoom si el PNG trae mucho margen vacío, cuánto agrandar y subir la cara
/// dentro del hueco si algo del marco tapa la parte de abajo, el color del
/// resplandor y sus destellos (x, y, retraso s, tamaño relativo, duración s).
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
    required this.glow,
    required this.sparks,
  });
  final String name;
  final String asset;
  final String? front;
  final double holeW, holeH, holeY, zoom, faceScale, faceDy;
  final Color glow;
  final List<(double, double, double, double, double)> sparks;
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
  glow: Color(0xFF05B8DB),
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
  glow: Color(0xFFF2C14E),
  sparks: [
    (0.50, 0.08, 0.2, 0.12, 3), // estrella del escudo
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
  glow: Color(0xFF2FD3F0),
  sparks: [
    (0.50, 0.852, 0.2, 0.12, 3), // gema de abajo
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

/// El marco con ese id, o null si no hay marco o la app no lo conoce.
AvatarFrame? avatarFrameOf(String? frameId) => frameId == null ? null : _frames[frameId];

// 12 s: múltiplo de todas las duraciones (1,5 · 2 · 3 · 4 s), así ningún
// destello salta al reiniciar. Resplandor y brillo repiten cada 3 s.
const _loop = Duration(seconds: 12);

/// Avatar dentro del marco, animado como carta de juego (loop de 3 s):
/// resplandor celeste suave que respira, brillo metálico que cruza solo sobre
/// el marco y destellos sueltos. [size] es el ancho del marco; [avatar] arma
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
              // Resplandor suave: sube y baja una vez por loop (solo el aro).
              final glow = 0.2 + 0.3 * (0.5 - 0.5 * math.cos(t * 2 * math.pi));
              // Brillo: cruza entre el 15 % y el 45 % del loop.
              final sweep = ((t - 0.15) / 0.30).clamp(0.0, 1.0);
              final center = -0.3 + 1.6 * Curves.easeInOut.transform(sweep);
              final shine = t > 0.15 && t < 0.45;

              return Stack(
                clipBehavior: Clip.none,
                children: [
                  IgnorePointer(
                    child: Opacity(
                      opacity: glow,
                      child: ImageFiltered(
                        imageFilter: ImageFilter.compose(
                          outer: ImageFilter.blur(sigmaX: size * 0.02, sigmaY: size * 0.02),
                          inner: ColorFilter.mode(f.glow, BlendMode.srcIn),
                        ),
                        child: back,
                      ),
                    ),
                  ),
                  back,
                  if (shine && _imgs[0] != null) CustomPaint(size: Size(size, size), painter: _ShinePainter(_imgs[0]!, center)),
                  photo!,
                  if (front != null) IgnorePointer(child: front),
                  if (shine && front != null && _imgs[1] != null) CustomPaint(size: Size(size, size), painter: _ShinePainter(_imgs[1]!, center)),
                  for (final (x, y, delay, k, dur) in f.sparks) _spark(size, x, y, k, ((secs - delay) % dur) / dur),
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
  Widget _spark(double size, double x, double y, double k, double p) {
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
        child: Transform.scale(scale: scale, child: CustomPaint(painter: _SparkPainter())),
      ),
    );
  }
}

/// Franja de brillo diagonal recortada con la silueta del marco (sumando luz).
class _ShinePainter extends CustomPainter {
  _ShinePainter(this.image, this.center);
  final ui.Image image;
  final double center; // posición de la franja, 0 = izquierda, 1 = derecha

  @override
  void paint(Canvas canvas, Size s) {
    final rect = Offset.zero & s;
    canvas.saveLayer(rect, Paint()..blendMode = BlendMode.plus);
    canvas.drawRect(
      rect,
      Paint()
        ..shader = LinearGradient(
          begin: const Alignment(-1, -1),
          end: const Alignment(1, 1),
          colors: const [Color(0x00FFFFFF), Color(0x40BFF4FF), Color(0xB3FFFFFF), Color(0x40BFF4FF), Color(0x00FFFFFF)],
          stops: [
            (center - 0.16).clamp(0.0, 1.0),
            (center - 0.05).clamp(0.0, 1.0),
            center.clamp(0.0, 1.0),
            (center + 0.05).clamp(0.0, 1.0),
            (center + 0.16).clamp(0.0, 1.0),
          ],
        ).createShader(rect),
    );
    // Deja la franja solo donde el marco es opaco.
    canvas.drawImageRect(
      image,
      Rect.fromLTWH(0, 0, image.width.toDouble(), image.height.toDouble()),
      rect,
      Paint()
        ..blendMode = BlendMode.dstIn
        ..filterQuality = FilterQuality.medium,
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(_ShinePainter old) => old.center != center || old.image != image;
}

class _SparkPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size s) {
    final w = s.width, h = s.height;
    // Halo celeste y blanco detrás de la estrella.
    canvas.drawCircle(
      Offset(w / 2, h / 2),
      w * 0.5,
      Paint()
        ..shader = const RadialGradient(colors: [Color(0x99FFFFFF), Color(0x3305B8DB), Color(0x0005B8DB)], stops: [0, 0.2, 0.6])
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
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
