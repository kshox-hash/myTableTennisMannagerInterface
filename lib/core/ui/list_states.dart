import 'app_button.dart';
import 'package:myttmi/core/ui/app_loading.dart';
import 'package:myttmi/core/helpers/friendly_error.dart';
import 'package:flutter/material.dart';
import 'package:myttmi/core/constants/app_colors.dart';
import 'package:myttmi/core/constants/app_typography.dart';
import 'pill_button.dart';

/// Carga dentro de una pantalla: el logo con su línea (ver AppLoading).
class LoadingState extends StatelessWidget {
  const LoadingState({super.key});

  @override
  Widget build(BuildContext context) => const AppLoading();
}

class EmptyState extends StatelessWidget {
  final IconData icon;
  final String message;
  /// Botón para salir de la pantalla vacía (p. ej. "Buscar campeonatos").
  final String? actionLabel;
  final VoidCallback? onAction;

  const EmptyState({super.key, this.icon = Icons.inbox_rounded, required this.message, this.actionLabel, this.onAction});

  @override
  Widget build(BuildContext context) {
    // Como la web: ícono y frase sueltos sobre el fondo, sin círculo ni tarjeta.
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 48, horizontal: 24),
      child: Column(
        children: [
          Icon(icon, color: AppColors.scorifyTextMuted, size: 24),
          const SizedBox(height: 12),
          Text(
            message,
            textAlign: TextAlign.center,
            style: AppTypography.bodyText.copyWith(fontSize: 14, fontWeight: FontWeight.w600, height: 1.4),
          ),
          if (actionLabel != null && onAction != null) ...[
            const SizedBox(height: 16),
            AppButton(label: actionLabel!, onPressed: onAction, height: 44, expand: false),
          ],
        ],
      ),
    );
  }
}

/// A diferencia de los `Text("Error: $e")` sueltos que hay hoy repartidos por
/// toda la app, siempre trae un botón para reintentar sin tener que salir y
/// volver a entrar a la pantalla.
class ErrorStateView extends StatelessWidget {
  final String message;
  final VoidCallback onRetry;

  const ErrorStateView({super.key, required this.message, required this.onRetry});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 26, horizontal: 20),
      child: Column(
        children: [
          Icon(Icons.error_outline_rounded, color: AppColors.scorifyNegative, size: 26),
          const SizedBox(height: 10),
          // Cada línea por separado: "No pudimos cargar X.\n<error crudo>".
          Text(
            message.split("\n").where((l) => l.trim().isNotEmpty).map(friendlyError).join("\n"),
            textAlign: TextAlign.center,
            style: AppTypography.bodyMuted,
          ),
          const SizedBox(height: 14),
          OutlinePillButton(label: "Reintentar", onTap: onRetry),
        ],
      ),
    );
  }
}
