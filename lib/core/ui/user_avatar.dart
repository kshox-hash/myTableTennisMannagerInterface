import "package:myttmi/core/ui/avatar_cache.dart";
import "package:myttmi/core/helpers/image_url.dart";
import "package:cached_network_image/cached_network_image.dart";
import "package:flutter/material.dart";
import "package:myttmi/core/constants/app_colors.dart";
import "package:myttmi/core/ui/identicon.dart";

/// Avatar del jugador: su foto (subida en la web o la app) si tiene, y si no
/// —o si la foto no carga— el avatar generado a partir de su id.
class UserAvatar extends StatelessWidget {
  final String? userId;
  final String? url;
  final double size;
  /// Nombre (si se sabe): sin foto, se muestran sus iniciales.
  final String? name;
  const UserAvatar({super.key, required this.userId, this.url, this.size = 40, this.name});

  @override
  Widget build(BuildContext context) {
    // Si esta pantalla no trae la foto, se usa la que ya se vio en otra
    // (AvatarCache); si la trae, queda anotada para las demás.
    AvatarCache.remember(userId, url);
    AvatarCache.rememberName(userId, name);
    final fallback = userId == null || userId!.isEmpty
        ? Container(width: size, height: size, color: AppColors.scorifySurface2)
        : Identicon(seed: userId!, size: size);
    final u = safeImageUrl((url ?? "").trim().isNotEmpty ? url : AvatarCache.urlFor(userId));
    // Decodificada chica (no la foto completa: en listas largas era lo que
    // trababa el scroll) y en dos tamaños fijos, para que la misma foto se
    // decodifique UNA vez y la reutilicen todos los avatares de la app
    // (el caché de imágenes de Flutter la guarda por dirección + tamaño).
    final px = size * MediaQuery.devicePixelRatioOf(context) <= 128 ? 128 : 256;
    return ClipOval(
      child: u == null
          ? fallback
          // Guardada en el teléfono: al volver a abrir la app no se descarga
          // de nuevo (Image.network solo la recordaba mientras estaba abierta).
          : CachedNetworkImage(
              imageUrl: u,
              width: size,
              height: size,
              memCacheWidth: px,
              fit: BoxFit.cover,
              fadeInDuration: Duration.zero,
              fadeOutDuration: Duration.zero,
              placeholder: (_, __) => fallback,
              errorWidget: (_, __, ___) => fallback,
            ),
    );
  }
}
