import "dart:ui" show ImageFilter;

import "package:flutter/material.dart";
import "package:myttmi/core/constants/app_colors.dart";
import "package:myttmi/core/constants/app_typography.dart";
import "package:myttmi/core/ui/app_button.dart";

/// Aviso importante al centro de la pantalla (permiso de notificaciones,
/// versión nueva, confirmaciones). Estilo sobrio: tarjeta sólida con borde
/// fino sobre el fondo difuminado, ícono discreto en un círculo tenue,
/// título, texto corto, beneficios opcionales, botón principal relleno (rojo
/// sólido si es peligroso) y el secundario con borde. Entra creciendo suave.
class PromptSheet extends StatelessWidget {
  final IconData icon;
  final String title;
  final String? message;
  final List<PromptBenefit> benefits;
  final String? footnote;
  final String primaryLabel;
  final VoidCallback? onPrimary;
  final String? secondaryLabel;
  final VoidCallback? onSecondary;
  /// Contenido propio debajo del texto (p. ej. la barra de descarga).
  final Widget? extra;
  /// Etiqueta chica sobre el título (p. ej. "Versión 1.0.0 (89)").
  final String? eyebrow;
  /// En vez del ícono de arriba (p. ej. el marco ganado, grande).
  final Widget? hero;
  /// Acción peligrosa (eliminar, cerrar sesión…): en rojo.
  final bool danger;
  /// El botón secundario como botón con borde (una opción real, p. ej.
  /// "No soy yo") en vez de texto discreto ("Ahora no").
  final bool secondaryOutlined;
  /// Botón principal con ruedita (mientras se envía la respuesta).
  final bool busy;

  const PromptSheet({
    super.key,
    required this.icon,
    required this.title,
    this.message,
    this.benefits = const [],
    this.footnote,
    required this.primaryLabel,
    this.onPrimary,
    this.secondaryLabel,
    this.onSecondary,
    this.extra,
    this.eyebrow,
    this.hero,
    this.danger = false,
    this.secondaryOutlined = false,
    this.busy = false,
  });

  /// Lo muestra y devuelve lo que cierre el panel (true/false/null).
  static Future<T?> show<T>(BuildContext context, {required Widget Function(BuildContext) builder, bool dismissible = true}) {
    return showGeneralDialog<T>(
      context: context,
      barrierDismissible: dismissible,
      barrierLabel: "Cerrar",
      barrierColor: Colors.black.withValues(alpha: 0.5),
      transitionDuration: const Duration(milliseconds: 320),
      pageBuilder: (ctx, _, __) => Material(type: MaterialType.transparency, child: builder(ctx)),
      transitionBuilder: (ctx, anim, _, child) {
        final grow = CurvedAnimation(parent: anim, curve: Curves.easeOutBack, reverseCurve: Curves.easeInCubic);
        final fade = CurvedAnimation(parent: anim, curve: const Interval(0, 0.6, curve: Curves.easeOut));
        return Stack(
          children: [
            // Fondo difuminado (los toques siguen llegando a la barrera).
            Positioned.fill(
              child: IgnorePointer(
                child: AnimatedBuilder(
                  animation: fade,
                  builder: (_, __) => BackdropFilter(
                    filter: ImageFilter.blur(sigmaX: 6 * fade.value, sigmaY: 6 * fade.value),
                    child: const SizedBox.expand(),
                  ),
                ),
              ),
            ),
            FadeTransition(
              opacity: fade,
              child: ScaleTransition(scale: Tween(begin: 0.88, end: 1.0).animate(grow), child: child),
            ),
          ],
        );
      },
    );
  }

  // Colores de marca: lima → celeste (rojo → naranja si es peligroso).
  static const _lime = Color(0xFFA6D32D);
  static const _cyan = Color(0xFF00B3D6);
  static const _red = Color(0xFFE5484D);
  static const _redDeep = Color(0xFFC8363B);
  static const _orange = Color(0xFFF59E0B);
  static const _ink = Color(0xFF03121B);

  @override
  Widget build(BuildContext context) {
    final brand = danger ? const [_red, _orange] : const [_lime, _cyan];
    final accent = danger ? AppColors.scorifyNegative : AppColors.scorifyMint;

    final body = Padding(
      padding: const EdgeInsets.fromLTRB(24, 28, 24, 22),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Center(child: hero ?? _HeroIcon(icon: icon, color: danger ? AppColors.scorifyNegative : AppColors.scorifyMint)),
          const SizedBox(height: 18),
          if (eyebrow != null) ...[
            Center(
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(color: accent.withValues(alpha: 0.14), borderRadius: BorderRadius.circular(99)),
                child: Text(
                  eyebrow!,
                  style: TextStyle(fontFamily: AppTypography.body, fontSize: 11.5, fontWeight: FontWeight.w700, color: accent, letterSpacing: 0.2),
                ),
              ),
            ),
            const SizedBox(height: 12),
          ],
          Text(
            title,
            textAlign: TextAlign.center,
            style: TextStyle(fontFamily: AppTypography.body, fontSize: 20, height: 1.2, fontWeight: FontWeight.w800, color: AppColors.scorifyText, letterSpacing: -0.2),
          ),
          if (message != null) ...[
            const SizedBox(height: 10),
            Text(
              message!,
              textAlign: TextAlign.center,
              style: TextStyle(fontFamily: AppTypography.body, fontSize: 14, height: 1.45, color: AppColors.scorifyTextMuted),
            ),
          ],
          if (benefits.isNotEmpty) ...[
            const SizedBox(height: 20),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
              decoration: BoxDecoration(color: AppColors.scorifySurface2, borderRadius: BorderRadius.circular(18)),
              child: Column(
                children: [
                  for (var i = 0; i < benefits.length; i++) ...[
                    if (i > 0) Divider(height: 1, color: AppColors.scorifyHairline),
                    _BenefitRow(benefit: benefits[i], color: accent),
                  ],
                ],
              ),
            ),
          ],
          if (extra != null) ...[const SizedBox(height: 20), extra!],
          const SizedBox(height: 24),
          AppButton(
            label: primaryLabel,
            onPressed: busy ? null : onPrimary,
            loading: busy,
            height: 50,
            variant: AppButtonVariant.primary,
            // Peligroso: rojo sólido con texto blanco (antes rosado pálido).
            gradient: danger ? const LinearGradient(colors: [_red, _redDeep]) : LinearGradient(colors: brand),
            foreground: danger ? Colors.white : _ink,
          ),
          if (secondaryLabel != null) ...[
            const SizedBox(height: 10),
            AppButton.outline(label: secondaryLabel!, onPressed: busy ? null : onSecondary, height: 48),
          ],
          if (footnote != null) ...[
            const SizedBox(height: 4),
            Text(
              footnote!,
              textAlign: TextAlign.center,
              style: TextStyle(fontFamily: AppTypography.body, fontSize: 11.5, height: 1.4, color: AppColors.scorifyTextFaint),
            ),
          ],
        ],
      ),
    );

    final kb = MediaQuery.of(context).viewInsets.bottom;
    return SafeArea(
      child: Padding(
        padding: EdgeInsets.fromLTRB(18, 18, 18, 18 + kb),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 400),
            child: SingleChildScrollView(
              child: Container(
                // Tarjeta sólida con borde fino y sombra profunda.
                decoration: BoxDecoration(
                  color: AppColors.scorifyDeep,
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: AppColors.scorifyCardBorder),
                  boxShadow: [
                    BoxShadow(color: Colors.black.withValues(alpha: AppColors.isLight ? 0.18 : 0.5), blurRadius: 40, offset: const Offset(0, 18)),
                  ],
                ),
                clipBehavior: Clip.antiAlias,
                child: body,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class PromptBenefit {
  final IconData icon;
  final String title;
  final String? subtitle;
  const PromptBenefit(this.icon, this.title, [this.subtitle]);
}

/// Círculo tenue del color de la acción con el ícono en ese color.
class _HeroIcon extends StatelessWidget {
  final IconData icon;
  final Color color;
  const _HeroIcon({required this.icon, required this.color});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 56,
      height: 56,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: color.withValues(alpha: 0.12),
        border: Border.all(color: color.withValues(alpha: 0.28)),
      ),
      child: Icon(icon, size: 26, color: color),
    );
  }
}

class _BenefitRow extends StatelessWidget {
  final PromptBenefit benefit;
  final Color color;
  const _BenefitRow({required this.benefit, required this.color});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 11),
      child: Row(
        children: [
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(color: color.withValues(alpha: 0.13), borderRadius: BorderRadius.circular(11)),
            child: Icon(benefit.icon, size: 19, color: color),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  benefit.title,
                  style: TextStyle(fontFamily: AppTypography.body, fontSize: 14, fontWeight: FontWeight.w700, color: AppColors.scorifyText),
                ),
                if (benefit.subtitle != null) ...[
                  const SizedBox(height: 2),
                  Text(
                    benefit.subtitle!,
                    style: TextStyle(fontFamily: AppTypography.body, fontSize: 12, height: 1.3, color: AppColors.scorifyTextMuted),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}
