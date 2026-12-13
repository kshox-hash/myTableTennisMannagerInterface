class Endpoints {
  static const path = "api";
  static const version = "v1";

  static const base = "/$path/$version";

  // AUTH
  static const signIn = "$base/auth/sign-in";
  static const signUp = "$base/auth/sign-up";

  // TOURNAMENTS (jugador)
  static const listTournaments = "$base/tournament/player/tournaments";
  static const subscribe = "$base/enrollments/subscribe";

  static String tournamentById(String tournamentId) =>
      "$base/tournament/player/tournaments/$tournamentId";

  // Seguir un campeonato como visita (GET estado · POST seguir · DELETE dejar).
  static const followingTournaments = "$base/tournament/me/following";

  static String tournamentFollow(String tournamentId) =>
      "$base/tournament/$tournamentId/follow";

  static String tournamentParticipants(String tournamentId) =>
      "$base/player/tournament/$tournamentId/participants";

  static String tournamentMatches(String tournamentId) =>
      "$base/player/tournament/$tournamentId/matches";

  static String categoryView(String tournamentId, String categoryId) =>
      "$base/player/tournament/$tournamentId/category/$categoryId";

  static String categoryStandings(String tournamentId, String categoryId) =>
      "$base/player/tournament/$tournamentId/category/$categoryId/standings";

  // Todos los grupos y la llave completa de la categoría (no solo "los
  // míos") — mismo endpoint que usa el panel admin, abierto a cualquier
  // jugador logueado.
  static String allGroups(String tournamentId, String categoryId) =>
      "$base/bracket/tournaments/$tournamentId/categories/$categoryId";

  static String matchDetail(String matchType, String matchId) =>
      "$base/player/match/$matchType/$matchId";
  // Varios partidos en una sola consulta (?ids=group:<id>,bracket:<id>).
  static String get matchDetails => "$base/player/matches";

  // Mesas en vivo + próximos partidos de la cola de despacho — versión
  // read-only para jugadores del mismo tablero que ve el admin.
  static String tablesQueue(String tournamentId) =>
      "$base/tournament/$tournamentId/tables/queue";

  static String userMatches(String userId) =>
      "$base/player/user/$userId/matches";

  static String userAchievements(String userId) =>
      "$base/player/user/$userId/achievements";

  // DASHBOARD / ENROLLMENTS PROPIAS
  static const playerDashboard = "$base/player/dashboard";
  /// Regalos sin abrir (marcos que mandó el superadmin).
  static const myGifts = "$base/player/me/gifts";
  static const playerCelebrations = "$base/player/me/celebrations";
  static const playerPerformance = "$base/player/me/performance";
  static String playerCelebrationDismiss(String id) => "$base/player/me/celebrations/$id/dismiss";
  static const myEnrollments = "$base/player/my-enrollments";

  // PERFIL
  static const me = "$base/users/me";
  /// PUT { frame } — ponerse o sacarse un marco de avatar de regalo.
  static const avatarFrame = "$base/users/me/avatar-frame";
  static const myStats = "$base/users/me/stats";

  static const lookupPlayerByEmail = "$base/users/lookup";
  static const findPlayers = "$base/users/find";
  static String userProfile(String userId) => "$base/users/$userId/profile";
  static String publicPlayerCard(String userId) => "$base/users/$userId/public-card";

  // CLUBES — selector al registrarse / desde Perfil, pide unirse con una
  // solicitud que confirma el admin dueño del club (mismo flujo que
  // myttmi-web, ver features/profile/api/clubsApi.ts ahí).
  static const clubs = "$base/clubs";
  static const clubMyRequest = "$base/clubs/me/request";
  static const clubMyMembership = "$base/clubs/me/membership";

  static String clubJoin(String idClub) => "$base/clubs/$idClub/join";

  // RANKING
  static const ranking = "$base/ranking";

  // NOTIFICACIONES
  // La app es el rol jugador: no trae los avisos de organizador.
  static const notifications = "$base/notifications?audience=player";
  static const notificationsUnreadCount = "$base/notifications/unread-count?audience=player";
  static const notificationsReadAll = "$base/notifications/read-all?audience=player";
  static const deviceToken = "$base/notifications/device-token";

  // Árbitro desde la app
  /// Solicitudes de la mesa para enlazar mi cuenta con un inscrito a mano.
  static const myAccountLinks = "$base/tournament/player/account-links";
  static const refereeMyMatches = "$base/bracket/referee/my-matches";
  static const refereeClaim = "$base/bracket/referee/claim";

  static String notificationRead(String idNotification) =>
      "$base/notifications/$idNotification/read";
}
