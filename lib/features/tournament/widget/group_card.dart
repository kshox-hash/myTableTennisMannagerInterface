import "package:myttmi/core/helpers/search_text.dart";
import "package:myttmi/core/ui/edge_to_edge.dart";
import "package:myttmi/core/ui/effects.dart";
import "package:myttmi/core/ui/sets_pill.dart";
import "package:myttmi/features/tournament/widget/pro_match_card.dart";
import "package:flutter/material.dart";
import "package:myttmi/core/constants/app_colors.dart";
import "package:myttmi/core/constants/app_typography.dart";
import "package:myttmi/features/player/models/bracket_view_model.dart";
import "package:myttmi/routes/app_routes.dart";

/// Card de UN grupo en "Partidos › Grupos": la tabla (posición, partidos
/// jugados, ganados y perdidos; los que clasifican
/// marcados) y, debajo, los resultados de cada partido del grupo. Antes solo
/// mostraba quiénes lo integraban y no se podían ver los resultados.
class GroupCard extends StatelessWidget {
  final GroupFullView group;
  final String? myUserId;
  /// Cuántos clasifican a la llave por grupo (null = no se sabe).
  final int? qualifiers;
  /// La categoría tiene Plata: el puesto siguiente va a la llave de Plata.
  final bool hasSilver;
  /// Resalta mi fila y mi nombre en los partidos ("Mi categoría", como la web).
  final bool highlightMe;

  /// Texto buscado: resalta a los jugadores que coinciden.
  final String highlight;
  bool _marked(String? id) =>
      id != null && ((highlightMe && id == myUserId) || (highlight.trim().isNotEmpty && matchesSearch(group.nameFor(id), highlight)));

  /// Tarjeta transparente con solo el borde (pestaña Grupos del campeonato,
  /// como la web). Sin esto va de borde a borde, sin tarjeta.
  final bool outlined;

  const GroupCard({super.key, required this.group, this.myUserId, this.highlightMe = false, this.highlight = "", this.qualifiers, this.hasSilver = false, this.outlined = false});

  static const _silver = Color(0xFFC0C7CF); // Plata (igual que la web)
  static Color get _gold => AppColors.scorifyMatchFill; // clasifica (como la web)

  // "GR-3" → "Grupo 3"
  static String _label(String name) {
    final m = RegExp(r"^GR-?(\w+)$", caseSensitive: false).firstMatch(name.trim());
    return "Grupo ${m != null ? m.group(1) : name}";
  }

  static TextStyle get _num => TextStyle(fontFamily: AppTypography.body, fontSize: 12, fontWeight: FontWeight.w600, color: AppColors.scorifyText);
  static TextStyle get _numMuted => TextStyle(fontFamily: AppTypography.body, fontSize: 12, fontWeight: FontWeight.w500, color: AppColors.scorifyTextMuted);
  static TextStyle get _numStrong => TextStyle(fontFamily: AppTypography.body, fontSize: 13, fontWeight: FontWeight.w800, color: AppColors.scorifyText);
  static TextStyle get _head => TextStyle(fontFamily: AppTypography.body, fontSize: 11, fontWeight: FontWeight.w700, letterSpacing: 0.3, color: AppColors.scorifyTextFaint);

  @override
  Widget build(BuildContext context) {
    final standing = {for (final s in group.standings) s.idUser: s};
    final members = group.members.toList()
      ..sort((a, b) {
        final pa = standing[a.idUser]?.position ?? a.groupPosition ?? 999;
        final pb = standing[b.idUser]?.position ?? b.groupPosition ?? 999;
        return pa.compareTo(pb);
      });
    final matches = group.matches.toList()
      ..sort((a, b) {
        final r = (a.round ?? 0).compareTo(b.round ?? 0);
        return r != 0 ? r : a.matchNumber.compareTo(b.matchNumber);
      });

    Widget stat(String v, {double w = 28, TextStyle? style}) =>
        SizedBox(width: w, child: Text(v, textAlign: TextAlign.center, style: style ?? _num));
    final playedCount = matches.where((m) => m.status == "played" || m.status == "walkover").length;
    // En vivo = sin terminar y con puntos cargados (igual que la web; tener
    // mesa asignada solo no basta).
    final live = matches.where((m) => m.status != "played" && m.status != "walkover" && m.setScores.isNotEmpty).toList();
    final rest = matches.where((m) => !live.contains(m)).toList();

    // Como la tarjeta de grupo de la web: "Grupo 1 · 0 de 3 jugados", tabla
    // # / JUGADOR / PJ / PG / SETS y, debajo, los partidos a la vista
    // (los en mesa primero, en franja roja).
    // De borde a borde, sin tarjeta. Cada grupo empieza con una franja de
    // fondo suave (así se ve dónde empieza uno y termina el otro); sin
    // filas alternadas ni líneas entre partidos.
    final body = Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            // Sin franja celeste (como la web): el título en negrita sobre el fondo.
            padding: EdgeInsets.fromLTRB(16, outlined ? 14 : 22, 16, 4),
            child: Row(crossAxisAlignment: CrossAxisAlignment.baseline, textBaseline: TextBaseline.alphabetic, children: [
              Text(_label(group.groupName), style: TextStyle(fontFamily: AppTypography.display, fontSize: 18, fontWeight: FontWeight.w800, color: AppColors.scorifyInk)),
              const Spacer(),
              Text(playedCount == matches.length && playedCount > 0 ? "Terminado" : "$playedCount de ${matches.length} jugados",
                  style: TextStyle(fontFamily: AppTypography.body, fontSize: 12, fontWeight: FontWeight.w600, color: AppColors.scorifyTextMuted)),
            ]),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 6),
            child: Row(
              children: [
                SizedBox(width: 32, child: Text("#", style: _head)),
                Expanded(child: Text("JUGADOR", style: _head)),
                stat("PJ", w: 40, style: _head),
                stat("PG", w: 40, style: _head),
                SizedBox(width: 72, child: Text("SETS", textAlign: TextAlign.center, style: _head)),
              ],
            ),
          ),
          for (var i = 0; i < members.length; i++)
            _memberRow(context, members[i], i, standing[members[i].idUser], stat),
          if (matches.isNotEmpty) ...[
            const SizedBox(height: 8),
            // Cada partido abre su detalle (ahí está ♥ Seguir). Una línea por
            // partido con una línea fina entre ellos (como la web).
            for (final m in live) _tapToMatch(context, m, _liveRow(m)),
            for (final m in rest) ...[
              Divider(height: 1, thickness: 1, color: AppColors.scorifyText.withValues(alpha: 0.07)),
              _tapToMatch(context, m, _vsRow(m)),
            ],
            if (!outlined) Divider(height: 1, thickness: 1, color: AppColors.scorifyText.withValues(alpha: 0.07)),
            SizedBox(height: outlined ? 4 : 6),
          ] else
            const SizedBox(height: 8),
        ],
    );
    if (outlined) {
      return Container(
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: AppColors.scorifyText.withValues(alpha: 0.12)),
        ),
        child: body,
      );
    }
    return EdgeToEdge(child: body);
  }

  /// Sets cerrados de cada uno y el set en juego (como liveSummary de la web):
  /// un set está cerrado si alguien llegó a 11 con 2 de diferencia.
  static (int, int, (int, int)?) _liveSummary(List<(int, int)> sets) {
    var s1 = 0, s2 = 0;
    (int, int)? open;
    for (final x in sets) {
      final closed = (x.$1 >= 11 || x.$2 >= 11) && (x.$1 - x.$2).abs() >= 2;
      if (closed) {
        x.$1 > x.$2 ? s1++ : s2++;
      } else {
        open = x;
      }
    }
    return (s1, s2, open);
  }

  /// "Thiago Rivera Riquelme" → "Thiago Rivera" (nombre + primer apellido, como la web).
  static String _short(String name) {
    final p = name.trim().split(RegExp(r"\s+"));
    return p.length > 2 ? "${p.first} ${p[p.length - 2]}" : name;
  }

  Widget _tapToMatch(BuildContext context, GroupMatchInfo m, Widget child) => Material(
        type: MaterialType.transparency,
        child: InkWell(
          onTap: () => Navigator.pushNamed(context, AppRoutes.matchDetail, arguments: {"matchType": "group", "matchId": m.idMatch}),
          child: child,
        ),
      );

  /// Partido en juego: franja roja tenue con "EN VIVO · SET N" y marcador tipo
  /// tablero — sets ganados en cuadritos y los puntos del set en juego al medio.
  Widget _liveRow(GroupMatchInfo m) {
    final (s1, s2, open) = _liveSummary(m.setScores);
    Widget box(int v) => Container(
          width: 24,
          height: 24,
          alignment: Alignment.center,
          decoration: BoxDecoration(color: AppColors.scorifySurface3, borderRadius: BorderRadius.circular(6)),
          child: ScoreBump("$v", style: _numStrong.copyWith(fontSize: 12)),
        );
    return Container(
      decoration: BoxDecoration(
        color: AppColors.scorifyNegative.withValues(alpha: 0.07),
        border: Border(left: BorderSide(color: AppColors.scorifyNegative, width: 3)),
      ),
      padding: const EdgeInsets.fromLTRB(13, 10, 16, 12),
      child: Column(children: [
        Row(mainAxisAlignment: MainAxisAlignment.center, children: [
          LiveDot(color: AppColors.scorifyNegative, size: 6),
          const SizedBox(width: 6),
          Text("EN VIVO${open != null ? " · SET ${s1 + s2 + 1}" : ""}",
              style: TextStyle(fontFamily: AppTypography.body, fontSize: 11, fontWeight: FontWeight.w800, letterSpacing: 0.6, color: AppColors.scorifyNegative)),
        ]),
        const SizedBox(height: 6),
        Row(children: [
          Expanded(child: Text(_short(group.nameFor(m.player1Id)), maxLines: 1, overflow: TextOverflow.ellipsis, textAlign: TextAlign.right, style: _vsName(false))),
          const SizedBox(width: 10),
          box(s1),
          SizedBox(
            width: 52,
            child: open != null
                ? ScoreBump("${open.$1} - ${open.$2}", textAlign: TextAlign.center, style: TextStyle(fontFamily: AppTypography.display, fontSize: 16, fontWeight: FontWeight.w800, color: AppColors.scorifyInk))
                : Text("sets", textAlign: TextAlign.center, style: _numMuted),
          ),
          box(s2),
          const SizedBox(width: 10),
          Expanded(child: Text(_short(group.nameFor(m.player2Id)), maxLines: 1, overflow: TextOverflow.ellipsis, style: _vsName(false))),
        ]),
      ]),
    );
  }

  TextStyle _vsName(bool strong, {bool dim = false}) => TextStyle(
      fontFamily: AppTypography.body,
      fontSize: 13,
      fontWeight: strong ? FontWeight.w800 : FontWeight.w600,
      color: dim ? AppColors.scorifyTextMuted : AppColors.scorifyText);

  /// "Jugador A  vs  Jugador B" (o el resultado en sets si ya se jugó).
  Widget _vsRow(GroupMatchInfo m) {
    final played = m.status == "played" || m.status == "walkover";
    final w1 = played && m.winnerId == m.player1Id;
    final w2 = played && m.winnerId == m.player2Id;
    Widget name(String? id, TextAlign align, TextStyle style) {
      final mine = _marked(id);
      final text = Text(_short(group.nameFor(id)), maxLines: 1, overflow: TextOverflow.ellipsis, textAlign: align, style: style);
      return Expanded(
        child: mine
            ? Container(
                padding: const EdgeInsets.symmetric(horizontal: 4),
                decoration: BoxDecoration(color: AppColors.scorifyButterfly.withValues(alpha: 0.15), borderRadius: BorderRadius.circular(4)),
                child: text,
              )
            : text,
      );
    }

    TextStyle n(Color c) => _numStrong.copyWith(fontSize: 13, fontWeight: FontWeight.w800, color: c);
    // Ganador en verde, perdedor en rojo; "VS" en amarillo si falta jugarlo.
    final pill = played
        ? Container(
            constraints: const BoxConstraints(minWidth: 54),
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            decoration: BoxDecoration(color: AppColors.scorifyText.withValues(alpha: 0.06), borderRadius: BorderRadius.circular(999)),
            child: Text.rich(
              TextSpan(children: [
                TextSpan(text: "${m.setsPlayer1}", style: n(w1 ? AppColors.scorifyButterfly : AppColors.scorifyNegative)),
                TextSpan(text: " - ", style: n(AppColors.scorifyTextMuted).copyWith(fontSize: 11)),
                TextSpan(text: "${m.setsPlayer2}", style: n(w2 ? AppColors.scorifyButterfly : AppColors.scorifyNegative)),
              ]),
              textAlign: TextAlign.center,
            ),
          )
        : Container(
            constraints: const BoxConstraints(minWidth: 54),
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
            decoration: BoxDecoration(color: AppColors.scorifyPending.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(999)),
            child: Text("VS",
                textAlign: TextAlign.center,
                style: TextStyle(fontFamily: AppTypography.body, fontSize: 11, fontWeight: FontWeight.w800, color: AppColors.scorifyPending)),
          );
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 10, 10, 10),
      child: Row(children: [
        name(m.player1Id, TextAlign.right, _vsName(w1)),
        const SizedBox(width: 10),
        pill,
        const SizedBox(width: 10),
        name(m.player2Id, TextAlign.left, _vsName(w2)),
        Icon(Icons.chevron_right_rounded, size: 18, color: AppColors.scorifyTextMuted),
      ]),
    );
  }

  Widget _memberRow(BuildContext context, GroupMemberInfo m, int i, GroupStandingInfo? s,
      Widget Function(String, {double w, TextStyle style}) stat) {
    final me = _marked(m.idUser);
    final pos = s?.position ?? i + 1;
    // Igual que la web: lima quien ya clasificó; plateado el puesto de Plata.
    final q = s?.qualifiedToBracket == true;
    final silver = !q && hasSilver && pos == (qualifiers ?? 2) + 1;
    return Material(
      color: me
          ? AppColors.scorifyButterfly.withValues(alpha: 0.15)
          : Colors.transparent,
      child: InkWell(
        onTap: () => Navigator.pushNamed(
          context,
          AppRoutes.playerProfile,
          arguments: {"userId": m.idUser, "playerName": m.displayName},
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
          child: Row(
            children: [
              SizedBox(
                width: 32,
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: Container(
                    width: 20,
                    height: 20,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(color: q ? _gold : (silver ? _silver : Colors.transparent), shape: BoxShape.circle),
                    child: Text("$pos",
                        style: TextStyle(
                            fontFamily: AppTypography.body,
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            color: q ? AppColors.scorifyOnButterfly : (silver ? Colors.black : AppColors.scorifyTextMuted))),
                  ),
                ),
              ),
              CrestOrInitial(idUser: m.idUser, name: m.displayName, background: AppColors.scorifySurface2),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      _short(m.displayName),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontFamily: AppTypography.body, fontSize: 14, fontWeight: FontWeight.w600, color: AppColors.scorifyText),
                    ),
                    if ((m.clubName ?? "").trim().isNotEmpty)
                      Text(m.clubName!.trim(),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontFamily: AppTypography.body, fontSize: 11, color: AppColors.scorifyTextMuted)),
                  ],
                ),
              ),
              stat("${s?.played ?? 0}", w: 40, style: _numMuted.copyWith(fontSize: 14)),
              stat("${s?.won ?? 0}", w: 40, style: _numStrong.copyWith(fontSize: 14, fontWeight: FontWeight.w800, color: (s?.won ?? 0) > 0 ? AppColors.scorifyButterfly : AppColors.scorifyTextMuted)),
              SizedBox(width: 72, child: Center(child: SetsPill(s?.setsFor ?? 0, s?.setsAgainst ?? 0, colored: true))),
            ],
          ),
        ),
      ),
    );
  }
}
