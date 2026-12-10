import "package:myttmi/features/player/presentation/celebration_dialog.dart";
import "package:myttmi/core/ui/panel_style.dart";
import "package:myttmi/core/ui/section_card.dart";
import "package:myttmi/core/ui/share_card.dart";
import "package:flutter/material.dart";
import "package:myttmi/core/constants/app_colors.dart";
import "package:myttmi/core/constants/app_typography.dart";
import "package:myttmi/features/player/models/achievement_model.dart";

String _placeLabel(int position) => switch (position) {
      1 => "Campeón",
      2 => "Subcampeón",
      _ => "3er lugar",
    };

const _months = ["ene", "feb", "mar", "abr", "may", "jun", "jul", "ago", "sep", "oct", "nov", "dic"];

String? _shortDate(String? iso) {
  final d = DateTime.tryParse(iso ?? "");
  if (d == null) return null;
  return "${d.day} ${_months[d.month - 1]} ${d.year}";
}

/// Moneda de MyTTM (las mismas de la web, del ranking y de la celebración):
/// oro, plata, bronce y, del 4° hacia abajo, la de participación.
class Medal extends StatelessWidget {
  final int position;
  final double size;
  /// Apagada (medallero en 0): se pinta translúcida en la propia imagen, sin
  /// un widget Opacity (que obliga a una capa extra y trababa el scroll).
  final bool dim;
  const Medal({super.key, required this.position, this.size = 40, this.dim = false});

  @override
  Widget build(BuildContext context) {
    final file = switch (position) {
      1 => "gold",
      2 => "silver",
      3 => "bronze",
      _ => "participation",
    };
    return Image.asset(
      "assets/images/medal_$file.webp",
      width: size,
      height: size,
      cacheWidth: (size * 3).round(),
      filterQuality: FilterQuality.medium,
      opacity: dim ? const AlwaysStoppedAnimation(0.35) : null,
      gaplessPlayback: true,
    );
  }
}

/// Copa del campeonato según su nivel (las mismas de las llaves de la web):
/// nacional, regional o local.
class LevelTrophy extends StatelessWidget {
  final String level;
  final double size;
  const LevelTrophy({super.key, required this.level, this.size = 40});

  @override
  Widget build(BuildContext context) {
    final file = switch (level) {
      "nacional" => "nacional",
      "regional" => "regional",
      _ => "local",
    };
    return SizedBox(
      width: size,
      height: size,
      child: Image.asset(
        "assets/images/trophy_$file.webp",
        fit: BoxFit.contain,
        cacheHeight: (size * 3).round(),
        filterQuality: FilterQuality.medium,
        gaplessPlayback: true,
      ),
    );
  }
}

/// Fila de un podio: medalla (o la copa del torneo si salió campeón) +
/// "Campeón · categoría" + torneo y fecha.
class AchievementRow extends StatelessWidget {
  final PlayerAchievement achievement;
  /// Tu nombre: si viene, aparece el botón para compartir el podio.
  final String? shareAs;
  const AchievementRow({super.key, required this.achievement, this.shareAs});

  @override
  Widget build(BuildContext context) {
    final a = achievement;
    final date = _shortDate(a.eventDate);
    // Tocar un podio vuelve a abrir el resumen de ese campeonato.
    return InkWell(
      onTap: () => Celebrations.showForCategory(context, a.idCategory),
      borderRadius: BorderRadius.circular(Panel.radius),
      child: Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        children: [
          a.position == 1 ? LevelTrophy(level: a.rankingLevel, size: 36) : Medal(position: a.position, size: 36),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  "${_placeLabel(a.position)} · ${a.categoryLabel}",
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontFamily: AppTypography.body, fontSize: 14, fontWeight: FontWeight.w600, color: AppColors.scorifyText),
                ),
                const SizedBox(height: 2),
                Text(
                  [a.tournamentName, if (date != null) date].join(" · "),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontFamily: AppTypography.body, fontSize: 12, fontWeight: FontWeight.w400, color: AppColors.scorifyTextMuted),
                ),
              ],
            ),
          ),
          if (shareAs != null)
            IconButton(
              tooltip: "Compartir",
              icon: Icon(Icons.ios_share_rounded, size: 20, color: AppColors.scorifyMint),
              onPressed: () => ShareImage.share(
                context,
                ShareCard(
                  kicker: a.position == 1 ? "¡Campeón!" : a.position == 2 ? "¡SUBCAMPEÓN!" : "¡3ER LUGAR!",
                  accent: a.position == 1 ? const Color(0xFFE0A526) : a.position == 2 ? const Color(0xFFC0C7CF) : const Color(0xFFC07A4A),
                  icon: Icons.emoji_events_rounded,
                  headline: a.categoryLabel,
                  tournament: a.tournamentName,
                  date: date,
                  playerName: shareAs!,
                ),
                text: "${_placeLabel(a.position)} en ${a.tournamentName} · MyTTM",
              ),
            ),
        ],
      ),
    ),
    );
  }
}

/// "Logros": medallero del jugador (cuántos oros, platas y bronces) y la
/// lista de sus podios en categorías finalizadas. En el perfil propio se
/// muestra aunque esté vacío (showEmpty); en el de otro jugador se oculta.
class AchievementsCard extends StatefulWidget {
  final List<PlayerAchievement> achievements;
  final bool showEmpty;
  /// Tu nombre (perfil propio): habilita compartir cada podio.
  final String? shareAs;
  /// Estilo lista (de borde a borde, sin tarjeta).
  final bool flat;
  const AchievementsCard({super.key, required this.achievements, this.showEmpty = false, this.shareAs, this.flat = false});

  @override
  State<AchievementsCard> createState() => _AchievementsCardState();
}

class _AchievementsCardState extends State<AchievementsCard> {
  static const _preview = 5;
  bool _all = false;

  @override
  Widget build(BuildContext context) {
    final list = widget.achievements.toList()
      ..sort((a, b) => (b.eventDate ?? "").compareTo(a.eventDate ?? ""));
    if (list.isEmpty && !widget.showEmpty) return const SizedBox.shrink();

    final golds = list.where((a) => a.position == 1).length;
    final silvers = list.where((a) => a.position == 2).length;
    final bronzes = list.where((a) => a.position >= 3).length;
    final shown = _all ? list : list.take(_preview).toList();

    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: SectionCard(
        flat: widget.flat,
        title: "Logros",
        icon: Icons.emoji_events_rounded,
        trailing: list.isEmpty
            ? null
            : Padding(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                child: Text("${list.length} ${list.length == 1 ? "podio" : "podios"}",
                    style: TextStyle(fontFamily: AppTypography.body, fontSize: 12, fontWeight: FontWeight.w400, color: AppColors.scorifyTextMuted)),
              ),
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 6),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (list.isEmpty)
              // Vacío con las tres medallas apagadas (antes solo texto).
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Row(
                  children: [
                    Row(
                      children: [for (final pos in [2, 1, 3]) Padding(padding: const EdgeInsets.only(right: 2), child: Medal(position: pos, size: pos == 1 ? 32 : 26, dim: true))],
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        "Todavía no tienes podios. Cuando quedes entre los 3 primeros de una categoría, tu medalla aparece aquí.",
                        style: TextStyle(fontFamily: AppTypography.body, fontSize: 13, height: 1.4, fontWeight: FontWeight.w400, color: AppColors.scorifyTextMuted),
                      ),
                    ),
                  ],
                ),
              )
            else ...[
              // Medallero: cuántos títulos de cada tipo.
              Row(
                children: [
                  Expanded(child: _Count(position: 1, count: golds, label: "Campeón")),
                  const SizedBox(width: 8),
                  Expanded(child: _Count(position: 2, count: silvers, label: "Subcampeón")),
                  const SizedBox(width: 8),
                  Expanded(child: _Count(position: 3, count: bronzes, label: "3er lugar")),
                ],
              ),
              const SizedBox(height: 10),
              for (var i = 0; i < shown.length; i++) ...[
                if (i > 0) Divider(height: 1, thickness: 1, color: AppColors.scorifySelected),
                AchievementRow(achievement: shown[i], shareAs: widget.shareAs),
              ],
              if (list.length > _preview)
                Center(
                  child: TextButton(
                    onPressed: () => setState(() => _all = !_all),
                    child: Text(_all ? "Ver menos" : "Ver todos (${list.length})",
                        style: TextStyle(fontFamily: AppTypography.body, fontWeight: FontWeight.w600, color: AppColors.scorifyMint)),
                  ),
                ),
            ],
          ],
        ),
      ),
    );
  }
}

class _Count extends StatelessWidget {
  final int position;
  final int count;
  final String label;
  const _Count({required this.position, required this.count, required this.label});

  @override
  Widget build(BuildContext context) {
    // Compacto: medalla, número y nombre en una fila baja (antes un bloque
    // alto por medalla, se veía demasiado grande).
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 8),
      decoration: panelBox(),
      child: Row(
        children: [
          Medal(position: position, size: 24, dim: count == 0),
          const SizedBox(width: 7),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text("$count",
                  style: TextStyle(fontFamily: AppTypography.display, fontSize: 16, height: 1.1, fontWeight: FontWeight.w800, color: AppColors.scorifyText)),
              Text(label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontFamily: AppTypography.body, fontSize: 11, fontWeight: FontWeight.w600, color: AppColors.scorifyTextMuted)),
            ]),
          ),
        ],
      ),
    );
  }
}
