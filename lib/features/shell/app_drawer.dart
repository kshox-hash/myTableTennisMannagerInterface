import "package:flutter/material.dart";
import "package:myttmi/core/constants/app_colors.dart";
import "package:myttmi/core/constants/app_typography.dart";
import "package:myttmi/core/ui/user_avatar.dart";
import "package:myttmi/features/profile/models/profile_model.dart";
import "package:myttmi/features/shell/app_shell.dart";

/// Opción del menú lateral (solo texto, como la web).
class DrawerItem {
  final String label;
  final VoidCallback onTap;
  final bool selected;
  DrawerItem(this.label, this.onTap, {this.selected = false});
}

/// Menú lateral (☰) igual al de la web del jugador en el celular: logo y
/// cerrar arriba, tu cuenta en una tarjeta, las secciones y herramientas
/// como filas de solo texto (la actual de borde a borde, en celeste suave
/// con una rayita a la izquierda) y "Cerrar sesión" en rojo abajo.
class AppDrawer extends StatelessWidget {
  final List<DrawerItem> main;
  final List<DrawerItem> more;
  /// Abajo de todo, encima de "Cerrar sesión" (p. ej. Ajustes).
  final List<DrawerItem> bottom;
  final VoidCallback onLogout;
  /// Tocar la tarjeta de la cuenta (abre tu perfil).
  final VoidCallback? onAccount;
  const AppDrawer({
    super.key,
    required this.main,
    required this.more,
    this.bottom = const [],
    required this.onLogout,
    this.onAccount,
  });

  @override
  Widget build(BuildContext context) {
    void go(VoidCallback f) {
      Navigator.pop(context);
      f();
    }

    Widget tile(String text, VoidCallback onTap, {bool selected = false, Color? color}) => Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: () => go(onTap),
            child: Ink(
              decoration: BoxDecoration(
                color: selected ? AppColors.scorifyMint.withValues(alpha: 0.10) : null,
                border: Border(left: BorderSide(color: selected ? AppColors.scorifyMint : Colors.transparent, width: 4)),
              ),
              padding: const EdgeInsets.fromLTRB(24, 14, 20, 14),
              child: Text(
                text,
                style: TextStyle(
                  fontFamily: AppTypography.body,
                  fontSize: 15,
                  fontWeight: FontWeight.w600,
                  color: color ?? (selected ? AppColors.scorifyMint : AppColors.scorifyText),
                ),
              ),
            ),
          ),
        );
    // Título chico de cada grupo.
    Widget label(String t) => Padding(
          padding: const EdgeInsets.fromLTRB(28, 18, 16, 6),
          child: Text(t,
              style: TextStyle(fontFamily: AppTypography.body, fontSize: 11, fontWeight: FontWeight.w800, letterSpacing: 1.6, color: AppColors.scorifyTextMuted)),
        );
    return Drawer(
      backgroundColor: AppColors.scorifyNavbar,
      width: 320,
      shape: const RoundedRectangleBorder(),
      child: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 14, 14, 10),
              child: Row(children: [
                Image.asset("assets/images/logo-mark.png", height: 26, filterQuality: FilterQuality.medium),
                const SizedBox(width: 8),
                Text("MYTTM",
                    style: TextStyle(fontFamily: AppTypography.display, fontSize: 19, fontWeight: FontWeight.w800, color: AppColors.scorifyText)),
                const Spacer(),
                Material(
                  color: AppColors.scorifyInput,
                  shape: const CircleBorder(),
                  child: InkWell(
                    customBorder: const CircleBorder(),
                    onTap: () => Navigator.pop(context),
                    child: SizedBox(width: 36, height: 36, child: Icon(Icons.close_rounded, size: 20, color: AppColors.scorifyTextMuted)),
                  ),
                ),
              ]),
            ),
            // Tu cuenta arriba (lleva al perfil).
            ValueListenableBuilder<UserProfile?>(
              valueListenable: CurrentUser.me,
              builder: (context, me, _) => Padding(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 6),
                child: Material(
                  color: AppColors.scorifyCardFill,
                  borderRadius: BorderRadius.circular(14),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(14),
                    onTap: onAccount == null ? null : () => go(onAccount!),
                    child: Container(
                      padding: const EdgeInsets.fromLTRB(12, 11, 10, 11),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: AppColors.scorifyHairline),
                      ),
                      child: Row(children: [
                        UserAvatar(userId: me?.idUser, url: me?.avatarUrl, size: 40),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            Text(me?.displayName ?? "Mi cuenta",
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(fontFamily: AppTypography.body, fontSize: 14.5, fontWeight: FontWeight.w800, color: AppColors.scorifyText)),
                            const SizedBox(height: 2),
                            Text("Jugador · Ver perfil",
                                style: TextStyle(fontFamily: AppTypography.body, fontSize: 12.5, color: AppColors.scorifyTextMuted)),
                          ]),
                        ),
                        Icon(Icons.chevron_right_rounded, size: 20, color: AppColors.scorifyTextMuted),
                      ]),
                    ),
                  ),
                ),
              ),
            ),
            label("SECCIONES"),
            for (final it in main) tile(it.label, it.onTap, selected: it.selected),
            if (more.isNotEmpty) ...[
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                child: Divider(height: 1, color: AppColors.scorifyHairline),
              ),
              label("HERRAMIENTAS"),
              for (final it in more) tile(it.label, it.onTap, selected: it.selected),
            ],
            const Spacer(),
            for (final it in bottom) tile(it.label, it.onTap, selected: it.selected),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Divider(height: 1, color: AppColors.scorifyHairline),
            ),
            tile("Cerrar sesión", onLogout, color: AppColors.scorifyNegative),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
  }
}
