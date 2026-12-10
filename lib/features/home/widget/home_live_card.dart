import "package:flutter/material.dart";
import "package:myttmi/core/ui/edge_to_edge.dart";
import "package:myttmi/routes/app_routes.dart";
import "package:myttmi/core/ui/premium_motion.dart";
import "package:myttmi/core/constants/app_colors.dart";
import "package:myttmi/core/constants/app_typography.dart";
import "package:myttmi/core/ui/panel_style.dart";
import "package:myttmi/features/home/presentation/live_players_screen.dart";
import "package:myttmi/features/player/models/live_summary_model.dart";
import "package:myttmi/routes/cyber_page_route.dart";

/// "En vivo" del Inicio: en el campeonato que estás jugando (tu categoría),
/// quiénes siguen (clasificados a la llave, o en carrera si ya se juega la
/// llave) y quiénes quedaron eliminados. Aquí van unos pocos nombres, cada
/// uno en su cajita; "Ver todos los jugadores" abre la lista completa. Se
/// actualiza con cada resultado (ver HomeScreen). Si juegas varias
/// categorías, las flechas del título cambian entre ellas.
class HomeLiveCard extends StatefulWidget {
  final List<LiveSummary> summaries;
  const HomeLiveCard({super.key, required this.summaries});

  @override
  State<HomeLiveCard> createState() => _HomeLiveCardState();
}

class _HomeLiveCardState extends State<HomeLiveCard> {
  int _i = 0;

  // Nombres por lista en el Inicio; el resto, en "Ver todos los jugadores".
  static const _preview = 4;

  @override
  Widget build(BuildContext context) {
    final all = widget.summaries;
    final s = all[_i.clamp(0, all.length - 1)];

    // Misma tarjeta plana que el resto del Inicio (el título de sección
    // "EN VIVO" lo pone el Inicio arriba).
    // Tocar la tarjeta abre la categoría (grupos, llave y quiénes siguen).
    // De borde a borde, sin tarjeta (como la web).
    return EdgeToEdge(
      child: Material(
      type: MaterialType.transparency,
      child: InkWell(
      onTap: () => Navigator.pushNamed(context, AppRoutes.myCategory, arguments: {
        "tournamentId": s.idTournament,
        "tournamentName": s.tournamentName,
        "categoryId": s.idCategory,
        "categoryLabel": s.categoryLabel,
      }),
      child: Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Encabezado con margen; las listas de nombres van de borde a borde.
          Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(
            children: [
              LiveDot(color: AppColors.scorifyNegative),
              const SizedBox(width: 4),
              Expanded(
                child: Text(s.tournamentName,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontFamily: "Montserrat", fontSize: 15, fontWeight: FontWeight.w800, color: AppColors.scorifyInk)),
              ),
              if (all.length > 1) ...[
                _Arrow(icon: Icons.chevron_left_rounded, onTap: _i == 0 ? null : () => setState(() => _i--)),
                Text("${_i + 1}/${all.length}", style: AppTypography.bodyMuted.copyWith(fontSize: 11)),
                _Arrow(icon: Icons.chevron_right_rounded, onTap: _i == all.length - 1 ? null : () => setState(() => _i++)),
              ],
            ],
          ),
          const SizedBox(height: 6),
          Row(
            children: [
              Expanded(child: Text(s.categoryLabel, style: AppTypography.bodyMuted.copyWith(fontSize: 12, fontWeight: FontWeight.w600))),
              if (s.currentRound != null) PanelChip(label: s.currentRound!, color: AppColors.scorifyLive, fontSize: 11),
            ],
          ),
          ]),
          ),
          const SizedBox(height: 12),
          if (s.classified.isEmpty && s.eliminated.isEmpty && s.movedToSilver.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Text("Todavía no termina ningún grupo.", style: AppTypography.bodyMuted.copyWith(fontSize: 12)),
            )
          else ...[
            _Names(title: s.aliveTitle, color: AppColors.scorifyButterfly, people: s.classified, max: _preview),
            if (s.movedToSilver.isNotEmpty) ...[
              const SizedBox(height: 14),
              _Names(title: "Pasaron a Plata", color: AppColors.scorifyMint, people: s.movedToSilver, max: _preview),
            ],
            const SizedBox(height: 14),
            _Names(title: "Eliminados", color: AppColors.scorifyNegative, people: s.eliminated, max: _preview, faint: true),
            const SizedBox(height: 6),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8),
              child: Align(
              alignment: Alignment.centerRight,
              child: TextButton(
                onPressed: () => Navigator.push(context, CyberPageRoute(waitForData: false, builder: (_) => LivePlayersScreen(summary: s))),
                child: Text(
                  "Ver todos los jugadores ›",
                  style: TextStyle(fontFamily: AppTypography.body, fontSize: 13, fontWeight: FontWeight.w600, color: AppColors.scorifyMint),
                ),
              ),
            ),
            ),
          ],
        ],
      ),
      ),
      ),
      ),
    );
  }
}

class _Arrow extends StatelessWidget {
  final IconData icon;
  final VoidCallback? onTap;
  const _Arrow({required this.icon, this.onTap});

  @override
  Widget build(BuildContext context) => InkWell(
        onTap: onTap,
        customBorder: const CircleBorder(),
        child: Padding(
          padding: const EdgeInsets.all(4),
          child: Icon(icon, size: 20, color: onTap == null ? AppColors.scorifyTextFaint : AppColors.scorifyText),
        ),
      );
}

/// "SIGUEN EN CARRERA · 8" y debajo los primeros nombres, cada uno en su
/// cajita con aire entre ellas ("Tú" siempre primero y en celeste); si hay
/// más, "+5".
class _Names extends StatelessWidget {
  final String title;
  final Color color;
  final List<LivePerson> people;
  final int max;
  final bool faint;
  const _Names({required this.title, required this.color, required this.people, required this.max, this.faint = false});

  @override
  Widget build(BuildContext context) {
    final sorted = [...people.where((p) => p.isMe), ...people.where((p) => !p.isMe)];
    final shown = sorted.take(max).toList();
    final rest = sorted.length - shown.length;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Text(
          "$title · ${people.length}",
          style: TextStyle(fontFamily: AppTypography.body, fontSize: 11, fontWeight: FontWeight.w700, letterSpacing: 0.3, color: color),
        ),
        ),
        const SizedBox(height: 8),
        if (people.isEmpty)
          Padding(padding: const EdgeInsets.symmetric(horizontal: 16), child: Text("—", style: AppTypography.bodyMuted.copyWith(fontSize: 13)))
        else
          // Un nombre por fila con su inicial (como la web); "Tú" resaltado.
          Container(
            decoration: BoxDecoration(border: Border.symmetric(horizontal: BorderSide(color: AppColors.scorifyHairline))),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              for (final (i, p) in shown.indexed)
                Container(
                  decoration: BoxDecoration(
                    color: p.isMe ? AppColors.scorifyMint.withValues(alpha: 0.08) : null,
                    border: i > 0 ? Border(top: BorderSide(color: AppColors.scorifyHairline)) : null,
                  ),
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                  child: Row(children: [
                    Container(
                      width: 28,
                      height: 28,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: p.isMe ? AppColors.scorifyMint.withValues(alpha: 0.18) : AppColors.scorifySurface2,
                      ),
                      child: Text(p.short.trim().isEmpty ? "?" : p.short.trim()[0].toUpperCase(),
                          style: TextStyle(fontFamily: AppTypography.body, fontSize: 12, fontWeight: FontWeight.w700, color: p.isMe ? AppColors.scorifyMint : AppColors.scorifyTextMuted)),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        p.isMe ? "Tú" : p.short,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontFamily: AppTypography.body,
                          fontSize: 14,
                          fontWeight: p.isMe ? FontWeight.w800 : FontWeight.w500,
                          color: faint ? AppColors.scorifyTextMuted : AppColors.scorifyText,
                        ),
                      ),
                    ),
                  ]),
                ),
              if (rest > 0)
                Container(
                  decoration: BoxDecoration(border: Border(top: BorderSide(color: AppColors.scorifyHairline))),
                  padding: const EdgeInsets.fromLTRB(56, 8, 16, 8),
                  child: Text("+$rest más", style: AppTypography.bodyMuted.copyWith(fontSize: 13, fontWeight: FontWeight.w600)),
                ),
            ]),
          ),
      ],
    );
  }
}
