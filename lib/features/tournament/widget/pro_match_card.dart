import "package:flutter/material.dart";
import "package:myttmi/core/clubs/club_crests.dart";
import "package:myttmi/core/constants/app_colors.dart";
import "package:myttmi/core/constants/app_typography.dart";
import "package:myttmi/core/favorites/favorite_button.dart";
import "package:myttmi/core/ui/effects.dart";

/// Escudo del club o, sin escudo, un círculo con la inicial (grupos y tarjetas
/// de partido, igual que la web).
class CrestOrInitial extends StatelessWidget {
  final String? idUser;
  final String name;
  final Color background;
  final double size;
  const CrestOrInitial({super.key, required this.idUser, required this.name, required this.background, this.size = 28});

  @override
  Widget build(BuildContext context) => ValueListenableBuilder(
        valueListenable: ClubCrests.map,
        builder: (context, m, _) {
          final hasCrest = (m[idUser]?.crest ?? "").isNotEmpty;
          return SizedBox(
            width: size,
            height: size,
            child: hasCrest
                // ClubCrest trae 5 px de aire a la derecha: aquí no van.
                ? OverflowBox(
                    maxWidth: size + 5,
                    alignment: Alignment.centerLeft,
                    child: ClubCrest(idUser: idUser!, size: size),
                  )
                : Container(
                    alignment: Alignment.center,
                    decoration: BoxDecoration(color: background, shape: BoxShape.circle),
                    child: Text(
                      idUser == null || name.trim().isEmpty ? "" : name.trim().substring(0, 1).toUpperCase(),
                      style: TextStyle(fontFamily: AppTypography.body, fontSize: 11, fontWeight: FontWeight.w700, color: AppColors.scorifyTextMuted),
                    ),
                  ),
          );
        },
      );
}

class ProPlayer {
  final String? id;
  final String name;
  final String? club;
  const ProPlayer({required this.id, required this.name, this.club});
}

/// Tarjeta de partido calcada de la web (ProMatchCard.tsx): arriba la fase y el
/// estado con ♥; abajo una fila por jugador con escudo, club, los puntos de
/// cada set y los sets en un cuadro. El ganador va en una franja más oscura.
class ProMatchCard extends StatelessWidget {
  final ProPlayer p1, p2;
  final String? winnerId;
  final int sets1, sets2;
  final List<(int, int)> setScores;
  final bool done;
  final bool live;
  final bool isFinal;
  final String headerLeft;
  final String? headerRight;
  final VoidCallback? onTap;
  /// ♥ para seguirlo: (tipo, id). null = sin corazón.
  final (String, String)? follow;
  const ProMatchCard({
    super.key,
    required this.p1,
    required this.p2,
    required this.winnerId,
    required this.sets1,
    required this.sets2,
    required this.setScores,
    required this.done,
    required this.live,
    this.isFinal = false,
    required this.headerLeft,
    this.headerRight,
    this.onTap,
    this.follow,
  });

  static bool _closed(int a, int b) => (a >= 11 || b >= 11) && (a - b).abs() >= 2;

  TextStyle _t(double s, FontWeight w, Color c) => TextStyle(fontFamily: AppTypography.body, fontSize: s, fontWeight: w, color: c);

  Widget _row(ProPlayer p, int? sets, List<(int, int)> points, bool won, bool lost) => Container(
        constraints: const BoxConstraints(minHeight: 54),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        color: won ? AppColors.scorifySurface3 : AppColors.scorifySurface2,
        child: Row(children: [
          CrestOrInitial(idUser: p.id, name: p.name, background: AppColors.scorifyCardFill),
          const SizedBox(width: 12),
          Expanded(
            child: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(p.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: _t(14, won ? FontWeight.w700 : (lost ? FontWeight.w500 : FontWeight.w600),
                      lost || p.id == null ? AppColors.scorifyTextMuted : AppColors.scorifyText)),
              if ((p.club ?? "").trim().isNotEmpty)
                Text(p.club!.trim(), maxLines: 1, overflow: TextOverflow.ellipsis, style: _t(11, FontWeight.w400, AppColors.scorifyTextMuted)),
            ]),
          ),
          for (final s in points)
            Container(
              width: 24,
              margin: const EdgeInsets.only(left: 2),
              decoration: _closed(s.$1, s.$2)
                  ? null
                  : BoxDecoration(color: AppColors.scorifyNegative.withValues(alpha: 0.25), borderRadius: BorderRadius.circular(4)),
              child: Text("${s.$1}",
                  textAlign: TextAlign.center,
                  style: !_closed(s.$1, s.$2) || s.$1 > s.$2
                      ? _t(12.5, FontWeight.w700, AppColors.scorifyText)
                      : _t(12.5, FontWeight.w400, AppColors.scorifyTextMuted)),
            ),
          if (points.isNotEmpty) Container(width: 1, height: 20, margin: const EdgeInsets.only(left: 10), color: AppColors.scorifyText.withValues(alpha: 0.10)),
          if (sets != null)
            Container(
              width: 32,
              height: 32,
              margin: const EdgeInsets.only(left: 12),
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: won ? (isFinal ? const Color(0xFFD99A2B) : AppColors.scorifyMatchFill) : AppColors.scorifyCardFill,
                borderRadius: BorderRadius.circular(6),
              ),
              child: Text("$sets", style: _t(15, FontWeight.w800, won ? AppColors.scorifyOnButterfly : AppColors.scorifyTextMuted)),
            ),
        ]),
      );

  @override
  Widget build(BuildContext context) {
    final w1 = done && winnerId != null && winnerId == p1.id;
    final w2 = done && winnerId != null && winnerId == p2.id;
    final showSets = done || live;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 2),
          child: Row(children: [
            Expanded(child: Text(headerLeft, maxLines: 1, overflow: TextOverflow.ellipsis, style: _t(11, FontWeight.w600, AppColors.scorifyTextMuted))),
            const SizedBox(width: 8),
            if (live) ...[
              LiveDot(color: AppColors.scorifyNegative, size: 6),
              const SizedBox(width: 4),
              Text("En vivo", style: _t(11, FontWeight.w700, AppColors.scorifyNegative)),
            ] else if (headerRight != null)
              Text(headerRight!, style: _t(11, FontWeight.w400, AppColors.scorifyTextMuted)),
            if (follow != null) ...[
              const SizedBox(width: 4),
              FavoriteButton(matchType: follow!.$1, matchId: follow!.$2, size: 15),
            ],
          ]),
        ),
        const SizedBox(height: 4),
        ClipRRect(
          borderRadius: BorderRadius.circular(12),
          child: Column(children: [
            _row(p1, showSets ? sets1 : null, [for (final s in setScores) (s.$1, s.$2)], w1, done && w2),
            _row(p2, showSets ? sets2 : null, [for (final s in setScores) (s.$2, s.$1)], w2, done && w1),
          ]),
        ),
      ]),
    );
  }
}
