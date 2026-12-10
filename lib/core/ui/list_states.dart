import 'app_button.dart';
import 'package:myttmi/core/ui/panel_style.dart';
import 'package:myttmi/core/helpers/friendly_error.dart';
import 'package:flutter/material.dart';
import 'package:myttmi/core/constants/app_colors.dart';
import 'package:myttmi/core/constants/app_typography.dart';
import 'pill_button.dart';

/// Carga tipo "skeleton": tarjetas grises con la forma del contenido que
/// late suave mientras llegan los datos (en vez de un spinner o la pelota).
class LoadingState extends StatefulWidget {
  final String? label;
  final int rows;

  const LoadingState({super.key, this.label, this.rows = 4});

  @override
  State<LoadingState> createState() => _LoadingStateState();
}

class _LoadingStateState extends State<LoadingState> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 900))..repeat(reverse: true);
  late final Animation<double> _fade = Tween(begin: 0.45, end: 1.0).animate(CurvedAnimation(parent: _c, curve: Curves.easeInOut));

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    Widget bar(double w, double h) => Container(
          width: w,
          height: h,
          decoration: panelBox(),
        );
    return FadeTransition(
      opacity: _fade,
      child: SingleChildScrollView(
        physics: const NeverScrollableScrollPhysics(),
        padding: const EdgeInsets.only(top: 4),
        child: Column(
          children: [
            for (var i = 0; i < widget.rows; i++)
              Container(
                margin: const EdgeInsets.only(bottom: 12),
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(color: AppColors.scorifyCardFill, borderRadius: BorderRadius.circular(Panel.radius)),
                child: Row(
                  children: [
                    Container(width: 42, height: 42, decoration: BoxDecoration(color: AppColors.scorifySurface2, shape: BoxShape.circle)),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          bar(i.isEven ? 170 : 130, 13),
                          const SizedBox(height: 8),
                          bar(i.isEven ? 110 : 150, 10),
                        ],
                      ),
                    ),
                    bar(34, 22),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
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
    // Mini ilustración: el ícono dentro de un círculo suave del celeste de
    // marca (antes un ícono gris suelto, se veía "sin terminar").
    // Sin tarjeta (estilo lista): ícono, texto y botón sueltos y centrados.
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 32, horizontal: 20),
      child: Column(
        children: [
          Container(
            width: 64,
            height: 64,
            decoration: BoxDecoration(color: AppColors.scorifyMint.withValues(alpha: 0.12), shape: BoxShape.circle),
            child: Icon(icon, color: AppColors.scorifyMint, size: 28),
          ),
          const SizedBox(height: 14),
          Text(message, textAlign: TextAlign.center, style: AppTypography.bodyMuted.copyWith(height: 1.4)),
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
