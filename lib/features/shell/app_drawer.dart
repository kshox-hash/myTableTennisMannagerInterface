import "package:flutter/material.dart";
import "package:myttmi/core/constants/app_colors.dart";
import "package:myttmi/core/constants/app_typography.dart";
import "package:myttmi/core/ui/user_avatar.dart";
import "package:myttmi/features/profile/models/profile_model.dart";
import "package:myttmi/features/shell/app_shell.dart";

/// Opción del menú lateral.
class DrawerItem {
  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final bool selected;
  DrawerItem(this.icon, this.label, this.onTap, {this.selected = false});
}

/// Menú lateral (☰) igual al de la web del jugador en el celular: logo y
/// cerrar arriba, la tarjeta de tu cuenta, las secciones (la actual en
/// píldora con el degradado), los accesos extra bajo una línea y "Cerrar
/// sesión" en rojo abajo.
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
    Widget tile(DrawerItem it, {Color? color}) => Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 2),
          child: Material(
            color: Colors.transparent,
            borderRadius: BorderRadius.circular(99),
            child: InkWell(
              onTap: () {
                Navigator.pop(context);
                it.onTap();
              },
              borderRadius: BorderRadius.circular(99),
              child: Ink(
                decoration: BoxDecoration(
                  color: it.selected ? AppColors.scorifySurface3 : null,
                  borderRadius: BorderRadius.circular(99),
                ),
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
                child: Row(
                  children: [
                    Icon(it.icon, size: 21, color: color ?? (it.selected ? AppColors.scorifyMint : AppColors.scorifyTextMuted)),
                    const SizedBox(width: 14),
                    Text(
                      it.label,
                      style: TextStyle(
                        fontFamily: AppTypography.body,
                        fontSize: 15,
                        fontWeight: it.selected ? FontWeight.w700 : FontWeight.w500,
                        color: color ?? (it.selected ? AppColors.scorifyInk : AppColors.scorifyText),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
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
              padding: const EdgeInsets.fromLTRB(16, 10, 12, 10),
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
            // Tu cuenta (como la web): foto, nombre y "Jugador · correo".
            ValueListenableBuilder<UserProfile?>(
              valueListenable: CurrentUser.me,
              builder: (context, me, _) => Padding(
                padding: const EdgeInsets.fromLTRB(14, 2, 14, 10),
                child: Material(
                  color: AppColors.scorifyCardFill,
                  borderRadius: BorderRadius.circular(12),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(12),
                    onTap: onAccount == null
                        ? null
                        : () {
                            Navigator.pop(context);
                            onAccount!();
                          },
                    child: Padding(
                      padding: const EdgeInsets.all(12),
                      child: Row(children: [
                        UserAvatar(userId: me?.idUser, url: me?.avatarUrl, size: 36),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            Text(me?.displayName ?? "Mi cuenta",
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(fontFamily: AppTypography.body, fontSize: 14.5, fontWeight: FontWeight.w800, color: AppColors.scorifyText)),
                            const SizedBox(height: 2),
                            Text("Jugador${me == null ? "" : " · ${me.email}"}",
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(fontFamily: AppTypography.body, fontSize: 12, color: AppColors.scorifyTextMuted)),
                          ]),
                        ),
                        Icon(Icons.chevron_right_rounded, size: 20, color: AppColors.scorifyTextMuted),
                      ]),
                    ),
                  ),
                ),
              ),
            ),
            for (final it in main) tile(it),
            if (more.isNotEmpty) ...[
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                child: Divider(height: 1, color: AppColors.scorifyHairline),
              ),
              for (final it in more) tile(it),
            ],
            const Spacer(),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Divider(height: 1, color: AppColors.scorifyHairline),
            ),
            const SizedBox(height: 8),
            for (final it in bottom) tile(it),
            tile(DrawerItem(Icons.logout_rounded, "Cerrar sesión", onLogout), color: AppColors.scorifyNegative),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
  }
}
