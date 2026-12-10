import "package:myttmi/core/ui/flat_tabs.dart";
import "package:myttmi/core/ui/section_label.dart";
import "package:myttmi/features/home/widget/ef_nav_bar.dart";
import "package:myttmi/core/api/api_http.dart";
import "package:myttmi/core/ui/motion.dart";
import "package:myttmi/core/helpers/search_text.dart";
import "package:myttmi/core/monitoring.dart";
import "package:myttmi/core/clubs/club_crests.dart";
import "package:myttmi/core/ui/user_avatar.dart";
import "package:myttmi/core/ui/card_border.dart";
import "package:myttmi/core/ui/panel_style.dart";
import "package:url_launcher/url_launcher.dart";
import "package:myttmi/core/ui/app_button.dart";
import "package:flutter/material.dart";
import "package:myttmi/core/constants/app_config.dart";
import "package:myttmi/core/ui/app_toast.dart";
import "package:myttmi/core/constants/app_colors.dart";
import "package:myttmi/core/constants/app_typography.dart";
import "package:myttmi/core/ui/confirm_dialog.dart";
import "package:myttmi/core/ui/glass_card.dart";
import "package:myttmi/core/ui/prism_background.dart";
import "package:myttmi/core/ui/list_states.dart";
import "package:myttmi/features/player/api/player_api.dart";
import "package:myttmi/features/player/models/player_category_view_model.dart";
import "package:myttmi/features/tournament/api/tournament_api.dart";
import "package:myttmi/routes/app_routes.dart";
import "package:myttmi/features/tournament/models/tournament_model.dart";
import "package:myttmi/features/tournament/widget/live_now_section.dart";

const _months = ["ene", "feb", "mar", "abr", "may", "jun", "jul", "ago", "sep", "oct", "nov", "dic"];
const _weekdays = ["lunes", "martes", "miércoles", "jueves", "viernes", "sábado", "domingo"];

// "sábado 4 oct · 10:00"
String? _formatWhen(String? date, String? time) {
  final d = DateTime.tryParse(date ?? "");
  if (d == null) return null;
  final hhmm = (time ?? "").length >= 5 ? time!.substring(0, 5) : null;
  final day = "${_weekdays[d.weekday - 1]} ${d.day} ${_months[d.month - 1]} ${d.year}";
  return hhmm == null ? day : "$day · $hhmm hrs";
}

// Campeonato de varios días: "Sáb 14 – Dom 15 Dic 2026 · 10:00 hrs".
String? _formatWhenRange(String? date, String? end, String? time) {
  final d = DateTime.tryParse(date ?? "");
  final e = DateTime.tryParse(end ?? "");
  if (d == null || e == null || !e.isAfter(d)) return _formatWhen(date, time);
  final hhmm = (time ?? "").length >= 5 ? time!.substring(0, 5) : null;
  final from = d.month == e.month ? "${_weekdays[d.weekday - 1]} ${d.day}" : "${_weekdays[d.weekday - 1]} ${d.day} ${_months[d.month - 1]}";
  final to = "${_weekdays[e.weekday - 1]} ${e.day} ${_months[e.month - 1]} ${e.year}";
  return hhmm == null ? "$from – $to" : "$from – $to · $hhmm hrs";
}

// Día de juego de una categoría: "Sáb 14 Dic · 10:00 hrs".
String? _categoryDay(String? date, String? time) {
  final d = DateTime.tryParse(date ?? "");
  if (d == null) return null;
  final hhmm = (time ?? "").length >= 5 ? time!.substring(0, 5) : null;
  final day = "${_weekdays[d.weekday - 1]} ${d.day} ${_months[d.month - 1]}";
  return hhmm == null ? day : "$day · $hhmm hrs";
}

// 5000 → "$5.000"
String _money(int v) {
  final s = v.toString();
  final b = StringBuffer();
  for (var i = 0; i < s.length; i++) {
    if (i > 0 && (s.length - i) % 3 == 0) b.write(".");
    b.write(s[i]);
  }
  return "\$$b";
}

String _levelLabel(String l) => switch (l) {
      "regional" => "regional",
      "nacional" => "nacional",
      _ => "local",
    };

String _genderLabel(String g) => switch (g) {
      "male" => "Masculino",
      "female" => "Femenino",
      "mixed" => "Mixto",
      _ => g,
    };

/// La categoría acepta inscripciones online: en inscripciones y abierta, o
/// en grupos con la inscripción reabierta por el organizador (el servidor
/// la acepta hasta que se arma la llave).
bool _acceptsEnrollment(TournamentCategory c) =>
    c.status == "active" && (c.phase == "enrollment" || c.phase == "groups");

class TournamentDetailScreen extends StatefulWidget {
  final Tournament tournament;

  const TournamentDetailScreen({super.key, required this.tournament});

  @override
  State<TournamentDetailScreen> createState() => _TournamentDetailScreenState();
}

class _TournamentDetailScreenState extends State<TournamentDetailScreen> {
  final TournamentApi api = TournamentApi();
  late Tournament _tournament;
  List<TournamentParticipant> _participants = [];
  // Se muestra al tiro con los datos que ya trae la lista (se refresca atrás).
  bool _participantsLoaded = true;
  String? _subscribingId;

  /// Con más de estas categorías se muestran como filas compactas.
  static const _compactFrom = 3;
  /// Con más de estas, aparece el filtro (Todas / Damas / Varones / Abiertas).
  static const _filtersFrom = 6;
  String _catFilter = "all";
  /// Categoría abierta: null = la por defecto (la primera tuya), "" = ninguna.
  String? _expandedId;

  @override
  void initState() {
    super.initState();
    _tournament = widget.tournament;
    _refresh();
  }

  /// Filtradas y con las tuyas primero (el resto en el orden del organizador).
  List<TournamentCategory> _visibleCats(List<TournamentCategory> cats) {
    final out = cats.where((c) => switch (_catFilter) {
          "female" => c.gender == "female",
          "male" => c.gender == "male",
          "open" => !_tournament.isCancelled && _acceptsEnrollment(c),
          _ => true,
        }).toList();
    final mine = out.where((c) => c.isEnrolled).toList();
    return [...mine, ...out.where((c) => !c.isEnrolled)];
  }

  String? _expandedCatId(List<TournamentCategory> cats) {
    if (_expandedId != null) return _expandedId!.isEmpty ? null : _expandedId;
    for (final c in cats) {
      if (c.isEnrolled) return c.idCategory;
    }
    return null;
  }

  // Trae el torneo fresco (cupos e inscritos al día). Ya no pide la lista
  // completa de inscritos de todas las categorías: era lo que ponía lenta la
  // pantalla y solo se usaba la cantidad, que ya viene en cada categoría.
  Future<void> _refresh() async {
    try {
      final fresh = await InstantLoad.run(() => api.getTournamentById(_tournament.idTournament), (d) {
        if (mounted) setState(() => _tournament = d);
      });
      if (!mounted) return;
      setState(() {
        _tournament = fresh;
        _participantsLoaded = true;
      });
    } catch (_) {
      if (mounted) setState(() => _participantsLoaded = true);
    }
  }

  // El campeonato "empezó" cuando alguna categoría salió de inscripciones
  // (grupos generados, llave o terminada). Antes de eso no hay partidos ni
  // mesas que mirar, así que esos accesos se esconden.
  bool get _started => _tournament.categories.any((c) => c.phase != "enrollment");

  /// Alguna categoría acepta inscripciones ahora (misma regla que el botón
  /// "Inscribirme" de cada categoría).
  bool get _anyOpen => !_tournament.isCancelled && _tournament.categories.any(_acceptsEnrollment);

  Future<void> _unsubscribe(TournamentCategory c) async {
    final ok = await confirmAction(
      context,
      title: "Anular inscripción",
      message: "¿Seguro que quieres anular tu inscripción en ${c.categoryLabel}? Puedes volver a inscribirte mientras sigan abiertas las inscripciones.",
      confirmLabel: "Anular",
      danger: true,
    );
    if (!ok || !mounted) return;
    setState(() => _subscribingId = c.idCategory);
    try {
      await api.unsubscribeFromCategory(tournamentId: _tournament.idTournament, categoryId: c.idCategory);
      if (!mounted) return;
      await _refresh();
      if (!mounted) return;
      showToast(context, "Anulaste tu inscripción en ${c.categoryLabel}");
    } catch (e) {
      if (!mounted) return;
      showToast(context, e.toString(), error: true);
    } finally {
      if (mounted) setState(() => _subscribingId = null);
    }
  }

  Future<void> _subscribe(TournamentCategory c) async {
    final ok = await confirmAction(
      context,
      title: "Confirmar inscripción",
      message: "¿Quieres inscribirte en ${c.categoryLabel} de ${_tournament.tournamentName}?\n\n"
          "Inscripción: ${c.inscriptionPrice > 0 ? _money(c.inscriptionPrice) : "Gratis"}",
      confirmLabel: "Inscribirme",
    );
    if (!ok || !mounted) return;
    setState(() => _subscribingId = c.idCategory);
    try {
      await api.subscribeToCategory(
        tournamentId: _tournament.idTournament,
        categoryId: c.idCategory,
      );
      if (!mounted) return;
      await _refresh();
      if (!mounted) return;
      Monitoring.log("inscripcion", {"categoria": c.categoryLabel});
      showToast(context, "Quedaste inscrito en ${c.categoryLabel}");
    } catch (e) {
      if (!mounted) return;
      showToast(context, e.toString(), error: true);
    } finally {
      if (mounted) setState(() => _subscribingId = null);
    }
  }

  void _goMyCategory(TournamentCategory c) {
    Navigator.pushNamed(
      context,
      AppRoutes.myCategory,
      arguments: {
        "tournamentId": _tournament.idTournament,
        "tournamentName": _tournament.tournamentName,
        "categoryId": c.idCategory,
        "categoryLabel": c.categoryLabel,
      },
    );
  }

  void _go(String route) {
    Navigator.pushNamed(
      context,
      route,
      arguments: {
        "tournamentId": _tournament.idTournament,
        "tournamentName": _tournament.tournamentName,
      },
    );
  }

  // ── Como la web del jugador ───────────────────────────────────────────
  // Muchas categorías (hasta 30): buscador y filtro para encontrar la tuya.
  String _catQuery = "";
  String _catPick = "all"; // all | mine | female | male | mixed

  bool _available(TournamentCategory c) {
    final open = !_tournament.isCancelled &&
        ((c.phase == "enrollment" && c.status != "closed") || (c.phase == "groups" && c.status == "active"));
    return c.isEnrolled || (open && c.ineligibleReason == null);
  }

  bool _matchesPick(TournamentCategory c) {
    if (!matchesSearch("${c.categoryType} ${c.categoryRange} ${_gender(c.gender)}", _catQuery)) return false;
    return switch (_catPick) {
      "mine" => c.isEnrolled || c.ineligibleReason == null,
      "female" => c.gender == "female",
      "male" => c.gender == "male",
      "mixed" => c.gender == "mixed",
      _ => true,
    };
  }

  static String _gender(String g) => switch (g) { "female" => "Damas", "male" => "Varones", "mixed" => "Mixto", _ => g };
  static String _phase(String p) =>
      switch (p) { "enrollment" => "Inscripciones", "groups" => "Fase de grupos", "bracket" => "Llave", "finished" => "Finalizada", _ => p };
  static String _price(int p) => p > 0 ? _money(p) : "Gratis";
  String? _ineligible(TournamentCategory c) => switch (c.ineligibleReason) {
        "GENDER_MISMATCH" => c.gender == "female" ? "Solo para damas" : "Solo para varones",
        "AGE_NOT_ELIGIBLE" => "No cumples el rango de edad",
        "GENDER_REQUIRED" => "Falta tu género en el perfil",
        "BIRTH_DATE_REQUIRED" => "Falta tu fecha de nacimiento en el perfil",
        _ => null,
      };
  String? _when(TournamentCategory c, bool multiDay) {
    final parts = <String>[];
    if (multiDay && c.playDate != null) {
      final d = DateTime.tryParse(c.playDate!);
      if (d != null) parts.add("${_weekdays[d.weekday - 1].substring(0, 3)} ${d.day}");
    }
    if ((c.startTime ?? "").isNotEmpty) parts.add(c.startTime!);
    return parts.isEmpty ? null : parts.join(" · ");
  }


  Widget _pill(String text, {required Color bg, required Color fg, VoidCallback? onTap, IconData? icon}) => TapFeedback(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
          decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(99)),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            if (icon != null) ...[Icon(icon, size: 14, color: fg), const SizedBox(width: 4)],
            Text(text, style: TextStyle(fontFamily: AppTypography.body, fontSize: 12, fontWeight: FontWeight.w700, color: fg)),
          ]),
        ),
      );

  // Filas de lista de borde a borde (sin tarjeta), con línea arriba y abajo.
  Widget _card(List<Widget> rows) => _FullBleed(Container(
        decoration: BoxDecoration(border: Border.symmetric(horizontal: BorderSide(color: AppColors.scorifyHairline))),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          for (var i = 0; i < rows.length; i++) ...[
            if (i > 0) Divider(height: 1, thickness: 1, color: AppColors.scorifyHairline),
            rows[i],
          ],
        ]),
      ));

  /// Da el margen de 16 a todo menos a lo marcado como [_FullBleed].
  List<Widget> _bleed(List<Widget> ws) => [
        for (final w in ws) w is _FullBleed ? w.child : Padding(padding: const EdgeInsets.symmetric(horizontal: 16), child: w),
      ];

  Widget _mineRow(TournamentCategory c, bool multiDay) {
    final when = _when(c, multiDay);
    final (chip, color) = c.isPaid
        ? ("Pagada", AppColors.scorifyButterfly)
        : c.inscriptionPrice > 0
            ? ("Pago pendiente", AppColors.scorifyPending)
            : ("Gratis", AppColors.scorifyTextMuted);
    return InkWell(
      onTap: () => _goMyCategory(c),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        child: Row(children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text("${c.categoryType} ${c.categoryRange} · ${_gender(c.gender)}".replaceAll("  ", " "),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontFamily: AppTypography.body, fontSize: 14, fontWeight: FontWeight.w600, color: AppColors.scorifyText)),
              const SizedBox(height: 2),
              Text("${_phase(c.phase)}${when != null ? " · $when" : ""}",
                  style: TextStyle(fontFamily: AppTypography.body, fontSize: 12, color: AppColors.scorifyTextMuted)),
            ]),
          ),
          const SizedBox(width: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            decoration: BoxDecoration(color: color.withValues(alpha: 0.15), borderRadius: BorderRadius.circular(99)),
            child: Text(chip, style: TextStyle(fontFamily: AppTypography.body, fontSize: 11.5, fontWeight: FontWeight.w700, color: color)),
          ),
          const SizedBox(width: 6),
          Icon(Icons.chevron_right_rounded, size: 20, color: AppColors.scorifyTextMuted),
        ]),
      ),
    );
  }

  void _openCategory(TournamentCategory c) => Navigator.pushNamed(context, AppRoutes.tournamentMatches, arguments: {
        "tournamentId": _tournament.idTournament,
        "tournamentName": _tournament.tournamentName,
        "categoryId": c.idCategory,
      });

  /// ⋯ de una categoría: lo que no va a la vista (jugadores, anular).
  Future<void> _categoryMenu(TournamentCategory c) async {
    final canLeave = c.isEnrolled && c.phase == "enrollment";
    Widget item(IconData icon, String label, VoidCallback onTap, {Color? color}) => ListTile(
          leading: Icon(icon, color: color ?? AppColors.scorifyTextMuted),
          title: Text(label,
              style: TextStyle(fontFamily: AppTypography.body, fontSize: 15, fontWeight: FontWeight.w600, color: color ?? AppColors.scorifyText)),
          onTap: () {
            Navigator.pop(context);
            onTap();
          },
        );
    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: Panel.sheetColor,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (_) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 18, 20, 6),
            child: Text("${c.categoryType} ${c.categoryRange} · ${_gender(c.gender)}".replaceAll("  ", " "),
                style: TextStyle(fontFamily: AppTypography.display, fontSize: 16, fontWeight: FontWeight.w700, color: AppColors.scorifyText)),
          ),
          if (canLeave) item(Icons.logout_rounded, "Anular inscripción", () => _unsubscribe(c), color: AppColors.scorifyNegative),
          const SizedBox(height: 8),
        ]),
      ),
    );
  }

  /// Una fila por categoría, limpia: nombre, inscritos y un solo estado a la
  /// derecha. Tocarla abre sus partidos, llave y ranking; el resto va en ⋯.
  /// Una categoría = UN botón grande (toda la fila abre sus grupos y llaves,
  /// con flecha ›). Pensado para que se encuentre a la primera aunque haya
  /// muchas y para gente mayor: letra grande, una sola acción por fila, el
  /// estado en palabras y las no disponibles apagadas. "Inscribirme" es lo
  /// único con color. (Antes: dos botones iguales por fila → 30 botones.)
  Widget _catRow(TournamentCategory c, bool multiDay, bool showPrice) {
    final t = _tournament;
    final enrolled = c.isEnrolled;
    final busy = _subscribingId == c.idCategory;
    final open = !t.isCancelled &&
        ((c.phase == "enrollment" && c.status != "closed") || (c.phase == "groups" && c.status == "active"));
    final full = c.quotas != null && c.enrolledCount >= c.quotas!;
    final reason = !enrolled && open ? _ineligible(c) : null;
    final needsProfile = c.ineligibleReason == "GENDER_REQUIRED" || c.ineligibleReason == "BIRTH_DATE_REQUIRED";
    final when = _when(c, multiDay);
    final quota = c.quotas == null
        ? "${c.enrolledCount} ${c.enrolledCount == 1 ? "inscrito" : "inscritos"}"
        : "${c.enrolledCount} de ${c.quotas} cupos";
    final canSubscribe = !enrolled && open && !full && !needsProfile && reason == null;
    // No es para mí: se apaga para que resalten las que sí.
    final dim = !enrolled && reason != null && !needsProfile;

    // Estado en palabras, en su propia línea.
    final (String statusText, Color statusColor, IconData statusIcon) = enrolled
        ? ("Estás inscrito", AppColors.scorifyButterfly, Icons.check_circle_rounded)
        : !open
            ? (c.phase == "enrollment" ? "Inscripción cerrada" : _phase(c.phase), AppColors.scorifyTextMuted, Icons.schedule_rounded)
            : full
                ? ("Sin cupos", AppColors.scorifyNegative, Icons.block_rounded)
                // Falta el perfil: lo dice UNA vez el aviso de arriba; repetido
                // en amarillo en cada fila cargaba la pantalla.
                : needsProfile
                    ? ("Inscripciones abiertas", AppColors.scorifyMint, Icons.how_to_reg_rounded)
                    : reason != null
                        ? (reason, AppColors.scorifyTextMuted, Icons.info_outline_rounded)
                        : ("Inscripciones abiertas", AppColors.scorifyMint, Icons.how_to_reg_rounded);

    final genderIcon = switch (c.gender) {
      "female" => Icons.female_rounded,
      "male" => Icons.male_rounded,
      _ => Icons.people_alt_rounded,
    };

    // Filas de menú a la vista (como la web): ícono, texto y flecha.
    Widget menuRow(IconData icon, Color color, Widget label, VoidCallback onTap) => Material(
          type: MaterialType.transparency,
          child: InkWell(
            onTap: onTap,
            child: Container(
              decoration: BoxDecoration(border: Border(top: BorderSide(color: AppColors.scorifyHairline))),
              padding: const EdgeInsets.fromLTRB(18, 12, 12, 12),
              child: Row(children: [
                Icon(icon, size: 19, color: color),
                const SizedBox(width: 12),
                Expanded(child: label),
                Icon(Icons.chevron_right_rounded, size: 20, color: AppColors.scorifyTextMuted),
              ]),
            ),
          ),
        );
    final menuText = TextStyle(fontFamily: AppTypography.body, fontSize: 14, fontWeight: FontWeight.w700, color: AppColors.scorifyText);
    final canLeave = enrolled && c.phase == "enrollment";

    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
    InkWell(
      onTap: () => _openCategory(c),
      onLongPress: canLeave ? () => _categoryMenu(c) : null,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 14, 8, 14),
        child: Row(children: [
          Opacity(
            opacity: dim ? 0.5 : 1,
            // Al inscribirse, el cuadrito se pinta de lima (animado).
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 350),
              curve: Curves.easeOutCubic,
              width: 46,
              height: 46,
              decoration: BoxDecoration(
                color: enrolled ? AppColors.scorifyMatchFill : AppColors.scorifySurface3,
                borderRadius: BorderRadius.circular(Panel.buttonRadius),
              ),
              child: Icon(genderIcon, size: 26, color: enrolled ? AppColors.scorifyOnButterfly : AppColors.scorifyMint),
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Opacity(
              opacity: dim ? 0.6 : 1,
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text.rich(
                    TextSpan(children: [
                      TextSpan(text: _gender(c.gender)),
                      if (showPrice)
                        TextSpan(
                            text: "  ${_price(c.inscriptionPrice)}",
                            style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: AppColors.scorifyTextMuted)),
                    ]),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontFamily: AppTypography.display, fontSize: 17, fontWeight: FontWeight.w800, color: AppColors.scorifyInk)),
                const SizedBox(height: 2),
                Text([quota, if (when != null) when].join(" · "),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontFamily: AppTypography.body, fontSize: 14, fontWeight: FontWeight.w500, color: AppColors.scorifyText)),
                const SizedBox(height: 4),
                // El estado cambia con un fundido ("Inscripciones abiertas" → "Estás inscrito").
                AnimatedSwitcher(
                  duration: const Duration(milliseconds: 280),
                  transitionBuilder: (child, a) => FadeTransition(
                    opacity: a,
                    child: SlideTransition(position: Tween(begin: const Offset(0, 0.4), end: Offset.zero).animate(a), child: child),
                  ),
                  child: Row(key: ValueKey(statusText), children: [
                    Icon(statusIcon, size: 16, color: statusColor),
                    const SizedBox(width: 5),
                    Flexible(
                      child: Text(statusText,
                          maxLines: 2,
                          style: TextStyle(fontFamily: AppTypography.body, fontSize: 13.5, fontWeight: FontWeight.w700, color: statusColor)),
                    ),
                    // El pago, al lado (antes solo en "Mis inscripciones").
                    if (enrolled && (c.isPaid || c.inscriptionPrice > 0)) ...[
                      const SizedBox(width: 6),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                        decoration: BoxDecoration(
                          color: (c.isPaid ? AppColors.scorifyButterfly : AppColors.scorifyPending).withValues(alpha: 0.15),
                          borderRadius: BorderRadius.circular(99),
                        ),
                        child: Text(c.isPaid ? "Pagada" : "Pago pendiente",
                            style: TextStyle(
                                fontFamily: AppTypography.body,
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                                color: c.isPaid ? AppColors.scorifyButterfly : AppColors.scorifyPending)),
                      ),
                    ],
                  ]),
                ),
              ]),
            ),
          ),
          const SizedBox(width: 8),
          // "Inscribirme" se transforma en un ✓ que aparece con rebote.
          AnimatedSwitcher(
            duration: const Duration(milliseconds: 420),
            switchInCurve: Curves.elasticOut,
            switchOutCurve: Curves.easeIn,
            transitionBuilder: (child, a) => ScaleTransition(scale: a, child: child),
            child: canSubscribe
                ? TapFeedback(
                    key: const ValueKey("sub"),
                    onTap: busy ? null : () => _subscribe(c),
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 11),
                      decoration: BoxDecoration(gradient: AppColors.primaryButton, borderRadius: BorderRadius.circular(99)),
                      child: busy
                          ? SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: AppColors.scorifyOnButterfly))
                          : Text("Inscribirme",
                              style: TextStyle(fontFamily: AppTypography.body, fontSize: 14, fontWeight: FontWeight.w800, color: AppColors.scorifyOnButterfly)),
                    ),
                  )
                : enrolled
                    ? Row(key: const ValueKey("in"), mainAxisSize: MainAxisSize.min, children: [
                        Icon(Icons.check_circle_rounded, size: 26, color: AppColors.scorifyButterfly),
                        // ⋮ solo para lo poco usado (anular la inscripción).
                        if (canLeave)
                          IconButton(
                            onPressed: () => _categoryMenu(c),
                            icon: Icon(Icons.more_vert_rounded, size: 22, color: AppColors.scorifyTextMuted),
                            tooltip: "Más opciones",
                            visualDensity: VisualDensity.compact,
                          )
                        else
                          const SizedBox(width: 6),
                      ])
                    : const SizedBox.shrink(key: ValueKey("none")),
          ),
          Icon(Icons.chevron_right_rounded, size: 28, color: AppColors.scorifyTextMuted),
        ]),
      ),
    ),
    menuRow(
      Icons.people_outline_rounded,
      AppColors.scorifyMint,
      Text.rich(TextSpan(children: [
        const TextSpan(text: "Ver jugadores"),
        TextSpan(text: " · ${c.enrolledCount}", style: TextStyle(fontWeight: FontWeight.w500, color: AppColors.scorifyTextMuted)),
      ]), style: menuText),
      () => _go(AppRoutes.tournamentPlayers),
    ),
    if (enrolled)
      menuRow(Icons.emoji_events_outlined, AppColors.scorifyButterfly, Text("Mi categoría", style: menuText), () => _goMyCategory(c)),
    ]);
  }

  @override
  Widget build(BuildContext context) {
    final t = _tournament;
    final multiDay = t.endDate != null && t.endDate != t.eventDate;
    final mine = t.categories.where((c) => c.isEnrolled).toList();
    final dateLabel = _formatWhenRange(t.eventDate, t.endDate, t.eventTime);
    final place = [t.address, t.region].where((x) => (x ?? "").trim().isNotEmpty).join(" · ");
    // Categorías agrupadas por nombre (Damas/Varones juntas), como la web.
    final groups = <String, List<TournamentCategory>>{};
    for (final c in t.categories.where(_matchesPick)) {
      groups.putIfAbsent("${c.categoryType} ${c.categoryRange}".trim(), () => []).add(c);
    }
    final manyCats = t.categories.length > 6;
    final info = TextStyle(fontFamily: AppTypography.body, fontSize: 14.5, fontWeight: FontWeight.w600, color: AppColors.scorifyText); // subtítulo con cuerpo (antes fino y gris)

    return Scaffold(
      backgroundColor: AppColors.scorifyBg,
      body: PrismBackground(
        child: SafeArea(
          bottom: false,
          top: false,
          child: !_participantsLoaded
              ? const LoadingState()
              : RefreshIndicator(
                  color: AppColors.scorifyMint,
                  onRefresh: _refresh,
                  child: ListView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: EdgeInsets.fromLTRB(0, 18, 0, EFBottomNav.scrollBottom(context)),
                    // Todo con margen salvo las listas (_FullBleed), que van de
                    // borde a borde como filas.
                    children: _bleed([
                      Align(
                        alignment: Alignment.centerLeft,
                        child: TapFeedback(
                          onTap: () => Navigator.maybePop(context),
                          child: Text("‹ Campeonatos",
                              style: TextStyle(fontFamily: AppTypography.body, fontSize: 12.5, fontWeight: FontWeight.w600, color: AppColors.scorifyTextMuted)),
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(t.tournamentName, style: AppTypography.h1.copyWith(fontSize: 24, height: 1.2)),
                      const SizedBox(height: 8),
                      if (dateLabel != null)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 4),
                          child: Row(children: [
                            Icon(Icons.calendar_today_rounded, size: 15, color: AppColors.scorifyMint),
                            const SizedBox(width: 6),
                            Expanded(child: Text(dateLabel[0].toUpperCase() + dateLabel.substring(1), style: info)),
                          ]),
                        ),
                      if (place.isNotEmpty)
                        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Padding(padding: const EdgeInsets.only(top: 2), child: Icon(Icons.place_outlined, size: 15, color: AppColors.scorifyMint)),
                          const SizedBox(width: 6),
                          Expanded(child: Text(place, style: info)),
                        ]),
                      const SizedBox(height: 10),
                      if ((t.contactPhone ?? "").trim().isNotEmpty)
                        Align(
                          alignment: Alignment.centerLeft,
                          child: _pill("Escribir al organizador",
                              icon: Icons.chat_rounded, bg: AppColors.scorifyInput, fg: AppColors.scorifyText, onTap: () => _whatsApp(context, t)),
                        ),
                      if (t.isLeague) ...[
                        const SizedBox(height: 16),
                        _QuickLink(
                          icon: Icons.leaderboard_rounded,
                          label: "Ver tabla de la liga",
                          onTap: () => launchUrl(Uri.parse("${AppConfig.webBaseUrl}/ligas/${t.idTournament}"), mode: LaunchMode.externalApplication),
                        ),
                      ],
                      // Lo que se está jugando ahora, en todas las categorías (como la web).
                      LiveNowSection(tournamentId: t.idTournament),
                      // Con pocas categorías repetía la lista de abajo ("Estás
                      // inscrito" y el pago ya van en la categoría): solo con muchas.
                      if (mine.isNotEmpty && t.categories.length > 3) ...[
                        const SizedBox(height: 22),
                        WebSectionLabel("Mis inscripciones", icon: Icons.how_to_reg_rounded, count: mine.length),
                        const SizedBox(height: 8),
                        _card([for (final c in mine) _mineRow(c, multiDay)]),
                      ],
                      const SizedBox(height: 22),
                      WebSectionLabel("Categorías", icon: Icons.emoji_events_outlined, count: t.categories.length),
                      const SizedBox(height: 8),
                      if (!t.isCancelled &&
                          t.categories.any((c) =>
                              !c.isEnrolled &&
                              // Solo si la inscripción está abierta (antes avisaba aunque el
                              // torneo ya estuviera en fase de grupos).
                              ((c.phase == "enrollment" && c.status != "closed") || (c.phase == "groups" && c.status == "active")) &&
                              (c.ineligibleReason == "GENDER_REQUIRED" || c.ineligibleReason == "BIRTH_DATE_REQUIRED"))) ...[
                        Container(
                          padding: const EdgeInsets.fromLTRB(14, 12, 10, 12),
                          decoration: BoxDecoration(
                            color: AppColors.scorifyPending.withValues(alpha: 0.12),
                            borderRadius: BorderRadius.circular(Panel.radius),
                          ),
                          child: Row(children: [
                            Icon(Icons.info_outline_rounded, size: 20, color: AppColors.scorifyPending),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Text("Completa tu género y fecha de nacimiento para poder inscribirte.",
                                  style: TextStyle(fontFamily: AppTypography.body, fontSize: 13, height: 1.35, color: AppColors.scorifyText)),
                            ),
                            TextButton(
                              onPressed: () => Navigator.pushNamed(context, AppRoutes.profile),
                              child: Text("Completar",
                                  style: TextStyle(fontFamily: AppTypography.body, fontSize: 13.5, fontWeight: FontWeight.w700, color: AppColors.scorifyMint)),
                            ),
                          ]),
                        ),
                        const SizedBox(height: 12),
                      ],
                      if (manyCats) ...[
                        TextField(
                          onChanged: (v) => setState(() => _catQuery = v),
                          style: AppTypography.bodyText,
                          decoration: InputDecoration(
                            hintText: "Buscar categoría (ej. Sub 15, Master…)",
                            hintStyle: AppTypography.bodyMuted,
                            prefixIcon: Icon(Icons.search_rounded, color: AppColors.scorifyTextMuted),
                            isDense: true,
                            filled: true,
                            fillColor: AppColors.scorifyInput,
                            contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                            border: OutlineInputBorder(borderRadius: BorderRadius.circular(99), borderSide: BorderSide.none),
                          ),
                        ),
                        const SizedBox(height: 10),
                        SingleChildScrollView(
                          scrollDirection: Axis.horizontal,
                          child: Row(children: [
                            for (final o in const [("all", "Todas"), ("mine", "Para mí"), ("female", "Damas"), ("male", "Varones"), ("mixed", "Mixto")])
                              Padding(
                                padding: const EdgeInsets.only(right: 6),
                                child: TapFeedback(
                                  onTap: () => setState(() => _catPick = o.$1),
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 11),
                                    decoration: BoxDecoration(
                                      color: _catPick == o.$1 ? AppColors.scorifyMint : AppColors.scorifyInput,
                                      borderRadius: BorderRadius.circular(99),
                                    ),
                                    child: Text(o.$2,
                                        style: TextStyle(
                                            fontFamily: AppTypography.body,
                                            fontSize: 12.5,
                                            fontWeight: FontWeight.w700,
                                            color: _catPick == o.$1 ? AppColors.scorifyOnMint : AppColors.scorifyTextMuted)),
                                  ),
                                ),
                              ),
                          ]),
                        ),
                        const SizedBox(height: 12),
                      ],
                      if (groups.isEmpty)
                        Text(t.categories.isEmpty ? "Este campeonato no tiene categorías aún." : "No hay categorías con este filtro.", style: AppTypography.bodyMuted)
                      else
                        for (final g in groups.entries) ...[
                          _FullBleed(Builder(builder: (context) {
                            final prices = g.value.map((c) => c.inscriptionPrice).toSet();
                            return Container(
                              decoration: BoxDecoration(border: Border.symmetric(horizontal: BorderSide(color: AppColors.scorifyHairline))),
                              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                                // Encabezado del grupo: franja con fondo suave, la etiqueta
                                // "CATEGORÍA" y el nombre; abajo van sus ramas (Damas,
                                // Varones, Mixto) como filas con sangría.
                                Container(
                                  // Celeste suave (no gris: se confundía con los campos de texto).
                                  color: AppColors.scorifyMint.withValues(alpha: 0.09),
                                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
                                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                    Text("CATEGORÍA",
                                        style: TextStyle(fontFamily: AppTypography.body, fontSize: 10.5, fontWeight: FontWeight.w700, letterSpacing: 1.2, color: AppColors.scorifyTextFaint)),
                                    const SizedBox(height: 3),
                                    Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
                                      Expanded(
                                        child: Text(g.key,
                                            maxLines: 2,
                                            overflow: TextOverflow.ellipsis,
                                            style: TextStyle(fontFamily: AppTypography.display, fontSize: 17.5, fontWeight: FontWeight.w800, height: 1.2, color: AppColors.scorifyInk)),
                                      ),
                                      // Precio a la derecha, como dato del grupo.
                                      if (prices.length == 1) ...[
                                        const SizedBox(width: 10),
                                        Text(prices.first > 0 ? _price(prices.first) : "Gratis",
                                            style: TextStyle(fontFamily: AppTypography.body, fontSize: 13, fontWeight: FontWeight.w600, color: AppColors.scorifyTextMuted)),
                                      ],
                                    ]),
                                  ]),
                                ),
                                for (var i = 0; i < g.value.length; i++) ...[
                                  if (i > 0) Divider(height: 1, thickness: 1, indent: 28, color: AppColors.scorifyHairline),
                                  Padding(padding: const EdgeInsets.only(left: 12), child: _catRow(g.value[i], multiDay, prices.length > 1)),
                                ],
                              ]),
                            );
                          })),
                          const SizedBox(height: 12),
                        ],
                    ]),
                  ),
                ),
        ),
      ),
    );
  }
}

/// Marca un bloque que va de borde a borde (sin el margen de la página).
class _FullBleed extends StatelessWidget {
  final Widget child;
  const _FullBleed(this.child);
  @override
  Widget build(BuildContext context) => child;
}

/// Abre WhatsApp con el organizador (número chileno sin +56 se completa).
Future<void> _whatsApp(BuildContext context, Tournament t) async {
  var digits = (t.contactPhone ?? "").replaceAll(RegExp(r"\D"), "");
  if (digits.length == 9 && digits.startsWith("9")) digits = "56$digits";
  final text = Uri.encodeComponent("Hola, te escribo por el campeonato ${t.tournamentName}.");
  final ok = await launchUrl(Uri.parse("https://wa.me/$digits?text=$text"), mode: LaunchMode.externalApplication);
  if (!ok && context.mounted) showToast(context, "No se pudo abrir WhatsApp.", error: true);
}

class _HeroCard extends StatelessWidget {
  final Tournament tournament;
  final bool started;
  final bool anyOpen;
  /// Encabezado (← Campeonato · compartir) que va encima de la foto.
  final Widget header;
  const _HeroCard({required this.tournament, required this.started, required this.anyOpen, required this.header});

  @override
  Widget build(BuildContext context) {
    final t = tournament;
    final when = _formatWhenRange(t.eventDate, t.endDate, t.eventTime);
    final enrolled = t.categories.fold<int>(0, (s, c) => s + c.enrolledCount);
    final allFinite = t.categories.isNotEmpty && t.categories.every((c) => c.quotas != null);
    final quota = allFinite ? t.categories.fold<int>(0, (s, c) => s + (c.quotas ?? 0)) : null;
    final allFinished = t.categories.isNotEmpty && t.categories.every((c) => c.phase == "finished");
    final (chipLabel, chipBg, chipFg) = t.isCancelled
        ? ("Cancelado", AppColors.scorifyNegative, Colors.white)
        : allFinished
            ? ("Finalizado", AppColors.scorifySurface2, AppColors.scorifyTextMuted)
            : started
                ? ("En juego", AppColors.scorifyLive, AppColors.scorifyOnLive)
                : anyOpen
                    ? ("Inscripciones abiertas", AppColors.scorifyMint, AppColors.scorifyOnMint)
                    : ("Inscripciones cerradas", AppColors.scorifyPending, AppColors.scorifyOnMint);

    // Cabecera de borde a borde con el encabezado arriba; abajo termina con un
    // filete, sin esquinas redondeadas.
    final topInset = MediaQuery.paddingOf(context).top;
    return DecoratedBox(
      position: DecorationPosition.foreground,
      decoration: BoxDecoration(border: Border(bottom: BorderSide(color: AppColors.scorifyCardBorderStrong))),
      child: GlassCard(
      // Sin foto (solo el login la tiene): fondo de la página y filete abajo.
      fillColor: Colors.transparent,
      square: true,
      padding: EdgeInsets.fromLTRB(16, topInset + 16, 16, 18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          header,
          const SizedBox(height: 18),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              _Pill(label: chipLabel, bg: chipBg, fg: chipFg),
              // Si suma puntos y de qué nivel (lo define el organizador).
              _Pill(
                label: t.isRanked ? "Puntúa · nivel ${_levelLabel(t.rankingLevel)}" : "No puntúa para el ranking",
                bg: AppColors.scorifySurface2,
                fg: t.isRanked ? AppColors.scorifyText : AppColors.scorifyTextMuted,
              ),
            ],
          ),
          const SizedBox(height: 12),
          Text(
            t.tournamentName,
            style: TextStyle(
              fontFamily: AppTypography.body,
              fontSize: 26,
              fontWeight: FontWeight.w800,
              letterSpacing: -0.4,
              height: 1.15,
              color: AppColors.scorifyInk,
              // Sombra solo en oscuro (en claro ensuciaba el título).
              shadows: AppColors.isLight ? null : const [Shadow(color: Color(0x99000000), blurRadius: 12, offset: Offset(0, 2))],
            ),
          ),
          const SizedBox(height: 10),
          // Filete de acento bajo el título (azul de marca → hielo).
          Container(
            width: 40,
            height: 3,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(2),
              gradient: LinearGradient(colors: [AppColors.scorifyMint, AppColors.scorifyCyan]),
            ),
          ),
          const SizedBox(height: 14),
          if (when != null) _InfoRow(icon: Icons.calendar_today_rounded, text: when),
          // La dirección abre Google Maps (cómo llegar al gimnasio).
          if ((t.address ?? "").trim().isNotEmpty)
            InkWell(
              borderRadius: BorderRadius.circular(Panel.radius),
              onTap: () => launchUrl(
                Uri.parse("https://www.google.com/maps/search/?api=1&query=${Uri.encodeComponent([t.address, t.region].whereType<String>().join(", "))}"),
                mode: LaunchMode.externalApplication,
              ),
              child: Row(
                children: [
                  Expanded(child: _InfoRow(icon: Icons.place_rounded, text: t.address!)),
                  Container(
                    margin: const EdgeInsets.only(bottom: 8, left: 8),
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                    decoration: BoxDecoration(
                      color: AppColors.scorifyMint.withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(999),
                      border: Border.all(color: AppColors.scorifyMint.withValues(alpha: 0.45)),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text("Cómo llegar", style: _meta.copyWith(color: AppColors.scorifyCyan, fontWeight: FontWeight.w700)),
                        const SizedBox(width: 4),
                        Icon(Icons.north_east_rounded, size: 13, color: AppColors.scorifyCyan),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          if ((t.region ?? "").trim().isNotEmpty) _InfoRow(icon: Icons.map_rounded, text: t.region!),
          if ((t.description ?? "").trim().isNotEmpty) ...[
            const SizedBox(height: 6),
            Text(t.description!, style: AppTypography.bodyMuted),
          ],
          const SizedBox(height: 16),
          // Franja de cifras: vidrio oscuro con filete azul arriba y divisores.
          ClipRRect(
            borderRadius: BorderRadius.circular(Panel.radius),
            child: Container(
              decoration: BoxDecoration(
                color: AppColors.isLight ? AppColors.scorifyCardFill : const Color(0x8C070B12),
                borderRadius: BorderRadius.circular(Panel.radius),
                border: Border.all(color: AppColors.scorifyCardBorder),
              ),
              child: Column(
                children: [
                  Container(
                    height: 2,
                    decoration: BoxDecoration(
                      gradient: LinearGradient(colors: [
                        AppColors.scorifyMint.withValues(alpha: 0),
                        AppColors.scorifyMint,
                        AppColors.scorifyMint.withValues(alpha: 0),
                      ]),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    child: IntrinsicHeight(
                      child: Row(
                        children: [
                          _Kpi(value: "${t.categories.length}", label: t.categories.length == 1 ? "Categoría" : "Categorías"),
                          VerticalDivider(width: 1, thickness: 1, color: AppColors.scorifyCardBorder),
                          _Kpi(value: "$enrolled", label: enrolled == 1 ? "Inscrito" : "Inscritos"),
                          VerticalDivider(width: 1, thickness: 1, color: AppColors.scorifyCardBorder),
                          _Kpi(value: quota != null ? "$quota" : "∞", label: "Cupos"),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          // Contacto con el organizador (si dejó su WhatsApp en la web).
          if ((t.contactPhone ?? "").replaceAll(RegExp(r"\D"), "").length >= 8) ...[
            const SizedBox(height: 12),
            AppButton.outline(
              label: "Escribir al organizador",
              icon: Icons.chat_rounded,
              onPressed: () => _whatsApp(context, t),
            ),
          ],
        ],
      ),
      ),
    );
  }
}

class _CategoryCard extends StatefulWidget {
  final String tournamentId;
  final TournamentCategory category;
  final bool tournamentCancelled;
  final List<TournamentParticipant> participants;
  final bool participantsLoaded;
  final bool subscribing;
  final VoidCallback onSubscribe;
  final VoidCallback onUnsubscribe;
  final VoidCallback onOpen;
  /// Lista completa de inscritos (pantalla aparte): la tarjeta muestra a
  /// lo más [_maxInline] para no estirarse con 50 jugadores.
  final VoidCallback onSeeAll;

  const _CategoryCard({
    required this.tournamentId,
    required this.category,
    this.tournamentCancelled = false,
    required this.participants,
    required this.participantsLoaded,
    required this.subscribing,
    required this.onSubscribe,
    required this.onUnsubscribe,
    required this.onOpen,
    required this.onSeeAll,
  });

  @override
  State<_CategoryCard> createState() => _CategoryCardState();
}

class _CategoryCardState extends State<_CategoryCard> {
  bool _expanded = false;
  static const _maxInline = 8;
  // Categoría terminada: los 3 primeros, para mostrar el podio en la
  // tarjeta (lo primero que quiere saber quien mira: quién ganó).
  List<CategoryStandingRow>? _podium;

  @override
  void initState() {
    super.initState();
    if (widget.category.phase == "finished") {
      ClubCrests.load(widget.tournamentId, widget.category.idCategory);
      PlayerApi().getCategoryStandings(widget.tournamentId, widget.category.idCategory).then((r) {
        if (!mounted) return;
        final top = r.standings.where((s) => s.position <= 3).toList()..sort((a, b) => a.position.compareTo(b.position));
        setState(() => _podium = top);
      }).catchError((_) {});
    }
  }

  Widget _podiumBlock() {
    final p = _podium!;
    final champ = p.where((r) => r.position == 1).firstOrNull;
    final rest = p.where((r) => r.position != 1).toList();
    const gold = Color(0xFFE6B94C), silver = Color(0xFFC0C7CF), bronze = Color(0xFFCD8B55);
    Color medal(int pos) => pos == 1 ? gold : pos == 2 ? silver : bronze;
    return Container(
      // Más oscuro que la tarjeta: el podio se despega.
      decoration: BoxDecoration(color: AppColors.isLight ? const Color(0xFFF4F4F6) : const Color(0xFF0F1620), borderRadius: BorderRadius.circular(Panel.radius)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Campeón: lo que más se quiere saber, destacado.
          if (champ != null)
            Container(
              padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
              // Dorado oscuro sólido con filo dorado a la izquierda (antes un tinte que se veía gris).
              decoration: BoxDecoration(
                color: AppColors.isLight ? Color(0xFFFFF4DA) : Color(0xFF2A2210),
                border: Border(left: BorderSide(color: gold, width: 3)),
              ),
              child: Row(
                children: [
                  // Ícono (no emoji): copa dorada dentro de un círculo con tinte.
                  Container(
                    width: 40,
                    height: 40,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(shape: BoxShape.circle, color: gold.withValues(alpha: 0.18)),
                    child: const Icon(Icons.emoji_events_rounded, color: gold, size: 22),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text("CAMPEÓN", style: _meta.copyWith(fontSize: 11, fontWeight: FontWeight.w800, letterSpacing: 1.4, color: gold)),
                        const SizedBox(height: 2),
                        Text(champ.playerName,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(fontFamily: AppTypography.body, fontSize: 17, fontWeight: FontWeight.w800, color: AppColors.scorifyText)),
                        ClubLine(idUser: champ.idUser, club: champ.clubName, style: _meta.copyWith(fontSize: 11.5)),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          // 2.º y 3.º: filas compactas, el puesto en su color de medalla.
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 6, 14, 8),
            child: Column(
              children: [
                for (final r in rest)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 5),
                    child: Row(
                      children: [
                        Container(
                          width: 24,
                          height: 24,
                          alignment: Alignment.center,
                          decoration: BoxDecoration(shape: BoxShape.circle, color: medal(r.position).withValues(alpha: 0.18)),
                          child: Text("${r.position}", style: TextStyle(fontFamily: AppTypography.body, fontSize: 12, fontWeight: FontWeight.w800, color: medal(r.position))),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(r.playerName,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(fontFamily: AppTypography.body, fontSize: 13.5, fontWeight: FontWeight.w600, color: AppColors.scorifyText)),
                              ClubLine(idUser: r.idUser, club: r.clubName, crestSize: 12, style: _meta.copyWith(fontSize: 11, color: AppColors.scorifyTextFaint)),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }


  @override
  Widget build(BuildContext context) {
    final c = widget.category;
    final players = widget.participants;
    final enrolledCount = widget.participantsLoaded ? players.length : c.enrolledCount;
    // Inscripción online: solo con la categoría sin empezar Y abierta. El
    // organizador puede cerrarla antes de empezar (para armar la siembra):
    // antes la app seguía ofreciendo "Inscribirme" y el servidor lo rechazaba.
    // En fase de grupos se cierra sola al empezar, pero el organizador puede
    // reabrirla (hasta armar la llave): entonces también se ofrece.
    final closedByOrganizer = c.phase == "enrollment" && c.status != "active";
    final lateOpen = c.phase == "groups" && c.status == "active";
    // Campeonato cancelado: nadie se inscribe (el servidor lo rechaza).
    final inEnrollment = !widget.tournamentCancelled && _acceptsEnrollment(c);
    final full = c.quotas != null && enrolledCount >= c.quotas!;
    final (phaseLabel, phaseColor) = switch (c.phase) {
      _ when widget.tournamentCancelled => ("Cancelada", AppColors.scorifyNegative),
      "enrollment" when closedByOrganizer => ("Inscripciones cerradas", AppColors.scorifyPending),
      "enrollment" => ("Inscripciones", AppColors.scorifyMint),
      "groups" when lateOpen => ("Grupos · inscripciones abiertas", AppColors.scorifyMint),
      "groups" => ("Fase de grupos", AppColors.scorifyLive),
      "bracket" => ("Llave", AppColors.scorifyLive),
      "finished" => ("Finalizada", AppColors.scorifyTextMuted),
      _ => (c.phase, AppColors.scorifyTextMuted),
    };

    return GlassCard(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Text(
                  c.categoryLabel,
                  style: TextStyle(
                    fontFamily: AppTypography.body,
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                    color: AppColors.scorifyText,
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(width: 7, height: 7, decoration: BoxDecoration(color: phaseColor, shape: BoxShape.circle)),
                  const SizedBox(width: 6),
                  Text(phaseLabel, style: _meta.copyWith(color: phaseColor, fontWeight: FontWeight.w600)),
                ],
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              _Fact(label: "Género", value: _genderLabel(c.gender)),
              _Fact(label: "Inscripción", value: c.inscriptionPrice > 0 ? _money(c.inscriptionPrice) : "Gratis"),
              _Fact(label: "Cupos", value: c.quotas != null ? "$enrolledCount / ${c.quotas}" : "Sin límite"),
            ],
          ),
          if (_categoryDay(c.playDate, c.startTime) != null) ...[
            const SizedBox(height: 10),
            Row(
              children: [
                Icon(Icons.event_rounded, size: 15, color: AppColors.scorifyMint),
                const SizedBox(width: 6),
                Text(
                  "Se juega: ${_categoryDay(c.playDate, c.startTime)}",
                  style: TextStyle(fontFamily: AppTypography.body, fontSize: 13, fontWeight: FontWeight.w600, color: AppColors.scorifyText),
                ),
              ],
            ),
          ],
          if (c.quotas != null && c.quotas! > 0) ...[
            const SizedBox(height: 12),
            ClipRRect(
              borderRadius: BorderRadius.circular(Panel.radius),
              child: LinearProgressIndicator(
                value: (enrolledCount / c.quotas!).clamp(0.0, 1.0),
                minHeight: 6,
                backgroundColor: AppColors.scorifySurface2,
                color: full ? AppColors.scorifyPending : AppColors.scorifyButterfly,
              ),
            ),
          ],
          const SizedBox(height: 14),
          if (_podium != null && _podium!.isNotEmpty) ...[
            _podiumBlock(),
            const SizedBox(height: 12),
          ],
          // El botón va antes de la lista: al desplegar los inscritos no se
          // corre hacia abajo.
          _actions(inEnrollment, full),
          const SizedBox(height: 14),
          _playersBlock(enrolledCount),
        ],
      ),
    );
  }

  Widget _playersBlock(int count) {
    final players = widget.participants;
    if (!widget.participantsLoaded) {
      return Text("Cargando inscritos…", style: _meta);
    }
    if (players.isEmpty) {
      return Row(
        children: [
          Icon(Icons.person_add_alt_1_rounded, size: 16, color: AppColors.scorifyTextMuted),
          const SizedBox(width: 8),
          Expanded(child: Text("Aún no hay inscritos. ¡Sé el primero!", style: _meta)),
        ],
      );
    }
    final shown = players.take(5).toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        InkWell(
          onTap: () => setState(() => _expanded = !_expanded),
          borderRadius: BorderRadius.circular(Panel.radius),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Row(
              children: [
                SizedBox(
                  width: 30.0 + (shown.length - 1) * 20.0,
                  height: 30,
                  child: Stack(
                    children: [
                      for (var i = 0; i < shown.length; i++)
                        Positioned(left: i * 20.0, child: _PlayerAvatar(player: shown[i], size: 26)),
                    ],
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    "$count ${count == 1 ? "inscrito" : "inscritos"}",
                    style: _meta.copyWith(color: AppColors.scorifyText, fontWeight: FontWeight.w600),
                  ),
                ),
                Text(_expanded ? "Ocultar" : "Ver lista", style: _meta.copyWith(color: AppColors.scorifyMint, fontWeight: FontWeight.w600)),
                Icon(
                  _expanded ? Icons.keyboard_arrow_up_rounded : Icons.keyboard_arrow_down_rounded,
                  size: 18,
                  color: AppColors.scorifyMint,
                ),
              ],
            ),
          ),
        ),
        AnimatedSize(
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOutCubic,
          alignment: Alignment.topCenter,
          child: !_expanded
              ? const SizedBox(width: double.infinity)
              : Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Column(
                    children: [
                      for (var i = 0; i < players.length && i < _maxInline; i++)
                        Container(
                          margin: const EdgeInsets.only(bottom: 6),
                          padding: const EdgeInsets.fromLTRB(12, 4, 4, 4),
                          decoration: panelBox(),
                          child: Row(
                            children: [
                              SizedBox(
                                width: 22,
                                child: Text("${i + 1}", style: _meta),
                              ),
                              _PlayerAvatar(player: players[i], size: 32),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      players[i].playerName,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        fontFamily: AppTypography.body,
                                        fontSize: 14,
                                        fontWeight: FontWeight.w600,
                                        color: AppColors.scorifyText,
                                      ),
                                    ),
                                    Text(
                                      (players[i].clubName ?? "").trim().isEmpty ? "Sin club" : players[i].clubName!,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: _meta,
                                    ),
                                  ],
                                ),
                              ),
                              IconButton(
                                tooltip: "Ver perfil",
                                visualDensity: VisualDensity.compact,
                                icon: Icon(Icons.visibility_rounded, size: 20, color: AppColors.scorifyMint),
                                onPressed: () => Navigator.pushNamed(
                                  context,
                                  AppRoutes.playerProfile,
                                  arguments: {"userId": players[i].idUser, "playerName": players[i].playerName},
                                ),
                              ),
                            ],
                          ),
                        ),
                      if (players.length > _maxInline)
                        Align(
                          alignment: Alignment.centerLeft,
                          child: TextButton.icon(
                            onPressed: widget.onSeeAll,
                            icon: Icon(Icons.people_alt_rounded, size: 18, color: AppColors.scorifyMint),
                            label: Text(
                              "Ver los ${players.length} inscritos",
                              style: _meta.copyWith(color: AppColors.scorifyMint, fontWeight: FontWeight.w600),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
        ),
      ],
    );
  }

  Widget _actions(bool inEnrollment, bool full) {
    final c = widget.category;
    if (c.isEnrolled) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              _Pill(label: "Estás inscrito ✓", bg: Color(0x332FD67B), fg: AppColors.scorifyButterfly),
              // Pago de la inscripción (lo marca el organizador en la mesa de control).
              c.isPaid
                  ? _Pill(label: "Inscripción pagada ✓", bg: AppColors.scorifyButterfly, fg: AppColors.scorifyOnButterfly)
                  : _Pill(
                      label: c.inscriptionPrice > 0 ? "Pago pendiente · ${_money(c.inscriptionPrice)}" : "Inscripción gratis",
                      bg: c.inscriptionPrice > 0 ? const Color(0x33EAB308) : AppColors.scorifySurface2,
                      fg: c.inscriptionPrice > 0 ? AppColors.scorifyPending : AppColors.scorifyTextMuted,
                    ),
            ],
          ),
          const SizedBox(height: 6),
          Row(
            children: [
              // Anular: solo antes de armar los grupos (con grupos el servidor
              // lo rechaza: "habla con el organizador"), aunque la inscripción
              // esté cerrada o reabierta.
              if (c.phase == "enrollment" && !widget.tournamentCancelled)
                TextButton(
                  onPressed: widget.subscribing ? null : widget.onUnsubscribe,
                  style: TextButton.styleFrom(padding: EdgeInsets.zero, minimumSize: const Size(0, 36)),
                  child: Text("Anular inscripción", style: _meta.copyWith(color: AppColors.scorifyNegative, fontWeight: FontWeight.w600)),
                ),
              const Spacer(),
              // Con grupos o llave hay algo que mirar (también si la
              // inscripción se reabrió en fase de grupos).
              if (c.phase != "enrollment")
                TextButton(
                  onPressed: widget.onOpen,
                  child: Text("Ver resumen de la categoría", style: _meta.copyWith(color: AppColors.scorifyMint, fontWeight: FontWeight.w600)),
                ),
            ],
          ),
        ],
      );
    }
    // No cumple el género o la edad de la categoría: se dice antes de
    // intentar (antes el botón estaba activo y recién al tocarlo salía el
    // error). Si solo le falta completar el perfil, se lo lleva a completarlo.
    final reason = c.ineligibleReason;
    if (inEnrollment && reason != null) {
      final needsProfile = reason == "GENDER_REQUIRED" || reason == "BIRTH_DATE_REQUIRED";
      final text = switch (reason) {
        "GENDER_MISMATCH" => c.gender == "female" ? "Categoría solo para damas" : "Categoría solo para varones",
        "AGE_NOT_ELIGIBLE" => "No cumples el rango de edad de esta categoría",
        "GENDER_REQUIRED" => "Completa tu género en tu perfil para inscribirte",
        _ => "Completa tu fecha de nacimiento en tu perfil para inscribirte",
      };
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(needsProfile ? Icons.info_outline_rounded : Icons.block_rounded, size: 16, color: AppColors.scorifyTextMuted),
              const SizedBox(width: 6),
              Expanded(child: Text(text, style: _meta.copyWith(color: AppColors.scorifyTextMuted, fontWeight: FontWeight.w600))),
            ],
          ),
          const SizedBox(height: 8),
          needsProfile
              ? AppButton.outline(
                  label: "Completar mi perfil",
                  onPressed: () => Navigator.pushNamed(context, AppRoutes.profile),
                )
              : const AppButton(label: "No disponible para ti", onPressed: null),
        ],
      );
    }
    if (widget.tournamentCancelled) {
      return const AppButton(label: "Campeonato cancelado", onPressed: null);
    }
    if (inEnrollment) {
      return AppButton(
        label: full ? "Cupos completos" : "Inscribirme",
        onPressed: full ? null : widget.onSubscribe,
        loading: widget.subscribing,
      );
    }
    // Cerrada antes de empezar: todavía no hay grupos que mirar.
    if (c.phase == "enrollment") {
      return const AppButton(label: "Inscripciones cerradas", onPressed: null);
    }
    return AppButton.outline(
      label: "Ver grupos y resultados",
      icon: Icons.groups_rounded,
      onPressed: widget.onOpen,
    );
  }
}

TextStyle get _meta => TextStyle(
  fontFamily: AppTypography.body,
  fontSize: 12,
  fontWeight: FontWeight.w400,
  color: AppColors.scorifyTextMuted,
);

class _InfoRow extends StatelessWidget {
  final IconData icon;
  final String text;
  const _InfoRow({required this.icon, required this.text});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 16, color: AppColors.scorifyMint),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              text,
              style: TextStyle(
                fontFamily: AppTypography.body,
                fontSize: 14,
                fontWeight: FontWeight.w400,
                color: AppColors.scorifyText,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _Kpi extends StatelessWidget {
  final String value;
  final String label;
  const _Kpi({required this.value, required this.label});

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Column(
        children: [
          Text(
            value,
            style: TextStyle(
              fontFamily: AppTypography.display, letterSpacing: -0.5,
              fontSize: 26,
              fontWeight: FontWeight.w800,
              height: 1.0,
              color: AppColors.scorifyInk,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            label.toUpperCase(),
            style: _meta.copyWith(fontSize: 11, fontWeight: FontWeight.w700, letterSpacing: 1.1, color: AppColors.scorifyTextMuted),
          ),
        ],
      ),
    );
  }
}

class _Fact extends StatelessWidget {
  final String label;
  final String value;
  const _Fact({required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label.toUpperCase(), style: _meta.copyWith(fontSize: 11, fontWeight: FontWeight.w700, letterSpacing: 1, color: AppColors.scorifyTextFaint)),
          const SizedBox(height: 2),
          Text(
            value,
            style: TextStyle(
              fontFamily: AppTypography.body,
              fontSize: 14,
              fontWeight: FontWeight.w600,
              color: AppColors.scorifyText,
            ),
          ),
        ],
      ),
    );
  }
}

class _Pill extends StatelessWidget {
  final String label;
  final Color bg;
  final Color fg;
  const _Pill({required this.label, required this.bg, required this.fg});

  // Estilo panel: etiqueta con filete del color (antes píldora teñida).
  @override
  Widget build(BuildContext context) => PanelChip.fromColors(label: label, bg: bg, fg: fg);
}

class _QuickLink extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback onTap;
  const _QuickLink({required this.icon, required this.label, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return CardBorder(child: DecoratedBox(decoration: BoxDecoration(gradient: AppColors.cardGradient, borderRadius: BorderRadius.circular(Panel.radius)), child: Material(
      color: Colors.transparent,
      borderRadius: BorderRadius.circular(Panel.radius),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(Panel.radius),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 16),
          child: Column(
            children: [
              // Ícono en un círculo azul translúcido con filete (más "pro").
              Container(
                width: 42,
                height: 42,
                // Plano, sin brillo ni degradado (se veía recargado).
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: AppColors.scorifyMint.withValues(alpha: 0.16),
                ),
                child: Icon(icon, color: AppColors.scorifyMint, size: 20),
              ),
              const SizedBox(height: 8),
              Text(
                label,
                style: TextStyle(
                  fontFamily: AppTypography.body,
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: AppColors.scorifyText,
                ),
              ),
            ],
          ),
        ),
      ),
    )));
  }
}

class _NoticeBanner extends StatelessWidget {
  final String text;
  const _NoticeBanner({required this.text});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.scorifyMint.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(Panel.radius),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.info_outline_rounded, size: 18, color: AppColors.scorifyMint),
          const SizedBox(width: 10),
          Expanded(child: Text(text, style: _meta.copyWith(color: AppColors.scorifyText, height: 1.4))),
        ],
      ),
    );
  }
}

class _SectionLabel extends StatelessWidget {
  final String text;
  const _SectionLabel(this.text);

  @override
  Widget build(BuildContext context) {
    // Mismo título de sección que el resto de la app (mayúsculas azul hielo).
    return Text(
      text.toUpperCase(),
      style: TextStyle(
        fontFamily: AppTypography.body,
        fontSize: 11,
        fontWeight: FontWeight.w800,
        letterSpacing: 1.3,
        color: AppColors.scorifySection,
      ),
    );
  }
}

// Foto del jugador si subió una; si no, el mismo avatar generado (Identicon)
// que se usa en su perfil.
class _PlayerAvatar extends StatelessWidget {
  final TournamentParticipant player;
  final double size;
  const _PlayerAvatar({required this.player, required this.size});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size + 4,
      height: size + 4,
      padding: const EdgeInsets.all(2),
      decoration: BoxDecoration(color: AppColors.scorifyCardFill, shape: BoxShape.circle),
      child: UserAvatar(userId: player.idUser, url: player.avatarUrl, size: size),
    );
  }
}

/// "Seguir campeonato" para quien no juega (familia, compañeros de club,
/// fans): sin inscribirse, recibe un aviso cuando empieza cada categoría,
/// cuando sale la llave, cuando hay campeón y si cambia la fecha, el lugar o
/// se cancela. Grupos y resultados ya se podían mirar; esto suma los avisos.
class _FollowCard extends StatefulWidget {
  final String tournamentId;
  const _FollowCard({required this.tournamentId});

  @override
  State<_FollowCard> createState() => _FollowCardState();
}

class _FollowCardState extends State<_FollowCard> {
  bool? _following;
  int _followers = 0;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    TournamentApi().getFollow(widget.tournamentId).then((r) {
      if (!mounted) return;
      setState(() {
        _following = r.following;
        _followers = r.followers;
      });
    }).catchError((_) {
      if (mounted) setState(() => _following = false);
    });
  }

  Future<void> _toggle() async {
    final next = !(_following ?? false);
    setState(() => _busy = true);
    try {
      await TournamentApi().setFollow(widget.tournamentId, next);
      if (!mounted) return;
      setState(() {
        _following = next;
        _followers = (_followers + (next ? 1 : -1)).clamp(0, 1 << 30);
      });
      if (next) {
        showToast(context, "Te avisaremos de los grupos, la llave y los campeones");
      }
    } catch (e) {
      if (mounted) showToast(context, e.toString().replaceFirst("Exception: ", ""), error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final following = _following ?? false;
    return GlassCard(
      padding: const EdgeInsets.fromLTRB(16, 14, 12, 14),
      child: Row(
        children: [
          Icon(
            following ? Icons.notifications_active_rounded : Icons.notifications_none_rounded,
            color: AppColors.scorifyMint,
            size: 24,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  following ? "Sigues este campeonato" : "¿No juegas? Síguelo",
                  style: TextStyle(fontFamily: AppTypography.body, fontSize: 14, fontWeight: FontWeight.w700, color: AppColors.scorifyText),
                ),
                const SizedBox(height: 2),
                Text(
                  following
                      ? "Te avisamos cuando empiece cada categoría, salga la llave y haya campeones."
                      : "Recibe avisos de los grupos, la llave y los campeones sin inscribirte."
                          "${_followers > 0 ? " · $_followers ${_followers == 1 ? "lo sigue" : "lo siguen"}" : ""}",
                  style: _meta,
                ),
              ],
            ),
          ),
          const SizedBox(width: 10),
          SizedBox(
            height: 36,
            child: _following == null
                ? SizedBox(width: 36, child: Center(child: SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: AppColors.scorifyMint))))
                : TextButton(
                    onPressed: _busy ? null : _toggle,
                    style: TextButton.styleFrom(
                      backgroundColor: following ? AppColors.scorifySurface2 : AppColors.scorifyMint,
                      foregroundColor: following ? AppColors.scorifyText : AppColors.scorifyOnMint,
                      padding: const EdgeInsets.symmetric(horizontal: 14),
                      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.all(Radius.circular(Panel.buttonRadius))),
                      textStyle: const TextStyle(fontFamily: AppTypography.body, fontSize: 13, fontWeight: FontWeight.w700),
                    ),
                    child: Text(following ? "Siguiendo ✓" : "Seguir"),
                  ),
          ),
        ],
      ),
    );
  }
}

/// Fase de la categoría para mostrarla (texto corto y color del punto).
(String, Color) _phaseOf(TournamentCategory c, bool cancelled) {
  final closedByOrganizer = c.phase == "enrollment" && c.status != "active";
  final lateOpen = c.phase == "groups" && c.status == "active";
  return switch (c.phase) {
    _ when cancelled => ("Cancelada", AppColors.scorifyNegative),
    "enrollment" when closedByOrganizer => ("Inscripción cerrada", AppColors.scorifyPending),
    "enrollment" => ("Inscripciones", AppColors.scorifyMint),
    "groups" when lateOpen => ("Grupos · abierta", AppColors.scorifyMint),
    "groups" => ("Grupos", AppColors.scorifyLive),
    "bracket" => ("Llave", AppColors.scorifyLive),
    "finished" => ("Finalizada", AppColors.scorifyTextMuted),
    _ => (c.phase, AppColors.scorifyTextMuted),
  };
}

/// Fila compacta de una categoría (cuando hay muchas): nombre y género a la
/// izquierda; fase, inscritos y flecha a la derecha. Al tocarla se abre la
/// tarjeta completa debajo.
class _CategoryRow extends StatelessWidget {
  final TournamentCategory category;
  final int enrolled;
  final bool cancelled;
  final bool expanded;
  final VoidCallback onTap;
  const _CategoryRow({
    required this.category,
    required this.enrolled,
    required this.cancelled,
    required this.expanded,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final c = category;
    final (phase, phaseColor) = _phaseOf(c, cancelled);
    final count = c.quotas != null ? "$enrolled/${c.quotas}" : "$enrolled";
    return Material(
      color: expanded ? AppColors.scorifySelected : AppColors.scorifyCardFill,
      shape: Border.all(color: expanded ? AppColors.scorifyCardBorderStrong : AppColors.scorifyHairline),
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 12, 10, 12),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            c.categoryLabel,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(fontFamily: AppTypography.body, fontSize: 15, fontWeight: FontWeight.w700, color: AppColors.scorifyInk),
                          ),
                        ),
                        if (c.isEnrolled) ...[
                          const SizedBox(width: 8),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                            color: AppColors.scorifyMint.withValues(alpha: 0.18),
                            child: Text("Juegas",
                                style: TextStyle(fontFamily: AppTypography.body, fontSize: 11, fontWeight: FontWeight.w800, color: AppColors.scorifyCyan)),
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 4),
                    Row(
                      children: [
                        Text(_genderLabel(c.gender), style: _meta.copyWith(color: AppColors.scorifyTextMuted)),
                        Text("  ·  ", style: _meta.copyWith(color: AppColors.scorifyTextFaint)),
                        Container(width: 6, height: 6, decoration: BoxDecoration(color: phaseColor, shape: BoxShape.circle)),
                        const SizedBox(width: 5),
                        Flexible(
                          child: Text(phase,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: _meta.copyWith(color: phaseColor, fontWeight: FontWeight.w600)),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 10),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(count, style: TextStyle(fontFamily: AppTypography.display, fontSize: 16, fontWeight: FontWeight.w800, color: AppColors.scorifyInk)),
                  Text("inscritos", style: _meta.copyWith(fontSize: 11, color: AppColors.scorifyTextFaint)),
                ],
              ),
              const SizedBox(width: 6),
              AnimatedRotation(
                turns: expanded ? 0.5 : 0,
                duration: const Duration(milliseconds: 180),
                child: Icon(Icons.expand_more_rounded, color: AppColors.scorifyTextMuted, size: 22),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Filtro de categorías (igual que los filtros de Campeonatos): barra negra
/// con filete; la elegida en blanco con una línea azul abajo.
class _CategoryFilterBar extends StatelessWidget {
  final String value;
  final ValueChanged<String> onChanged;
  const _CategoryFilterBar({required this.value, required this.onChanged});

  // Pestañas planas (texto + raya celeste), como el resto de los filtros.
  @override
  Widget build(BuildContext context) {
    const keys = ["all", "female", "male", "open"];
    return FlatTabs(
      labels: const ["Todas", "Damas", "Varones", "Abiertas"],
      selected: keys.indexOf(value).clamp(0, 3),
      onTap: (i) => onChanged(keys[i]),
    );
  }
}
