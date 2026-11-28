import "package:myttmi/core/ui/effects.dart";
import "package:myttmi/core/ui/panel_style.dart";
import "package:myttmi/core/clubs/club_crests.dart";
import "package:myttmi/core/ui/player_actions.dart";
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
  final bool isMyGroup;
  /// Cuántos clasifican a la llave por grupo (null = no se sabe).
  final int? qualifiers;
  /// La categoría tiene Plata: el puesto siguiente va a la llave de Plata.
  final bool hasSilver;
  const GroupCard({super.key, required this.group, this.myUserId, this.isMyGroup = false, this.qualifiers, this.hasSilver = false});

  static const _silver = Color(0xFFC0C7CF); // Plata (igual que la web)
  static Color get _gold => AppColors.scorifyButterfly; // clasifica: lima de la web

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
    final anyPlayed = group.standings.any((s) => s.played > 0);
    final matches = group.matches.toList()
      ..sort((a, b) {
        final r = (a.round ?? 0).compareTo(b.round ?? 0);
        return r != 0 ? r : a.matchNumber.compareTo(b.matchNumber);
      });

    Widget stat(String v, {double w = 28, TextStyle? style}) =>
        SizedBox(width: w, child: Text(v, textAlign: TextAlign.center, style: style ?? _num));
    // Los botones de cada jugador (ver recorrido) solo existen dentro de
    // "Partidos": fuera de ahí la columna no se reserva. Antes el encabezado
    // guardaba 24 px aunque los botones no estuvieran y PJ/G/P quedaban
    // corridos respecto de los números.
    // Sin el trofeo por fila (ensuciaba la tabla): tocar al jugador abre su perfil.
    const hasActions = false;

    final playedCount = matches.where((m) => m.status == "played" || m.status == "walkover").length;
    // En vivo = sin terminar y con puntos cargados (igual que la web; tener
    // mesa asignada solo no basta).
    final live = matches.where((m) => m.status != "played" && m.status != "walkover" && m.setScores.isNotEmpty).toList();
    final rest = matches.where((m) => !live.contains(m)).toList();

    // Como la tarjeta de grupo de la web: "Grupo 1 · 0 de 3 jugados", tabla
    // # / JUGADOR / PJ / PG / SETS y, debajo, los partidos a la vista
    // (los en mesa primero, en franja roja).
    return Container(
      decoration: BoxDecoration(
        color: AppColors.scorifyCardFill,
        border: Border.all(color: isMyGroup ? AppColors.scorifyMint.withValues(alpha: 0.5) : AppColors.scorifyHairline),
        borderRadius: BorderRadius.circular(Panel.radius),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 10),
            child: Row(crossAxisAlignment: CrossAxisAlignment.baseline, textBaseline: TextBaseline.alphabetic, children: [
              Text(_label(group.groupName), style: TextStyle(fontFamily: AppTypography.display, fontSize: 17, fontWeight: FontWeight.w800, color: AppColors.scorifyInk)),
              if (isMyGroup) ...[
                const SizedBox(width: 8),
                Text("Tu grupo", style: TextStyle(fontFamily: AppTypography.body, fontSize: 12, fontWeight: FontWeight.w700, color: AppColors.scorifyMint)),
              ],
              const Spacer(),
              Text("$playedCount de ${matches.length} jugados",
                  style: TextStyle(fontFamily: AppTypography.body, fontSize: 12, fontWeight: FontWeight.w600, color: AppColors.scorifyTextMuted)),
            ]),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 6),
            child: Row(
              children: [
                SizedBox(width: 22, child: Text("#", style: _head)),
                Expanded(child: Text("JUGADOR", style: _head)),
                stat("PJ", style: _head),
                stat("PG", style: _head),
                const SizedBox(width: 6),
                SizedBox(width: 50, child: Text("SETS", textAlign: TextAlign.center, style: _head)),
              ],
            ),
          ),
          for (var i = 0; i < members.length; i++)
            _memberRow(context, members[i], i, standing[members[i].idUser], anyPlayed, stat, hasActions),
          if (qualifiers != null && qualifiers! > 0 && anyPlayed)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
              child: Wrap(
                spacing: 14,
                runSpacing: 6,
                children: [
                  _ruleChip(_gold, hasSilver ? "Clasifica a Oro" : "Clasifica a la llave"),
                  if (hasSilver) _ruleChip(_silver, "Clasifica a Plata"),
                ],
              ),
            ),
          if (matches.isNotEmpty) ...[
            const SizedBox(height: 8),
            // Cada partido abre su detalle (ahí está ♥ Seguir); antes eran
            // filas de solo lectura y no había cómo entrar desde el grupo.
            for (final m in live) _tapToMatch(context, m, _liveRow(m)),
            for (var i = 0; i < rest.length; i++) ...[
              if (i > 0 || live.isEmpty) Divider(height: 1, thickness: 1, color: AppColors.scorifyHairline),
              _tapToMatch(context, rest[i], _vsRow(rest[i])),
            ],
          ] else
            const SizedBox(height: 8),
        ],
      ),
    );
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
    final wo = m.status == "walkover";
    final w1 = played && m.winnerId == m.player1Id;
    final w2 = played && m.winnerId == m.player2Id;
    final mid = !played ? "vs" : (wo ? "W.O." : "${m.setsPlayer1} - ${m.setsPlayer2}");
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 11),
      child: Row(children: [
        Expanded(child: Text(group.nameFor(m.player1Id), maxLines: 1, overflow: TextOverflow.ellipsis, textAlign: TextAlign.right, style: _vsName(w1, dim: played && !w1))),
        SizedBox(
          width: 56,
          child: Text(mid, textAlign: TextAlign.center, style: played ? _numStrong : _numMuted.copyWith(fontWeight: FontWeight.w700)),
        ),
        Expanded(child: Text(group.nameFor(m.player2Id), maxLines: 1, overflow: TextOverflow.ellipsis, style: _vsName(w2, dim: played && !w2))),
      ]),
    );
  }

  static const double _actionsW = 28;

  static Widget _ruleChip(Color color, String text) => Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(width: 8, height: 8, decoration: BoxDecoration(color: color, shape: BoxShape.circle)),
          const SizedBox(width: 6),
          Text(text, style: TextStyle(fontFamily: AppTypography.body, fontSize: 11, fontWeight: FontWeight.w500, color: AppColors.scorifyTextFaint)),
        ],
      );

  Widget _memberRow(BuildContext context, GroupMemberInfo m, int i, GroupStandingInfo? s, bool anyPlayed,
      Widget Function(String, {double w, TextStyle style}) stat, bool hasActions) {
    final me = m.idUser == myUserId;
    final pos = s?.position ?? i + 1;
    final q = qualifiers;
    // Zona: con resultados (o ya definido). Antes de jugar el orden es el
    // del sorteo y marcar "clasifica" confundiría.
    final decided = s?.qualifiedToBracket == true;
    final inGold = decided || (anyPlayed && q != null && pos <= q);
    final inSilver = !inGold && anyPlayed && hasSilver && q != null && pos == q + 1;
    final zone = inGold ? _gold : (inSilver ? _silver : null);
    return Material(
      // Filas alternadas (como la web) y la mía en celeste tenue.
      color: me ? AppColors.scorifyMint.withValues(alpha: 0.10) : (i.isEven ? AppColors.scorifySurface2.withValues(alpha: 0.55) : Colors.transparent),
      child: InkWell(
        onTap: () => Navigator.pushNamed(
          context,
          AppRoutes.playerProfile,
          arguments: {"userId": m.idUser, "playerName": m.displayName},
        ),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
          child: Row(
            children: [
              // Posición en círculo (como la web): lima clasifica, plateado Plata.
              Container(
                width: 20,
                height: 20,
                margin: const EdgeInsets.only(right: 2),
                alignment: Alignment.center,
                decoration: BoxDecoration(color: zone ?? Colors.transparent, shape: BoxShape.circle),
                child: Text("${s?.position ?? i + 1}",
                    style: TextStyle(
                        fontFamily: AppTypography.body,
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: zone != null ? const Color(0xFF16210A) : AppColors.scorifyTextMuted)),
              ),
              // Sin avatar con la inicial (pedido): basta el escudo del club, abajo.
              const SizedBox(width: 6),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      me ? "${m.displayName} (tú)" : m.displayName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      // Jerarquía: quien clasifica (o soy yo) en blanco fuerte; el resto, apagado.
                      style: TextStyle(
                        fontFamily: AppTypography.body,
                        fontSize: 13.5,
                        fontWeight: zone != null || me ? FontWeight.w700 : FontWeight.w500,
                        color: zone != null || me ? AppColors.scorifyText : AppColors.scorifyTextMuted,
                      ),
                    ),
                    // Club con su escudo (como en la web).
                    ClubLine(
                      idUser: m.idUser,
                      club: m.clubName,
                      style: TextStyle(fontFamily: AppTypography.body, fontSize: 11, color: AppColors.scorifyTextMuted),
                    ),
                  ],
                ),
              ),
              stat("${s?.played ?? 0}", style: _numMuted.copyWith(fontSize: 13)),
              stat("${s?.won ?? 0}", style: _numStrong),
              const SizedBox(width: 6),
              // Sets a favor : en contra, en cajita (como la web).
              Container(
                width: 50,
                padding: const EdgeInsets.symmetric(vertical: 4),
                alignment: Alignment.center,
                decoration: BoxDecoration(color: AppColors.scorifySurface2, borderRadius: BorderRadius.circular(4)),
                child: Text.rich(TextSpan(children: [
                  TextSpan(text: "${s?.setsFor ?? 0}", style: (s?.setsFor ?? 0) > 0 ? _numStrong : _numMuted),
                  TextSpan(text: " : ", style: _numMuted),
                  TextSpan(text: "${s?.setsAgainst ?? 0}", style: (s?.setsAgainst ?? 0) > 0 ? _numStrong : _numMuted),
                ])),
              ),
              if (hasActions)
                SizedBox(
                  width: _actionsW,
                  child: PlayerActions(playerId: m.idUser, playerName: m.displayName, showProfile: false),
                ),
            ],
          ),
        ),
      ),
    );
  }

}

