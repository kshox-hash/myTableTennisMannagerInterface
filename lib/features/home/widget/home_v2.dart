import "package:myttmi/core/ui/edge_to_edge.dart";
import "package:myttmi/core/ui/motion.dart";
import "package:flutter/services.dart";
import "dart:async";
import "dart:math" as math;
import "package:myttmi/core/ui/top_header.dart";
import "package:myttmi/core/ui/stat_gauge.dart";

import "package:flutter/material.dart";
import "package:myttmi/core/ui/avatar_cache.dart";
import "package:myttmi/core/ui/avatar_frames.dart";
import "package:myttmi/core/constants/app_colors.dart";
import "package:myttmi/core/constants/app_typography.dart";
import "package:myttmi/core/ui/app_button.dart";
import "package:myttmi/core/ui/card_border.dart";
import "package:myttmi/core/ui/panel_style.dart";
import "package:myttmi/core/ui/section_card.dart";
import "package:myttmi/core/ui/user_avatar.dart";
import "package:myttmi/features/home/widget/home_layout.dart";
import "package:myttmi/core/ui/section_label.dart";

/// Inicio (diseño nuevo): perfil en una fila, próximo partido destacado,
/// rendimiento con anillo, racha actual y últimos resultados.

Color get _mint => AppColors.scorifyMint;

// Tarjetas del Inicio: marino con filete azul (rediseño 2026-10), las
// mismas de AppColors. La principal (mi temporada) lleva tinte azul.
LinearGradient get _glass => AppColors.cardGradient;
LinearGradient get _glassFeatured => AppColors.featuredGradient;
Color get _lime => AppColors.scorifyButterfly;

// Degradados de las tarjetas de Inicio: la principal con tinte azul, el
// resto marino como cualquier tarjeta.
LinearGradient get homeGradientMain => AppColors.featuredGradient;
LinearGradient get homeGradientTeal => AppColors.cardGradient;
LinearGradient get homeGradientEmerald => AppColors.cardGradient;

/// Números grandes (marcadores, KPIs): Manrope negrita, cifras tabulares.
TextStyle _num(double size, {Color? c}) =>
    TextStyle(fontFamily: AppTypography.display, letterSpacing: -0.5, fontSize: size * 0.76, fontWeight: FontWeight.w700, color: c ?? AppColors.scorifyText, height: 1.0, fontFeatures: const [FontFeature.tabularFigures()]);

/// Títulos "premium": Manrope, tracking cerrado.
TextStyle _lux(double size, FontWeight w) => TextStyle(
    fontFamily: AppTypography.display, fontSize: size, fontWeight: w, color: AppColors.scorifyInk, letterSpacing: -0.6, height: 1.15);

/// Versalitas espaciadas para etiquetas y datos.
TextStyle _caps(double size, Color c) => TextStyle(
    fontFamily: AppTypography.display,
    fontSize: size,
    fontWeight: FontWeight.w600,
    color: c,
    letterSpacing: 2.0,
    height: 1.3,
    fontFeatures: const [FontFeature.tabularFigures()]);

TextStyle _t(double size, {FontWeight w = FontWeight.w400, Color? c, double? ls, double? h}) =>
    TextStyle(fontFamily: AppTypography.body, fontSize: size, fontWeight: w, color: c ?? AppColors.scorifyText, letterSpacing: ls, height: h);

/// Tarjeta del Inicio: fondo en degradado tenue y borde sutil.
class HomeCard extends StatefulWidget {
  final Widget child;
  final EdgeInsetsGeometry padding;
  final Gradient? gradient;
  final VoidCallback? onTap;
  const HomeCard({super.key, required this.child, this.padding = const EdgeInsets.all(16), this.gradient, this.onTap});

  @override
  State<HomeCard> createState() => _HomeCardState();
}

// Vidrio liviano (sin desenfoque, que sobre un video es caro): fondo
// semitransparente, filete claro arriba y sombra suave para que flote.
class _HomeCardState extends State<HomeCard> {
  bool _down = false;

  DateTime? _downAt;

  void _press(bool v) {
    if (widget.onTap == null || _down == v) return;
    if (v) {
      HapticFeedback.selectionClick();
      _downAt = DateTime.now();
      setState(() => _down = true);
    } else {
      releasePress(_downAt, () {
        if (mounted) setState(() => _down = false);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    const radius = 0.0; // esquinas rectas
    final r = BorderRadius.circular(radius);
    // Tarjeta destacada (la central: bienvenida / próximo partido): borde
    // neón verde fino, sin halo. Las demás, planas.
    final featured = widget.gradient == _glassFeatured;
    // Tarjetas sólidas y sin borde: color opaco (no se ve el fondo a través)
    // y sin filete ni borde neón.
    return AnimatedScale(
      scale: _down ? 0.96 : 1,
      duration: const Duration(milliseconds: 110),
      // Plano en oscuro; en claro con la sombra suave de la web.
      child: CardBorder(child: Material(
        color: _solidCard,
        borderRadius: BorderRadius.circular(Panel.radius),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: widget.onTap,
          onTapDown: (_) => _press(true),
          onTapUp: (_) => _press(false),
          onTapCancel: () => _press(false),
          child: Padding(padding: widget.padding, child: widget.child),
        ),
      ),)
    );
  }
}

/// Colores sólidos de las tarjetas del Inicio (las mismas tintas de antes, sin transparencia).
// Paleta "dark premium" cobalto: la misma luz azul fría del fondo del Inicio.
Color get _solidCard => AppColors.scorifyCardFill; // tarjeta
const _cardTop = Color(0xFF0A1830);
const _solidFeatured = Color(0xFF2D3138);
const _tileAccent = Color(0xFF6F9BEA); // azul de las franjas de la textura

/// Título de sección dentro de la tarjeta: ícono + texto en mayúsculas de
/// color, y una acción a la derecha ("Ver estadísticas ›").
class HomeCardTitle extends StatelessWidget {
  final IconData icon;
  final String title;
  final Color? color;
  final String? action;
  final VoidCallback? onAction;
  const HomeCardTitle({super.key, required this.icon, required this.title, this.color, this.action, this.onAction});

  @override
  Widget build(BuildContext context) {
    // Estilo panel: mayúsculas espaciadas y, debajo, la línea encendida al
    // centro (la misma de la franja de título de las tarjetas con título).
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Icon(icon, size: 17, color: color ?? AppColors.scorifyTextMuted),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                // Título en blanco; el color de la sección va solo en el ícono.
                title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: _t(13.5, w: FontWeight.w600, c: AppColors.scorifyTextMuted),
              ),
            ),
            if (action != null)
              InkWell(
                onTap: onAction,
                borderRadius: BorderRadius.circular(Panel.buttonRadius),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
                  child: Text(
                    "$action ›",
                    style: _t(12, w: FontWeight.w500, c: _mint),
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: 4),
      ],
    );
  }
}

/// Fila del perfil: foto con bandera, nombre, país · club y, a la derecha,
/// edad y género. Tocándola se abre el perfil.
class HomeProfileRow extends StatelessWidget {
  final String? userId;
  final String name;
  final String? country;
  final String? club;
  final int? age;
  final String? gender;
  final String? avatarUrl;
  final VoidCallback onTap;

  /// Saludo y frase del momento (si vienen, reemplazan nombre y datos).
  final String? greeting;
  final String? context;
  const HomeProfileRow({
    this.greeting,
    this.context,
    super.key,
    required this.userId,
    required this.name,
    this.country,
    this.club,
    this.age,
    this.gender,
    this.avatarUrl,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final genderLabel = switch (gender) {
      "male" => "Masculino",
      "female" => "Femenino",
      "other" => "Otro",
      _ => null,
    };
    final sub = [if ((country ?? "").isNotEmpty) country!, if ((club ?? "").trim().isNotEmpty) club!.trim()].join(" · ");
    Widget meta(IconData icon, String text) => Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 15, color: _mint),
        const SizedBox(width: 4),
        Text(text, style: _t(12.5, c: AppColors.scorifyText)),
      ],
    );
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(Panel.radius),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Row(
          children: [
            Stack(
              clipBehavior: Clip.none,
              children: [
                Container(
                  padding: const EdgeInsets.all(2),
                  decoration: BoxDecoration(shape: BoxShape.circle, gradient: appButtonGradient),
                  child: UserAvatar(userId: userId, url: avatarUrl, size: 54),
                ),
                if ((country ?? "").isNotEmpty) Positioned(right: -2, bottom: -2, child: CountryFlag(country: country!, size: 16)),
              ],
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          greeting ?? name,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: _t(18, w: FontWeight.w600, h: 1.2),
                        ),
                      ),
                      Icon(Icons.chevron_right_rounded, color: AppColors.scorifyTextMuted),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          this.context ?? sub,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: _t(13, c: this.context != null ? _mint : AppColors.scorifyTextMuted),
                        ),
                      ),
                      if (this.context == null) ...[
                        if (age != null) ...[meta(Icons.person_outline_rounded, "$age años"), const SizedBox(width: 12)],
                        if (genderLabel != null) meta(gender == "female" ? Icons.female_rounded : Icons.male_rounded, genderLabel),
                      ],
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Próximo partido: competición, los dos jugadores, fecha · mesa · lugar y
/// el botón "Ver detalle del partido".
class HomeMatchCard extends StatelessWidget {
  final String tournamentName;
  final String? myId;
  /// Tu nombre (en vez de "Tú": con nombre tiene más personalidad).
  final String? myName;
  final String? myAvatarUrl;
  final String? myClub;
  final String? opponentId;
  final String opponentName;
  final String? opponentAvatarUrl;
  final String? opponentClub;
  /// Marcos de avatar puestos (id) de cada uno.
  final String? myFrame;
  final String? opponentFrame;
  final String when; // "Sáb. 27 Sep\n15:30" o "Por definir"
  final String table; // "Mesa 4" / "En cola"
  final String? place;

  /// Historial entre ambos ("Se han enfrentado 3 veces · 2-1").
  final String? h2h;

  /// Para el estado en vivo: hora programada y mesa asignada.
  final DateTime? startsAt;
  final int? tableNumber;
  /// Id del partido: activa la transición de las fotos hacia el detalle.
  final String? matchId;
  final VoidCallback onDetail;
  final VoidCallback? onOpponent;
  const HomeMatchCard({
    super.key,
    required this.tournamentName,
    this.myId,
    this.myName,
    this.myAvatarUrl,
    this.myClub,
    this.opponentId,
    required this.opponentName,
    this.opponentAvatarUrl,
    this.opponentClub,
    this.myFrame,
    this.opponentFrame,
    required this.when,
    required this.table,
    this.place,
    this.h2h,
    this.startsAt,
    this.tableNumber,
    this.matchId,
    required this.onDetail,
    this.onOpponent,
  });

  @override
  Widget build(BuildContext context) {
    // Marco de regalo (Interclubes Cordillera): si alguno de los dos lo tiene,
    // los dos lugares usan el alto del marco para que los nombres calcen.
    const frameSize = 150.0;
    final anyFrame = avatarFrameOf(myFrame) != null || avatarFrameOf(opponentFrame) != null;
    Widget face(String? id, String? url, String name, double size) =>
        (url ?? '').trim().isNotEmpty || AvatarCache.urlFor(id) != null
            ? UserAvatar(userId: id, url: url, size: size)
            : Container(
                width: size,
                height: size,
                alignment: Alignment.center,
                decoration: BoxDecoration(shape: BoxShape.circle, color: _mint.withValues(alpha: 0.15)),
                child: Text(name.trim().isEmpty ? '?' : name.trim()[0].toUpperCase(),
                    style: TextStyle(fontFamily: 'Montserrat', fontSize: size * 0.41, fontWeight: FontWeight.w700, color: _mint)),
              );
    Widget avatarOf(String? id, String? url, String name) {
      final frame = avatarFrameOf(id == myId ? myFrame : opponentFrame);
      if (frame != null) {
        // Foco de luz detrás del marco: presentación de jugadores (como la web).
        return SizedBox(
          width: frameSize,
          height: frameSize,
          child: Stack(clipBehavior: Clip.none, alignment: Alignment.center, children: [
            Positioned(
              left: -frameSize * 0.12,
              right: -frameSize * 0.12,
              top: -frameSize * 0.12,
              bottom: -frameSize * 0.12,
              child: IgnorePointer(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: RadialGradient(colors: [_mint.withValues(alpha: 0.16), _mint.withValues(alpha: 0)]),
                  ),
                ),
              ),
            ),
            FramedAvatar(frame: frame, size: frameSize, avatar: (s) => face(id, url, name, s)),
          ]),
        );
      }
      final plain = face(id, url, name, 56);
      return anyFrame ? SizedBox(height: frameSize, child: Center(child: plain)) : plain;
    }

    Widget player(String? id, String? url, String name, String? club, {VoidCallback? onTap}) => InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(Panel.radius),
      // Foto arriba y nombre debajo, todo centrado a su lado del "VS".
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          // Plano (como la web): sin anillo; sin foto, círculo celeste
          // suave con la inicial.
          maybeHero(
            matchId != null && id != null ? matchAvatarHeroTag(matchId!, id) : null,
            avatarOf(id, url, name),
          ),
          const SizedBox(height: 8),
          Text(
            name,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.center,
            style: _t(14, w: FontWeight.w600),
          ),
          if ((club ?? "").trim().isNotEmpty)
            Text(
              club!.trim(),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
              style: _t(11, c: AppColors.scorifyTextMuted),
            ),
        ],
      ),
    );
    // Panel tipo "ficha": etiqueta en mayúsculas con su bajada a la
    // izquierda y el dato en una caja oscura con filete a la derecha.
    Widget field(String label, String hint, String value) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 7),
      child: Row(
        children: [
          Expanded(
            flex: 4,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(label, style: _t(13, w: FontWeight.w700, ls: 0.3)),
                const SizedBox(height: 1),
                Text(hint, style: _t(9.5, c: AppColors.scorifyTextMuted, ls: 0.3)),
              ],
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            flex: 6,
            child: Container(
              constraints: const BoxConstraints(minHeight: 34),
              alignment: Alignment.centerLeft,
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              // Caja de dato: gris casi negro neutro y liso, filete gris.
              decoration: BoxDecoration(
                color: Panel.field,
                borderRadius: BorderRadius.circular(Panel.buttonRadius),
              ),
              child: Text(value, maxLines: 2, overflow: TextOverflow.ellipsis, style: _t(12.5, w: FontWeight.w500, h: 1.25)),
            ),
          ),
        ],
      ),
    );
    Widget divider() => Container(height: 1, color: AppColors.scorifyCardBorder.withValues(alpha: 0.7));

    // Panel medido de la referencia: filete verde azulado oscuro alrededor,
    // línea encendida de 1 px en el borde superior, franja de título gris
    // neutra y, debajo de ella, una línea que pasa de gris en las puntas a
    // verde azulado brillante al centro (con un halo de 2 px). El cuerpo
    // baja de verde azulado muy oscuro a uno apenas más claro.
    // Sin tarjeta (como la web): sobre el fondo, sin caja gris.
    return SizedBox(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Franja de título: gris neutro, mayúsculas espaciadas.
          Container(
            padding: const EdgeInsets.fromLTRB(16, 14, 12, 0),
            child: Row(
              children: [
                Expanded(child: Text(tableNumber != null ? "A LA MESA" : "PRÓXIMO PARTIDO", style: _t(11, w: FontWeight.w800, c: AppColors.scorifySection, ls: 1.3))),
                _LiveStatus(startsAt: startsAt, tableNumber: tableNumber),
              ],
            ),
          ),
          // Línea bajo el título: gris en las puntas, encendida al centro.
          const PanelGlowLine(),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
            child: Column(
              children: [
                Text(
                  tournamentName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.center,
                  style: _t(11, w: FontWeight.w600, c: AppColors.scorifyTextMuted, ls: 0.3),
                ),
                const SizedBox(height: 14),
                if (anyFrame)
                  // Con marco (como la web): el "VS" va encima al centro, sin
                  // quitarle ancho a los nombres, inclinado y con el degradado
                  // de la marca, con una línea fina que separa los dos lados.
                  Stack(
                    children: [
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(child: player(myId, myAvatarUrl, (myName ?? "").trim().isEmpty ? "Tú" : myName!, myClub)),
                          const SizedBox(width: 12),
                          Expanded(child: player(opponentId, opponentAvatarUrl, opponentName, opponentClub, onTap: onOpponent)),
                        ],
                      ),
                      Positioned(
                        left: 0,
                        right: 0,
                        top: 0,
                        height: frameSize,
                        child: IgnorePointer(
                          child: Column(children: [
                            Expanded(child: Container(width: 1, decoration: BoxDecoration(gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [_mint.withValues(alpha: 0), _mint.withValues(alpha: 0.4)])))),
                            ShaderMask(
                              blendMode: BlendMode.srcIn,
                              shaderCallback: (r) => AppColors.primaryButton.createShader(r),
                              child: Padding(
                                padding: const EdgeInsets.fromLTRB(0, 6, 4, 6),
                                child: Text("VS", style: TextStyle(fontFamily: "Montserrat", fontSize: 21, height: 1.0, fontStyle: FontStyle.italic, fontWeight: FontWeight.w800, color: Colors.white)),
                              ),
                            ),
                            Expanded(child: Container(width: 1, decoration: BoxDecoration(gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [_mint.withValues(alpha: 0.4), _mint.withValues(alpha: 0)])))),
                          ]),
                        ),
                      ),
                    ],
                  )
                else
                  Row(
                    children: [
                      Expanded(child: player(myId, myAvatarUrl, (myName ?? "").trim().isEmpty ? "Tú" : myName!, myClub)),
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 8),
                        child: Text(
                          "VS",
                          style: _t(14, w: FontWeight.w600, c: AppColors.scorifyTextMuted),
                        ),
                      ),
                      Expanded(child: player(opponentId, opponentAvatarUrl, opponentName, opponentClub, onTap: onOpponent)),
                    ],
                  ),
                if (h2h != null) ...[
                  const SizedBox(height: 10),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(Icons.compare_arrows_rounded, size: 16, color: _mint),
                      const SizedBox(width: 6),
                      Flexible(
                        child: Text(
                          h2h!,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: _t(12, c: AppColors.scorifyTextMuted),
                        ),
                      ),
                    ],
                  ),
                ],
                const SizedBox(height: 16),
                // Sin caja (como la web): la mesa en grande y la hora y el
                // lugar en chico debajo.
                Center(child: Text("MESA", style: _t(10, w: FontWeight.w800, c: AppColors.scorifyTextMuted, ls: 2.4))),
                Center(
                  child: tableNumber != null
                      // Con personalidad (como la web): grande, inclinado y con
                      // el degradado de la marca.
                      ? ShaderMask(
                          blendMode: BlendMode.srcIn,
                          shaderCallback: (r) => AppColors.primaryButton.createShader(r),
                          child: Padding(
                            padding: const EdgeInsets.only(right: 10),
                            child: Text("$tableNumber",
                                style: TextStyle(
                                    fontFamily: "Montserrat",
                                    fontSize: 76,
                                    height: 1.0,
                                    letterSpacing: -2,
                                    fontStyle: FontStyle.italic,
                                    fontWeight: FontWeight.w800,
                                    color: Colors.white)),
                          ),
                        )
                      : Padding(
                          padding: const EdgeInsets.only(top: 4),
                          child: Text("Por definir",
                              style: TextStyle(fontFamily: AppTypography.display, fontSize: 24, fontWeight: FontWeight.w800, color: AppColors.scorifyTextMuted)),
                        ),
                ),
                const SizedBox(height: 8),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(Icons.schedule_rounded, size: 15, color: _mint),
                    const SizedBox(width: 5),
                    // Solo la hora: el lugar ya sale en el campeonato (como la web).
                    Text(tableNumber != null ? "Ahora" : when.replaceAll("\n", " · "), style: _t(12.5, w: FontWeight.w700)),
                  ],
                ),
                const SizedBox(height: 18),
                // Pie de la tarjeta (como la web): dos acciones de texto con un
                // divisor, en vez de dos bloques que competían con el cartel.
                Container(
                  decoration: BoxDecoration(border: Border(top: BorderSide(color: AppColors.scorifyInk.withValues(alpha: 0.08)))),
                  child: IntrinsicHeight(
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Expanded(
                          child: InkWell(
                            onTap: onOpponent,
                            child: Padding(
                              padding: const EdgeInsets.symmetric(vertical: 13),
                              child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                                Icon(Icons.person_outline_rounded, size: 17, color: onOpponent == null ? AppColors.scorifyTextMuted : _mint),
                                const SizedBox(width: 6),
                                Text("Ver rival", style: _t(13.5, w: FontWeight.w600, c: onOpponent == null ? AppColors.scorifyTextMuted : AppColors.scorifyText)),
                              ]),
                            ),
                          ),
                        ),
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 10),
                          child: Container(width: 1, color: AppColors.scorifyInk.withValues(alpha: 0.08)),
                        ),
                        Expanded(
                          child: InkWell(
                            onTap: onDetail,
                            child: Padding(
                              padding: const EdgeInsets.symmetric(vertical: 13),
                              child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                                Text("Ver detalle", style: _t(13.5, w: FontWeight.w600, c: _mint)),
                                const SizedBox(width: 2),
                                Icon(Icons.chevron_right_rounded, size: 19, color: _mint),
                              ]),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Rendimiento: anillo de efectividad, partidos/victorias/derrotas y una
/// curva con tu diferencia de sets acumulada partido a partido (sube con
/// cada victoria —más con un 3-0—, baja con cada derrota).
class HomePerformanceCard extends StatelessWidget {
  final int played;
  final int won;
  final List<int> trend; // sets ganados − perdidos por partido, del más antiguo al más reciente
  final VoidCallback onStats;
  const HomePerformanceCard({super.key, required this.played, required this.won, required this.trend, required this.onStats});

  @override
  Widget build(BuildContext context) {
    final lost = math.max(0, played - won);
    final rate = played == 0 ? 0.0 : won / played;
    Widget stat(String value, String label) => Expanded(
      child: Column(
        children: [
          Text(value, style: _num(36)),
          const SizedBox(height: 2),
          Text(label, style: _t(12, c: AppColors.scorifyTextMuted)),
        ],
      ),
    );
    Widget sep() => Container(width: 1, height: 44, color: AppColors.scorifyInk.withValues(alpha: 0.10));
    return HomeCard(
      padding: EdgeInsets.zero,
      child: Stack(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
            child: Column(
              children: [
                HomeCardTitle(icon: Icons.bar_chart_rounded, title: "Rendimiento", action: "Ver estadísticas", onAction: onStats),
                const SizedBox(height: 14),
                Row(
                  children: [
                    StatGauge(
                      fraction: played == 0 ? 0 : rate,
                      value: played == 0 ? "—" : "${(rate * 100).round()}%",
                      caption: "Efectividad",
                      size: 96,
                      stroke: 6,
                      open: false,
                      valueSize: 22,
                    ),
                    const SizedBox(width: 14),
                    stat("$played", "Partidos"),
                    sep(),
                    stat("$won", "Victorias"),
                    sep(),
                    stat("$lost", "Derrotas"),
                  ],
                ),
                // Espacio para la línea de tendencia, bajo los números.
                const SizedBox(height: 32),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// los últimos 5 resultados (G/P).
class HomeStreakCardV2 extends StatelessWidget {
  final List<bool> form; // últimos 5, del más antiguo al más reciente
  final int streak; // racha actual (cantidad)
  final bool winning;
  final int bestPrevious; // mejor racha de victorias anterior
  final VoidCallback? onTap;
  const HomeStreakCardV2({
    super.key,
    required this.form,
    required this.streak,
    required this.winning,
    required this.bestPrevious,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final color = winning ? _lime : AppColors.scorifyNegative;
    String? compare;
    if (winning && streak > 0) {
      if (streak > bestPrevious && bestPrevious > 0) {
        compare = "+${streak - bestPrevious} vs. tu mejor racha anterior";
      } else if (streak == bestPrevious && bestPrevious > 0) {
        compare = "Igualas tu mejor racha";
      } else if (bestPrevious > streak) {
        compare = "Tu mejor racha: $bestPrevious";
      }
    }
    return HomeCard(
      onTap: onTap,
      padding: EdgeInsets.zero,
      child: Stack(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 10, 14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                HomeCardTitle(icon: Icons.local_fire_department_rounded, title: "Racha actual", color: color),
                const SizedBox(height: 6),
                Row(
                  children: [
                    if (form.isEmpty)
                      Expanded(
                        child: Text("Juega tu primer partido", style: _t(16, w: FontWeight.w600)),
                      )
                    else ...[
                      Text("$streak", style: _num(58)),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              winning ? (streak == 1 ? "victoria" : "victorias") : (streak == 1 ? "derrota" : "derrotas"),
                              style: _t(19, w: FontWeight.w600),
                            ),
                            if (compare != null)
                              Row(
                                children: [
                                  if (compare.startsWith("+")) Icon(Icons.arrow_upward_rounded, size: 13, color: _mint),
                                  const SizedBox(width: 2),
                                  Flexible(
                                    child: Text(
                                      compare,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: _t(11, c: AppColors.scorifyTextMuted),
                                    ),
                                  ),
                                ],
                              ),
                          ],
                        ),
                      ),
                    ],
                    for (final w in form)
                      Container(
                        width: 28,
                        height: 28,
                        margin: const EdgeInsets.symmetric(horizontal: 2),
                        alignment: Alignment.center,
                        // Estilo panel: caja oscura con filete del color (antes círculo sólido).
                        decoration: panelBox(color: w ? _lime : AppColors.scorifyNegative),
                        child: Text(
                          w ? "G" : "P",
                          style: _t(12, w: FontWeight.w700, c: w ? _lime : AppColors.scorifyNegative),
                        ),
                      ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Un resultado para la tarjeta "Últimos resultados".
class HomeResult {
  final bool won;
  final String score; // "3 - 1" (tus sets primero)
  final String opponent;
  final String date; // "21 Sep"
  final VoidCallback onTap;
  HomeResult({required this.won, required this.score, required this.opponent, required this.date, required this.onTap});
}

class HomeResultsCard extends StatefulWidget {
  final List<HomeResult> results;
  final VoidCallback onAll;
  const HomeResultsCard({super.key, required this.results, required this.onAll});

  @override
  State<HomeResultsCard> createState() => _HomeResultsCardState();
}

class _HomeResultsCardState extends State<HomeResultsCard> {
  int _page = 0;

  @override
  Widget build(BuildContext context) {
    final results = widget.results;
    final onAll = widget.onAll;
    final pages = ((results.length + 3) ~/ 4).clamp(1, 3);
    final page = _page.clamp(0, pages - 1);
    final shown = results.skip(page * 4).take(4).toList();
    return HomeCard(
      padding: const EdgeInsets.fromLTRB(14, 14, 14, 14),
      child: Column(
        children: [
          HomeCardTitle(
            icon: Icons.schedule_rounded,
            title: "Últimos resultados",
            action: "Ver todos",
            onAction: onAll,
            color: AppColors.scorifyText,
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              for (var i = 0; i < 4; i++) ...[
                if (i > 0) const SizedBox(width: 6),
                Expanded(child: i < shown.length ? _ResultTile(r: shown[i]) : const SizedBox.shrink()),
              ],
            ],
          ),
          if (pages > 1) ...[
            const SizedBox(height: 10),
            Row(
              children: [
                PagerButton(next: false, onTap: page > 0 ? () => setState(() => _page = page - 1) : null),
                Expanded(
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      for (var i = 0; i < pages; i++)
                        Container(
                          margin: const EdgeInsets.symmetric(horizontal: 3),
                          width: i == page ? 18 : 6,
                          height: 6,
                          decoration: BoxDecoration(
                            color: i == page ? AppColors.scorifyMint : AppColors.scorifySurface2,
                            borderRadius: BorderRadius.circular(Panel.buttonRadius),
                          ),
                        ),
                    ],
                  ),
                ),
                PagerButton(next: true, onTap: page < pages - 1 ? () => setState(() => _page = page + 1) : null),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

class _ResultTile extends StatelessWidget {
  final HomeResult r;
  const _ResultTile({required this.r});

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppColors.scorifyInk.withValues(alpha: 0.04),
      borderRadius: BorderRadius.circular(Panel.radius),
      child: InkWell(
        onTap: r.onTap,
        borderRadius: BorderRadius.circular(Panel.radius),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(8, 8, 6, 8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    width: 20,
                    height: 20,
                    alignment: Alignment.center,
                    decoration: panelBox(color: r.won ? _lime : AppColors.scorifyNegative),
                    child: Text(
                      r.won ? "G" : "P",
                      style: _t(10, w: FontWeight.w700, c: r.won ? _lime : AppColors.scorifyNegative),
                    ),
                  ),
                  const SizedBox(width: 6),
                  Flexible(
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(r.score, style: _t(15, w: FontWeight.w600)),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                "vs. ${r.opponent}",
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: _t(10, c: AppColors.scorifyTextMuted),
              ),
              const SizedBox(height: 2),
              Text(r.date, style: _t(10, c: AppColors.scorifyTextMuted)),
            ],
          ),
        ),
      ),
    );
  }
}

/// Campeonato con la inscripción abierta (para el carrusel del Inicio).
class HomeOpenItem {
  final String name;
  final String when; // "Sáb. 12 Oct"
  final String? place;
  final VoidCallback onTap;
  final int? players;
  final IconData? icon;
  /// Etiquetas chicas junto al nombre: (texto, color).
  final List<(String, Color)> tags;
  HomeOpenItem({
    required this.name,
    required this.when,
    this.place,
    required this.onTap,
    this.players,
    this.icon,
    this.tags = const [],
  });
}

/// "Inscripciones abiertas": la invitación principal a jugar.
class HomeOpenTournamentsCard extends StatelessWidget {
  final List<HomeOpenItem> items;
  final VoidCallback onAll;
  const HomeOpenTournamentsCard({super.key, required this.items, required this.onAll});

  @override
  Widget build(BuildContext context) {
    return HomeCard(
      padding: const EdgeInsets.fromLTRB(14, 14, 0, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(right: 14),
            child: HomeCardTitle(icon: Icons.how_to_reg_rounded, title: "Inscripciones abiertas", action: "Ver todos", onAction: onAll),
          ),
          const SizedBox(height: 12),
          SizedBox(
            height: 112,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.only(right: 14),
              itemCount: items.length,
              separatorBuilder: (_, __) => const SizedBox(width: 10),
              itemBuilder: (_, i) {
                final it = items[i];
                return SizedBox(
                  width: items.length == 1 ? MediaQuery.sizeOf(context).width - 60 : 230,
                  child: Material(
                    color: AppColors.scorifyInk.withValues(alpha: 0.04),
                    borderRadius: BorderRadius.circular(Panel.radius),
                    child: InkWell(
                      onTap: it.onTap,
                      borderRadius: BorderRadius.circular(Panel.radius),
                      child: Padding(
                        padding: const EdgeInsets.all(12),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              it.name,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: _t(14, w: FontWeight.w600, h: 1.2),
                            ),
                            const Spacer(),
                            Row(
                              children: [
                                Icon(Icons.event_rounded, size: 14, color: _mint),
                                const SizedBox(width: 4),
                                Text(it.when, style: _t(12)),
                              ],
                            ),
                            if ((it.place ?? "").trim().isNotEmpty) ...[
                              const SizedBox(height: 2),
                              Row(
                                children: [
                                  Icon(Icons.place_rounded, size: 14, color: _mint),
                                  const SizedBox(width: 4),
                                  Expanded(
                                    child: Text(
                                      it.place!.trim(),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: _t(12, c: AppColors.scorifyTextMuted),
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ],
                        ),
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

/// Un evento de "Esta semana".
class HomeWeekItem {
  final String day; // "SÁB"
  final String date; // "12"
  final String title;
  final String subtitle;
  final VoidCallback onTap;
  HomeWeekItem({required this.day, required this.date, required this.title, required this.subtitle, required this.onTap});
}

class HomeWeekCard extends StatelessWidget {
  final List<HomeWeekItem> items;
  final VoidCallback onCalendar;
  const HomeWeekCard({super.key, required this.items, required this.onCalendar});

  @override
  Widget build(BuildContext context) {
    return HomeCard(
      padding: const EdgeInsets.fromLTRB(14, 14, 14, 8),
      child: Column(
        children: [
          HomeCardTitle(icon: Icons.date_range_rounded, title: "Próximos eventos", action: "Calendario", onAction: onCalendar),
          const SizedBox(height: 6),
          if (items.isEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 4, bottom: 10),
              child: Text("No tienes eventos en los próximos 14 días.", style: _t(13, c: AppColors.scorifyTextMuted)),
            ),
          for (var i = 0; i < items.length; i++) ...[
            if (i > 0) Divider(height: 1, color: AppColors.scorifyInk.withValues(alpha: 0.08)),
            InkWell(
              onTap: items[i].onTap,
              borderRadius: BorderRadius.circular(Panel.radius),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 9),
                child: Row(
                  children: [
                    Container(
                      width: 42,
                      padding: const EdgeInsets.symmetric(vertical: 5),
                      decoration: panelBox(color: _mint),
                      child: Column(
                        children: [
                          Text(
                            items[i].day,
                            style: _t(11, w: FontWeight.w600, c: _mint, ls: 0.3),
                          ),
                          Text(items[i].date, style: _t(17, w: FontWeight.w600, h: 1.1)),
                        ],
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            items[i].title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: _t(14, w: FontWeight.w600),
                          ),
                          Text(
                            items[i].subtitle,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: _t(12, c: AppColors.scorifyTextMuted),
                          ),
                        ],
                      ),
                    ),
                    Icon(Icons.chevron_right_rounded, color: AppColors.scorifyTextMuted),
                  ],
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// Un logro positivo (solo se muestra cuando lo hay): racha o último podio.
class HomeHighlightCard extends StatelessWidget {
  final IconData icon;
  final Color color;
  final String title;
  final String subtitle;
  const HomeHighlightCard({super.key, required this.icon, required this.color, required this.title, required this.subtitle});

  @override
  Widget build(BuildContext context) {
    return HomeCard(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
      child: Row(
        children: [
          Container(
            width: 44,
            height: 44,
            decoration: panelBox(color: color, circle: true),
            child: Icon(icon, color: color, size: 24),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: _t(15, w: FontWeight.w600)),
                const SizedBox(height: 2),
                Text(
                  subtitle,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: _t(12.5, c: AppColors.scorifyTextMuted),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Un paso de la guía para nuevos.
class HomeStep {
  final String title;
  final bool done;
  final VoidCallback onTap;
  HomeStep({required this.title, required this.done, required this.onTap});
}

/// "Empieza en MyTTM": guía para quien recién llega. Desaparece cuando
/// completó todos los pasos.
class HomeOnboardingCard extends StatelessWidget {
  final List<HomeStep> steps;
  const HomeOnboardingCard({super.key, required this.steps});

  @override
  Widget build(BuildContext context) {
    final done = steps.where((s) => s.done).length;
    return HomeCard(
      gradient: _glass,
      padding: const EdgeInsets.fromLTRB(14, 14, 14, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Expanded(
                child: HomeCardTitle(icon: Icons.rocket_launch_rounded, title: "Empieza en MyTTM"),
              ),
              Text("$done de ${steps.length}", style: _t(12, c: AppColors.scorifyTextMuted)),
            ],
          ),
          const SizedBox(height: 10),
          ClipRRect(
            borderRadius: BorderRadius.circular(Panel.buttonRadius),
            child: LinearProgressIndicator(
              value: steps.isEmpty ? 0 : done / steps.length,
              minHeight: 5,
              backgroundColor: AppColors.scorifyInk.withValues(alpha: 0.08),
              color: _mint,
            ),
          ),
          const SizedBox(height: 6),
          for (final s in steps)
            InkWell(
              onTap: s.done ? null : s.onTap,
              borderRadius: BorderRadius.circular(Panel.radius),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 9),
                child: Row(
                  children: [
                    Container(
                      width: 24,
                      height: 24,
                      decoration: s.done
                          ? panelBox(color: _mint, circle: true)
                          : BoxDecoration(shape: BoxShape.circle, border: Border.all(color: AppColors.scorifyTextMuted, width: 1.5)),
                      child: s.done ? Icon(Icons.check_rounded, size: 16, color: _mint) : null,
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        s.title,
                        style: _t(14, w: FontWeight.w500, c: s.done ? AppColors.scorifyTextMuted : AppColors.scorifyText),
                      ),
                    ),
                    if (!s.done) Icon(Icons.chevron_right_rounded, color: AppColors.scorifyTextMuted),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// Acceso rápido del Inicio (ícono + texto).
class HomeQuick {
  final IconData icon;
  final String label;
  final VoidCallback onTap;
  HomeQuick(this.icon, this.label, this.onTap);
}

/// Fila de accesos rápidos: siempre visible, ordena el Inicio.
class HomeQuickActions extends StatelessWidget {
  final List<HomeQuick> items;
  const HomeQuickActions({super.key, required this.items});

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        for (var i = 0; i < items.length; i++) ...[
          if (i > 0) const SizedBox(width: 10),
          Expanded(
            child: HomeCard(
              onTap: items[i].onTap,
              padding: const EdgeInsets.symmetric(vertical: 12),
              child: Column(
                children: [
                  Icon(items[i].icon, color: _mint, size: 24),
                  const SizedBox(height: 6),
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(items[i].label, style: _t(11.5, w: FontWeight.w500)),
                  ),
                ],
              ),
            ),
          ),
        ],
      ],
    );
  }
}

/// "Tu temporada": solo números que suben (jugados, campeonatos, podios).
class HomeSeasonCard extends StatelessWidget {
  final int played;
  final int tournaments;
  final int podiums;
  const HomeSeasonCard({super.key, required this.played, required this.tournaments, required this.podiums});

  @override
  Widget build(BuildContext context) {
    Widget stat(IconData icon, String value, String label) => Expanded(
      child: Column(
        children: [
          Icon(icon, size: 20, color: _mint),
          const SizedBox(height: 4),
          Text(value, style: _num(32)),
          Text(
            label,
            style: _t(11, w: FontWeight.w500, c: AppColors.scorifyTextMuted, ls: 0.3),
          ),
        ],
      ),
    );
    Widget sep() => Container(width: 1, height: 44, color: AppColors.scorifyInk.withValues(alpha: 0.10));
    return HomeCard(
      padding: const EdgeInsets.fromLTRB(14, 14, 14, 14),
      child: Column(
        children: [
          const HomeCardTitle(icon: Icons.auto_graph_rounded, title: "Tu temporada"),
          const SizedBox(height: 12),
          Row(
            children: [
              stat(Icons.sports_tennis_rounded, "$played", "Partidos"),
              sep(),
              stat(Icons.flag_rounded, "$tournaments", "Campeonatos"),
              sep(),
              stat(Icons.emoji_events_rounded, "$podiums", "Podios"),
            ],
          ),
        ],
      ),
    );
  }
}

/// Banner deportivo del centro del Inicio. Si existe la imagen
/// (assets/images/home_banner.jpg) va de fondo; mientras tanto, un fondo
/// provisional con degradado y una paleta tenue.
class HomeBanner extends StatelessWidget {
  final String title;
  final String button;
  final VoidCallback onTap;
  final String? imageAsset;
  const HomeBanner({super.key, required this.title, required this.button, required this.onTap, this.imageAsset});

  @override
  Widget build(BuildContext context) {
    return CardBorder(
      child: ClipRRect(
        borderRadius: BorderRadius.circular(Panel.buttonRadius),
        child: SizedBox(
          height: 170,
          child: Stack(
            fit: StackFit.expand,
            children: [
              if (imageAsset != null)
                Image.asset(imageAsset!, fit: BoxFit.cover, alignment: Alignment.centerRight)
              else
                const DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.centerLeft,
                      end: Alignment.centerRight,
                      colors: [Color(0xFF0A1824), Color(0xFF0E2233)],
                    ),
                  ),
                ),
              // Oscurece la izquierda para que el texto se lea sobre la foto.
              const DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.centerLeft,
                    end: Alignment.centerRight,
                    colors: [Color(0xE604151C), Color(0x0004151C)],
                    stops: [0.25, 0.75],
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(18, 18, 18, 18),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    SizedBox(
                      width: 200,
                      child: Text(title, style: _t(20, w: FontWeight.w700, h: 1.2)),
                    ),
                    const SizedBox(height: 14),
                    AppButton(label: button, trailingIcon: Icons.chevron_right_rounded, onPressed: onTap, height: 38, expand: false),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Un campeonato en el que estás inscrito.
class HomeMyTournament {
  final String name;
  final String detail; // categoría
  final String status; // "En curso" / "Sáb. 12 Oct"
  final bool live;
  final VoidCallback onTap;
  HomeMyTournament({required this.name, required this.detail, required this.status, required this.live, required this.onTap});
}

/// "Mis campeonatos": en curso o por jugar. Vacío: invita a inscribirse.
class HomeMyTournamentsCard extends StatelessWidget {
  final List<HomeMyTournament> items;
  final VoidCallback onBrowse;
  const HomeMyTournamentsCard({super.key, required this.items, required this.onBrowse});

  @override
  Widget build(BuildContext context) {
    return HomeCard(
      padding: const EdgeInsets.fromLTRB(14, 14, 14, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          HomeCardTitle(
            icon: Icons.emoji_events_rounded,
            title: "Mis campeonatos",
            action: items.isEmpty ? "Explorar" : "Ver todos",
            onAction: onBrowse,
          ),
          const SizedBox(height: 6),
          if (items.isEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 4, bottom: 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    "Aún no estás inscrito en ningún campeonato. Cuando te inscribas, aparecerán aquí.",
                    style: _t(13, c: AppColors.scorifyTextMuted),
                  ),
                ],
              ),
            )
          else
            for (var i = 0; i < items.length; i++) ...[
              if (i > 0) Divider(height: 1, color: AppColors.scorifyInk.withValues(alpha: 0.08)),
              InkWell(
                onTap: items[i].onTap,
                borderRadius: BorderRadius.circular(Panel.radius),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 10),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              items[i].name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: _t(14, w: FontWeight.w600),
                            ),
                            Text(
                              items[i].detail,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: _t(12, c: AppColors.scorifyTextMuted),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                        decoration: BoxDecoration(
                          color: (items[i].live ? _lime : _mint).withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(Panel.radius),
                        ),
                        child: Text(
                          items[i].status,
                          style: _t(11.5, w: FontWeight.w600, c: items[i].live ? _lime : _mint),
                        ),
                      ),
                      Icon(Icons.chevron_right_rounded, color: AppColors.scorifyTextMuted),
                    ],
                  ),
                ),
              ),
            ],
        ],
      ),
    );
  }
}

/// Estado del partido: "EN MESA 3" con un punto cyan (está pasando ahora) que late, o
/// "Faltan 2 h 15 min" (se actualiza cada 30 s). Nada si no hay hora.
class _LiveStatus extends StatefulWidget {
  final DateTime? startsAt;
  final int? tableNumber;
  const _LiveStatus({this.startsAt, this.tableNumber});

  @override
  State<_LiveStatus> createState() => _LiveStatusState();
}

class _LiveStatusState extends State<_LiveStatus> with SingleTickerProviderStateMixin {
  late final AnimationController _pulse = AnimationController(vsync: this, duration: const Duration(milliseconds: 1100))
    ..repeat(reverse: true);
  Timer? _tick;

  @override
  void initState() {
    super.initState();
    _tick = Timer.periodic(const Duration(seconds: 30), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _tick?.cancel();
    _pulse.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (widget.tableNumber != null) {
      return Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          FadeTransition(
            opacity: Tween(begin: 0.35, end: 1.0).animate(_pulse),
            child: Container(
              width: 9,
              height: 9,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: AppColors.scorifyLive,
              ),
            ),
          ),
          const SizedBox(width: 6),
          Text(
            "EN MESA ${widget.tableNumber}",
            style: _t(12, w: FontWeight.w700, c: AppColors.scorifyLive, ls: 0.3),
          ),
        ],
      );
    }
    final at = widget.startsAt;
    if (at == null) return const SizedBox.shrink();
    final left = at.difference(DateTime.now());
    if (left.isNegative)
      return Text(
        "Por comenzar",
        style: _t(12, w: FontWeight.w600, c: _mint),
      );
    final h = left.inHours, m = left.inMinutes % 60;
    final text = left.inDays >= 1
        ? "Faltan ${left.inDays} ${left.inDays == 1 ? "día" : "días"}"
        : h > 0
        ? "Faltan $h h $m min"
        : "Faltan $m min";
    return Text(
      text,
      style: _t(12, w: FontWeight.w600, c: _mint),
    );
  }
}

/// "Mis campeonatos" en carrusel: tarjetas con insignia de iniciales,
/// nombre, categoría y un chip "en 5 días" / "EN CURSO".
class HomeMyTournamentsCarousel extends StatelessWidget {
  final List<HomeMyTournament> items;
  final VoidCallback onBrowse;
  const HomeMyTournamentsCarousel({super.key, required this.items, required this.onBrowse});

  static String _initials(String name) {
    final words = name.split(RegExp(r"\s+")).where((w) => w.length > 2 && w[0].toUpperCase() == w[0]).toList();
    final src = words.isEmpty ? name.split(RegExp(r"\s+")) : words;
    return src.take(2).map((w) => w.isEmpty ? "" : w[0].toUpperCase()).join();
  }

  static const _badgeColors = [Color(0xFF2D8CFF), Color(0xFF00C8FF), Color(0xFF2FD67B), Color(0xFFFFA62B), Color(0xFF8B7CF6)];

  @override
  Widget build(BuildContext context) {
    if (items.isEmpty) return HomeMyTournamentsCard(items: items, onBrowse: onBrowse);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 2),
          child: HomeCardTitle(icon: Icons.emoji_events_rounded, title: "Mis campeonatos", action: "Ver todos", onAction: onBrowse),
        ),
        const SizedBox(height: 10),
        SizedBox(
          height: 150,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            itemCount: items.length,
            separatorBuilder: (_, __) => const SizedBox(width: 10),
            itemBuilder: (_, i) {
              final it = items[i];
              final color = _badgeColors[it.name.hashCode.abs() % _badgeColors.length];
              return SizedBox(
                width: items.length == 1 ? MediaQuery.sizeOf(context).width - 32 : 200,
                child: HomeCard(
                  onTap: it.onTap,
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Container(
                            width: 42,
                            height: 42,
                            alignment: Alignment.center,
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(Panel.radius),
                              color: color,
                            ),
                            child: Text(
                              _initials(it.name),
                              style: _t(15, w: FontWeight.w700, c: AppColors.scorifyOnMint),
                            ),
                          ),
                          const Spacer(),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                            decoration: BoxDecoration(
                              color: (it.live ? _lime : _mint).withValues(alpha: 0.12),
                              borderRadius: BorderRadius.circular(Panel.radius),
                            ),
                            child: Text(
                              it.status,
                              style: _t(11.5, w: FontWeight.w700, c: it.live ? _lime : _mint),
                            ),
                          ),
                        ],
                      ),
                      const Spacer(),
                      Text(
                        it.name,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: _t(14.5, w: FontWeight.w600, h: 1.2),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        it.detail,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: _t(12, c: AppColors.scorifyTextMuted),
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
      ],
    );
  }
}

/// Portada del Inicio (a la derecha de la foto): saludo, titular con
/// "desafío" en degradado, bajada y botón.
class HomeHeroText extends StatelessWidget {
  final String greeting; // "Buenas tardes, Ignacio"
  final String? contextLine; // "Tienes un partido hoy"
  final VoidCallback onGreeting;
  const HomeHeroText({super.key, required this.greeting, this.contextLine, required this.onGreeting});

  @override
  Widget build(BuildContext context) {
    const shadow = [Shadow(color: Color(0xCC000000), blurRadius: 14)];
    final parts = greeting.replaceAll(" 👋", "").split(", ");
    return TapFeedback(
      onTap: onGreeting,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            parts.first,
            style: _t(14, w: FontWeight.w500, c: AppColors.scorifyText.withValues(alpha: 0.85)).copyWith(shadows: shadow),
          ),
          if (parts.length > 1)
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(
                parts.sublist(1).join(", "),
                maxLines: 1,
                style: _t(26, w: FontWeight.w700, h: 1.15).copyWith(shadows: shadow),
              ),
            ),
          const SizedBox(height: 10),
          Container(
            width: 32,
            height: 3,
            decoration: BoxDecoration(gradient: appButtonGradient, borderRadius: BorderRadius.circular(Panel.buttonRadius)),
          ),
          if (contextLine != null) ...[
            const SizedBox(height: 10),
            Text(
              contextLine!,
              textAlign: TextAlign.left,
              style: _t(13, w: FontWeight.w500, c: _mint, h: 1.3).copyWith(shadows: shadow),
            ),
          ],
        ],
      ),
    );
  }
}

/// "Próximo desafío": tu próximo campeonato o el primero con inscripción.
class HomeChallengeCard extends StatelessWidget {
  final String kicker;
  final String name;
  final String? date;
  final String? place;
  final int? players;
  final String? chip; // "En inscripción" / "Inscrito"
  /// Texto bajo el nombre (estado vacío).
  final String? subtitle;
  final String button;
  final VoidCallback onTap;
  const HomeChallengeCard({
    super.key,
    this.kicker = "Próximo desafío",
    required this.name,
    this.date,
    this.place,
    this.players,
    this.chip,
    this.subtitle,
    this.button = "Ver campeonato",
    required this.onTap,
  });

  // Estilo panel, igual que "Próximo partido": franja de título con la
  // línea encendida, nombre centrado, filas etiqueta | dato en caja oscura y
  // el botón a todo el ancho (antes: kicker lima, nombre grande a la
  // izquierda y datos sueltos, que rompía el diseño).
  @override
  Widget build(BuildContext context) {
    Widget field(String label, String value) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 7),
      child: Row(
        children: [
          Expanded(flex: 4, child: Text(label, style: _t(13, w: FontWeight.w700, ls: 0.3))),
          const SizedBox(width: 10),
          Expanded(
            flex: 6,
            child: Container(
              constraints: const BoxConstraints(minHeight: 34),
              alignment: Alignment.centerLeft,
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: panelBox(),
              child: Text(value, maxLines: 2, overflow: TextOverflow.ellipsis, style: _t(12.5, w: FontWeight.w500, h: 1.25)),
            ),
          ),
        ],
      ),
    );
    Widget divider() => Container(height: 1, color: AppColors.scorifyCardBorder.withValues(alpha: 0.7));
    final rows = <Widget>[
      if (date != null) field("Fecha", date!),
      if ((place ?? "").trim().isNotEmpty) field("Lugar", place!.trim()),
      if (players != null) field("Jugadores", "$players ${players == 1 ? "inscrito" : "inscritos"}"),
    ];
    return SectionCard(
      title: kicker,
      icon: Icons.emoji_events_rounded,
      onTap: onTap,
      trailing: chip == null ? null : PanelChip(label: chip!, color: _lime, fontSize: 11),
      padding: const EdgeInsets.fromLTRB(14, 14, 14, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            name,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.center,
            style: _t(17, w: FontWeight.w700, h: 1.25),
          ),
          if (subtitle != null) ...[
            const SizedBox(height: 4),
            Text(subtitle!, textAlign: TextAlign.center, style: _t(12.5, c: AppColors.scorifyTextMuted, h: 1.35)),
          ],
          if (rows.isNotEmpty) ...[
            const SizedBox(height: 12),
            divider(),
            for (final r in rows) ...[r, divider()],
          ],
          const SizedBox(height: 12),
          AppButton(label: button, trailingIcon: Icons.chevron_right_rounded, onPressed: onTap, height: 40),
        ],
      ),
    );
  }
}

/// Tarjeta chica (mitad de ancho): ícono en círculo, un número grande
/// con su etiqueta y una sola acción.
class HomeTile extends StatelessWidget {
  final IconData icon;
  final String value; // "2"
  final String title; // "Mis campeonatos"
  final String caption; // "inscritos"
  final String action;
  final VoidCallback onTap;

  /// Si el número es 0, se muestra esto en vez de un "0" gigante.
  final String? emptyText;

  /// Degradado de fondo (homeGradientTeal / homeGradientEmerald).
  final Gradient? gradient;
  const HomeTile({
    super.key,
    this.gradient,
    required this.icon,
    required this.value,
    required this.title,
    required this.caption,
    required this.action,
    required this.onTap,
    this.emptyText,
  });

  @override
  Widget build(BuildContext context) {
    // Las dos tarjetas de abajo usan los paneles de imagen (assets/images/card_paneles.png).
    return HomeCard(
      onTap: onTap,
      gradient: gradient,
      padding: EdgeInsets.zero,
      child: Stack(
        clipBehavior: Clip.hardEdge,
        children: [
          // Premium: sin ícono ni enlace; el número grande y fino manda,
          // con el nombre en mayúsculas chicas y el detalle debajo.
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 18, 18, 18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text(title.toUpperCase(), maxLines: 1, style: _t(10.5, w: FontWeight.w700, c: _tileAccent, ls: 1.6)),
                ),
                const SizedBox(height: 10),
                if (value == "0" && emptyText != null) ...[
                  // Sin datos: una frase en vez de un 0 grande (no se ve "muerto").
                  Text(emptyText!, maxLines: 2, style: _lux(16, FontWeight.w300)),
                ] else ...[
                  Text(value,
                      style: TextStyle(
                        fontFamily: AppTypography.display,
                        fontSize: 48,
                        height: 1.0,
                        letterSpacing: -1.5,
                        fontWeight: FontWeight.w300,
                        color: AppColors.scorifyInk,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      )),
                  const SizedBox(height: 6),
                  Text(caption, maxLines: 1, overflow: TextOverflow.ellipsis, style: _t(12, c: const Color(0x99FFFFFF))),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Sección del Inicio sin datos todavía: el mismo panel con su título (así
/// la estructura del Inicio es siempre la misma) y un "No se registran…"
/// con la explicación de cuándo va a aparecer algo, en vez de esconderla.
class HomeEmptyCard extends StatelessWidget {
  final String title;
  final IconData icon;
  final String message;
  final String? hint;
  final String? action;
  final VoidCallback? onAction;
  /// Línea con datos reales bajo el título de la card "Tu próximo desafío".
  final String? detail;
  /// Encabezado del Inicio para ponerlo encima de la foto ("Buscar campeonatos").
  final Widget? header;
  const HomeEmptyCard({super.key, required this.title, required this.icon, required this.message, this.hint, this.action, this.onAction, this.detail, this.header});

  /// "Bienvenido a MyTTM": la marca como el logo, "My" en blanco y "TTM" en
  /// verde, cursiva y negrita.
  Widget _title() {
    final base = _t(22, w: FontWeight.w700, h: 1.2);
    const brand = "MyTTM";
    final i = title.indexOf(brand);
    if (i < 0) return Text(title, style: base);
    final mark = base.copyWith(fontStyle: FontStyle.italic, fontWeight: FontWeight.w800);
    return Text.rich(
      TextSpan(
        style: base,
        children: [
          TextSpan(text: title.substring(0, i)),
          TextSpan(text: "My", style: mark.copyWith(color: AppColors.scorifyText)),
          TextSpan(text: "TTM", style: mark.copyWith(color: _mint)),
          TextSpan(text: title.substring(i + brand.length)),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    // Sin inscripciones: solo el botón-imagen "Buscar campeonatos", sin la tarjeta que lo encerraba.
    if (action == "Buscar campeonatos") return _ImageButton(onTap: onAction, detail: detail, header: header);
    // Tarjeta destacada (filo iluminado con halo): ícono grande, título con
    // la marca resaltada, el mensaje y el botón principal en degradado.
    return HomeCard(
      gradient: _glassFeatured,
      padding: const EdgeInsets.fromLTRB(18, 20, 18, 18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Icon(icon, size: 40, color: _mint),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _title(),
                    const SizedBox(height: 6),
                    Text(message, style: _t(14, c: AppColors.scorifyTextMuted, h: 1.35)),
                  ],
                ),
              ),
            ],
          ),
          if (hint != null) ...[
            const SizedBox(height: 10),
            Text(hint!, style: _t(13, c: AppColors.scorifyTextMuted, h: 1.4)),
          ],
          if (action != null) ...[
            const SizedBox(height: 16),
            // "Buscar campeonatos": el botón es una imagen.
            action == "Buscar campeonatos"
                ? _ImageButton(onTap: onAction)
                : AppButton(
                    label: action!,
                    icon: Icons.search_rounded,
                    trailingIcon: Icons.chevron_right_rounded,
                    onPressed: onAction,
                    height: 50,
                  ),
          ],
        ],
      ),
    );
  }
}

/// Inicio sin campeonatos: el encabezado (☰ · M · campana · perfil) y el
/// botón "Buscar campeonatos", sin foto de fondo.
class _ImageButton extends StatelessWidget {
  final VoidCallback? onTap;
  final String? detail;
  final Widget? header;
  const _ImageButton({this.onTap, this.detail, this.header});

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // El botón "Buscar campeonatos" va al final del Inicio (HomeSearchButton).
        if (header != null) ...[header!, const SizedBox(height: 20)],
      ],
    );
  }
}

/// "Buscar campeonatos" con el mismo estilo que "Continuar con Google" del
/// login: negro translúcido, filete fino, esquinas rectas y texto centrado,
/// sin íconos.
class HomeSearchButton extends StatelessWidget {
  final VoidCallback? onTap;
  const HomeSearchButton({super.key, this.onTap});

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: double.infinity,
      height: 48,
      child: OutlinedButton(
        onPressed: onTap,
        style: OutlinedButton.styleFrom(
          backgroundColor: const Color(0x99000000),
          foregroundColor: Colors.white,
          side: const BorderSide(color: Color(0x40FFFFFF)),
          shape: const RoundedRectangleBorder(borderRadius: BorderRadius.zero),
        ),
        child: const Text(
          "Buscar campeonatos",
          style: TextStyle(fontFamily: "Montserrat", fontSize: 14, fontWeight: FontWeight.w600),
        ),
      ),
    );
  }
}


/// Inicio: una sección en filas (Mis inscripciones, Siguiendo) con el color
/// de las tarjetas. Si no hay nada, una fila con [emptyText].
class HomeOpenRows extends StatelessWidget {
  final String title;
  final String emptyText;
  /// Ícono de la fila vacía (dibujito en un círculo suave).
  final IconData emptyIcon;
  final String actionLabel;
  final List<HomeOpenItem> items;
  final VoidCallback onAll;
  /// Total real (se muestran solo algunas filas): va junto al título.
  final int? total;
  const HomeOpenRows({
    super.key,
    this.total,
    required this.title,
    required this.emptyText,
    this.emptyIcon = Icons.inbox_rounded,
    this.actionLabel = "Ver todos",
    required this.items,
    required this.onAll,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Título como el de la web: celeste en negrita y "Ver todos" en gris.
        WebSectionLabel(title, icon: emptyIcon, count: total, action: actionLabel, onAction: onAll, strong: true),
        const SizedBox(height: 10),
        // Vacío: solo la frase en gris (como la web), sin recuadro.
        if (items.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 2),
            child: Text(emptyText, style: _t(13.5, c: AppColors.scorifyTextMuted).copyWith(height: 1.5)),
          )
        else
        // Filas de borde a borde (estilo lista), con líneas finas entre ellas.
        EdgeToEdge(
          child: DecoratedBox(
            decoration: BoxDecoration(
              border: Border.symmetric(horizontal: BorderSide(color: AppColors.scorifyHairline)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
        if (items.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
            child: Text(emptyText, style: _t(14.5, c: AppColors.scorifyTextMuted)),
          ),
        for (var i = 0; i < items.length; i++) ...[
          if (i > 0) Divider(height: 1, thickness: 1, indent: 16, endIndent: 16, color: AppColors.scorifyHairline),
          Builder(builder: (context) {
          final it = items[i];
          return Material(
            color: Colors.transparent,
            child: InkWell(
              onTap: it.onTap,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 12, 12),
                child: Row(
                  children: [
                    if (it.icon != null) ...[
                      Icon(it.icon, size: 20, color: AppColors.scorifyMint),
                      const SizedBox(width: 12),
                    ],
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(it.name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: _t(15, w: FontWeight.w700, c: AppColors.scorifyInk)),
                          // Etiquetas en su propia línea: al lado del nombre lo cortaban.
                          if (it.tags.isNotEmpty) ...[
                            const SizedBox(height: 5),
                            Wrap(
                              spacing: 6,
                              runSpacing: 4,
                              children: [
                                for (final tag in it.tags)
                                  Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                    color: tag.$2.withValues(alpha: 0.18),
                                    child: Text(tag.$1, style: _t(10, w: FontWeight.w800, c: tag.$2)),
                                  ),
                              ],
                            ),
                          ],
                          const SizedBox(height: 4),
                          Text(
                            [it.when, if ((it.place ?? "").trim().isNotEmpty) it.place!].join("  ·  "),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: _t(12, c: AppColors.scorifyTextMuted),
                          ),
                        ],
                      ),
                    ),
                    if (it.players != null) ...[
                    const SizedBox(width: 10),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Text("${it.players}",
                            style: TextStyle(fontFamily: AppTypography.display, fontSize: 16, fontWeight: FontWeight.w800, color: AppColors.scorifyInk)),
                        Text("inscritos", style: _t(10, c: AppColors.scorifyTextFaint)),
                      ],
                    ),
                    ],
                    const SizedBox(width: 6),
                    Icon(Icons.chevron_right_rounded, color: AppColors.scorifyTextMuted, size: 22),
                  ],
                ),
              ),
            ),
          );
          }),
        ],
              ],
            ),
          ),
        ),
      ],
    );
  }
}
