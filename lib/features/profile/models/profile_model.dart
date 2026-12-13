import "package:myttmi/core/ui/avatar_cache.dart";
import "package:myttmi/core/helpers/json_parse.dart";
class UserProfile {
  final String idUser;
  final String email;
  final String role; // "admin" | "player"
  final DateTime? createdAt;
  final String? firstName;
  final String? lastName;
  final String? gender; // "male" | "female" | "other"
  final String? club;
  /// Lo aceptó un club con administrador (sello de verificado).
  final bool clubVerified;
  final DateTime? birthDate;
  final String? country;
  /// Foto subida por el jugador (null = usar el avatar generado).
  final String? avatarUrl;
  /// Marco de avatar puesto (id, ej. "cordillera") y los que ganó.
  /// No es final: "Mis marcos" lo cambia sin recargar el perfil.
  String? avatarFrame;
  final List<String> avatarFramesOwned;
  /// "right-handed" | "left-handed" (como la web).
  final String? dominantHand;
  /// smooth | short_pips | medium_pips | long_pips | antispin
  final String? forehandRubber;
  final String? backhandRubber;

  static const handLabels = {"right-handed": "Diestro", "left-handed": "Zurdo"};
  static const rubberLabels = {
    "smooth": "Lisa",
    "short_pips": "Poro corto",
    "medium_pips": "Poro medio",
    "long_pips": "Poro largo",
    "antispin": "Antitop",
  };

  UserProfile({
    required this.idUser,
    required this.email,
    required this.role,
    required this.createdAt,
    this.firstName,
    this.lastName,
    this.gender,
    this.club,
    this.clubVerified = false,
    this.birthDate,
    this.country,
    this.avatarUrl,
    this.avatarFrame,
    this.avatarFramesOwned = const [],
    this.dominantHand,
    this.forehandRubber,
    this.backhandRubber,
  });

  String get displayName {
    final joined = [firstName, lastName].where((s) => (s ?? "").trim().isNotEmpty).join(" ");
    return joined.isNotEmpty ? joined : email;
  }

  int? get age {
    final b = birthDate;
    if (b == null) return null;
    final now = DateTime.now();
    var years = now.year - b.year;
    if (now.month < b.month || (now.month == b.month && now.day < b.day)) years--;
    return years;
  }

  factory UserProfile.fromJson(Map<String, dynamic> json) {
    AvatarCache.rememberRow(json);
    DateTime? parseDate(dynamic v) {
      if (v == null) return null;
      return DateTime.tryParse(v.toString());
    }

    return UserProfile(
      idUser: (json["id_user"] ?? "").toString(),
      email: (json["email"] ?? "").toString(),
      role: (json["role"] ?? "player").toString().toLowerCase(),
      createdAt: parseDate(json["created_at"]),
      firstName: json["first_name"] as String?,
      lastName: json["last_name"] as String?,
      gender: json["gender"] as String?,
      club: json["club_name"] as String?,
      clubVerified: json["club_verified"] == true,
      birthDate: parseDate(json["birth_date"]),
      country: json["country"] as String?,
      avatarUrl: json["avatar_url"] as String?,
      avatarFrame: json["avatar_frame"] as String?,
      avatarFramesOwned: (json["avatar_frames_owned"] as List?)?.map((e) => e.toString()).toList() ?? const [],
      dominantHand: json["dominant_hand"] as String?,
      forehandRubber: json["forehand_rubber"] as String?,
      backhandRubber: json["backhand_rubber"] as String?,
    );
  }
}

class PlayerStats {
  final int matchesPlayed;
  final int matchesWon;
  final int matchesLost;
  final int setsWon;
  final int setsLost;

  PlayerStats({
    required this.matchesPlayed,
    required this.matchesWon,
    required this.matchesLost,
    required this.setsWon,
    required this.setsLost,
  });

  double get winRate => matchesPlayed == 0 ? 0 : matchesWon / matchesPlayed;

  factory PlayerStats.fromJson(Map<String, dynamic>? json) {
    return PlayerStats(
      matchesPlayed: intOrDefault(json?["matches_played"]),
      matchesWon: intOrDefault(json?["matches_won"]),
      matchesLost: intOrDefault(json?["matches_lost"]),
      setsWon: intOrDefault(json?["sets_won"]),
      setsLost: intOrDefault(json?["sets_lost"]),
    );
  }
}

class PublicPlayerProfile {
  final String idUser;
  final String displayName;
  final String? club;
  final String? gender;
  final String? avatarUrl;
  final String? avatarFrame;
  /// Su club tiene administrador (sello azul al lado del club).
  final bool clubVerified;
  final String? country;
  final String? region;
  final String? dominantHand;
  final String? forehandRubber;
  final String? backhandRubber;
  final DateTime? memberSince;
  final PlayerStats stats;
  final int tournamentsCount;

  PublicPlayerProfile({
    required this.idUser,
    required this.displayName,
    this.club,
    this.gender,
    this.avatarUrl,
    this.avatarFrame,
    this.clubVerified = false,
    this.country,
    this.region,
    this.dominantHand,
    this.forehandRubber,
    this.backhandRubber,
    this.memberSince,
    required this.stats,
    this.tournamentsCount = 0,
  });

  factory PublicPlayerProfile.fromJson(Map<String, dynamic> json) {
    AvatarCache.rememberRow(json);
    final first = (json["first_name"] as String?)?.trim();
    final last = (json["last_name"] as String?)?.trim();
    final joined = [first, last].where((s) => s != null && s.isNotEmpty).join(" ");

    return PublicPlayerProfile(
      idUser: (json["id_user"] ?? "").toString(),
      displayName: joined.isNotEmpty ? joined : "Jugador",
      club: json["club_name"] as String?,
      gender: json["gender"] as String?,
      avatarUrl: json["avatar_url"] as String?,
      avatarFrame: json["avatar_frame"] as String?,
      clubVerified: json["club_verified"] == true,
      country: json["country"] as String?,
      region: json["region"] as String?,
      dominantHand: json["dominant_hand"] as String?,
      forehandRubber: json["forehand_rubber"] as String?,
      backhandRubber: json["backhand_rubber"] as String?,
      memberSince: DateTime.tryParse("${json["member_since"] ?? ""}"),
      stats: PlayerStats.fromJson(json["stats"] as Map<String, dynamic>?),
      tournamentsCount: int.tryParse("${json["tournaments_count"] ?? 0}") ?? 0,
    );
  }
}
