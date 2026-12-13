import "package:myttmi/features/player/presentation/celebration_dialog.dart";
import "package:flutter/material.dart";
import "package:myttmi/features/player/presentation/account_link_dialog.dart";
import "package:myttmi/features/player/presentation/gift_inbox.dart";
import "package:myttmi/features/tournament/api/tournament_api.dart";
import "package:myttmi/features/notifications/models/notification_model.dart";
import "package:myttmi/routes/app_routes.dart";
import "package:myttmi/routes/cyber_page_route.dart";
import "package:myttmi/features/referee/referee_screen.dart";

/// Al tocar una notificación (en la lista o en el aviso emergente): lleva a
/// donde está la acción — el partido, la categoría o el perfil (club).
void openNotification(NavigatorState nav, AppNotification n) {
  // "¡Eres campeón!" / posición final: abre el resumen con el podio.
  if (n.type == "final_position" && n.idCategory != null) {
    Celebrations.showForCategory(nav.context, n.idCategory!);
    return;
  }
  // "¿Eres tú?": aceptar o rechazar que enlacen la cuenta.
  if (n.type == "account_link_request") {
    AccountLinks.check(nav.context, force: true);
    return;
  }
  // Regalo: sale la caja; si ya se abrió, está en "Mis marcos".
  if (n.type == "gift_received") {
    GiftInbox.check(nav.context).then((shown) {
      if (!shown && nav.mounted) nav.pushNamed(AppRoutes.profile);
    });
    return;
  }
  // "Te toca arbitrar": directo a la pantalla para anotar.
  if ((n.type == "referee_assigned" || n.type == "referee_on_table") && n.idMatch != null && n.matchType != null) {
    nav.push(CyberPageRoute(builder: (_) => RefereeScreen(matchType: n.matchType!, matchId: n.idMatch!)));
    return;
  }
  if (n.type == "club_payment" || n.type.startsWith("club_join")) {
    nav.pushNamed(AppRoutes.profile);
    return;
  }
  if (n.idMatch != null && n.matchType != null && n.type != "match_result_corrected") {
    nav.pushNamed(
      AppRoutes.matchDetail,
      arguments: {"matchType": n.matchType, "matchId": n.idMatch},
    );
    return;
  }
  if (n.idCategory != null && n.idTournament != null) {
    nav.pushNamed(
      AppRoutes.myCategory,
      arguments: {
        "tournamentId": n.idTournament,
        "tournamentName": n.tournamentName ?? "",
        "categoryId": n.idCategory,
        "categoryLabel": n.categoryLabel ?? n.tournamentName ?? "Mi categoría",
      },
    );
    return;
  }
  // Solo el campeonato (p. ej. el recordatorio del día antes): su ficha.
  if (n.idTournament != null) {
    TournamentApi()
        .getTournamentById(n.idTournament!)
        .then((t) => nav.pushNamed(AppRoutes.tournamentDetail, arguments: t))
        .catchError((_) => null);
  }
}
