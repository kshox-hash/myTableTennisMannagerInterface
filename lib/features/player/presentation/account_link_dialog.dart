import "dart:convert";

import "package:flutter/material.dart";
import "package:myttmi/core/api/api_http.dart";
import "package:myttmi/core/constants/app_colors.dart";
import "package:myttmi/core/constants/app_config.dart";
import "package:myttmi/core/constants/app_typography.dart";
import "package:myttmi/core/helpers/endpoints.dart";
import "package:myttmi/core/helpers/text_format.dart";
import "package:myttmi/core/storage/session_storage.dart";
import "package:myttmi/core/ui/app_button.dart";
import "package:myttmi/core/ui/app_toast.dart";
import "package:myttmi/features/tournament/api/tournament_api.dart";

/// "¿Eres tú?": la mesa de control quiere enlazar a un inscrito a mano con
/// esta cuenta. No se enlaza nada hasta que el dueño de la cuenta acepta.
/// Sale al abrir la app, al volver a ella o al llegar el aviso; cerrarla la
/// deja para después (vuelve a salir al tocar la notificación).
class AccountLinks {
  AccountLinks._();

  static bool _busy = false;
  static final Set<String> _postponed = {};

  static Uri _uri([String? id]) => Uri.parse("${AppConfig.baseUrl}${Endpoints.myAccountLinks}${id == null ? "" : "/$id"}");

  static Future<Map<String, String>> _headers() async {
    final token = await SessionStorage().getToken();
    return {
      "Content-Type": "application/json",
      if (token != null && token.isNotEmpty) "Authorization": "Bearer $token",
    };
  }

  /// Cambió de cuenta: lo que se dejó para después era de la otra.
  static void reset() => _postponed.clear();

  /// [force]: la abrió el jugador desde la notificación.
  static Future<void> check(BuildContext context, {bool force = false}) async {
    if (_busy) return;
    _busy = true;
    try {
      if (force) _postponed.clear();
      final res = await apiHttp.get(_uri(), headers: await _headers()).timeout(const Duration(seconds: 20));
      if (res.statusCode != 200) return;
      final rows = ((jsonDecode(res.body) as Map<String, dynamic>)["data"] as List? ?? const []).cast<Map<String, dynamic>>();
      if (force && rows.isEmpty && context.mounted) {
        showToast(context, "Esta solicitud ya fue respondida o cancelada.", error: true);
      }
      for (final r in rows) {
        if (_postponed.contains(r["id_request"].toString())) continue;
        if (!context.mounted) return;
        final answered = await showDialog<bool>(context: context, builder: (_) => _AccountLinkDialog(request: r));
        if (answered != true) _postponed.add(r["id_request"].toString());
      }
    } catch (_) {
      // Sin señal: se reintenta en el próximo aviso o al volver a la app.
    } finally {
      _busy = false;
    }
  }

  /// Cómo quedó la solicitud y si ya se había respondido en otro dispositivo.
  static Future<(bool linked, bool already)> _answer(String id, bool accept) async {
    final res = await apiHttp
        .post(_uri(id), headers: await _headers(), body: jsonEncode({"accept": accept}))
        .timeout(const Duration(seconds: 30));
    Map<String, dynamic>? j;
    try {
      j = jsonDecode(res.body) as Map<String, dynamic>;
    } catch (_) {}
    if (res.statusCode != 200) {
      final message = (j?["message"] ?? "No se pudo responder").toString();
      // Cancelada o ya no existe: no queda nada que responder.
      if (res.statusCode == 404 || !await _isPending(id)) throw _Gone(message);
      throw Exception(message);
    }
    final data = j?["data"] as Map<String, dynamic>?;
    return (data == null ? accept : data["status"] == "accepted", data?["already"] == true);
  }

  static Future<bool> _isPending(String id) async {
    try {
      final res = await apiHttp.get(_uri(), headers: await _headers()).timeout(const Duration(seconds: 20));
      final rows = (jsonDecode(res.body) as Map<String, dynamic>)["data"] as List? ?? const [];
      return rows.any((r) => (r as Map)["id_request"].toString() == id);
    } catch (_) {
      return true;
    }
  }
}

class _Gone implements Exception {
  final String message;
  _Gone(this.message);
}

class _AccountLinkDialog extends StatefulWidget {
  final Map<String, dynamic> request;
  const _AccountLinkDialog({required this.request});

  @override
  State<_AccountLinkDialog> createState() => _AccountLinkDialogState();
}

class _AccountLinkDialogState extends State<_AccountLinkDialog> {
  bool _sending = false;
  String? _error;

  Future<void> _reply(bool accept) async {
    setState(() {
      _sending = true;
      _error = null;
    });
    try {
      final (linked, already) = await AccountLinks._answer(widget.request["id_request"].toString(), accept);
      if (!mounted) return;
      // Vale la primera respuesta: si fue en otro dispositivo, se dice cómo quedó.
      showToast(
        context,
        already
            ? (linked
                ? "Ya respondiste desde otro dispositivo: tu cuenta quedó enlazada."
                : "Ya respondiste desde otro dispositivo: dijiste que no eres tú.")
            : (linked ? "Listo: ya puedes ver tu grupo y tus partidos." : "Le avisamos a la mesa que no eres tú."),
      );
      // El Inicio se recarga entero: aparecen el grupo y los partidos.
      if (linked) TournamentApi.enrollmentsChanged.value++;
      Navigator.pop(context, true);
    } on _Gone catch (e) {
      if (!mounted) return;
      showToast(context, e.message, error: true);
      Navigator.pop(context, true);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _sending = false;
        _error = e.toString().replaceFirst("Exception: ", "");
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final r = widget.request;
    final categories = (r["categories"] as List? ?? const []).map((e) => e.toString());
    final detail = [...categories, if (r["club_name"] != null) r["club_name"].toString()].join(" · ");
    final muted = TextStyle(fontFamily: AppTypography.body, fontSize: 13.5, height: 1.4, color: AppColors.scorifyTextMuted);
    return Dialog(
      backgroundColor: AppColors.isLight ? Colors.white : const Color(0xFF193139),
      insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 24),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 400),
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 14, 20, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(children: [
                Expanded(
                  child: Text("¿Eres tú?",
                      style: TextStyle(fontFamily: AppTypography.display, fontSize: 20, fontWeight: FontWeight.w800, color: AppColors.scorifyText)),
                ),
                IconButton(
                  onPressed: _sending ? null : () => Navigator.pop(context, false),
                  icon: Icon(Icons.close_rounded, color: AppColors.scorifyTextMuted),
                  tooltip: "Responder después",
                ),
              ]),
              Text("La mesa de control de ${prettyTitle((r["tournament_name"] ?? "").toString())} quiere enlazar a este jugador con tu cuenta:", style: muted),
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                decoration: BoxDecoration(color: AppColors.scorifySurface3.withValues(alpha: 0.6), borderRadius: BorderRadius.circular(14)),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text((r["walkin_name"] ?? "").toString(),
                      style: TextStyle(fontFamily: AppTypography.display, fontSize: 18, fontWeight: FontWeight.w800, color: AppColors.scorifyInk)),
                  if (detail.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 2), child: Text(detail, style: muted)),
                ]),
              ),
              const SizedBox(height: 12),
              Text("Si aceptas, su grupo, sus partidos y sus resultados en este campeonato quedan en tu cuenta. Si no eres tú, recházala.",
                  style: muted.copyWith(fontSize: 12.5)),
              if (_error != null) ...[
                const SizedBox(height: 10),
                Text(_error!, style: muted.copyWith(fontWeight: FontWeight.w600, color: AppColors.scorifyNegative)),
              ],
              const SizedBox(height: 18),
              AppButton(label: "Sí, soy yo", height: 46, onPressed: _sending ? null : () => _reply(true)),
              const SizedBox(height: 8),
              AppButton.outline(label: "No soy yo", height: 46, onPressed: _sending ? null : () => _reply(false)),
            ],
          ),
        ),
      ),
    );
  }
}
