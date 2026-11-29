import "package:flutter/material.dart";
import "package:myttmi/core/constants/app_colors.dart";
import "package:myttmi/core/constants/app_typography.dart";
import "package:myttmi/core/helpers/friendly_error.dart";
import "package:myttmi/core/ui/app_button.dart";
import "package:myttmi/core/ui/panel_style.dart";
import "package:myttmi/features/profile/api/profile_api.dart";

/// "Buscar jugador" del menú, igual que la web: por el correo exacto.
/// Devuelve el id del jugador encontrado.
Future<String?> showPlayerSearch(BuildContext context) => showDialog<String>(
      context: context,
      builder: (_) => const _PlayerSearchDialog(),
    );

class _PlayerSearchDialog extends StatefulWidget {
  const _PlayerSearchDialog();

  @override
  State<_PlayerSearchDialog> createState() => _PlayerSearchDialogState();
}

class _PlayerSearchDialogState extends State<_PlayerSearchDialog> {
  final _ctrl = TextEditingController();
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  Future<void> _search() async {
    final q = _ctrl.text.trim();
    if (q.isEmpty || _busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final id = await ProfileApi().lookupByEmail(q);
      if (mounted) Navigator.pop(context, id);
    } catch (e) {
      if (mounted) {
        setState(() {
          _busy = false;
          _error = friendlyError(e);
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        backgroundColor: AppColors.scorifyCardFill,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Text("Buscar jugador",
            style: TextStyle(fontFamily: AppTypography.display, fontSize: 18, fontWeight: FontWeight.w700, color: AppColors.scorifyText)),
        content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          TextField(
            controller: _ctrl,
            autofocus: true,
            keyboardType: TextInputType.emailAddress,
            autocorrect: false,
            textInputAction: TextInputAction.search,
            onSubmitted: (_) => _search(),
            style: AppTypography.bodyText,
            decoration: InputDecoration(
              hintText: "Correo del jugador",
              hintStyle: AppTypography.bodyMuted,
              filled: true,
              fillColor: AppColors.scorifyInput,
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(Panel.radius), borderSide: BorderSide.none),
            ),
          ),
          if (_error != null) ...[
            const SizedBox(height: 10),
            Text(_error!, style: AppTypography.bodyMuted.copyWith(color: AppColors.scorifyNegative)),
          ],
          const SizedBox(height: 14),
          AppButton(label: "Buscar", loading: _busy, onPressed: _busy ? null : _search),
        ]),
      );
}
