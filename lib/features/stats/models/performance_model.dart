// "Mi juego › Rendimiento": lo que calcula el servidor con TODOS los partidos
// (GET /player/me/performance).

class WonLost {
  final int won;
  final int lost;
  const WonLost(this.won, this.lost);
  int get total => won + lost;

  factory WonLost.fromJson(dynamic j) {
    final m = (j as Map?) ?? const {};
    int n(dynamic v) => v is num ? v.toInt() : int.tryParse("$v") ?? 0;
    return WonLost(n(m["won"]), n(m["lost"]));
  }
}

class TournamentPerformance {
  final String id;
  final String name;
  final String eventDate;
  final int played;
  final int won;
  final int setsWon;
  final int setsLost;
  final int points;
  const TournamentPerformance({
    required this.id,
    required this.name,
    required this.eventDate,
    required this.played,
    required this.won,
    required this.setsWon,
    required this.setsLost,
    required this.points,
  });

  double get winRate => played == 0 ? 0 : won / played;

  factory TournamentPerformance.fromJson(Map<String, dynamic> j) {
    int n(dynamic v) => v is num ? v.toInt() : int.tryParse("$v") ?? 0;
    return TournamentPerformance(
      id: "${j["id_tournament"] ?? ""}",
      name: "${j["tournament_name"] ?? ""}",
      eventDate: "${j["event_date"] ?? ""}",
      played: n(j["played"]),
      won: n(j["won"]),
      setsWon: n(j["sets_won"]),
      setsLost: n(j["sets_lost"]),
      points: n(j["points"]),
    );
  }
}

class PlayerPerformance {
  final WonLost matches;
  final WonLost sets;
  /// Victorias sin ceder un set (2-0, 3-0).
  final int cleanWins;
  /// Partidos en que perdió el primer set: dados vuelta (won) y no (lost).
  final WonLost comeback;
  /// Partidos en que ganó el 1er set: cerrados (won) o dados vuelta (lost).
  final WonLost firstSetWon;
  /// Derrotas sin ganar un set (0-2, 0-3).
  final int cleanLosses;
  /// Partidos por formato: a 3, 5 y 7 sets.
  final Map<int, WonLost> formats;
  /// Finales de llave jugadas y podios (1°, 2° o 3°).
  final WonLost finals;
  final int podiums;
  /// Ganados tras ir perdiendo 0-2 (a 5) o 0-3 (a 7).
  final WonLost bigComeback;
  /// Últimos 5 resultados (true = ganó), el más reciente primero.
  final List<bool> recent;
  /// Sets que llegaron a 10-10.
  final WonLost deuce;
  /// Ganados con el rival bajo 5 / perdidos con uno mismo bajo 5.
  final WonLost crushing;
  /// Partidos que llegaron al último set (2-2 en a 5 sets, 1-1 en a 3).
  final WonLost decisive;
  final int elimGroups;
  final int elimBracket;
  final int champion;
  /// Últimos campeonatos, el más reciente primero.
  final List<TournamentPerformance> tournaments;

  const PlayerPerformance({
    required this.matches,
    required this.sets,
    this.cleanWins = 0,
    this.comeback = const WonLost(0, 0),
    this.firstSetWon = const WonLost(0, 0),
    this.cleanLosses = 0,
    this.formats = const {},
    this.finals = const WonLost(0, 0),
    this.podiums = 0,
    this.bigComeback = const WonLost(0, 0),
    required this.recent,
    required this.deuce,
    required this.crushing,
    required this.decisive,
    required this.elimGroups,
    required this.elimBracket,
    required this.champion,
    required this.tournaments,
  });

  factory PlayerPerformance.fromJson(Map<String, dynamic> j) {
    final e = (j["eliminations"] as Map?) ?? const {};
    int n(dynamic v) => v is num ? v.toInt() : int.tryParse("$v") ?? 0;
    return PlayerPerformance(
      matches: WonLost.fromJson(j["matches"]),
      sets: WonLost.fromJson(j["sets"]),
      cleanWins: n(j["clean_wins"]),
      comeback: WonLost.fromJson(j["comeback"]),
      firstSetWon: WonLost.fromJson(j["first_set_won"]),
      cleanLosses: n(j["clean_losses"]),
      formats: {
        for (final e in ((j["formats"] as Map?) ?? const {}).entries)
          if (int.tryParse("${e.key}") != null) int.parse("${e.key}"): WonLost.fromJson(e.value),
      },
      finals: WonLost.fromJson(j["finals"]),
      podiums: n(j["podiums"]),
      bigComeback: WonLost.fromJson(j["big_comeback"]),
      recent: [for (final r in (j["recent"] as List? ?? const [])) r == true],
      deuce: WonLost.fromJson(j["deuce"]),
      crushing: WonLost.fromJson(j["crushing"]),
      decisive: WonLost.fromJson(j["decisive"]),
      elimGroups: n(e["groups"]),
      elimBracket: n(e["bracket"]),
      champion: n(e["champion"]),
      tournaments: [
        for (final t in (j["tournaments"] as List? ?? const []))
          if (t is Map<String, dynamic>) TournamentPerformance.fromJson(t),
      ],
    );
  }
}
