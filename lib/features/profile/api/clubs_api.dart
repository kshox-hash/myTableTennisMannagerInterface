import "dart:convert";
import "package:myttmi/core/api/api_http.dart";

import "package:myttmi/core/constants/app_config.dart";
import "package:myttmi/core/helpers/endpoints.dart";
import "package:myttmi/core/storage/session_storage.dart";
import "package:myttmi/features/profile/models/club_model.dart";

// Selector de club (registro y Perfil) — pedir unirse manda una solicitud
// al admin dueño del club, no asigna el club directo. Mismo mecanismo que
// myttmi-web (ver features/profile/api/clubsApi.ts ahí).
class ClubsApi {
  final String baseUrl;
  ClubsApi({String? baseUrl}) : baseUrl = baseUrl ?? AppConfig.baseUrl;

  // El listado es público (sin login) — tiene que poder verse en el
  // registro, antes de que exista sesión. Si hay token igual se manda,
  // no hace daño.
  Future<Map<String, String>> _headers() async {
    final token = await SessionStorage().getToken();
    final headers = {"Content-Type": "application/json"};
    if (token != null && token.isNotEmpty) headers["Authorization"] = "Bearer $token";
    return headers;
  }

  /// Cuota y pagos del socio con su club. null si no tiene club o si el
  /// dueño no activó "Mostrar a los socios su historial de pagos".
  Future<MyClubPayments?> getMyPayments() async {
    final uri = Uri.parse("$baseUrl${Endpoints.clubs}/me/payments");
    final res = await apiHttp.get(uri, headers: await _headers()).timeout(const Duration(seconds: 60));
    if (res.statusCode != 200) throw Exception("HTTP ${res.statusCode}: ${res.body}");
    final decoded = jsonDecode(res.body) as Map<String, dynamic>;
    final data = decoded["data"];
    return data == null ? null : MyClubPayments.fromJson(data as Map<String, dynamic>);
  }

  Future<List<PublicClub>> list() async {
    final uri = Uri.parse("$baseUrl${Endpoints.clubs}");
    final res = await apiHttp.get(uri, headers: await _headers()).timeout(const Duration(seconds: 60));

    if (res.statusCode != 200) {
      throw Exception("HTTP ${res.statusCode}: ${res.body}");
    }
    final decoded = jsonDecode(res.body) as Map<String, dynamic>;
    if (decoded["ok"] != true) {
      throw Exception(decoded["message"] ?? "No se pudo cargar la lista de clubes");
    }
    final data = decoded["data"] as List<dynamic>? ?? [];
    return data.map((e) => PublicClub.fromJson(e as Map<String, dynamic>)).toList();
  }

  Future<MyClubRequest?> getMyRequest() async {
    final uri = Uri.parse("$baseUrl${Endpoints.clubMyRequest}");
    final res = await apiHttp.get(uri, headers: await _headers()).timeout(const Duration(seconds: 60));

    if (res.statusCode != 200) {
      throw Exception("HTTP ${res.statusCode}: ${res.body}");
    }
    final decoded = jsonDecode(res.body) as Map<String, dynamic>;
    if (decoded["ok"] != true) {
      throw Exception(decoded["message"] ?? "No se pudo cargar la solicitud");
    }
    final data = decoded["data"];
    if (data == null) return null;
    return MyClubRequest.fromJson(data as Map<String, dynamic>);
  }

  /// true = quedó en el club al tiro (sin administrador que apruebe).
  Future<bool> requestJoin(String idClub) async {
    final uri = Uri.parse("$baseUrl${Endpoints.clubJoin(idClub)}");
    final res = await apiHttp.post(uri, headers: await _headers()).timeout(const Duration(seconds: 60));

    if (res.statusCode != 201 && res.statusCode != 200) {
      final decoded = jsonDecode(res.body) as Map<String, dynamic>?;
      throw Exception(decoded?["message"] ?? "No se pudo enviar la solicitud");
    }
    final data = (jsonDecode(res.body) as Map<String, dynamic>)["data"];
    return data is Map && data["joined"] == true;
  }

  /// Salir del club actual.
  Future<void> leaveMyClub() async {
    final uri = Uri.parse("$baseUrl${Endpoints.clubMyMembership}");
    final res = await apiHttp.delete(uri, headers: await _headers()).timeout(const Duration(seconds: 60));
    if (res.statusCode != 200) {
      final decoded = jsonDecode(res.body) as Map<String, dynamic>?;
      throw Exception(decoded?["message"] ?? "No se pudo salir del club");
    }
  }

  Future<void> cancelMyRequest() async {
    final uri = Uri.parse("$baseUrl${Endpoints.clubMyRequest}");
    final res = await apiHttp.delete(uri, headers: await _headers()).timeout(const Duration(seconds: 60));

    if (res.statusCode != 200) {
      final decoded = jsonDecode(res.body) as Map<String, dynamic>?;
      throw Exception(decoded?["message"] ?? "No se pudo cancelar la solicitud");
    }
  }
}
