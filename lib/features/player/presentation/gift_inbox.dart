import "dart:convert";

import "package:flutter/material.dart";
import "package:myttmi/core/api/api_http.dart";
import "package:myttmi/core/constants/app_config.dart";
import "package:myttmi/core/helpers/endpoints.dart";
import "package:myttmi/core/storage/session_storage.dart";
import "package:myttmi/core/ui/avatar_frames.dart";
import "package:myttmi/core/ui/gift_reveal.dart";
import "package:myttmi/core/ui/user_avatar.dart";
import "package:myttmi/features/profile/api/profile_api.dart";
import "package:myttmi/features/shell/app_shell.dart" show CurrentUser;

/// Regalo de un marco de avatar: la caja y, al abrirla, tu foto con el marco.
/// Queda en "Mis marcos"; ponérselo lo decide el jugador. [onOpen] avisa al
/// servidor que se abrió (los regalos del campeonato ya vienen entregados).
Future<void> showFrameGift(BuildContext context, AvatarFrame frame, String frameId, {Future<void> Function()? onOpen}) async {
  final me = await SessionStorage().getUserId();
  if (!context.mounted) return;
  // Se guarda al tocar la caja; si falló (sin señal), se reintenta al elegir.
  Future<void>? saved;
  Future<void> save() async {
    if (onOpen == null) return;
    final f = saved ??= onOpen();
    try {
      await f;
    } catch (_) {
      if (saved == f) saved = null;
      rethrow;
    }
  }

  await GiftReveal.show(
    context,
    title: "¡Te ganaste el marco ${frame.name}!",
    message: "Lo guardamos en Mi perfil → Mis marcos. Póntelo cuando quieras.",
    item: (size) => FramedAvatar(frame: frame, size: size, avatar: (s) => UserAvatar(userId: me, size: s)),
    onOpen: () => save().catchError((_) {}),
    primaryLabel: "Ponérmelo ahora",
    onPrimary: () async {
      await save();
      await ProfileApi().setAvatarFrame(frameId);
    },
    secondaryLabel: "Guardar",
    onSecondary: save,
  );
  // El Inicio y Mi perfil se ponen al día solos.
  try {
    CurrentUser.me.value = await ProfileApi().getMe();
  } catch (_) {}
  GiftInbox.framesChanged.value++;
}

/// Regalos que mandó el superadmin: la caja sale sola al abrir la app, al
/// volver a ella o al llegar el aviso. Si hay varios, uno después del otro.
class GiftInbox {
  GiftInbox._();

  static bool _busy = false;

  /// Cambió el marco puesto o los ganados desde la caja del regalo.
  static final framesChanged = ValueNotifier<int>(0);

  static Uri _uri([String tail = ""]) => Uri.parse("${AppConfig.baseUrl}${Endpoints.myGifts}$tail");

  static Future<Map<String, String>> _headers() async {
    final token = await SessionStorage().getToken();
    return {
      "Content-Type": "application/json",
      if (token != null && token.isNotEmpty) "Authorization": "Bearer $token",
    };
  }

  /// Devuelve si mostró alguno.
  static Future<bool> check(BuildContext context) async {
    if (_busy) return false;
    _busy = true;
    var shown = false;
    try {
      final res = await apiHttp.get(_uri(), headers: await _headers()).timeout(const Duration(seconds: 20));
      if (res.statusCode != 200) return false;
      final rows = ((jsonDecode(res.body) as Map<String, dynamic>)["data"] as List? ?? const []).cast<Map<String, dynamic>>();
      for (final g in rows) {
        // Un marco que esta versión no conoce queda sin abrir (sale en la web).
        final frameId = g["frame"]?.toString() ?? "";
        final frame = avatarFrameOf(frameId);
        if (frame == null) continue;
        if (!context.mounted) return shown;
        shown = true;
        await showFrameGift(context, frame, frameId, onOpen: () => _open(g["id_gift"].toString()));
      }
    } catch (_) {
      // Sin señal: se reintenta en el próximo aviso o al volver a la app.
    } finally {
      _busy = false;
    }
    return shown;
  }

  static Future<void> _open(String id) async {
    final res = await apiHttp.post(_uri("/$id/open"), headers: await _headers()).timeout(const Duration(seconds: 20));
    if (res.statusCode == 200) return;
    String? message;
    try {
      message = (jsonDecode(res.body) as Map<String, dynamic>)["message"]?.toString();
    } catch (_) {}
    throw Exception(message ?? "No se pudo guardar el regalo. Intenta de nuevo.");
  }
}
