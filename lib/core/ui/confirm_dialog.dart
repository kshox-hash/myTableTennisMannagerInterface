import "package:flutter/material.dart";
import "package:myttmi/core/ui/prompt_sheet.dart";

/// Confirmación antes de una acción importante (cerrar sesión, inscribirse,
/// pedir unirse a un club...). Devuelve true solo si el usuario tocó el
/// botón de confirmar.
///
/// Mismo estilo que los demás avisos de la app ([PromptSheet]): panel que
/// sube desde abajo, ícono grande, título, texto y botón ancho; en rojo si
/// la acción es peligrosa.
Future<bool> confirmAction(
  BuildContext context, {
  required String title,
  required String message,
  String confirmLabel = "Confirmar",
  bool danger = false,
  IconData? icon,
}) async {
  final ok = await PromptSheet.show<bool>(
    context,
    builder: (ctx) => PromptSheet(
      icon: icon ?? (danger ? Icons.warning_amber_rounded : Icons.help_outline_rounded),
      title: title,
      message: message,
      danger: danger,
      primaryLabel: confirmLabel,
      onPrimary: () => Navigator.pop(ctx, true),
      secondaryLabel: "Cancelar",
      onSecondary: () => Navigator.pop(ctx, false),
    ),
  );
  return ok == true;
}
