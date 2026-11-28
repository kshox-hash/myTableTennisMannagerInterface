import "package:myttmi/core/ui/app_button.dart";
import "package:flutter/material.dart";
import "package:myttmi/core/constants/app_colors.dart";
import "package:myttmi/core/constants/app_typography.dart";

/// Confirmación antes de una acción importante (cerrar sesión, inscribirse,
/// pedir unirse a un club...) — igual que el confirmDialog de la web.
/// Devuelve true solo si el usuario tocó el botón de confirmar.
///
/// Se despega del fondo: velo oscuro detrás, tarjeta un tono más clara con
/// borde y sombra, un ícono arriba y los dos botones del mismo ancho.
Future<bool> confirmAction(
  BuildContext context, {
  required String title,
  required String message,
  String confirmLabel = "Confirmar",
  bool danger = false,
  IconData? icon,
}) async {
  final accent = danger ? AppColors.scorifyNegative : AppColors.scorifyMint;
  final ok = await showDialog<bool>(
    context: context,
    barrierColor: Colors.black.withValues(alpha: AppColors.isLight ? 0.45 : 0.72),
    builder: (ctx) => Dialog(
      backgroundColor: Colors.transparent,
      insetPadding: const EdgeInsets.symmetric(horizontal: 28),
      child: Container(
        constraints: const BoxConstraints(maxWidth: 380),
        padding: const EdgeInsets.fromLTRB(22, 26, 22, 20),
        decoration: BoxDecoration(
          color: AppColors.isLight ? Colors.white : const Color(0xFF193139),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: AppColors.isLight ? const Color(0xFFE2E2E5) : const Color(0xFF2E5263)),
          boxShadow: [
            BoxShadow(color: Colors.black.withValues(alpha: AppColors.isLight ? 0.18 : 0.55), blurRadius: 40, offset: const Offset(0, 18)),
          ],
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 56,
              height: 56,
              decoration: BoxDecoration(
                color: accent.withValues(alpha: 0.14),
                shape: BoxShape.circle,
                border: Border.all(color: accent.withValues(alpha: 0.35)),
              ),
              child: Icon(icon ?? (danger ? Icons.warning_amber_rounded : Icons.help_outline_rounded), color: accent, size: 28),
            ),
            const SizedBox(height: 16),
            Text(
              title,
              textAlign: TextAlign.center,
              style: TextStyle(fontFamily: AppTypography.display, fontSize: 20, fontWeight: FontWeight.w700, color: AppColors.scorifyText),
            ),
            const SizedBox(height: 8),
            Text(
              message,
              textAlign: TextAlign.center,
              style: AppTypography.bodyMuted.copyWith(height: 1.45, fontSize: 14),
            ),
            const SizedBox(height: 22),
            Row(
              children: [
                Expanded(
                  flex: 2,
                  child: AppButton.outline(
                    label: "Cancelar",
                    onPressed: () => Navigator.pop(ctx, false),
                    height: 46,
                  ),
                ),
                const SizedBox(width: 10),
                // Más ancho que "Cancelar": "INSCRIBIRME" o "ELIMINAR MI CUENTA" se
                // cortaban ("INSCRIBIR…") con los dos botones del mismo ancho.
                Expanded(
                  flex: 3,
                  child: AppButton(
                    label: confirmLabel,
                    onPressed: () => Navigator.pop(ctx, true),
                    variant: danger ? AppButtonVariant.danger : AppButtonVariant.primary,
                    height: 46,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    ),
  );
  return ok == true;
}
