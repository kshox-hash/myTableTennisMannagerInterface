import "package:myttmi/core/ui/avatar_cache.dart";
import "package:myttmi/core/helpers/text_format.dart";
import "package:myttmi/core/helpers/json_parse.dart";
import "package:myttmi/features/player/models/player_category_view_model.dart";
import "package:myttmi/features/referee/match_cards.dart";

class TournamentMatch {
  final String idMatch;
  final String matchType; // group | bracket
  final String idCategory;
  final String categoryType;
  final String categoryRange;
  final String? groupName;
  final int? round;
  final int? totalRounds;
  final int matchNumber;
  final String player1Id;
  final String player1Name;
  final String? player1Club;
  final String player2Id;
  final String player2Name;
  final String? player2Club;
  final String status;
  final int setsPlayer1;
  final int setsPlayer2;
  final String? winnerId;
  /// Motivo de un W.O. (no_show | injury | retired | disqualified) — ver walkoverText.
  final String? resultReason;
  final String? playedAt;
  final int? tableNumber;
  final int? playedTableNumber;
  final int? nextRound;
  final int? nextMatchNumber;
  final int? nextMatchSlot;
  /// Puntos de cada set: (jugador 1, jugador 2). Vacío si no se cargaron.
  final List<(int, int)> setScores;

  TournamentMatch({
    required this.idMatch,
    required this.matchType,
    required this.idCategory,
    required this.categoryType,
    required this.categoryRange,
    this.groupName,
    this.round,
    this.totalRounds,
    required this.matchNumber,
    required this.player1Id,
    required this.player1Name,
    this.player1Club,
    required this.player2Id,
    required this.player2Name,
    this.player2Club,
    required this.status,
    required this.setsPlayer1,
    required this.setsPlayer2,
    this.winnerId,
    this.resultReason,
    this.playedAt,
    this.tableNumber,
    this.playedTableNumber,
    this.nextRound,
    this.nextMatchNumber,
    this.nextMatchSlot,
    this.setScores = const [],
  });

  String get categoryLabel =>
      categoryRange.trim().isEmpty || categoryRange == "General"
      ? categoryType
      : "$categoryType $categoryRange";

  factory TournamentMatch.fromJson(Map<String, dynamic> json) {
    AvatarCache.rememberRow(json);
    return TournamentMatch(
      idMatch: (json["id_match"] ?? "").toString(),
      matchType: (json["match_type"] ?? "group").toString(),
      idCategory: (json["id_category"] ?? "").toString(),
      categoryType: (json["category_type"] ?? "").toString(),
      categoryRange: (json["category_range"] ?? "").toString(),
      groupName: json["group_name"] as String?,
      round: intOrNull(json["round"]),
      totalRounds: intOrNull(json["total_rounds"]),
      matchNumber: intOrDefault(json["match_number"]),
      player1Id: (json["player1_id"] ?? "").toString(),
      player1Name: (json["player1_name"] ?? "Por definir").toString(),
      player1Club: json["player1_club"] as String?,
      player2Id: (json["player2_id"] ?? "").toString(),
      player2Name: (json["player2_name"] ?? "Por definir").toString(),
      player2Club: json["player2_club"] as String?,
      status: (json["status"] ?? "scheduled").toString(),
      setsPlayer1: intOrDefault(json["sets_player1"]),
      setsPlayer2: intOrDefault(json["sets_player2"]),
      winnerId: json["winner_id"] as String?,
      resultReason: json["result_reason"] as String?,
      playedAt: json["played_at"] as String?,
      tableNumber: intOrNull(json["table_number"]),
      playedTableNumber: intOrNull(json["played_table_number"]),
      nextRound: intOrNull(json["next_round"]),
      nextMatchNumber: intOrNull(json["next_match_number"]),
      nextMatchSlot: intOrNull(json["next_match_slot"]),
      setScores: [
        if (json["set_scores"] is List)
          for (final e in json["set_scores"] as List)
            if (e is Map && e["p1"] != null && e["p2"] != null)
              (intOrDefault(e["p1"]), intOrDefault(e["p2"])),
      ],
    );
  }
}

class MatchDetail {
  final String idMatch;
  final String matchType;
  final String tournamentName;
  final String categoryType;
  final String categoryRange;
  final String? groupName;
  final int? round;
  final int? totalRounds;
  final int matchNumber;
  final int bestOfSets;
  /// Puntos para ganar un set: 11, o 21 en el formato "1 set a 21" (078).
  final int pointsPerSet;
  final String? player1Id;
  final String player1Name;
  final String? player1Club;
  final String? player1AvatarUrl;
  final String? player1AvatarFrame;
  final String? player2Id;
  final String player2Name;
  final String? player2Club;
  final String? player2AvatarUrl;
  final String? player2AvatarFrame;
  final String? winnerId;
  /// Motivo de un W.O. (no_show | injury | retired | disqualified) — ver walkoverText.
  final String? resultReason;
  final int setsPlayer1;
  final int setsPlayer2;
  final List<SetScore>? setScores;
  final String status;
  final String? playedAt;
  final int? tableNumber;
  final int? playedTableNumber;
  final String? refereeName;
  /// Árbitro asignado (la pantalla de árbitro revisa si sigue siendo uno).
  final String? refereeId;
  /// Tarjetas mostradas por el árbitro (amarilla, amarilla+roja, roja).
  final List<MatchCard> cards;
  /// Tiempo muerto en curso (en vivo).
  final LiveTimeout? liveTimeout;
  final int? player1Seed;
  final int? player2Seed;

  MatchDetail({
    required this.idMatch,
    required this.matchType,
    required this.tournamentName,
    required this.categoryType,
    required this.categoryRange,
    this.groupName,
    this.round,
    this.totalRounds,
    required this.matchNumber,
    required this.bestOfSets,
    this.pointsPerSet = 11,
    this.player1Id,
    required this.player1Name,
    this.player1Club,
    this.player1AvatarUrl,
    this.player1AvatarFrame,
    this.player2Id,
    required this.player2Name,
    this.player2Club,
    this.player2AvatarUrl,
    this.player2AvatarFrame,
    this.winnerId,
    this.resultReason,
    required this.setsPlayer1,
    required this.setsPlayer2,
    this.setScores,
    required this.status,
    this.playedAt,
    this.tableNumber,
    this.playedTableNumber,
    this.refereeName,
    this.refereeId,
    this.cards = const [],
    this.liveTimeout,
    this.player1Seed,
    this.player2Seed,
  });

  String get categoryLabel =>
      categoryRange.trim().isEmpty || categoryRange == "General"
      ? categoryType
      : "$categoryType $categoryRange";

  factory MatchDetail.fromJson(Map<String, dynamic> json) {
    AvatarCache.rememberRow(json);
    return MatchDetail(
      idMatch: (json["id_match"] ?? "").toString(),
      matchType: (json["match_type"] ?? "group").toString(),
      tournamentName: prettyTitle((json["tournament_name"] ?? "").toString()),
      categoryType: (json["category_type"] ?? "").toString(),
      categoryRange: (json["category_range"] ?? "").toString(),
      groupName: json["group_name"] as String?,
      round: intOrNull(json["round"]),
      totalRounds: intOrNull(json["total_rounds"]),
      matchNumber: intOrDefault(json["match_number"]),
      bestOfSets: intOrDefault(json["best_of_sets"], 3),
      pointsPerSet: intOrDefault(json["points_per_set"], 11),
      player1Id: json["player1_id"] as String?,
      player1Name: (json["player1_name"] ?? "Por definir").toString(),
      player1Club: json["player1_club"] as String?,
      player1AvatarUrl: json["player1_avatar_url"] as String?,
      player1AvatarFrame: json["player1_avatar_frame"] as String?,
      player2Id: json["player2_id"] as String?,
      player2Name: (json["player2_name"] ?? "Por definir").toString(),
      player2Club: json["player2_club"] as String?,
      player2AvatarUrl: json["player2_avatar_url"] as String?,
      player2AvatarFrame: json["player2_avatar_frame"] as String?,
      winnerId: json["winner_id"] as String?,
      resultReason: json["result_reason"] as String?,
      setsPlayer1: intOrDefault(json["sets_player1"]),
      setsPlayer2: intOrDefault(json["sets_player2"]),
      setScores: setScoresFromJson(json["set_scores"]),
      status: (json["status"] ?? "").toString(),
      playedAt: json["played_at"] as String?,
      tableNumber: intOrNull(json["table_number"]),
      playedTableNumber: intOrNull(json["played_table_number"]),
      refereeName: json["referee_name"] as String?,
      refereeId: json["referee_id"] as String?,
      cards: MatchCard.parse(json["cards"]),
      liveTimeout: LiveTimeout.parse(json["live_timeout"]),
      player1Seed: intOrNull(json["seed1"]),
      player2Seed: intOrNull(json["seed2"]),
    );
  }
}

class PlayerMatchHistoryItem {
  final String idMatch;
  final String matchType;
  final String tournamentName;
  final String categoryType;
  final String categoryRange;
  final String? groupName;
  final int? round;
  final int? totalRounds;
  final String player1Id;
  final String player1Name;
  final String player2Id;
  final String player2Name;
  final String? opponentClub;
  final String status;
  final int setsPlayer1;
  final int setsPlayer2;
  final String? winnerId;
  /// Motivo de un W.O. (no_show | injury | retired | disqualified) — ver walkoverText.
  final String? resultReason;
  final String? playedAt;

  PlayerMatchHistoryItem({
    required this.idMatch,
    required this.matchType,
    required this.tournamentName,
    required this.categoryType,
    required this.categoryRange,
    this.groupName,
    this.round,
    this.totalRounds,
    required this.player1Id,
    required this.player1Name,
    required this.player2Id,
    required this.player2Name,
    this.opponentClub,
    required this.status,
    required this.setsPlayer1,
    required this.setsPlayer2,
    this.winnerId,
    this.resultReason,
    this.playedAt,
  });

  String get categoryLabel =>
      categoryRange.trim().isEmpty || categoryRange == "General"
      ? categoryType
      : "$categoryType $categoryRange";

  factory PlayerMatchHistoryItem.fromJson(Map<String, dynamic> json) {
    AvatarCache.rememberRow(json);
    return PlayerMatchHistoryItem(
      idMatch: (json["id_match"] ?? "").toString(),
      matchType: (json["match_type"] ?? "group").toString(),
      tournamentName: prettyTitle((json["tournament_name"] ?? "").toString()),
      categoryType: (json["category_type"] ?? "").toString(),
      categoryRange: (json["category_range"] ?? "").toString(),
      groupName: json["group_name"] as String?,
      round: intOrNull(json["round"]),
      totalRounds: intOrNull(json["total_rounds"]),
      player1Id: (json["player1_id"] ?? "").toString(),
      player1Name: (json["player1_name"] ?? "").toString(),
      player2Id: (json["player2_id"] ?? "").toString(),
      player2Name: (json["player2_name"] ?? "").toString(),
      opponentClub: json["opponent_club"] as String?,
      status: (json["status"] ?? "").toString(),
      setsPlayer1: intOrDefault(json["sets_player1"]),
      setsPlayer2: intOrDefault(json["sets_player2"]),
      winnerId: json["winner_id"] as String?,
      resultReason: json["result_reason"] as String?,
      playedAt: json["played_at"] as String?,
    );
  }
}
