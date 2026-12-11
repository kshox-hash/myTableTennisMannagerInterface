import 'package:flutter/material.dart';
import 'app_colors.dart';

/// Tres roles tipográficos: Manrope negrita para números grandes de
/// marcador, Montserrat (la fuente del brand kit / la web) para todo el
/// texto de interfaz, y IBM Plex Mono con cifras tabulares para tablas de
/// estadísticas/rankings donde los dígitos necesitan alinear.
class AppTypography {
  static const String display = 'Manrope'; // números grandes: sans negrita (antes Teko, condensada)
  static const String body = 'Montserrat';
  static const String mono = 'IBM Plex Mono';

  static TextStyle get displayXl => TextStyle(
    fontFamily: display,
    fontWeight: FontWeight.w700,
    fontSize: 40,
    height: 1.05,
    letterSpacing: -1,
    color: AppColors.scorifyText,
    fontFeatures: [FontFeature.tabularFigures()],
  );

  static TextStyle get displayLg => TextStyle(
    fontFamily: display,
    fontWeight: FontWeight.w700,
    fontSize: 28,
    height: 1.05,
    letterSpacing: -0.5,
    color: AppColors.scorifyText,
    fontFeatures: [FontFeature.tabularFigures()],
  );

  static TextStyle get displayMd => TextStyle(
    fontFamily: display,
    fontWeight: FontWeight.w700,
    fontSize: 20, // escala fija: 40 · 28 · 20 · 16 · 14 · 12 · 11
    height: 1.05,
    letterSpacing: -0.3,
    color: AppColors.scorifyText,
    fontFeatures: [FontFeature.tabularFigures()],
  );

  static TextStyle get h1 => TextStyle(
    fontFamily: body,
    fontWeight: FontWeight.w800,
    fontSize: 22,
    letterSpacing: -0.3,
    color: AppColors.scorifyText,
  );

  /// Título de página (el mismo en toda la app): al lado de la flecha ←.
  static TextStyle get pageTitle => TextStyle(
    fontFamily: display,
    fontWeight: FontWeight.w800,
    fontSize: 20,
    height: 1.2,
    letterSpacing: -0.2,
    color: AppColors.scorifyText,
  );

  /// Dato chico bajo el título de página (fecha, lugar, categoría).
  static TextStyle get pageSubtitle => TextStyle(
    fontFamily: body,
    fontWeight: FontWeight.w500,
    fontSize: 13,
    height: 1.3,
    color: AppColors.scorifyTextMuted,
  );

  /// Título de una sección dentro de la página ("Campeones", "Grupos").
  static TextStyle get sectionTitle => TextStyle(
    fontFamily: display,
    fontWeight: FontWeight.w800,
    fontSize: 16,
    height: 1.25,
    color: AppColors.scorifyText,
  );

  static TextStyle get h2 => TextStyle(
    fontFamily: body,
    fontWeight: FontWeight.w700,
    fontSize: 16,
    color: AppColors.scorifyText,
  );

  static TextStyle get bodyText => TextStyle(
    fontFamily: body,
    fontWeight: FontWeight.w400,
    fontSize: 14,
    color: AppColors.scorifyText,
  );

  static TextStyle get bodyMuted => TextStyle(
    fontFamily: body,
    fontWeight: FontWeight.w400,
    fontSize: 12,
    color: AppColors.scorifyTextMuted,
  );

  static TextStyle get caption => TextStyle(
    fontFamily: body,
    fontWeight: FontWeight.w500,
    fontSize: 11,
    letterSpacing: 0.2,
    color: AppColors.scorifyTextFaint,
  );

  // Igual que los botones de la web: Montserrat seminegrita, 14 px.
  static TextStyle get button => TextStyle(
    fontFamily: body,
    fontWeight: FontWeight.w600,
    fontSize: 14,
    letterSpacing: 0,
    color: AppColors.scorifyText,
  );

  static TextStyle get mono14 => TextStyle(
    fontFamily: mono,
    fontWeight: FontWeight.w400,
    fontSize: 13,
    color: AppColors.scorifyText,
    fontFeatures: [FontFeature.tabularFigures()],
  );

  static TextStyle get monoStrong => TextStyle(
    fontFamily: mono,
    fontWeight: FontWeight.w600,
    fontSize: 14,
    color: AppColors.scorifyMint,
    fontFeatures: [FontFeature.tabularFigures()],
  );
}
