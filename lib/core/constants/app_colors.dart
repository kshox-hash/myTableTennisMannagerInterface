import 'package:flutter/material.dart';

/// Paleta MYTTM, en oscuro (la misma de la web del jugador).
///
/// Los NOMBRES no cambian (scorifyBg, scorifyMint, etc. se usan en toda la
/// app): cada color es un getter que devuelve el valor del modo activo. Por
/// eso ya no son `const` — no usarlos dentro de expresiones const.
///
/// Jerarquía de color (cada color significa UNA cosa en toda la app):
///   celeste (scorifyMint) = lo que se toca: botones, enlaces, pestaña activa
///   coral (scorifyLive) = está pasando ahora: en mesa, en vivo
///   lima (scorifyButterfly) = victoria / partido ganado
///   ámbar (scorifyPending) = pendiente / esperando
///   rojo (scorifyNegative) = derrota / error
class AppColors {
  /// El área de jugador va solo en oscuro, igual que la web (desde 2026-12).
  /// La paleta clara queda definida, pero sin forma de activarla.
  static bool get isLight => false;

  static Color _p(int dark, int light) => Color(isLight ? light : dark);

  static Color get scorifyBg => _p(0xFF060E12, 0xFFF7FBFD); // fondo base (mismos colores que la web)
  static Color get scorifyDeep => _p(0xFF11232B, 0xFFFFFFFF); // hojas, diálogos (opaco)
  static Color get scorifyNavbar => _p(0xFF020304, 0xFFFFFFFF); // barra inferior
  static Color get scorifySurface2 => _p(0xFF193139, 0xFFECECEE); // campos y bloques internos (surface2 de la web)

  // Acento principal: celeste de marca. Texto encima: scorifyOnMint.
  static Color get scorifyMint => _p(0xFF05B8DB, 0xFF007E9C);
  static Color get scorifyMintDark => _p(0xFF007A94, 0xFF006F88);
  static Color get scorifyCyan => _p(0xFF7FE0F5, 0xFF0AA2C4);

  // Bordes: casi invisibles, solo para separar cuando hace falta.
  static Color get scorifyCardBorder => _p(0xFF21404C, 0xFFE2E2E5);
  static Color get scorifyCardBorderStrong => _p(0xFF2E5263, 0xFFB4C0CC);

  static Color get scorifyLive => _p(0xFFFF7A4D, 0xFFE0592A);
  static Color get scorifyOnLive => _p(0xFF2A0E04, 0xFFFFFFFF);

  static Color get scorifyButterfly => _p(0xFFA6D32D, 0xFF4C8100);
  /// Rellenos de "partido" de la web: lima en oscuro, celeste en claro.
  static Color get scorifyMatchFill => _p(0xFFA6D32D, 0xFF0B8FD0);
  static Color get scorifyOnButterfly => _p(0xFF16210A, 0xFFFFFFFF);

  static Color get scorifyText => _p(0xFFEEF4F7, 0xFF18181B);
  /// Texto más fuerte (títulos, cifras): blanco en oscuro, casi negro en claro.
  static Color get scorifyInk => _p(0xFFFFFFFF, 0xFF0B0B0D);
  static Color get scorifyTextMuted => _p(0xFF9DA9B7, 0xFF5E5E66);
  static Color get scorifyTextFaint => _p(0xFF89979F, 0xFF696972); // labels, timestamps
  static Color get scorifyOnMint => _p(0xFF03121B, 0xFFFFFFFF); // texto sobre el azul de marca
  static Color get scorifyNegative => _p(0xFFFF5C5C, 0xFFD33A3A);
  static Color get scorifyPending => _p(0xFFEAB308, 0xFFB8860B);
  static Color get scorifyBadge => _p(0xFFFF4D5E, 0xFFE5334A); // contador de notifs
  static Color get scorifyCardFill => _p(0xFF11232B, 0xFFFFFFFF); // tarjeta sólida (surface de la web)
  static Color get scorifyInput => _p(0xFF193139, 0xFFECECEE); // campos de texto
  static Color get scorifySurface3 => _p(0xFF24414C, 0xFFDFDFE2); // chips neutros, franjas (surface3 de la web)
  static Color get scorifyAccent => _p(0xFF007A94, 0xFF00799A); // chip "default" de la web
  /// Títulos de sección ("MIS INSCRIPCIONES", "CATEGORÍAS"…).
  static Color get scorifySection => _p(0xFF05B8DB, 0xFF007E9C);
  /// Separadores y filetes finos dentro de tarjetas.
  static Color get scorifyHairline => _p(0xFF1F3139, 0xFFEDEDEE);
  /// Velo de "elegido" (fila o pestaña activa).
  static Color get scorifySelected => _p(0xFF193139, 0x0F0088A6);

  // Fondo de las tarjetas: liso (se deja como "degradado" de un solo color
  // porque muchas pantallas lo pasan donde se espera un Gradient).
  static LinearGradient get cardGradient => LinearGradient(colors: [scorifyCardFill, scorifyCardFill]);

  /// Tarjeta principal (próximo partido): un paso más clara (o celeste muy suave en claro).
  static LinearGradient get featuredGradient {
    final c = scorifyCardFill;
    return LinearGradient(colors: [c, c]);
  }

  /// Fondo de la app: el mismo de la web (.player-backdrop) — en oscuro,
  /// marino casi negro con un brillo verde arriba a la izquierda y celeste
  /// abajo a la derecha; en claro, celeste muy suave que se funde en blanco.
  static LinearGradient get appBackground => isLight
      ? const LinearGradient(
          begin: Alignment(-0.17, -1),
          end: Alignment(0.17, 1),
          colors: [Color(0xFFDFF2FB), Color(0xFFF3FAFD), Color(0xFFFFFFFF)],
          stops: [0, 0.35, 0.7],
        )
      : const LinearGradient(
          begin: Alignment(-0.34, -1),
          end: Alignment(0.34, 1),
          colors: [Color(0x420E6E4A), Color(0x120E6E4A), Color(0x00060E12), Color(0x120096B2), Color(0x2E0096B2)],
          stops: [0, 0.3, 0.55, 0.82, 1],
        );

  /// Login (portada): siempre oscuro, va sobre la foto del jugador.
  static const Color loginAccent = Color(0xFF00B3D6);
  static const Color loginOnAccent = Color(0xFF03121B);
  static const LinearGradient loginButton = LinearGradient(colors: [loginAccent, loginAccent]);

  /// Botón principal: el mismo degradado que la web — lima → celeste en
  /// oscuro, celeste fuerte → celeste claro en claro.
  static LinearGradient get primaryButton => isLight
      ? const LinearGradient(colors: [Color(0xFF0B8FD0), Color(0xFF45B8EC)])
      : const LinearGradient(colors: [Color(0xFFA6D32D), Color(0xFF00B3D6)]);
}
