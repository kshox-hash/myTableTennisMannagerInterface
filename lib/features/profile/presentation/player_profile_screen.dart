import "package:flutter/material.dart";
import "package:myttmi/core/api/api_http.dart";
import "package:myttmi/core/constants/app_colors.dart";
import "package:myttmi/core/constants/app_typography.dart";
import "package:myttmi/core/ui/list_states.dart";
import "package:myttmi/core/ui/page_lights.dart";
import "package:myttmi/core/ui/player_face.dart";
import "package:myttmi/core/ui/prism_background.dart";
import "package:myttmi/core/ui/section_label.dart";
import "package:myttmi/core/ui/stagger_in.dart";
import "package:myttmi/core/ui/top_header.dart";
import "package:myttmi/features/home/widget/ef_nav_bar.dart";
import "package:myttmi/features/home/widget/home_layout.dart" show CountryFlag;
import "package:myttmi/features/player/api/player_api.dart";
import "package:myttmi/features/player/models/achievement_model.dart";
import "package:myttmi/features/profile/api/profile_api.dart";
import "package:myttmi/features/profile/models/profile_model.dart";

/// Presentación de un jugador ("Ver rival", inscritos, grupos…), igual que la
/// web: su avatar en grande, quién es, sus cifras y la ficha técnica. Muestra
/// solo lo positivo: sin partidos jugados ni porcentaje de victorias.
class PlayerProfileScreen extends StatefulWidget {
  final String userId;
  final String? playerName;

  /// "Se han enfrentado 3 veces · …": solo si se llega desde el cartel VS.
  final String? h2h;

  const PlayerProfileScreen({super.key, required this.userId, this.playerName, this.h2h});

  @override
  State<PlayerProfileScreen> createState() => _PlayerProfileScreenState();
}

typedef _Card = ({PublicPlayerProfile profile, int titles, int? age});

class _PlayerProfileScreenState extends State<PlayerProfileScreen> {
  final _profileApi = ProfileApi();
  final _playerApi = PlayerApi();
  late Future<_Card> _future;

  @override
  void initState() {
    super.initState();
    // Al volver a un perfil ya visto se muestra al tiro lo guardado y se
    // revisa por detrás; solo se redibuja si algo cambió.
    _future = InstantLoad.run(_fetch, (d) {
      if (mounted) setState(() => _future = Future.value(d));
    });
  }

  Future<_Card> _fetch() async {
    final profileF = _profileApi.getPublicProfile(widget.userId);
    // Los títulos y la edad son extras: si fallan, la ficha se ve igual.
    final achievementsF = _playerApi.getPlayerAchievements(widget.userId).catchError((_) => <PlayerAchievement>[]);
    final ageF = _profileApi.getPublicAge(widget.userId);
    final profile = await profileF;
    final achievements = await achievementsF;
    final age = await ageF;
    return (profile: profile, titles: achievements.where((a) => a.position == 1).length, age: age);
  }

  static String? _since(DateTime? d) {
    if (d == null) return null;
    const months = ["Enero", "Febrero", "Marzo", "Abril", "Mayo", "Junio", "Julio", "Agosto", "Septiembre", "Octubre", "Noviembre", "Diciembre"];
    final l = d.toLocal();
    return "${months[l.month - 1]} de ${l.year}";
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.scorifyBg,
      body: PrismBackground(
        lights: PageLights.duelo,
        // Sin margen abajo: la barra de navegación flota sobre el contenido.
        child: SafeArea(
          bottom: false,
          child: FutureBuilder<_Card>(
            future: _future,
            builder: (context, snap) {
              if (snap.hasData) return _content(snap.data!);
              return Stack(children: [
                Positioned.fill(
                  child: snap.hasError
                      ? Padding(
                          padding: const EdgeInsets.only(top: 64),
                          child: ErrorStateView(
                            message: "No pudimos cargar este perfil.\n${snap.error}",
                            onRetry: () => setState(() => _future = _fetch()),
                          ),
                        )
                      : const LoadingState(),
                ),
                _back(),
              ]);
            },
          ),
        ),
      ),
    );
  }

  Widget _back() => Positioned(left: 8, top: 12, child: BackCircleButton(onTap: () => Navigator.maybePop(context)));

  Widget _content(_Card data) {
    final p = data.profile;
    final since = _since(p.memberSince);
    Text value(String v) => Text(
          v,
          textAlign: TextAlign.right,
          style: TextStyle(fontFamily: AppTypography.body, fontSize: 14, fontWeight: FontWeight.w600, color: AppColors.scorifyText),
        );
    final gender = switch (p.gender) { "male" => "Masculino", "female" => "Femenino", "other" => "Otro", _ => null };
    final hand = switch (p.dominantHand) { "right-handed" => "Derecha", "left-handed" => "Izquierda", _ => null };
    final fore = UserProfile.rubberLabels[p.forehandRubber];
    final back = UserProfile.rubberLabels[p.backhandRubber];
    final country = (p.country ?? "").trim();
    final region = (p.region ?? "").trim();
    final details = <(String, Widget)>[
      if (data.age != null) ("Edad", value("${data.age} años")),
      if (hand != null) ("Mano", value(hand)),
      if (fore != null) ("Goma del derecho", value(fore)),
      if (back != null) ("Goma del revés", value(back)),
      if (gender != null) ("Categoría", value(gender)),
      if (country.isNotEmpty)
        (
          "País",
          Row(mainAxisSize: MainAxisSize.min, children: [
            CountryFlag(country: country, size: 15),
            const SizedBox(width: 6),
            Flexible(child: value(country)),
          ])
        ),
      if (region.isNotEmpty) ("Región", value(region)),
      if (since != null) ("En MYTTM desde", value(since)),
    ];

    return ListView(
      padding: EdgeInsets.fromLTRB(0, 12, 0, EFBottomNav.scrollBottom(context)),
      children: staggerChildren([
        Stack(children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Column(children: [
              const SizedBox(width: double.infinity),
              PlayerFace(userId: p.idUser, url: p.avatarUrl, frameId: p.avatarFrame, name: p.displayName),
              const SizedBox(height: 10),
              Text(
                p.displayName,
                textAlign: TextAlign.center,
                style: TextStyle(fontFamily: AppTypography.display, fontSize: 20, height: 1.2, fontWeight: FontWeight.w700, color: AppColors.scorifyText),
              ),
              const SizedBox(height: 4),
              PlayerClubLine(club: p.club, verified: p.clubVerified),
              if (widget.h2h != null) ...[
                const SizedBox(height: 12),
                Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                  Icon(Icons.compare_arrows_rounded, size: 16, color: AppColors.scorifyMint),
                  const SizedBox(width: 6),
                  Flexible(
                    child: Text(
                      widget.h2h!,
                      textAlign: TextAlign.center,
                      style: TextStyle(fontFamily: AppTypography.body, fontSize: 13, fontWeight: FontWeight.w600, color: AppColors.scorifyText),
                    ),
                  ),
                ]),
              ],
              const SizedBox(height: 24),
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 384),
                child: Row(children: [
                  // Sin "Partidos": con partidos y victorias se deducían las derrotas.
                  _stat("Torneos", p.tournamentsCount),
                  _stat("Victorias", p.stats.matchesWon),
                  _stat("Títulos", data.titles),
                ]),
              ),
              const SizedBox(height: 12),
            ]),
          ),
          Positioned(left: 8, top: 0, child: BackCircleButton(onTap: () => Navigator.maybePop(context))),
        ]),
        if (details.isNotEmpty)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 20, 16, 0),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              const WebSectionLabel("Ficha técnica", icon: Icons.assignment_outlined, strong: true),
              const SizedBox(height: 8),
              for (final (i, (label, child)) in details.indexed)
                Container(
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  decoration: i == 0 ? null : BoxDecoration(border: Border(top: BorderSide(color: AppColors.scorifyInk.withValues(alpha: 0.07)))),
                  child: Row(children: [
                    Text(label, style: TextStyle(fontFamily: AppTypography.body, fontSize: 14, color: AppColors.scorifyTextMuted)),
                    const SizedBox(width: 16),
                    Expanded(child: Align(alignment: Alignment.centerRight, child: child)),
                  ]),
                ),
            ]),
          ),
      ]),
    );
  }

  Widget _stat(String label, int value) => Expanded(
        child: Column(children: [
          BrandNumber("$value", size: 32, spacing: -0.8),
          const SizedBox(height: 4),
          Text(
            label.toUpperCase(),
            style: TextStyle(fontFamily: AppTypography.body, fontSize: 10, letterSpacing: 1.2, fontWeight: FontWeight.w700, color: textOnLights),
          ),
        ]),
      );
}
