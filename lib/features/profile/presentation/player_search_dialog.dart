import "dart:async";

import "package:flutter/material.dart";
import "package:myttmi/core/constants/app_colors.dart";
import "package:myttmi/core/constants/app_typography.dart";
import "package:myttmi/core/helpers/friendly_error.dart";
import "package:myttmi/core/ui/edge_to_edge.dart";
import "package:myttmi/core/ui/list_states.dart";
import "package:myttmi/core/ui/panel_style.dart";
import "package:myttmi/core/ui/prism_background.dart";
import "package:myttmi/core/ui/top_header.dart";
import "package:myttmi/core/ui/user_avatar.dart";
import "package:myttmi/features/home/widget/ef_nav_bar.dart";
import "package:myttmi/features/profile/api/profile_api.dart";
import "package:myttmi/routes/app_routes.dart";

/// "Buscar jugador" del menú: pantalla completa que busca mientras escribes,
/// por nombre, apellido o correo exacto. Antes era una ventanita que solo
/// aceptaba el correo exacto. El servidor nunca devuelve correos.
class PlayerSearchScreen extends StatefulWidget {
  const PlayerSearchScreen({super.key});

  @override
  State<PlayerSearchScreen> createState() => _PlayerSearchScreenState();
}

typedef _Player = ({String id, String name, String? club, String? avatarUrl});

class _PlayerSearchScreenState extends State<PlayerSearchScreen> {
  final _ctrl = TextEditingController();
  Timer? _debounce;
  // Cada búsqueda lleva un número: si llega tarde una respuesta vieja, se ignora.
  int _seq = 0;
  bool _loading = false;
  String? _error;
  List<_Player>? _results;

  @override
  void dispose() {
    _debounce?.cancel();
    _ctrl.dispose();
    super.dispose();
  }

  void _onChanged(String v) {
    _debounce?.cancel();
    final q = v.trim();
    if (q.length < 2) {
      _seq++;
      setState(() {
        _loading = false;
        _error = null;
        _results = null;
      });
      return;
    }
    setState(() => _loading = true);
    _debounce = Timer(const Duration(milliseconds: 300), () => _search(q));
  }

  Future<void> _search(String q) async {
    final my = ++_seq;
    try {
      final r = await ProfileApi().findPlayers(q);
      if (!mounted || my != _seq) return;
      setState(() {
        _results = r;
        _error = null;
        _loading = false;
      });
    } catch (e) {
      if (!mounted || my != _seq) return;
      setState(() {
        _error = friendlyError(e);
        _loading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final results = _results;
    return Scaffold(
      backgroundColor: AppColors.scorifyBg,
      body: PrismBackground(
        // Sin margen abajo: la barra de navegación flota sobre la lista.
        child: SafeArea(
          bottom: false,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const TopHeader(title: "Buscar jugador", subtitle: "Por nombre, apellido o correo"),
                    const SizedBox(height: 14),
                    TextField(
                      controller: _ctrl,
                      autofocus: true,
                      autocorrect: false,
                      textInputAction: TextInputAction.search,
                      onChanged: _onChanged,
                      onSubmitted: (v) {
                        if (v.trim().length >= 2) _search(v.trim());
                      },
                      style: AppTypography.bodyText,
                      decoration: InputDecoration(
                        hintText: "Ej: Rivera, Tomás Núñez…",
                        hintStyle: AppTypography.bodyMuted,
                        prefixIcon: Icon(Icons.search_rounded, color: AppColors.scorifyTextMuted, size: 20),
                        suffixIcon: _loading
                            ? Padding(
                                padding: const EdgeInsets.all(14),
                                child: SizedBox(
                                  width: 16,
                                  height: 16,
                                  child: CircularProgressIndicator(strokeWidth: 2, color: AppColors.scorifyMint),
                                ),
                              )
                            : _ctrl.text.isNotEmpty
                                ? IconButton(
                                    icon: Icon(Icons.close_rounded, color: AppColors.scorifyTextMuted, size: 20),
                                    onPressed: () {
                                      _ctrl.clear();
                                      _onChanged("");
                                    },
                                  )
                                : null,
                        filled: true,
                        fillColor: AppColors.scorifyInput,
                        isDense: true,
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(Panel.radius), borderSide: BorderSide.none),
                      ),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: _error != null
                    ? ListView(children: [
                        EmptyState(icon: Icons.error_outline_rounded, message: _error!),
                      ])
                    : results == null
                        ? ListView(children: const [
                            EmptyState(
                              icon: Icons.person_search_rounded,
                              message: "Escribe al menos 2 letras del nombre o apellido.\nTambién puedes poner su correo completo.",
                            ),
                          ])
                        : results.isEmpty
                            ? ListView(children: const [
                                EmptyState(icon: Icons.search_off_rounded, message: "No encontramos jugadores con ese nombre."),
                              ])
                            : ListView.builder(
                                keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
                                padding: EdgeInsets.fromLTRB(16, 0, 16, EFBottomNav.scrollBottom(context)),
                                itemCount: results.length,
                                itemBuilder: (context, i) => _row(context, results[i], first: i == 0),
                              ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// Fila de borde a borde (estilo lista): foto, nombre y club.
  Widget _row(BuildContext context, _Player p, {required bool first}) {
    final line = BorderSide(color: AppColors.scorifyHairline);
    final name = p.name.isEmpty ? "Jugador" : p.name;
    return EdgeToEdge(
      child: DecoratedBox(
        decoration: BoxDecoration(border: Border(top: first ? line : BorderSide.none, bottom: line)),
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: () => Navigator.pushNamed(context, AppRoutes.playerProfile, arguments: {"userId": p.id, "playerName": name}),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 12, 12),
              child: Row(
                children: [
                  UserAvatar(userId: p.id, url: p.avatarUrl, size: 40),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(fontFamily: AppTypography.body, fontSize: 15, fontWeight: FontWeight.w700, color: AppColors.scorifyText)),
                        const SizedBox(height: 2),
                        Text((p.club ?? "").trim().isEmpty ? "Sin club" : p.club!.trim(),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: AppTypography.bodyMuted.copyWith(fontSize: 12.5)),
                      ],
                    ),
                  ),
                  Icon(Icons.chevron_right_rounded, color: AppColors.scorifyTextMuted),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
