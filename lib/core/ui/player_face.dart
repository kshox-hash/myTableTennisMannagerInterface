import "package:flutter/material.dart";
import "package:myttmi/core/constants/app_colors.dart";
import "package:myttmi/core/constants/app_typography.dart";
import "package:myttmi/core/ui/avatar_cache.dart";
import "package:myttmi/core/ui/avatar_frames.dart";
import "package:myttmi/core/ui/user_avatar.dart";
import "package:myttmi/core/ui/verified_badge.dart";

/// Cara grande de un jugador (cartel del Inicio, Ver rival, Ver detalle y Mi
/// perfil): mismas medidas que la web. Con marco, el marco mide [height]; sin
/// marco, la foto es del tamaño que tendría dentro de uno y ocupa el mismo
/// alto, para que los nombres de los dos jugadores queden parejos.
class PlayerFace extends StatelessWidget {
  final String? userId;
  final String? url;
  final String? frameId;
  final String name;
  const PlayerFace({super.key, required this.userId, this.url, this.frameId, required this.name});

  static const double height = 124;
  static const double photo = 89;

  Widget _avatar(double size) {
    if ((url ?? "").trim().isNotEmpty || AvatarCache.urlFor(userId) != null) {
      return UserAvatar(userId: userId, url: url, size: size);
    }
    // Sin foto: círculo celeste suave con la inicial.
    final initial = name.trim().isEmpty ? "?" : name.trim().characters.first.toUpperCase();
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(shape: BoxShape.circle, color: Color.alphaBlend(AppColors.scorifyMint.withValues(alpha: 0.18), AppColors.scorifyBg)),
      child: Text(initial, style: TextStyle(fontFamily: AppTypography.body, fontSize: size * 0.41, fontWeight: FontWeight.w700, color: AppColors.scorifyMint)),
    );
  }

  @override
  Widget build(BuildContext context) {
    final frame = avatarFrameOf(frameId);
    return SizedBox(
      height: height,
      child: Center(
        widthFactor: 1,
        child: frame == null ? _avatar(photo) : FramedAvatar(frame: frame, size: height, avatar: _avatar),
      ),
    );
  }
}

/// Texto secundario sobre las luces: más claro que el gris de las listas.
Color get textOnLights => AppColors.scorifyText.withValues(alpha: 0.82);

/// Club bajo el nombre, con su escudo y el sello si está verificado.
class PlayerClubLine extends StatelessWidget {
  final String? club;
  final bool verified;
  const PlayerClubLine({super.key, required this.club, this.verified = false});

  @override
  Widget build(BuildContext context) {
    final name = (club ?? "").trim();
    return Row(
      mainAxisSize: MainAxisSize.min,
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Icon(Icons.shield_outlined, size: 14, color: textOnLights),
        const SizedBox(width: 6),
        Flexible(
          child: Text(
            name.isEmpty ? "Sin club" : name,
            textAlign: TextAlign.center,
            style: TextStyle(fontFamily: AppTypography.body, fontSize: 13, color: textOnLights),
          ),
        ),
        if (name.isNotEmpty && verified) ...[const SizedBox(width: 6), const VerifiedBadge(size: 15, label: "Club verificado")],
      ],
    );
  }
}

/// Número con el degradado de la marca, grande e inclinado (mesa, cifras, VS).
class BrandNumber extends StatelessWidget {
  final String text;
  final double size;
  final double spacing;
  const BrandNumber(this.text, {super.key, required this.size, this.spacing = 0});

  @override
  Widget build(BuildContext context) => ShaderMask(
        blendMode: BlendMode.srcIn,
        shaderCallback: (r) => AppColors.primaryButton.createShader(r),
        child: Padding(
          // Aire a la derecha: la letra inclinada se sale de su caja.
          padding: EdgeInsets.only(right: size * 0.13),
          child: Text(
            text,
            style: TextStyle(
              fontFamily: AppTypography.body,
              fontSize: size,
              height: 1,
              letterSpacing: spacing,
              fontStyle: FontStyle.italic,
              fontWeight: FontWeight.w800,
              color: Colors.white,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ),
      );
}
