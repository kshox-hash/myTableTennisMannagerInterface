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
    // Fila de lista de borde a borde (sin tarjeta). La sección actual va con
    // la fila entera en celeste suave y una rayita celeste a la izquierda.
    Widget tile(DrawerItem it, {Color? color}) => Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: () {
              Navigator.pop(context);
              it.onTap();
            },
            child: Ink(
              decoration: BoxDecoration(
                color: it.selected ? AppColors.scorifyMint.withValues(alpha: 0.10) : null,
                border: Border(left: BorderSide(color: it.selected ? AppColors.scorifyMint : Colors.transparent, width: 3)),
              ),
              padding: const EdgeInsets.fromLTRB(25, 15, 20, 15),
              child: Row(
                children: [
                  Icon(it.icon, size: 21, color: color ?? (it.selected ? AppColors.scorifyMint : AppColors.scorifyTextMuted)),
                  const SizedBox(width: 16),
                  Text(
                    it.label,
                    style: TextStyle(
                      fontFamily: AppTypography.body,
                      fontSize: 15,
                      fontWeight: it.selected ? FontWeight.w700 : FontWeight.w500,
                      color: color ?? (it.selected ? AppColors.scorifyMint : AppColors.scorifyText),
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
    // Título chico de cada grupo (en vez de una línea suelta).
    Widget label(String t) => Padding(
          padding: const EdgeInsets.fromLTRB(30, 18, 16, 6),
          child: Text(t,
              style: TextStyle(fontFamily: AppTypography.body, fontSize: 11, fontWeight: FontWeight.w700, letterSpacing: 1.2, color: AppColors.scorifyTextFaint)),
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
              padding: const EdgeInsets.fromLTRB(20, 14, 14, 6),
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
            label("SECCIONES"),
            for (final it in main) tile(it),
            if (more.isNotEmpty) ...[
              const SizedBox(height: 8),
              label("HERRAMIENTAS"),
              for (final it in more) tile(it),
            ],
            const Spacer(),
            for (final it in bottom) tile(it),
            const SizedBox(height: 6),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Divider(height: 1, color: AppColors.scorifyHairline),
            ),
            // Pie: tu cuenta (lleva al perfil) y, a la derecha, cerrar sesión.
            ValueListenableBuilder<UserProfile?>(
              valueListenable: CurrentUser.me,
              builder: (context, me, _) => Padding(
                padding: const EdgeInsets.fromLTRB(8, 8, 10, 8),
                child: Row(children: [
                  Expanded(
                    child: InkWell(
                      borderRadius: BorderRadius.circular(12),
                      onTap: onAccount == null
                          ? null
                          : () {
                              Navigator.pop(context);
                              onAccount!();
                            },
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
                        child: Row(children: [
                          UserAvatar(userId: me?.idUser, url: me?.avatarUrl, size: 38),
                          const SizedBox(width: 11),
                          Expanded(
                            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                              Text(me?.displayName ?? "Mi cuenta",
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(fontFamily: AppTypography.body, fontSize: 14, fontWeight: FontWeight.w700, color: AppColors.scorifyText)),
                              if (me != null) ...[
                                const SizedBox(height: 2),
                                Text(me.email,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(fontFamily: AppTypography.body, fontSize: 12, color: AppColors.scorifyTextMuted)),
                              ],
                            ]),
                          ),
                        ]),
                      ),
                    ),
                  ),
                  IconButton(
                    onPressed: () {
                      Navigator.pop(context);
                      onLogout();
                    },
                    tooltip: "Cerrar sesión",
                    icon: Icon(Icons.logout_rounded, size: 21, color: AppColors.scorifyNegative),
                  ),
                ]),
              ),
            ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
  }
}
