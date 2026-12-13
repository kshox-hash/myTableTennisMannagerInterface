import "dart:convert";
import "package:myttmi/core/api/api_http.dart";

import "package:myttmi/core/constants/app_config.dart";
import "package:myttmi/core/helpers/endpoints.dart";
import "package:myttmi/core/storage/session_storage.dart";
import "package:myttmi/features/profile/models/profile_model.dart";

class ProfileApi {
  final String baseUrl;
  ProfileApi({String? baseUrl}) : baseUrl = baseUrl ?? AppConfig.baseUrl;

  Future<Map<String, String>> _authHeaders() async {
    final token = await SessionStorage().getToken();
    if (token == null || token.isEmpty) {
      throw Exception("Sin sesión (token vacío)");
    }
    return {
      "Content-Type": "application/json",
      "Authorization": "Bearer $token",
    };
  }

  Future<UserProfile> getMe() async {
    final uri = Uri.parse("$baseUrl${Endpoints.me}");
    final res = await apiHttp.get(uri, headers: await _authHeaders());

    if (res.statusCode != 200) {
      throw Exception("HTTP ${res.statusCode}: ${res.body}");
    }

    final decoded = jsonDecode(res.body) as Map<String, dynamic>;
    if (decoded["ok"] != true) {
      throw Exception(decoded["message"] ?? "Respuesta inválida");
    }

    return UserProfile.fromJson(decoded["data"] as Map<String, dynamic>);
  }

  Future<UserProfile> updateMe({
    String? firstName,
    String? lastName,
    String? gender,
    String? birthDate,
    String? country,
    // Mano y gomas: siempre se mandan (null = sin especificar), como la web.
    bool sendStyle = false,
    String? dominantHand,
    String? forehandRubber,
    String? backhandRubber,
  }) async {
    final uri = Uri.parse("$baseUrl${Endpoints.me}");
    final res = await apiHttp.patch(
      uri,
      headers: await _authHeaders(),
      body: jsonEncode({
        if (firstName != null) "first_name": firstName,
        if (lastName != null) "last_name": lastName,
        if (gender != null) "gender": gender,
        if (birthDate != null) "birth_date": birthDate,
        if (country != null) "country": country,
        if (sendStyle) "dominant_hand": dominantHand,
        if (sendStyle) "forehand_rubber": forehandRubber,
        if (sendStyle) "backhand_rubber": backhandRubber,
      }),
    );

    if (res.statusCode != 200) {
      throw Exception("HTTP ${res.statusCode}: ${res.body}");
    }

    final decoded = jsonDecode(res.body) as Map<String, dynamic>;
    if (decoded["ok"] != true) {
      throw Exception(decoded["message"] ?? "No se pudo actualizar el perfil");
    }

    return UserProfile.fromJson(decoded["data"] as Map<String, dynamic>);
  }

  /// Ponerse un marco (uno de los ganados) o sacárselo (null).
  Future<String?> setAvatarFrame(String? frame) async {
    final uri = Uri.parse("$baseUrl${Endpoints.avatarFrame}");
    final res = await apiHttp.put(uri, headers: await _authHeaders(), body: jsonEncode({"frame": frame}));
    final decoded = jsonDecode(res.body) as Map<String, dynamic>;
    if (res.statusCode != 200 || decoded["ok"] != true) {
      throw Exception(decoded["message"] ?? "No se pudo cambiar el marco");
    }
    return (decoded["data"] as Map<String, dynamic>?)?["avatar_frame"] as String?;
  }

  Future<PlayerStats> getStats() async {
    final uri = Uri.parse("$baseUrl${Endpoints.myStats}");
    final res = await apiHttp.get(uri, headers: await _authHeaders());

    if (res.statusCode != 200) {
      throw Exception("HTTP ${res.statusCode}: ${res.body}");
    }

    final decoded = jsonDecode(res.body) as Map<String, dynamic>;
    if (decoded["ok"] != true) {
      throw Exception(decoded["message"] ?? "Respuesta inválida");
    }

    return PlayerStats.fromJson(decoded["data"] as Map<String, dynamic>?);
  }

  Future<PublicPlayerProfile> getPublicProfile(String userId) async {
    final uri = Uri.parse("$baseUrl${Endpoints.userProfile(userId)}");
    final res = await apiHttp.get(uri, headers: await _authHeaders());

    if (res.statusCode != 200) {
      throw Exception("HTTP ${res.statusCode}: ${res.body}");
    }

    final decoded = jsonDecode(res.body) as Map<String, dynamic>;
    if (decoded["ok"] != true) {
      throw Exception(decoded["message"] ?? "Respuesta inválida");
    }

    return PublicPlayerProfile.fromJson(decoded["data"] as Map<String, dynamic>);
  }

  /// Edad del jugador (solo los años; la fecha no se publica), o null si no
  /// la puso o no se pudo leer.
  Future<int?> getPublicAge(String userId) async {
    try {
      final res = await apiHttp.get(Uri.parse("$baseUrl${Endpoints.publicPlayerCard(userId)}"), headers: await _authHeaders());
      if (res.statusCode != 200) return null;
      final data = (jsonDecode(res.body) as Map<String, dynamic>)["data"] as Map<String, dynamic>?;
      return (data?["age"] as num?)?.toInt();
    } catch (_) {
      return null;
    }
  }

  /// Jugador por su correo exacto (buscador del menú, como la web).
  Future<String> lookupByEmail(String email) async {
    final uri = Uri.parse("$baseUrl${Endpoints.lookupPlayerByEmail}").replace(queryParameters: {"email": email});
    final res = await apiHttp.get(uri, headers: await _authHeaders());
    final decoded = jsonDecode(res.body) as Map<String, dynamic>;
    if (res.statusCode != 200) throw Exception(decoded["message"] ?? "No se pudo buscar el jugador.");
    return (decoded["data"]["id_user"]).toString();
  }

  /// "Buscar jugador": por nombre, apellido o correo exacto (sin correos en la respuesta).
  Future<List<({String id, String name, String? club, String? avatarUrl})>> findPlayers(String q) async {
    final uri = Uri.parse("$baseUrl${Endpoints.findPlayers}").replace(queryParameters: {"q": q});
    final res = await apiHttp.get(uri, headers: await _authHeaders());
    final decoded = jsonDecode(res.body) as Map<String, dynamic>;
    if (res.statusCode != 200) throw Exception(decoded["message"] ?? "No se pudo buscar.");
    return [
      for (final r in (decoded["data"] as List).cast<Map<String, dynamic>>())
        (
          id: r["id_user"].toString(),
          name: "${r["first_name"] ?? ""} ${r["last_name"] ?? ""}".trim(),
          club: r["club_name"] as String?,
          avatarUrl: r["avatar_url"] as String?,
        ),
    ];
  }

  /// Elimina la cuenta: el servidor borra los datos personales (nombre,
  /// email, foto, ficha) y deja los resultados de partidos anónimos.
  Future<void> deleteAccount() async {
    final uri = Uri.parse("$baseUrl${Endpoints.me}");
    final res = await apiHttp.delete(uri, headers: await _authHeaders());
    if (res.statusCode != 200) {
      throw Exception("HTTP ${res.statusCode}: ${res.body}");
    }
  }
}
