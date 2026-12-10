import "package:myttmi/features/stats/models/performance_model.dart";
import "dart:convert";
import "package:myttmi/core/api/api_http.dart";
import "package:myttmi/core/constants/app_config.dart";
import "package:myttmi/core/helpers/endpoints.dart";
import "package:myttmi/core/storage/session_storage.dart";
import "package:myttmi/features/player/models/player_dashboard_model.dart";
import "package:myttmi/features/player/models/player_category_view_model.dart";
import "package:myttmi/features/player/models/bracket_view_model.dart";
import "package:myttmi/features/player/models/tournament_match_model.dart";
import "package:myttmi/features/player/models/achievement_model.dart";
import "package:myttmi/features/player/models/live_summary_model.dart";

class PlayerApi {
  final String baseUrl;

  PlayerApi({String? baseUrl}) : baseUrl = baseUrl ?? AppConfig.baseUrl;

  Future<Map<String, String>> _authHeaders() async {
    final token = await SessionStorage().getToken();
    return {
      "Content-Type": "application/json",
      if (token != null && token.isNotEmpty) "Authorization": "Bearer $token",
    };
  }

  Future<dynamic> _get(String path, {Map<String, String>? query}) async {
    var uri = Uri.parse("$baseUrl$path");
    if (query != null && query.isNotEmpty) {
      uri = uri.replace(queryParameters: query);
    }
    final res = await apiHttp.get(uri, headers: await _authHeaders());
    if (res.statusCode != 200) {
      throw Exception(_extractMessage(res.body) ?? "HTTP ${res.statusCode}");
    }
    final decoded = jsonDecode(res.body) as Map<String, dynamic>;
    if (decoded["ok"] != true) {
      throw Exception(decoded["message"] ?? "Respuesta inválida");
    }
    return decoded["data"];
  }

  String? _extractMessage(String body) {
    try {
      final decoded = jsonDecode(body) as Map<String, dynamic>;
      return decoded["message"] as String?;
    } catch (_) {
      return null;
    }
  }

  Future<PlayerDashboard> getDashboard() async {
    final data = await _get(Endpoints.playerDashboard) as Map<String, dynamic>;
    return PlayerDashboard.fromJson(data);
  }

  /// "En vivo" del Inicio: cómo va cada categoría que estoy jugando.
  Future<List<LiveSummary>> getLiveSummary() async {
    final data = await _get(Endpoints.playerLiveSummary) as List;
    return data.map((e) => LiveSummary.fromJson(e as Map<String, dynamic>)).toList();
  }

  /// "Mi juego › Rendimiento": sets a 10-10, aplastantes, set decisivo,
  /// eliminaciones y la comparación de los últimos campeonatos.
  Future<PlayerPerformance> getPerformance() async {
    final data = await _get(Endpoints.playerPerformance) as Map<String, dynamic>;
    return PlayerPerformance.fromJson(data);
  }

  Future<List<PlayerEnrollment>> getMyEnrollments() async {
    final data = await _get(Endpoints.myEnrollments) as List;
    return data
        .map((e) => PlayerEnrollment.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  Future<PlayerCategoryView> getCategoryView(
    String tournamentId,
    String categoryId,
  ) async {
    final data =
        await _get(Endpoints.categoryView(tournamentId, categoryId))
            as Map<String, dynamic>;
    return PlayerCategoryView.fromJson(data);
  }

  // A diferencia de getCategoryView (que solo trae "mi" grupo/partidos), esto
  // da la tabla de posiciones general — visible para cualquier jugador,
  // esté o no inscripto en la categoría (modo espectador).
  Future<CategoryStandings> getCategoryStandings(
    String tournamentId,
    String categoryId,
  ) async {
    final data =
        await _get(Endpoints.categoryStandings(tournamentId, categoryId))
            as Map<String, dynamic>;
    return CategoryStandings.fromJson(data);
  }

  // Todos los grupos de la categoría (no solo "el mío") — para poder ver
  // cómo van los demás grupos, igual que en el panel admin.
  // Si ya se están pidiendo los grupos de esa categoría (p. ej. adelantados
  // al abrir Partidos), se espera ese mismo pedido en vez de hacer otro.
  static final _groupsInFlight = <String, Future<CategoryGroupsView>>{};

  Future<CategoryGroupsView> getAllGroups(
    String tournamentId,
    String categoryId, {
    String? onlyGroup,
  }) {
    if (onlyGroup != null) return _fetchGroups(tournamentId, categoryId, onlyGroup);
    final key = "$tournamentId/$categoryId";
    final running = _groupsInFlight[key];
    if (running != null) return running;
    final f = _fetchGroups(tournamentId, categoryId, null);
    _groupsInFlight[key] = f;
    f.whenComplete(() => _groupsInFlight.remove(key)).ignore();
    return f;
  }

  Future<CategoryGroupsView> _fetchGroups(String tournamentId, String categoryId, String? onlyGroup) async {
    final data =
        await _get(Endpoints.allGroups(tournamentId, categoryId),
                query: onlyGroup != null ? {"id_group": onlyGroup} : null)
            as Map<String, dynamic>;
    return CategoryGroupsView.fromJson(data);
  }

  Future<List<TournamentParticipant>> getTournamentParticipants(
    String tournamentId,
  ) async {
    final data =
        await _get(Endpoints.tournamentParticipants(tournamentId)) as List;
    return data
        .map((e) => TournamentParticipant.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  Future<List<TournamentMatch>> getTournamentMatches(
    String tournamentId, {
    String? status,
    int? limit,
  }) async {
    final raw = await _get(
      Endpoints.tournamentMatches(tournamentId),
      query: {
        if (status != null) "status": status,
        if (limit != null) "limit": limit.toString(),
      },
    );
    // El backend pasó a responder paginado ({matches, total}); se acepta
    // también la lista suelta del formato anterior.
    final data = raw is Map<String, dynamic>
        ? (raw["matches"] as List? ?? const [])
        : raw as List;
    return data
        .map((e) => TournamentMatch.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  /// TODOS los partidos del torneo: el servidor entrega de a 100, así que se
  /// piden todas las páginas. (Con una sola página, en torneos de más de 100
  /// partidos la llave —y la pre-llave— quedaban afuera.)
  Future<List<TournamentMatch>> getAllTournamentMatches(String tournamentId, {String? categoryId}) async {
    // El servidor entrega de a 100. La primera página dice cuántos hay y el
    // resto se pide todo a la vez (antes, una tras otra: con 400 partidos
    // eran 4 viajes seguidos a Render, ~1 s, cada 4 s en vivo).
    const size = 100;
    final first = await getTournamentMatchesPage(tournamentId, categoryId: categoryId, limit: size, offset: 0);
    final out = <TournamentMatch>[...first.items];
    if (first.items.length < size || out.length >= first.total) return out;
    final total = first.total.clamp(0, 5000);
    final rest = await Future.wait([
      for (var offset = size; offset < total; offset += size)
        getTournamentMatchesPage(tournamentId, categoryId: categoryId, limit: size, offset: offset),
    ]);
    for (final p in rest) {
      out.addAll(p.items);
    }
    return out;
  }

  /// Una página de partidos del torneo (para la lista con scroll infinito):
  /// los partidos de esa página y el total que hay con ese filtro.
  Future<({List<TournamentMatch> items, int total})> getTournamentMatchesPage(
    String tournamentId, {
    String? status,
    String? categoryId,
    /// "group" | "bracket": solo partidos de grupos o solo de llaves.
    String? stage,
    int limit = 20,
    int offset = 0,
  }) async {
    final raw = await _get(
      Endpoints.tournamentMatches(tournamentId),
      query: {
        if (status != null) "status": status,
        if (categoryId != null) "category": categoryId,
        if (stage != null) "stage": stage,
        "limit": limit.toString(),
        "offset": offset.toString(),
      },
    );
    final list = raw is Map<String, dynamic> ? (raw["matches"] as List? ?? const []) : raw as List;
    final items = list.map((e) => TournamentMatch.fromJson(e as Map<String, dynamic>)).toList();
    final total = raw is Map<String, dynamic> && raw["total"] is num ? (raw["total"] as num).toInt() : items.length;
    return (items: items, total: total);
  }

  Future<MatchDetail> getMatchDetail(String matchType, String matchId) async {
    final data =
        await _get(Endpoints.matchDetail(matchType, matchId))
            as Map<String, dynamic>;
    return MatchDetail.fromJson(data);
  }

  /// Varios partidos en una sola consulta ("Partidos guardados"). Devuelve
  /// solo los que existen, con clave "tipo:id". Si la consulta combinada
  /// falla (p. ej. el servidor todavía no tiene la ruta), los pide uno por
  /// uno como antes.
  Future<Map<String, MatchDetail>> getMatchDetails(
    List<(String, String)> items,
  ) async {
    if (items.isEmpty) return {};
    try {
      final data = await _get(
        Endpoints.matchDetails,
        query: {"ids": items.map((i) => "${i.$1}:${i.$2}").join(",")},
      ) as List;
      return {
        for (final j in data)
          "${j["match_type"]}:${j["id_match"]}":
              MatchDetail.fromJson(j as Map<String, dynamic>),
      };
    } catch (_) {
      final out = <String, MatchDetail>{};
      await Future.wait(items.map((i) async {
        try {
          out["${i.$1}:${i.$2}"] = await getMatchDetail(i.$1, i.$2);
        } catch (_) {}
      }));
      return out;
    }
  }

  Future<List<PlayerMatchHistoryItem>> getPlayerMatchHistory(
    String userId, {
    int limit = 15,
    int offset = 0,
  }) async {
    final data =
        await _get(
              Endpoints.userMatches(userId),
              query: {"limit": limit.toString(), if (offset > 0) "offset": offset.toString()},
            )
            as List;
    return data
        .map((e) => PlayerMatchHistoryItem.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  Future<List<PlayerAchievement>> getPlayerAchievements(String userId) async {
    final data = await _get(Endpoints.userAchievements(userId)) as List;
    return data
        .map((e) => PlayerAchievement.fromJson(e as Map<String, dynamic>))
        .toList();
  }
}
