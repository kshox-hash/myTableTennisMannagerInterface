import "package:myttmi/core/ui/top_header.dart";
import "package:myttmi/core/ui/motion.dart";
import "dart:convert";

import "package:flutter/material.dart";
import "package:myttmi/core/ui/panel_style.dart";
import "package:myttmi/core/ui/card_border.dart";
import "package:myttmi/core/api/api_http.dart";
import "package:myttmi/core/constants/app_colors.dart";
import "package:myttmi/core/constants/app_config.dart";
import "package:myttmi/core/constants/app_typography.dart";
import "package:myttmi/core/helpers/endpoints.dart";
import "package:myttmi/core/ui/list_states.dart";
import "package:myttmi/core/ui/user_avatar.dart";
import "package:myttmi/routes/app_routes.dart";

/// Fila del ranking de la plataforma (igual que /ranking de la web).
class _Row {
  final String idUser;
  final String name;
  final String? club;
  final String? avatarUrl;
  final int points;
  final int position;
  _Row.fromJson(Map<String, dynamic> j)
      : idUser = "${j["id_user"]}",
        name = [j["first_name"], j["last_name"]].where((s) => (s ?? "").toString().trim().isNotEmpty).join(" "),
        club = j["club_name"] as String?,
        avatarUrl = j["avatar_url"] as String?,
        points = (j["ranking_points"] as num?)?.toInt() ?? 0,
        position = (j["ranking_position"] as num?)?.toInt() ?? 0;
}

/// Ranking igual a la web: "Jugadores", puntos de los últimos 12 meses según
/// la ronda alcanzada en la llave (tabla ITTF), con General / Oro / Plata.
class RankingScreen extends StatefulWidget {
  final bool showHeader;
  const RankingScreen({super.key, this.showHeader = true});

  @override
  State<RankingScreen> createState() => _RankingScreenState();
}

class _RankingScreenState extends State<RankingScreen> {
  String _copa = "general";
  List<_Row>? _rows;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _rows = null;
      _error = null;
    });
    try {
      final r = await apiHttp.get(Uri.parse("${AppConfig.baseUrl}${Endpoints.base}/ranking/public?limit=100&copa=$_copa"));
      final body = jsonDecode(r.body);
      final data = body is Map ? body["data"] : body;
      if (r.statusCode >= 400 || data is! List) throw Exception("ranking");
      if (mounted) setState(() => _rows = data.cast<Map<String, dynamic>>().map(_Row.fromJson).toList());
    } catch (_) {
      if (mounted) setState(() => _error = "No se pudo cargar el ranking");
    }
  }

  @override
  Widget build(BuildContext context) {
    Widget copa(String value, String label, String? emoji) {
      final on = _copa == value;
      // Mismo control de pestañas que "Mi juego" y "Campeonatos".
      return Expanded(
        child: TapFeedback(
          onTap: () {
            if (on) return;
            setState(() => _copa = value);
            _load();
          },
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 180),
            height: 38,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: on ? (AppColors.isLight ? Colors.white : AppColors.scorifySurface3) : Colors.transparent,
              borderRadius: BorderRadius.circular(99),
            ),
            child: Text("${emoji == null ? "" : "$emoji "}$label",
                style: TextStyle(
                    fontFamily: AppTypography.body, fontSize: 13, fontWeight: on ? FontWeight.w700 : FontWeight.w600, color: on ? AppColors.scorifyInk : AppColors.scorifyTextMuted)),
          ),
        ),
      );
    }

    final head = TextStyle(fontFamily: AppTypography.body, fontSize: 11, fontWeight: FontWeight.w700, letterSpacing: 0.8, color: AppColors.scorifyTextMuted);

    return RefreshIndicator(
      color: AppColors.scorifyMint,
      onRefresh: _load,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 28),
        children: [
          // Título a la izquierda, como las demás pestañas.
          const TopHeader(title: "Ranking", showBack: false),
          const SizedBox(height: 4),
          Text(
            "Puntos de los últimos 12 meses según la ronda alcanzada en la llave de cada campeonato (tabla ITTF).",
            style: TextStyle(fontFamily: AppTypography.body, fontSize: 13.5, height: 1.4, color: AppColors.scorifyTextMuted),
          ),
          const SizedBox(height: 14),
          Container(
            padding: const EdgeInsets.all(4),
            decoration: BoxDecoration(
              color: AppColors.isLight ? AppColors.scorifySurface3 : AppColors.scorifyCardFill,
              borderRadius: BorderRadius.circular(99),
            ),
            child: Row(children: [
              copa("general", "General", null),
              copa("oro", "Oro", "🥇"),
              copa("plata", "Plata", "🥈"),
            ]),
          ),
          const SizedBox(height: 20),
          if (_error != null)
            ErrorStateView(message: _error!, onRetry: _load)
          else if (_rows == null)
            const Padding(padding: EdgeInsets.only(top: 40), child: Center(child: CircularProgressIndicator()))
          else if (_rows!.isEmpty)
            Container(
              padding: const EdgeInsets.symmetric(vertical: 36, horizontal: 20),
              decoration: BoxDecoration(color: AppColors.scorifyCardFill, border: Border.all(color: AppColors.scorifyHairline), borderRadius: BorderRadius.circular(Panel.radius)),
              child: Column(children: [
                Container(
                  width: 52,
                  height: 52,
                  decoration: BoxDecoration(shape: BoxShape.circle, color: AppColors.scorifyInput),
                  child: Icon(Icons.military_tech_outlined, color: AppColors.scorifyTextMuted),
                ),
                const SizedBox(height: 14),
                Text("Todavía no hay partidos jugados en la plataforma.",
                    textAlign: TextAlign.center,
                    style: TextStyle(fontFamily: AppTypography.body, fontSize: 15, fontWeight: FontWeight.w700, color: AppColors.scorifyText)),
              ]),
            )
          else
            Container(
              decoration: BoxDecoration(color: AppColors.scorifyCardFill, border: Border.all(color: AppColors.scorifyHairline), borderRadius: BorderRadius.circular(Panel.radius), boxShadow: lightCardShadow),
              child: Column(children: [
                Container(
                  color: AppColors.scorifyInput,
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                  child: Row(children: [
                    SizedBox(width: 40, child: Text("POS", style: head)),
                    Expanded(child: Text("JUGADOR", style: head)),
                    Text("PUNTOS", style: head),
                  ]),
                ),
                for (final r in _rows!)
                  InkWell(
                    onTap: () => Navigator.pushNamed(context, AppRoutes.playerProfile, arguments: {"userId": r.idUser, "playerName": r.name}),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                      child: Row(children: [
                        SizedBox(
                          width: 40,
                          child: Text("${r.position}",
                              style: TextStyle(fontFamily: AppTypography.body, fontSize: 14, fontWeight: FontWeight.w800, color: AppColors.scorifyText)),
                        ),
                        UserAvatar(userId: r.idUser, url: r.avatarUrl, size: 28),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            Text(r.name,
                                maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontFamily: AppTypography.body, fontSize: 14, color: AppColors.scorifyText)),
                            if ((r.club ?? "").isNotEmpty)
                              Text(r.club!,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(fontFamily: AppTypography.body, fontSize: 11.5, color: AppColors.scorifyTextMuted)),
                          ]),
                        ),
                        Text("${r.points}",
                            style: TextStyle(fontFamily: AppTypography.body, fontSize: 14, fontWeight: FontWeight.w800, color: AppColors.scorifyMint)),
                      ]),
                    ),
                  ),
              ]),
            ),
        ],
      ),
    );
  }
}
