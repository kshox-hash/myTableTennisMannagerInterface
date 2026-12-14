import "package:myttmi/features/player/presentation/gift_inbox.dart";
import "package:myttmi/features/home/widget/home_layout.dart" show CountryFlag;
import "package:myttmi/core/ui/player_face.dart";
import "package:myttmi/core/ui/page_lights.dart";
import "package:myttmi/features/home/widget/ef_nav_bar.dart";
import "package:myttmi/core/ui/edge_to_edge.dart";
import "package:myttmi/core/ui/verified_badge.dart";
import "package:myttmi/features/shell/app_shell.dart";
import "package:myttmi/core/ui/panel_style.dart";
import "package:myttmi/core/ui/stagger_in.dart";
import "package:myttmi/core/helpers/friendly_error.dart";
import "package:myttmi/core/ui/section_card.dart";
import "package:myttmi/core/ui/app_button.dart";
import "package:flutter/material.dart";
import "package:myttmi/core/ui/user_avatar.dart";
import "package:myttmi/core/ui/avatar_frames.dart";
import "package:myttmi/core/ui/app_toast.dart";
import "package:myttmi/core/constants/app_colors.dart";
import "package:myttmi/core/ui/confirm_dialog.dart";
import "package:myttmi/core/constants/app_typography.dart";
import "package:myttmi/core/storage/session_storage.dart";
import "package:myttmi/core/ui/achievement_row.dart";
import "package:myttmi/core/ui/list_states.dart";
import "package:myttmi/core/ui/pill_button.dart";
import "package:myttmi/core/ui/prism_background.dart";
import "package:myttmi/core/ui/top_header.dart";
import "package:myttmi/features/player/api/player_api.dart";
import "package:myttmi/features/player/models/achievement_model.dart";
import "package:myttmi/features/profile/api/clubs_api.dart";
import "package:myttmi/features/profile/api/profile_api.dart";
import "package:myttmi/features/profile/models/club_model.dart";
import "package:myttmi/features/profile/models/profile_model.dart";
import "package:myttmi/routes/app_routes.dart";

class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key});

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  final api = ProfileApi();
  final _playerApi = PlayerApi();
  late Future<UserProfile> future;
  Future<List<PlayerAchievement>>? achievementsFuture;
  Future<int>? tournamentsFuture;
  /// Victorias reales (las mismas de Mi juego).
  int? _wins;
  late Future<PlayerStats> statsFuture = api.getStats();
  bool _editing = false;
  bool _saving = false;

  final _firstNameCtrl = TextEditingController();
  final _lastNameCtrl = TextEditingController();
  final _countryCtrl = TextEditingController();
  String? _gender;
  String? _hand;
  String? _foreRubber;
  String? _backRubber;
  DateTime? _birthDate;

  @override
  void initState() {
    super.initState();
    future = api.getMe();
    GiftInbox.framesChanged.addListener(_onFramesChanged);
    _loadAchievements();
    _playerApi.getPerformance().then((p) {
      if (mounted) setState(() => _wins = p.matches.won);
    }).catchError((_) {});
  }

  // Le llegó un regalo mirando su perfil: aparece en "Mis marcos".
  void _onFramesChanged() {
    final me = CurrentUser.me.value;
    if (mounted && me != null) setState(() => future = Future.value(me));
  }

  Future<void> _loadAchievements() async {
    final userId = await SessionStorage().getUserId();
    if (userId == null || !mounted) return;
    // Con llaves: la flecha devolvía el Future asignado y Flutter lo marca
    // como error ("setState() callback argument returned a Future").
    setState(() {
      achievementsFuture = _playerApi.getPlayerAchievements(userId);
      tournamentsFuture = api.getPublicProfile(userId).then((x) => x.tournamentsCount);
    });
  }

  @override
  void dispose() {
    GiftInbox.framesChanged.removeListener(_onFramesChanged);
    _firstNameCtrl.dispose();
    _lastNameCtrl.dispose();
    _countryCtrl.dispose();
    super.dispose();
  }

  String _genderLabel(String? g) {
    switch (g) {
      case "male":
        return "Masculino";
      case "female":
        return "Femenino";
      case "other":
        return "Otro";
      default:
        return "Sin especificar";
    }
  }

  String _memberSince(DateTime? dt) {
    if (dt == null) return "—";
    const months = ["ene", "feb", "mar", "abr", "may", "jun", "jul", "ago", "sep", "oct", "nov", "dic"];
    final d = dt.toLocal();
    return "${months[d.month - 1]} ${d.year}";
  }

  String _formatBirthDate(DateTime? dt) {
    if (dt == null) return "Seleccionar fecha";
    String two(int n) => n.toString().padLeft(2, "0");
    return "${two(dt.day)}/${two(dt.month)}/${dt.year}";
  }

  Future<void> _pickBirthDate() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: _birthDate ?? DateTime(now.year - 20, now.month, now.day),
      firstDate: DateTime(now.year - 100),
      lastDate: now,
      builder: (context, child) {
        return Theme(
          data: Theme.of(context).copyWith(
            colorScheme: ColorScheme.dark(
              primary: AppColors.scorifyMint,
              onPrimary: AppColors.scorifyOnMint,
              surface: AppColors.scorifyDeep,
              onSurface: AppColors.scorifyText,
            ),
          ),
          child: child!,
        );
      },
    );
    if (picked != null) setState(() => _birthDate = picked);
  }

  Future<void> _refresh() async {
    setState(() {
      future = api.getMe();
    });
    await future;
    statsFuture = api.getStats();
    await _loadAchievements();
  }

  void _startEditing(UserProfile p) {
    _firstNameCtrl.text = p.firstName ?? "";
    _lastNameCtrl.text = p.lastName ?? "";
    _countryCtrl.text = p.country ?? "";
    _gender = p.gender;
    _hand = p.dominantHand;
    _foreRubber = p.forehandRubber;
    _backRubber = p.backhandRubber;
    _birthDate = p.birthDate;
    setState(() => _editing = true);
  }

  Future<void> _save() async {
    // El país es obligatorio (igual que en el registro y en la web).
    if (_countryCtrl.text.trim().isEmpty) {
      showToast(context, "Escribe tu país.", error: true);
      return;
    }
    setState(() => _saving = true);
    try {
      await api.updateMe(
        firstName: _firstNameCtrl.text.trim(),
        lastName: _lastNameCtrl.text.trim(),
        gender: _gender,
        sendStyle: true,
        dominantHand: _hand,
        forehandRubber: _foreRubber,
        backhandRubber: _backRubber,
        country: _countryCtrl.text.trim(),
        birthDate: _birthDate == null
            ? null
            : "${_birthDate!.year.toString().padLeft(4, '0')}-"
                  "${_birthDate!.month.toString().padLeft(2, '0')}-"
                  "${_birthDate!.day.toString().padLeft(2, '0')}",
      );
      if (!mounted) return;
      setState(() => _editing = false);
      await _refresh();
      if (!mounted) return;
      showToast(context, "Perfil guardado");
    } catch (e) {
      if (!mounted) return;
      showToast(context, e.toString(), error: true);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  InputDecoration _inputDeco(IconData? icon) {
    final border = OutlineInputBorder(borderRadius: BorderRadius.circular(Panel.radius), borderSide: BorderSide.none);
    return InputDecoration(
      isDense: true,
      filled: true,
      fillColor: AppColors.scorifyInput,
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
      prefixIcon: icon == null ? null : Icon(icon, color: AppColors.scorifyTextMuted, size: 20),
      border: border,
      enabledBorder: border,
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(Panel.radius),
        borderSide: BorderSide(color: AppColors.scorifyMint, width: 1.4),
      ),
    );
  }

  /// Lista para elegir (con "Sin especificar").
  Widget _choice(String? value, Map<String, String> options, IconData icon, ValueChanged<String?> onChanged) => DropdownButtonFormField<String?>(
        initialValue: options.containsKey(value) ? value : null,
        isExpanded: true,
        dropdownColor: AppColors.scorifySurface2,
        borderRadius: BorderRadius.circular(Panel.radius),
        icon: Icon(Icons.keyboard_arrow_down_rounded, color: AppColors.scorifyTextMuted),
        style: AppTypography.bodyText,
        decoration: _inputDeco(icon),
        items: [
          const DropdownMenuItem<String?>(value: null, child: Text("Sin especificar")),
          for (final e in options.entries) DropdownMenuItem<String?>(value: e.key, child: Text(e.value)),
        ],
        onChanged: onChanged,
      );

  Widget _textInput(TextEditingController c, IconData? icon) =>
      TextField(controller: c, style: AppTypography.bodyText, decoration: _inputDeco(icon));

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.scorifyBg,
      body: PrismBackground(
        lights: PageLights.perfil,
        // Sin margen abajo: la barra de navegación flota sobre la lista.
        child: SafeArea(
          bottom: false,
          child: Padding(
            padding: EdgeInsets.zero,
            child: ScrollingHeaderPage(
              sidePadding: 16,
              header: [
                const SizedBox(height: 16),
              ],
              body: FutureBuilder<UserProfile>(
                    future: future,
                    // El perfil que ya cargó la app: se ve al instante y se actualiza al llegar.
                    initialData: CurrentUser.me.value,
                    builder: (context, snap) {
                      if (snap.connectionState == ConnectionState.waiting && !snap.hasData) {
                        return const LoadingState();
                      }
                      if (snap.hasError) {
                        return ErrorStateView(
                          message:
                              "No pudimos cargar tu perfil.\n${snap.error}",
                          onRetry: _refresh,
                        );
                      }

                      final p = snap.data!;

                      if (_editing) {
                        // Estilo lista: sin tarjeta, de borde a borde, con dos
                        // secciones con banda celeste (como "Mis datos").
                        return BleedClip(
                          child: ListView(
                            clipBehavior: Clip.none,
                            padding: EdgeInsets.only(bottom: EFBottomNav.scrollBottom(context)),
                            children: staggerChildren([
                              Padding(
                                padding: const EdgeInsets.fromLTRB(0, 4, 0, 18),
                                child: Row(
                                  children: [
                                    UserAvatar(userId: p.idUser, url: p.avatarUrl, size: 56),
                                    const SizedBox(width: 14),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          Text("Editar perfil",
                                              style: TextStyle(fontFamily: AppTypography.body, fontSize: 22, fontWeight: FontWeight.w800, letterSpacing: -0.3, color: AppColors.scorifyText)),
                                          const SizedBox(height: 3),
                                          Text("Así te verán los organizadores y rivales.",
                                              style: TextStyle(fontFamily: AppTypography.body, fontSize: 13, color: AppColors.scorifyTextMuted)),
                                        ],
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              SectionCard(
                                flat: true,
                                title: "Datos personales",
                                icon: Icons.person_rounded,
                                padding: const EdgeInsets.fromLTRB(16, 14, 16, 22),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.stretch,
                                  children: [
                                    Row(
                                      children: [
                                        Expanded(child: _FormField(label: "Nombre", child: _textInput(_firstNameCtrl, Icons.badge_rounded))),
                                        const SizedBox(width: 10),
                                        Expanded(child: _FormField(label: "Apellido", child: _textInput(_lastNameCtrl, null))),
                                      ],
                                    ),
                                    const SizedBox(height: 14),
                                    _FormField(
                                      label: "Fecha de nacimiento",
                                      child: InkWell(
                                        borderRadius: BorderRadius.circular(Panel.radius),
                                        onTap: _pickBirthDate,
                                        child: InputDecorator(
                                          decoration: _inputDeco(Icons.cake_rounded).copyWith(
                                            suffixIcon: Icon(Icons.calendar_month_rounded, color: AppColors.scorifyMint, size: 20),
                                          ),
                                          child: Text(_formatBirthDate(_birthDate), style: AppTypography.bodyText),
                                        ),
                                      ),
                                    ),
                                    const SizedBox(height: 14),
                                    _FormField(
                                      label: "Género",
                                      child: DropdownButtonFormField<String>(
                                        initialValue: _gender,
                                        isExpanded: true,
                                        dropdownColor: AppColors.scorifySurface2,
                                        borderRadius: BorderRadius.circular(Panel.radius),
                                        icon: Icon(Icons.keyboard_arrow_down_rounded, color: AppColors.scorifyTextMuted),
                                        style: AppTypography.bodyText,
                                        decoration: _inputDeco(Icons.wc_rounded),
                                        items: const [
                                          DropdownMenuItem(value: "male", child: Text("Masculino")),
                                          DropdownMenuItem(value: "female", child: Text("Femenino")),
                                          DropdownMenuItem(value: "other", child: Text("Otro")),
                                        ],
                                        onChanged: (v) => setState(() => _gender = v),
                                      ),
                                    ),
                                    const SizedBox(height: 14),
                                    _FormField(label: "País", child: _textInput(_countryCtrl, Icons.public_rounded)),
                                  ],
                                ),
                              ),
                              SectionCard(
                                flat: true,
                                title: "Mi juego",
                                icon: Icons.sports_tennis_rounded,
                                padding: const EdgeInsets.fromLTRB(16, 14, 16, 22),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.stretch,
                                  children: [
                                    _FormField(label: "Mano", child: _choice(_hand, UserProfile.handLabels, Icons.back_hand_outlined, (v) => setState(() => _hand = v))),
                                    const SizedBox(height: 14),
                                    _FormField(label: "Goma del derecho", child: _choice(_foreRubber, UserProfile.rubberLabels, Icons.sports_tennis_rounded, (v) => setState(() => _foreRubber = v))),
                                    const SizedBox(height: 14),
                                    _FormField(label: "Goma del revés", child: _choice(_backRubber, UserProfile.rubberLabels, Icons.sports_tennis_rounded, (v) => setState(() => _backRubber = v))),
                                  ],
                                ),
                              ),
                              const SizedBox(height: 6),
                              Row(
                                children: [
                                  Expanded(
                                    child: AppButton.outline(
                                      label: "Cancelar",
                                      onPressed: _saving ? null : () => setState(() => _editing = false),
                                    ),
                                  ),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: AppButton(
                                      label: "Guardar",
                                      onPressed: _saving ? null : _save,
                                      loading: _saving,
                                    ),
                                  ),
                                ],
                              ),
                            ]),
                          ),
                        );
                      }

                      return RefreshIndicator(
                        color: AppColors.scorifyMint,
                        onRefresh: _refresh,
                        // Secciones de borde a borde (estilo lista).
                        child: BleedClip(child: ListView(
                          clipBehavior: Clip.none,
                          padding: EdgeInsets.only(bottom: EFBottomNav.scrollBottom(context)),
                          children: [
                            FutureBuilder<PlayerStats>(
                              future: statsFuture,
                              builder: (context, st) => FutureBuilder<int>(
                                future: tournamentsFuture,
                                builder: (context, tc) => FutureBuilder<List<PlayerAchievement>>(
                                  future: achievementsFuture,
                                  builder: (context, a) => _ProfileHero(
                                    profile: p,
                                    stats: st.data,
                                    tournaments: tc.data,
                                    wins: _wins,
                                    titles: a.data?.where((x) => x.position == 1).length,
                                    onEdit: () => _startEditing(p),
                                  ),
                                ),
                              ),
                            ),
                            // Mis marcos antes de Mis datos (como la web).
                            if (p.avatarFramesOwned.any((id) => avatarFrameOf(id) != null)) ...[
                              const SizedBox(height: 14),
                              _MyFrames(profile: p, onChanged: (frame) => setState(() => p.avatarFrame = frame)),
                            ],
                            const SizedBox(height: 14),
                            // Datos en un solo panel negro con filete (como el
                            // botón de Google del login), grilla 2×2 con divisores.
                            _MyData(
                              onEdit: () => _startEditing(p),
                              rows: [
                                ("Género", (p.gender ?? "").isEmpty ? "—" : _genderLabel(p.gender)),
                                ("Mano", UserProfile.handLabels[p.dominantHand] ?? "—"),
                                ("Goma del derecho", UserProfile.rubberLabels[p.forehandRubber] ?? "—"),
                                ("Goma del revés", UserProfile.rubberLabels[p.backhandRubber] ?? "—"),
                                ("Nacimiento", p.birthDate == null ? "—" : _formatBirthDate(p.birthDate)),
                                ("País", (p.country ?? "").trim().isEmpty ? "—" : p.country!),
                                ("Correo", p.email),
                              ],
                            ),
                            if (achievementsFuture != null) ...[
                              const SizedBox(height: 14),
                              FutureBuilder<List<PlayerAchievement>>(
                                future: achievementsFuture,
                                builder: (context, aSnap) => AchievementsCard(flat: true, band: false, achievements: aSnap.data ?? [], showEmpty: aSnap.connectionState == ConnectionState.done, shareAs: p.displayName),
                              ),
                            ],
                            const SizedBox(height: 14),
                            _ClubSection(currentClub: p.club, verified: p.clubVerified, onChanged: _refresh),
                            if (kClubDuesEnabled && p.club != null) ...[
                              const SizedBox(height: 12),
                              const _DuesCard(),
                            ],
                            const SizedBox(height: 18),
                            Center(
                              child: Text("Cuenta creada el ${_memberSince(p.createdAt)}",
                                  style: TextStyle(fontFamily: AppTypography.body, fontSize: 12.5, color: AppColors.scorifyTextMuted)),
                            ),
                          ],
                        )),
                      );
                    },
                  ),
            ),
          ),
        ),
      ),
    );
  }
}

// Club: ya no es texto libre — el jugador elige uno de la lista y manda
// una solicitud, el admin dueño del club la acepta o la rechaza (mismo
// flujo que myttmi-web, ver features/profile/pages/ProfilePage.tsx ahí).
class _ClubSection extends StatefulWidget {
  final String? currentClub;
  final bool verified;
  final VoidCallback onChanged;
  const _ClubSection({required this.currentClub, required this.onChanged, this.verified = false});

  @override
  State<_ClubSection> createState() => _ClubSectionState();
}

class _ClubSectionState extends State<_ClubSection> {
  final _api = ClubsApi();
  List<PublicClub> _clubs = [];
  MyClubRequest? _myRequest;
  String? _selectedClubId;
  bool _loading = true;
  bool _busy = false;
  String? _error;
  // Ya es socio y quiere pedir otro club (al aprobarse se cambia).
  bool _changing = false;

  PublicClub? get _selected => _clubs.where((c) => c.idClub == _selectedClubId).firstOrNull;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final results = await Future.wait([_api.list(), _api.getMyRequest()]);
      final clubs = results[0] as List<PublicClub>;
      final req = results[1] as MyClubRequest?;
      if (!mounted) return;
      setState(() {
        _clubs = clubs.where((c) => c.name != widget.currentClub).toList();
        _myRequest = (req != null && req.status == "pending") ? req : null;
      });
    } catch (_) {
      // silencioso — la sección de club no es crítica para ver el resto del perfil.
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _requestJoin() async {
    final idClub = _selectedClubId;
    if (idClub == null) return;
    final ok = await confirmAction(
      context,
      title: "Unirte al club",
      message: _selected?.verified == false ? "¿Unirte a ${_selected!.name}?" : "¿Enviar la solicitud para unirte a este club? El club debe aceptarte.",
      confirmLabel: _selected?.verified == false ? "Unirme" : "Enviar solicitud",
    );
    if (!ok || !mounted) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final joined = await _api.requestJoin(idClub);
      if (mounted) {
        showToast(context, joined ? "Te uniste al club" : "Solicitud enviada");
        setState(() {
          _changing = false;
          _selectedClubId = null;
        });
      }
      if (joined) widget.onChanged();
      await _load();
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _leave() async {
    final ok = await confirmAction(
      context,
      title: "Salir del club",
      message: "¿Salir de ${widget.currentClub}? Puedes volver a pedir unirte cuando quieras.",
      confirmLabel: "Salir",
      danger: true,
    );
    if (!ok || !mounted) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await _api.leaveMyClub();
      if (mounted) showToast(context, "Saliste del club");
      widget.onChanged();
      await _load();
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _cancelRequest() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await _api.cancelMyRequest();
      await _load();
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return SectionCard(
      flat: true,
      band: false,
      title: "Mi club",
      icon: Icons.shield_rounded,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (_loading)
            Center(
              child: SizedBox(
                width: 18,
                height: 18,
                child: CircularProgressIndicator(strokeWidth: 2.2, color: AppColors.scorifyMint),
              ),
            )
          else if (widget.currentClub != null) ...[
            // El nombre del club ya va bajo tu nombre (como la web): aquí solo
            // el sello si tu club tiene administrador (club verificado).
            if (widget.verified) ...[
              Row(children: [
                const VerifiedBadge(size: 17),
                const SizedBox(width: 6),
                Text("Club verificado", style: AppTypography.bodyMuted),
              ]),
              const SizedBox(height: 12),
            ],
            if (_myRequest == null && !_changing)
              Wrap(spacing: 8, children: [
                if (_clubs.isNotEmpty) OutlinePillButton(label: "Cambiar de club", onTap: _busy ? () {} : () => setState(() => _changing = true)),
                OutlinePillButton(label: "Salir", onTap: _busy ? () {} : _leave),
              ]),
          ],
          if (_loading || (widget.currentClub != null && _myRequest == null && !_changing))
            const SizedBox.shrink()
          else if (_myRequest != null)
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  "Solicitud enviada a ${_myRequest!.clubName} — esperando respuesta del club.",
                  style: AppTypography.bodyMuted,
                ),
                const SizedBox(height: 12),
                _busy
                    ? Center(
                        child: SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2.2, color: AppColors.scorifyMint),
                        ),
                      )
                    : OutlinePillButton(label: "Cancelar solicitud", onTap: _cancelRequest),
              ],
            )
          else if (_clubs.isEmpty)
            Text("Todavía no hay clubes disponibles para unirte.", style: AppTypography.bodyMuted)
          else
            Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(widget.currentClub != null
                        ? "Elige tu nuevo club. Sigues en el actual hasta que el nuevo te acepte."
                        : "Todavía no perteneces a un club. Elige uno para unirte.",
                    style: AppTypography.bodyMuted.copyWith(height: 1.4)),
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  initialValue: _selectedClubId,
                  dropdownColor: AppColors.scorifyDeep,
                  iconEnabledColor: AppColors.scorifyTextMuted,
                  style: AppTypography.bodyText,
                  // isExpanded: el nombre del club lo escribe cada admin
                  // libremente, puede ser largo y desbordar el botón cerrado.
                  isExpanded: true,
                  decoration: InputDecoration(
                    labelText: "Elige un club",
                    labelStyle: AppTypography.bodyMuted,
                    filled: true,
                    fillColor: AppColors.scorifyInput,
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(Panel.radius), borderSide: BorderSide.none),
                  ),
                  items: _clubs
                      .map((c) => DropdownMenuItem(
                            value: c.idClub,
                            child: Text(c.name, overflow: TextOverflow.ellipsis),
                          ))
                      .toList(),
                  onChanged: (v) => setState(() => _selectedClubId = v),
                ),
                const SizedBox(height: 12),
                _busy
                    ? Center(
                        child: SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2.2, color: AppColors.scorifyMint),
                        ),
                      )
                    : SolidPillButton(
                        label: _selected?.verified == false ? "Unirme" : "Enviar solicitud",
                        onTap: _selectedClubId == null ? () {} : _requestJoin,
                      ),
                if (_changing && !_busy) ...[
                  const SizedBox(height: 8),
                  OutlinePillButton(label: "Cancelar", onTap: () => setState(() => _changing = false)),
                ],
              ],
            ),
          if (_error != null) ...[
            const SizedBox(height: 8),
            Text(friendlyError(_error!), style: AppTypography.bodyMuted.copyWith(color: Colors.redAccent)),
          ],
        ],
      ),
    );
  }
}

/// Cuotas en pausa a pedido (el sistema se sentía rígido): la tarjeta no
/// se muestra, pero el código queda. Volver a true para reactivarla.
const bool kClubDuesEnabled = false;

/// Cuotas del club, en positivo: la cuota del socio y su último pago, con
/// el historial completo en una hoja. Solo aparece si el dueño del club
/// activó "Mostrar a los socios su historial de pagos" — si no, el servidor
/// responde null y no se dibuja nada. Nunca muestra deudas.
class _DuesCard extends StatefulWidget {
  const _DuesCard();

  @override
  State<_DuesCard> createState() => _DuesCardState();
}

const _months = ["enero", "febrero", "marzo", "abril", "mayo", "junio", "julio", "agosto", "septiembre", "octubre", "noviembre", "diciembre"];
const _methodLabel = {"cash": "Efectivo", "transfer": "Transferencia", "other": "Otro"};

String _money(int v) {
  final s = v.toString();
  final b = StringBuffer();
  for (var i = 0; i < s.length; i++) {
    if (i > 0 && (s.length - i) % 3 == 0) b.write(".");
    b.write(s[i]);
  }
  return "\$${b.toString()}";
}

String _day(DateTime d) => "${d.day} ${_months[d.month - 1].substring(0, 3)} ${d.year}";

/// "septiembre 2026", o "agosto – octubre 2026" si cubre varios meses.
String _covers(ClubPayment p, String frequency) {
  if (frequency == "weekly") {
    final weeks = p.periods == 1 ? "1 semana" : "${p.periods} semanas";
    return "$weeks desde el ${_day(p.firstPeriod)}";
  }
  final first = p.firstPeriod;
  final last = DateTime(first.year, first.month + p.periods - 1);
  if (p.periods == 1) return "${_months[first.month - 1]} ${first.year}";
  final from = first.year == last.year ? _months[first.month - 1] : "${_months[first.month - 1]} ${first.year}";
  return "$from – ${_months[last.month - 1]} ${last.year}";
}

class _DuesCardState extends State<_DuesCard> {
  MyClubPayments? _data;
  bool _loaded = false;

  @override
  void initState() {
    super.initState();
    ClubsApi().getMyPayments().then((d) {
      if (mounted) setState(() { _data = d; _loaded = true; });
    }).catchError((_) {
      if (mounted) setState(() => _loaded = true);
    });
  }

  String _feeText(MyClubPayments d) {
    final per = d.feeFrequency == "weekly" ? "semanal" : "mensual";
    switch (d.feeMode) {
      case "standard":
      case "custom":
        return d.feeAmount != null ? "Tu cuota: ${_money(d.feeAmount!)} $per" : "Tu cuota $per";
      case "exempt":
        return "Tu cuota: Exento";
      case "paused":
        return "Cuota en pausa";
      default:
        return "Sin cuota asignada";
    }
  }

  void _openHistory(MyClubPayments d) {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: Panel.sheetColor,
      isScrollControlled: true,
      shape: Panel.sheetShape,
      builder: (_) => SafeArea(
        child: ConstrainedBox(
          constraints: BoxConstraints(maxHeight: MediaQuery.of(context).size.height * 0.7),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: EdgeInsets.fromLTRB(20, 20, 20, 8),
                child: Text("Mis pagos", style: TextStyle(color: AppColors.scorifyText, fontSize: 18, fontWeight: FontWeight.w700)),
              ),
              Flexible(
                child: ListView.separated(
                  shrinkWrap: true,
                  padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
                  itemCount: d.payments.length,
                  separatorBuilder: (_, __) => Divider(color: AppColors.scorifySelected, height: 1),
                  itemBuilder: (_, i) {
                    final p = d.payments[i];
                    final method = p.method != null ? " · ${_methodLabel[p.method] ?? ""}" : "";
                    return Padding(
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      child: Row(
                        children: [
                          Icon(Icons.receipt_long_rounded, color: AppColors.scorifyButterfly, size: 20),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(_covers(p, d.feeFrequency),
                                    style: TextStyle(color: AppColors.scorifyText, fontSize: 14, fontWeight: FontWeight.w600)),
                                Text("${_day(p.paidOn)}$method",
                                    style: TextStyle(color: AppColors.scorifyTextMuted, fontSize: 12)),
                              ],
                            ),
                          ),
                          Text(_money(p.amount),
                              style: TextStyle(color: AppColors.scorifyText, fontSize: 14, fontWeight: FontWeight.w700)),
                        ],
                      ),
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final d = _data;
    if (!_loaded || d == null) return const SizedBox.shrink();
    final last = d.lastPayment;
    return SectionCard(
      flat: true,
      title: "Cuotas del club",
      icon: Icons.payments_rounded,
      onTap: last != null ? () => _openHistory(d) : null,
      child: Row(
        children: [
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: (last != null ? AppColors.scorifyButterfly : AppColors.scorifyTextMuted).withValues(alpha: 0.15),
              borderRadius: BorderRadius.circular(Panel.radius),
            ),
            child: Icon(
              last != null ? Icons.verified_rounded : Icons.receipt_long_rounded,
              color: last != null ? AppColors.scorifyButterfly : AppColors.scorifyTextMuted,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  last != null ? "Último pago: ${_covers(last, d.feeFrequency)}" : "Aún no hay pagos registrados",
                  style: TextStyle(color: AppColors.scorifyText, fontSize: 14, fontWeight: FontWeight.w600),
                ),
                const SizedBox(height: 2),
                Text(
                  last != null ? "${_money(last.amount)} · ${_feeText(d)}" : _feeText(d),
                  style: TextStyle(color: AppColors.scorifyTextMuted, fontSize: 12, fontWeight: FontWeight.w600),
                ),
              ],
            ),
          ),
          if (last != null) Icon(Icons.chevron_right_rounded, color: AppColors.scorifyTextMuted),
        ],
      ),
    );
  }
}

/// Cabecera de Mi perfil: tu cara en grande (con tu marco), nombre, club y
/// país, tus números y los botones de editar y ver la ficha pública.
class _ProfileHero extends StatelessWidget {
  final UserProfile profile;
  final PlayerStats? stats;
  final VoidCallback onEdit;
  final int? tournaments;
  final int? titles;
  final int? wins;
  const _ProfileHero({required this.profile, required this.onEdit, this.stats, this.tournaments, this.titles, this.wins});

  @override
  Widget build(BuildContext context) {
    final p = profile;
    final won = wins ?? stats?.matchesWon ?? 0;
    final country = (p.country ?? "").trim();
    Widget stat(String value, String label, {bool highlight = false}) => Expanded(
          child: Column(children: [
            Text(value,
                style: TextStyle(
                    fontFamily: AppTypography.display,
                    fontSize: 32,
                    height: 1,
                    fontWeight: FontWeight.w700,
                    fontFeatures: const [FontFeature.tabularFigures()],
                    // Con títulos, en dorado (como la web).
                    color: highlight ? const Color(0xFFD99A2B) : AppColors.scorifyText)),
            const SizedBox(height: 6),
            Text(label.toUpperCase(),
                style: TextStyle(fontFamily: AppTypography.body, fontSize: 11, letterSpacing: 0.4, fontWeight: FontWeight.w600, color: textOnLights)),
          ]),
        );
    Widget divider() => Container(width: 1, height: 44, color: AppColors.scorifyInk.withValues(alpha: 0.1));

    return Padding(
      padding: const EdgeInsets.fromLTRB(0, 4, 0, 10),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        // Igual que Ver rival: la cara grande al medio y todo centrado debajo.
        Center(child: PlayerFace(userId: p.idUser, url: p.avatarUrl, frameId: p.avatarFrame, name: p.displayName)),
        const SizedBox(height: 8),
        Text(p.displayName,
            textAlign: TextAlign.center,
            style: TextStyle(fontFamily: AppTypography.display, fontSize: 20, height: 1.2, fontWeight: FontWeight.w700, color: AppColors.scorifyText)),
        const SizedBox(height: 4),
        Wrap(
          alignment: WrapAlignment.center,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 16,
          runSpacing: 4,
          children: [
            PlayerClubLine(club: p.club, verified: p.clubVerified),
            if (country.isNotEmpty)
              Row(mainAxisSize: MainAxisSize.min, children: [
                CountryFlag(country: country, size: 14),
                const SizedBox(width: 6),
                Text(country, style: TextStyle(fontFamily: AppTypography.body, fontSize: 13, color: textOnLights)),
              ]),
          ],
        ),
        const SizedBox(height: 24),
        Divider(height: 1, thickness: 1, color: AppColors.scorifyInk.withValues(alpha: 0.1)),
        const SizedBox(height: 20),
        Row(children: [
          stat(tournaments == null ? "—" : "$tournaments", "Torneos"),
          divider(),
          stat(stats == null ? "—" : "$won", "Victorias"),
          divider(),
          stat(titles == null ? "—" : "$titles", "Títulos", highlight: (titles ?? 0) > 0),
        ]),
        const SizedBox(height: 18),
        AppButton(label: "Editar perfil", icon: Icons.edit_outlined, onPressed: onEdit, height: 44),
        const SizedBox(height: 8),
        AppButton.outline(
          label: "Ver mi ficha pública",
          icon: Icons.visibility_outlined,
          height: 40,
          onPressed: () => Navigator.pushNamed(context, AppRoutes.playerProfile, arguments: {"userId": p.idUser, "playerName": p.displayName}),
        ),
      ]),
    );
  }
}

/// "Mis marcos": los marcos de avatar que ganó el jugador (los da el
/// superadmin). Toca uno para ponértelo o "Sin marco" para sacarlo (como la web).
class _MyFrames extends StatefulWidget {
  final UserProfile profile;
  final ValueChanged<String?> onChanged;
  const _MyFrames({required this.profile, required this.onChanged});

  @override
  State<_MyFrames> createState() => _MyFramesState();
}

class _MyFramesState extends State<_MyFrames> {
  bool _busy = false;

  /// Una sola palabra larga ("Independencia") se achica en vez de partirse.
  Widget _oneWord(String label, Widget text) => label.contains(" ") ? text : FittedBox(fit: BoxFit.scaleDown, child: text);

  Future<void> _pick(String? frame) async {
    if (_busy || frame == widget.profile.avatarFrame) return;
    setState(() => _busy = true);
    try {
      final saved = await ProfileApi().setAvatarFrame(frame);
      widget.onChanged(saved);
    } catch (_) {
      if (mounted) showToast(context, "No se pudo cambiar el marco. Intenta de nuevo.", error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.profile;
    final ids = p.avatarFramesOwned.where((id) => avatarFrameOf(id) != null).toList();
    // Igual que la web: fichas chicas en grilla de 4 y solo la imagen del
    // marco, sin foto ni efectos. La puesta con borde lima y un visto.
    Widget option(String? id, String label, Widget preview) {
      final on = id == p.avatarFrame;
      return Opacity(
        opacity: _busy ? 0.6 : 1,
        child: Material(
          color: on ? AppColors.scorifyButterfly.withValues(alpha: 0.07) : Colors.transparent,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
            side: BorderSide(color: on ? AppColors.scorifyButterfly.withValues(alpha: 0.6) : AppColors.scorifyInk.withValues(alpha: 0.08)),
          ),
          child: InkWell(
            borderRadius: BorderRadius.circular(12),
            onTap: _busy ? null : () => _pick(id),
            child: Stack(children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(4, 6, 4, 6),
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 64),
                    child: AspectRatio(aspectRatio: 1, child: Center(child: preview)),
                  ),
                  const SizedBox(height: 4),
                  SizedBox(
                    height: 26,
                    child: Center(
                      child: _oneWord(label, Text(label,
                          textAlign: TextAlign.center,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                              fontFamily: AppTypography.body,
                              fontSize: 10.5,
                              height: 1.2,
                              fontWeight: FontWeight.w600,
                              color: on ? AppColors.scorifyButterfly : AppColors.scorifyText))),
                    ),
                  ),
                ]),
              ),
              if (on)
                Positioned(
                  right: 4,
                  top: 4,
                  child: Container(
                    width: 16,
                    height: 16,
                    decoration: BoxDecoration(color: AppColors.scorifyButterfly, shape: BoxShape.circle),
                    child: Icon(Icons.check_rounded, size: 11, color: AppColors.scorifyOnMint),
                  ),
                ),
            ]),
          ),
        ),
      );
    }

    Widget tile(String id) => option(
          id,
          avatarFrameOf(id)!.name,
          Transform.scale(
            scale: avatarFrameOf(id)!.zoom,
            // Decodificada al tamaño de la ficha: nítida y liviana aunque haya muchas.
            child: Image.asset(avatarFrameOf(id)!.asset,
                fit: BoxFit.contain, filterQuality: FilterQuality.medium, cacheWidth: (64 * MediaQuery.devicePixelRatioOf(context)).round()),
          ),
        );
    // Premium (con efectos) y básicos de clubes, por separado.
    final basic = ids.where((id) => avatarFrameOf(id)!.basic).toList()
      ..sort((a, b) => avatarFrameOf(a)!.name.compareTo(avatarFrameOf(b)!.name));

    final premium = <Widget>[
      option(
        null,
        "Sin marco",
        FractionallySizedBox(
          widthFactor: 0.75,
          heightFactor: 0.75,
          child: Container(
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              border: Border.all(color: AppColors.scorifyInk.withValues(alpha: 0.2), width: 2),
            ),
            child: Icon(Icons.block_rounded, size: 18, color: AppColors.scorifyTextMuted),
          ),
        ),
      ),
      for (final id in ids)
        if (!avatarFrameOf(id)!.basic) tile(id),
    ];

    Widget subtitle(String text) => Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
          child: Text(text, style: TextStyle(fontFamily: AppTypography.body, fontSize: 13, fontWeight: FontWeight.w700, color: AppColors.scorifyText)),
        );
    Widget grid(List<Widget> tiles) => Padding(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 8),
          child: LayoutBuilder(builder: (context, c) {
            const gap = 8.0;
            final w = (c.maxWidth - gap * 3) / 4;
            return Wrap(spacing: gap, runSpacing: gap, children: [for (final t in tiles) SizedBox(width: w, child: t)]);
          }),
        );

    return EdgeToEdge(
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        // Título como las demás secciones del perfil (sin franja, como la web).
        const PanelTitleBar(title: "Mis marcos", icon: Icons.diamond_outlined),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 2, 16, 0),
          child: Text("Elige tu marco preferido.",
              style: TextStyle(fontFamily: AppTypography.body, fontSize: 12.5, color: AppColors.scorifyTextMuted)),
        ),
        if (basic.isNotEmpty) subtitle("Premium"),
        grid(premium),
        if (basic.isNotEmpty) ...[subtitle("Básicos de clubes"), grid([for (final id in basic) tile(id)])],
      ]),
    );
  }
}

/// "Mis datos" como la web: etiqueta a la izquierda, valor a la derecha.
class _MyData extends StatelessWidget {
  final List<(String, String)> rows;
  final VoidCallback onEdit;
  const _MyData({required this.rows, required this.onEdit});

  @override
  Widget build(BuildContext context) {
    return EdgeToEdge(
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        // Título como las demás secciones del perfil (sin franja, como la web).
        PanelTitleBar(
          title: "Mis datos",
          icon: Icons.badge_outlined,
          trailing: TextButton.icon(
            onPressed: onEdit,
            icon: Icon(Icons.edit_outlined, size: 16, color: AppColors.scorifyMint),
            label: Text("Editar", style: TextStyle(fontFamily: AppTypography.body, fontSize: 14, fontWeight: FontWeight.w600, color: AppColors.scorifyMint)),
          ),
        ),
        for (var i = 0; i < rows.length; i++) ...[
          if (i > 0) Divider(height: 1, thickness: 1, indent: 16, endIndent: 16, color: AppColors.scorifyHairline),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
            child: Row(children: [
              Text(rows[i].$1, style: TextStyle(fontFamily: AppTypography.body, fontSize: 14.5, color: AppColors.scorifyTextMuted)),
              const SizedBox(width: 12),
              Expanded(
                child: Text(rows[i].$2,
                    textAlign: TextAlign.right,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontFamily: AppTypography.body, fontSize: 14.5, fontWeight: FontWeight.w700, color: AppColors.scorifyText)),
              ),
            ]),
          ),
        ],
      ]),
    );
  }
}

class _InfoTile extends StatelessWidget {
  final IconData icon;
  final String label;
  final String value;
  const _InfoTile({required this.icon, required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
      child: Row(
        children: [
          Icon(icon, color: AppColors.scorifyTextMuted, size: 20),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label.toUpperCase(),
                  style: TextStyle(fontFamily: AppTypography.body, fontSize: 11, fontWeight: FontWeight.w700, letterSpacing: 1.1, color: AppColors.scorifyTextMuted),
                ),
                const SizedBox(height: 4),
                Text(value,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontFamily: AppTypography.body, fontSize: 16, fontWeight: FontWeight.w800, color: AppColors.scorifyInk)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Panel de datos del perfil, como el botón de Google del login: negro
/// translúcido con filete fino, sin azul, y los datos en 2×2 con divisores.
class _InfoPanel extends StatelessWidget {
  final List<Widget> tiles;
  const _InfoPanel({required this.tiles});

  @override
  Widget build(BuildContext context) {
    final divider = AppColors.scorifyHairline;
    Widget row(Widget a, Widget b) => IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(child: a),
              VerticalDivider(width: 1, thickness: 1, color: divider),
              Expanded(child: b),
            ],
          ),
        );
    return Container(
      decoration: BoxDecoration(
        color: AppColors.scorifyCardFill,
        border: Border.all(color: AppColors.scorifyHairline),
      ),
      child: Column(
        children: [
          for (var i = 0; i < tiles.length; i += 2) ...[
            if (i > 0) Divider(height: 1, thickness: 1, color: divider),
            row(tiles[i], i + 1 < tiles.length ? tiles[i + 1] : const SizedBox()),
          ],
        ],
      ),
    );
  }
}

/// Campo del formulario con su etiqueta arriba (antes la etiqueta quedaba
/// montada sobre el borde del campo y costaba leerla).
class _FormField extends StatelessWidget {
  final String label;
  final Widget child;
  const _FormField({required this.label, required this.child});

  @override
  Widget build(BuildContext context) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(left: 4, bottom: 6),
            child: Text(label,
                style: TextStyle(fontFamily: AppTypography.body, fontSize: 12, fontWeight: FontWeight.w600, color: AppColors.scorifyTextMuted)),
          ),
          child,
        ],
      );
}
