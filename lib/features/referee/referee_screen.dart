import "package:myttmi/core/ui/panel_style.dart";
import "package:myttmi/core/helpers/friendly_error.dart";
import "package:myttmi/core/ui/app_button.dart";
import "package:myttmi/core/ui/user_avatar.dart";
import "package:myttmi/core/ui/section_card.dart";
import "dart:async";
import "dart:math";
import "package:flutter/material.dart";
import "package:myttmi/features/shell/app_shell.dart";
import "package:flutter/services.dart";
import "package:shared_preferences/shared_preferences.dart";
import "package:myttmi/core/constants/app_colors.dart";
import "package:myttmi/core/constants/app_typography.dart";
import "package:myttmi/core/constants/match_status_labels.dart";
import "package:myttmi/core/ui/app_toast.dart";
import "package:myttmi/core/ui/confirm_dialog.dart";
import "package:myttmi/core/ui/list_states.dart";
import "package:myttmi/core/ui/prism_background.dart";
import "package:myttmi/core/ui/top_header.dart";
import "package:myttmi/features/player/api/player_api.dart";
import "package:myttmi/features/player/models/tournament_match_model.dart";
import "package:myttmi/features/referee/referee_api.dart";
import "package:myttmi/features/referee/match_cards.dart";

/// Pantalla de árbitro: al terminar cada set se escribe su marcador en una
/// grilla igual a la del panel del organizador (una fila por jugador, una
/// columna por set). Cada set completo y válido (11 con 2 de diferencia) se
/// guarda solo "en vivo" para que jugadores y público lo vean; cuando alguien
/// gana el partido se confirma y queda como resultado oficial (avanza la
/// llave, tablas, avisos), igual que si lo cargara el organizador.
class RefereeScreen extends StatefulWidget {
  final String matchType;
  final String matchId;
  const RefereeScreen({super.key, required this.matchType, required this.matchId});

  @override
  State<RefereeScreen> createState() => _RefereeScreenState();
}

class _RefereeScreenState extends State<RefereeScreen> {
  final _playerApi = PlayerApi();
  final _api = RefereeApi();

  MatchDetail? _m;
  String? _error;
  bool _loading = true;
  bool _saving = false;
  bool _done = false;
  // Lo cerró este árbitro recién: se le agradece en pantalla.
  bool _thanked = false;
  // El organizador eligió a otra persona como árbitro.
  bool _removed = false;
  // El organizador cargó el resultado desde el panel (no este árbitro).
  bool _closedByOther = false;
  Timer? _poll;

  // ── Punto a punto ──
  // Se toca el jugador que gana cada punto; el set se cierra solo (11 y 2 de
  // diferencia) y pasa a la grilla, que lo guarda en vivo como siempre. Los
  // sets anotados antes de empezar a tocar puntos quedan fijos (_base).
  // Solo punto a punto (la grilla queda como resumen de los sets).
  final bool _pointMode = true;
  final List<int> _log = [];
  int _base = 0;

  // ── Saque ──
  // Quién sacó primero en el set 1 (se elige antes del primer punto). En cada
  // set empieza sacando quien recibió primero en el anterior; el saque cambia
  // cada 2 puntos (cada 5 en sets a 21) y, desde 10-10 (20-20), en cada punto.
  // Sorteo (reglamento): quien gana elige sacar, recibir o lado; el otro
  // elige lo que queda. Define quién saca primero y quién queda a la
  // izquierda del árbitro en el set 1 (los lados se cambian solos en cada set
  // y a los 5 puntos del set decisivo). Se recuerda en el celular por partido.
  TossResult? _toss;
  int get _firstServer => _toss?.firstServer ?? 1;
  int get _leftAtStart => _toss?.leftAtStart ?? 1;

  // ── Tarjetas ──
  // Se guardan en el partido junto al marcador en vivo.
  List<MatchCard> _cards = [];
  bool _cardsLoaded = false;
  // Para "Deshacer": cuántos puntos sumó cada acción y si fue una tarjeta.
  final List<(int, bool)> _actions = [];

  // ── Tiempo muerto ──
  // Cada jugador puede pedir uno por partido, de hasta 1 minuto.
  static const _timeoutLength = Duration(minutes: 1);
  final Set<int> _timeoutUsed = {};
  int? _timeoutBy;
  DateTime? _timeoutEnds;
  Timer? _timeoutTick;
  // Marcador del set en juego hacia el público (punto a punto), un instante
  // después del último toque para no mandar uno por cada dedo rápido.
  Timer? _pointSend;
  String _savedLive = ""; // sets ya guardados en vivo (para no repetir el envío)

  List<TextEditingController> _a = [];
  List<TextEditingController> _b = [];

  @override
  void initState() {
    super.initState();
    _load();
    // Cada 6 s se mira el partido: si llegó a una mesa, si cambió el árbitro o
    // si el organizador ya cargó el resultado, la pantalla lo muestra al tiro.
    _poll = Timer.periodic(const Duration(seconds: 6), (_) => _check());
    SharedPreferences.getInstance().then((p) {
      // Sorteo y tiempos usados de este partido (si se reabre a mitad).
      final local = p.getString(_localKey);
      if (local != null && mounted) {
        final parts = local.split("|");
        final t = parts[0].split(",");
        setState(() {
          if (t.length == 2) _toss = TossResult(int.tryParse(t[0]) ?? 1, int.tryParse(t[1]) ?? 1);
          if (parts.length > 1) _timeoutUsed.addAll(parts[1].split(",").map(int.tryParse).whereType<int>());
        });
      }
    });
  }

  String get _localKey => "referee_match_${widget.matchId}";
  void _saveLocal() {
    final t = _toss == null ? "" : "${_toss!.firstServer},${_toss!.leftAtStart}";
    final v = "$t|${_timeoutUsed.join(",")}";
    SharedPreferences.getInstance().then((p) => p.setString(_localKey, v));
  }

  /// Quién queda a la izquierda del árbitro: cambia en cada set y, en el set
  /// decisivo, cuando alguien llega a 5.
  int _leftOf(int setIndex, int pa, int pb) {
    var l = setIndex.isEven ? _leftAtStart : 3 - _leftAtStart;
    if (setIndex == (_m?.bestOfSets ?? 3) - 1 && max(pa, pb) >= 5) l = 3 - l;
    return l;
  }

  /// Tarjeta: el árbitro elige cuál. Amarilla = advertencia (no da puntos);
  /// roja = descalificación: el rival gana el partido por W.O.
  Future<void> _giveCard(int player) async {
    final m = _m;
    if (m == null || _done || _saving || _decided(_validPrefix)) return;
    final name = player == 1 ? m.player1Name : m.player2Name;
    final rival = player == 1 ? m.player2Name : m.player1Name;
    final kind = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      backgroundColor: AppColors.scorifyCardFill,
      builder: (ctx) => _CardSheet(name: name),
    );
    if (kind == null || !mounted) return;
    final card = MatchCard(player: player, kind: kind, set: _validPrefix.length + 1);
    if (kind == "yellow") {
      if (_log.isEmpty) _base = _validPrefix.length;
      HapticFeedback.heavyImpact();
      setState(() => _cards = [..._cards, card]);
      _actions.add((0, true));
      _applyLog();
      showToast(context, "Amarilla a $name");
      return;
    }
    final ok = await confirmAction(
      context,
      title: "🟥 Tarjeta roja",
      message: "Tarjeta roja a $name: queda descalificado y $rival gana el partido.\n\nSe guarda como resultado oficial.",
      danger: true,
    );
    if (!ok || !mounted) return;
    HapticFeedback.heavyImpact();
    final next = [..._cards, card];
    setState(() => _cards = next);
    try {
      await _api.saveLive(widget.matchType, widget.matchId, _validPrefix, cards: next);
    } catch (_) {}
    if (!mounted) return;
    await _submitWalkover(player != 1, "disqualified");
  }

  /// Sets cerrados y puntos del set en juego, a partir de los puntos tocados.
  (List<(int, int)>, int, int) get _fromLog {
    final closed = <(int, int)>[];
    var pa = 0, pb = 0;
    for (final p in _log) {
      p == 1 ? pa++ : pb++;
      if (_legal(pa, pb)) {
        closed.add((pa, pb));
        pa = 0;
        pb = 0;
      }
    }
    return (closed, pa, pb);
  }

  /// Quién saca ahora en el set [setIndex] con [pa]-[pb] puntos.
  int _server(int setIndex, int pa, int pb) {
    final first = setIndex.isEven ? _firstServer : 3 - _firstServer;
    final n = pa + pb;
    final every = _pts == 21 ? 5 : 2;
    final deuce = 2 * (_pts - 1);
    final turns = n < deuce ? n ~/ every : deuce ~/ every + (n - deuce);
    return turns.isEven ? first : 3 - first;
  }

  /// Antes del primer punto del set se puede cambiar quién saca.
  void _swapServer() {
    setState(() => _toss = TossResult(3 - _firstServer, _leftAtStart));
    _saveLocal();
  }

  /// Antes del primer punto del set se pueden invertir los lados.
  void _swapSides() {
    setState(() => _toss = TossResult(_firstServer, 3 - _leftAtStart));
    _saveLocal();
  }

  void _startTimeout(int player) {
    if (_timeoutUsed.contains(player) || _timeoutBy != null) return;
    HapticFeedback.mediumImpact();
    setState(() {
      _timeoutUsed.add(player);
      _saveLocal();
      _timeoutBy = player;
      _timeoutEnds = DateTime.now().add(_timeoutLength);
    });
    _timeoutTick?.cancel();
    _sendPoints();
    _timeoutTick = Timer.periodic(const Duration(seconds: 1), (t) {
      if (!mounted) return t.cancel();
      if (_timeoutLeft == Duration.zero) {
        t.cancel();
        HapticFeedback.heavyImpact();
      }
      setState(() {});
    });
  }

  void _endTimeout() {
    _timeoutTick?.cancel();
    setState(() {
      _timeoutBy = null;
      _timeoutEnds = null;
    });
    _sendPoints();
  }

  Duration get _timeoutLeft {
    final end = _timeoutEnds;
    if (end == null) return Duration.zero;
    final left = end.difference(DateTime.now());
    return left.isNegative ? Duration.zero : left;
  }

  void _point(int player) {
    if (_done || _saving || _decided(_validPrefix)) return;
    if (_log.isEmpty) _base = _validPrefix.length;
    _log.add(player);
    _actions.add((1, false));
    HapticFeedback.selectionClick();
    final (_, pa, pb) = _fromLog;
    if (_validPrefix.length == (_m?.bestOfSets ?? 3) - 1 && ((player == 1 && pa == 5 && pb < 5) || (player == 2 && pb == 5 && pa < 5))) {
      HapticFeedback.heavyImpact();
    }
    _applyLog();
  }

  void _undo() {
    final last = _actions.isEmpty ? null : _actions.removeLast();
    if (last != null && last.$2) {
      setState(() => _cards = _cards.sublist(0, _cards.length - 1));
      for (var i = 0; i < last.$1 && _log.isNotEmpty; i++) {
        _log.removeLast();
      }
      _applyLog();
      return;
    }
    if (_log.isEmpty) return;
    _log.removeLast();
    _applyLog();
  }

  bool get _canUndo => _log.isNotEmpty || (_actions.isNotEmpty && _actions.last.$2);

  /// Los sets que se cerraron con los puntos pasan a la grilla (y de ahí, en vivo).
  void _applyLog() {
    final (closed, _, _) = _fromLog;
    for (var i = _base; i < _a.length; i++) {
      final k = i - _base;
      _a[i].text = k < closed.length ? "${closed[k].$1}" : "";
      _b[i].text = k < closed.length ? "${closed[k].$2}" : "";
    }
    _onChanged();
    _sendPoints();
  }

  /// Punto a punto: manda los sets cerrados más el set en juego (sin terminar),
  /// así quien sigue el partido ve el marcador punto por punto.
  void _sendPoints() {
    if (!_pointMode || _done || _removed) return;
    _pointSend?.cancel();
    _pointSend = Timer(const Duration(milliseconds: 250), () {
      if (!mounted || _done) return;
      final valid = _validPrefix;
      final (_, pa, pb) = _fromLog;
      final sets = [...valid, if (!_decided(valid) && pa + pb > 0) (pa, pb)];
      final to = _timeoutBy != null && _timeoutEnds != null ? LiveTimeout(_timeoutBy!, _timeoutEnds!) : null;
      _api.saveLive(widget.matchType, widget.matchId, sets, cards: _cards, timeout: to, clearTimeout: to == null).catchError((e) {
        if (mounted) showToast(context, "No se pudo mandar el marcador en vivo: ${friendlyError(e)}", error: true);
      });
    });
  }

  /// Al volver a abrir la pantalla con un set a medio jugar (mandado punto a
  /// punto), esos puntos siguen en el contador en vez de quedar en la grilla.
  void _seedOpenSet() {
    final valid = _validPrefix;
    final i = valid.length;
    if (i >= _a.length || _decided(valid)) return;
    final open = _set(i);
    if (open == null || _legal(open.$1, open.$2)) return;
    _base = i;
    _log
      ..clear()
      ..addAll([for (var k = 0; k < open.$1; k++) 1, for (var k = 0; k < open.$2; k++) 2]);
    _a[i].text = "";
    _b[i].text = "";
  }

  Future<void> _check() async {
    if (_m == null || _done || _saving || _removed) return;
    try {
      final d = await _playerApi.getMatchDetail(widget.matchType, widget.matchId);
      if (!mounted || _done || _saving) return;
      final me = CurrentUser.me.value?.idUser;
      if (me != null && d.refereeId != me) {
        setState(() => _removed = true);
        return;
      }
      if (d.status == "played" || d.status == "walkover") {
        await _load();
        if (mounted) setState(() => _closedByOther = true);
        return;
      }
      if (d.tableNumber != _m!.tableNumber) setState(() => _m = d);
    } catch (_) {
      // Sin conexión un momento: se vuelve a intentar en el próximo ciclo.
    }
  }

  @override
  void dispose() {
    _poll?.cancel();
    _timeoutTick?.cancel();
    for (final c in [..._a, ..._b]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final m = await _playerApi.getMatchDetail(widget.matchType, widget.matchId);
      if (!mounted) return;
      final n = m.bestOfSets;
      final prev = m.setScores ?? const [];
      setState(() {
        _m = m;
        if (!_cardsLoaded) {
          _cardsLoaded = true;
          _cards = [...m.cards];
        }
        _a = List.generate(n, (i) => TextEditingController(text: i < prev.length ? "${prev[i].p1}" : ""));
        _b = List.generate(n, (i) => TextEditingController(text: i < prev.length ? "${prev[i].p2}" : ""));
        _savedLive = prev.map((x) => "${x.p1}-${x.p2}").join(",");
        _done = m.status == "played" || m.status == "walkover";
        _loading = false;
        _seedOpenSet();
      });
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = e.toString();
          _loading = false;
        });
      }
    }
  }

  // ── Cálculo a partir de la grilla ────────────────────────────────────

  int get _toWin => ((_m?.bestOfSets ?? 3) / 2).ceil();

  /// Puntos para ganar un set: 11, o 21 en el formato "1 set a 21".
  int get _pts => _m?.pointsPerSet == 21 ? 21 : 11;

  /// Set legal: se gana con 11 (o 21); desde 10-10 (20-20) hay que ganar por
  /// 2 (12-10, 13-11…). Misma regla que el servidor (isLegalSetScore).
  bool _legal(int a, int b) {
    if (a == b) return false;
    final w = a > b ? a : b, l = a > b ? b : a;
    if (w < _pts) return false;
    if (w == _pts) return l <= _pts - 2;
    return l == w - 2;
  }

  /// Faltan jugadores (el cruce de la llave todavía no se definió): no se
  /// puede anotar ni confirmar.
  bool get _missingPlayers => _m?.player1Id == null || _m?.player2Id == null;

  (int, int)? _set(int i) {
    final x = int.tryParse(_a[i].text.trim()), y = int.tryParse(_b[i].text.trim());
    if (x == null || y == null) return null;
    return (x, y);
  }

  bool _filled(int i) => _a[i].text.trim().isNotEmpty || _b[i].text.trim().isNotEmpty;

  /// Sets válidos y seguidos desde el primero (lo que se puede guardar).
  List<(int, int)> get _validPrefix {
    final out = <(int, int)>[];
    var w1 = 0, w2 = 0;
    for (var i = 0; i < _a.length; i++) {
      final s = _set(i);
      if (s == null || !_legal(s.$1, s.$2)) break;
      out.add(s);
      s.$1 > s.$2 ? w1++ : w2++;
      if (w1 >= _toWin || w2 >= _toWin) break; // partido decidido
    }
    return out;
  }

  int _wins(List<(int, int)> sets, int player) =>
      sets.where((s) => player == 1 ? s.$1 > s.$2 : s.$2 > s.$1).length;

  /// Mensaje de error de la grilla, o null si está bien.
  String? get _problem {
    final valid = _validPrefix;
    for (var i = 0; i < _a.length; i++) {
      if (!_filled(i)) continue;
      final s = _set(i);
      if (i > valid.length) return "Set ${i + 1}: completa antes los sets anteriores.";
      if (i == valid.length) {
        if (s == null) return null; // a medio escribir
        if (!_legal(s.$1, s.$2)) return "Set ${i + 1}: ${s.$1}-${s.$2} no es válido (se gana con $_pts y 2 de diferencia).";
      }
      if (i >= valid.length && _decided(valid)) return "El partido ya está decidido: borra el set ${i + 1}.";
    }
    return null;
  }

  bool _decided(List<(int, int)> s) => _wins(s, 1) >= _toWin || _wins(s, 2) >= _toWin;

  void _onChanged() {
    setState(() {});
    final valid = _validPrefix;
    // Set terminado nuevo o corregido → se guarda en vivo.
    final key = valid.map((x) => "${x.$1}-${x.$2}").join(",");
    if (!_done && valid.isNotEmpty && key != _savedLive && _problem == null) {
      _savedLive = key;
      HapticFeedback.mediumImpact();
      _api.saveLive(widget.matchType, widget.matchId, valid).catchError((e) {
        if (mounted) showToast(context, "No se pudo guardar el set en vivo: ${friendlyError(e)}", error: true);
      });
    }
  }

  Future<void> _confirm() async {
    final m = _m!;
    final sets = _validPrefix;
    final w1 = _wins(sets, 1) > _wins(sets, 2);
    final ok = await confirmAction(
      context,
      title: "Confirmar resultado",
      message: "¿Confirmar el resultado? Se guarda como resultado oficial.",
      confirmLabel: "Confirmar",
    );
    if (ok != true || !mounted) return;
    setState(() => _saving = true);
    try {
      await _api.submitResult(
        matchType: widget.matchType,
        matchId: widget.matchId,
        winnerId: (w1 ? m.player1Id : m.player2Id)!,
        sets: sets,
        bestOfSets: m.bestOfSets,
      );
      if (!mounted) return;
      setState(() {
        _done = true;
        _thanked = true;
      });
    } catch (e) {
      if (mounted) showToast(context, e.toString().replaceFirst("Exception: ", ""), error: true);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  /// Partido no jugado (no se presentó, lesión, abandono, descalificación):
  /// el árbitro elige quién se lo lleva y el motivo; queda como W.O. oficial,
  /// igual que si lo cerrara el organizador.
  Future<void> _walkover() async {
    final m = _m!;
    final choice = await showModalBottomSheet<(bool, String)>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => _WalkoverSheet(player1: m.player1Name, player2: m.player2Name),
    );
    if (choice == null || !mounted) return;
    final (p1Wins, reason) = choice;
    final ok = await confirmAction(
      context,
      title: "Confirmar W.O.",
      message: "Gana ${p1Wins ? m.player1Name : m.player2Name} por ${resultReasonLabel[reason]?.toLowerCase() ?? "W.O."} de ${p1Wins ? m.player2Name : m.player1Name}.\n\nSe guarda como resultado oficial.",
      confirmLabel: "Confirmar",
    );
    if (ok != true || !mounted) return;
    await _submitWalkover(p1Wins, reason);
  }

  Future<void> _submitWalkover(bool p1Wins, String reason) async {
    final m = _m!;
    setState(() => _saving = true);
    try {
      await _api.submitResult(
        matchType: widget.matchType,
        matchId: widget.matchId,
        winnerId: (p1Wins ? m.player1Id : m.player2Id)!,
        sets: const [],
        resultReason: reason,
        bestOfSets: m.bestOfSets,
        winnerIsPlayer1: p1Wins,
      );
      if (!mounted) return;
      await _load();
      if (mounted) setState(() => _thanked = true);
    } catch (e) {
      if (mounted) showToast(context, e.toString(), error: true);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  // ── UI ───────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.scorifyBg,
      body: PrismBackground(
        child: SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const TopHeader(title: "Arbitrar"),
                const SizedBox(height: 12),
                Expanded(child: _body()),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _body() {
    if (_loading) return const LoadingState();
    if (_error != null || _m == null) {
      return ErrorStateView(message: "No se pudo abrir el partido.\n${_error ?? ""}", onRetry: _load);
    }
    final m = _m!;
    if (_removed) {
      return const EmptyState(
        icon: Icons.person_off_rounded,
        message: "Ya no arbitras este partido: el organizador eligió a otra persona. Gracias igual.",
      );
    }
    if (_missingPlayers && !_done) {
      return const EmptyState(
        icon: Icons.hourglass_top_rounded,
        message: "Faltan jugadores: este partido todavía no tiene a los dos definidos. Vuelve cuando el organizador arme el cruce.",
      );
    }
    final valid = _validPrefix;
    final wo = m.status == "walkover";
    // W.O.: no hay sets; el marcador muestra los sets que asigna el servidor.
    final s1 = wo ? m.setsPlayer1 : _wins(valid, 1), s2 = wo ? m.setsPlayer2 : _wins(valid, 2);
    final decided = _decided(valid);
    final problem = _problem;
    final current = decided ? -1 : valid.length; // set que se está jugando

    // Mensaje de ayuda con ícono (guía / error / guardado).
    final (IconData hintIcon, Color hintColor, String hintText) = problem != null
        ? (Icons.warning_amber_rounded, AppColors.scorifyNegative, problem)
        : valid.isEmpty
            ? (Icons.info_rounded, AppColors.scorifyMint,
                _pointMode
                    ? "Toca el jugador que gana cada punto. El set se cierra solo y se guarda en vivo."
                    : "Al terminar cada set, escribe su marcador. Se guarda solo y los jugadores lo ven en vivo.")
            : decided
                ? (Icons.check_circle_rounded, AppColors.scorifyButterfly, "Partido decidido. Revisa los sets y confirma el resultado.")
                : (Icons.check_circle_rounded, AppColors.scorifyButterfly,
                    "${valid.length} ${valid.length == 1 ? "set guardado" : "sets guardados"} en vivo");

    return ListView(
      children: [
        // Todavía sin mesa: se avisa cuando la tenga (puede ir anotando si ya empezó).
        if (!_done && m.tableNumber == null)
          Container(
            margin: const EdgeInsets.only(bottom: 12),
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: AppColors.scorifyPending.withValues(alpha: 0.14),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: AppColors.scorifyPending.withValues(alpha: 0.4)),
            ),
            child: Row(
              children: [
                Icon(Icons.hourglass_top_rounded, color: AppColors.scorifyPending),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    "Esperando mesa. Cuando el organizador ponga este partido en una mesa te avisamos y aparece aquí.",
                    style: TextStyle(fontFamily: AppTypography.body, fontSize: 13, height: 1.35, color: AppColors.scorifyText),
                  ),
                ),
              ],
            ),
          ),
        // ── Marcador ──
        SectionCard(
          title: "Marcador",
          icon: Icons.scoreboard_rounded,
          gradient: AppColors.featuredGradient,
          trailing: Padding(padding: const EdgeInsets.only(right: 10), child: _LiveBadge(decided: decided, started: valid.isNotEmpty)),
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 18),
          child: Column(
            children: [
              Wrap(
                alignment: WrapAlignment.center,
                spacing: 6,
                runSpacing: 6,
                children: [
                  if (m.tableNumber != null) _chip("Mesa ${m.tableNumber}", AppColors.scorifyMint),
                  _chip(m.categoryType, AppColors.scorifyTextMuted),
                  _chip("Mejor de ${m.bestOfSets}", AppColors.scorifyTextMuted),
                ],
              ),
              const SizedBox(height: 16),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(child: _player(m.player1Id, m.player1Name, s1 > s2)),
                  Column(
                    children: [
                      Text("$s1 – $s2",
                          style: TextStyle(
                            fontFamily: AppTypography.body,
                            fontSize: 40,
                            height: 1.1,
                            fontWeight: FontWeight.w700,
                            color: decided ? AppColors.scorifyButterfly : AppColors.scorifyText,
                          )),
                      Text("Sets",
                          style: TextStyle(fontFamily: AppTypography.body, fontSize: 11, fontWeight: FontWeight.w600, letterSpacing: 0.3, color: AppColors.scorifyTextMuted)),
                    ],
                  ),
                  Expanded(child: _player(m.player2Id, m.player2Name, s2 > s1)),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        if (!_done && m.status != "walkover") ...[
          if (_pointMode && !decided && _toss == null && _log.isEmpty && _validPrefix.isEmpty) ...[
            TossCard(
              p1: m.player1Name,
              p2: m.player2Name,
              onDone: (t) {
                setState(() => _toss = t);
                _saveLocal();
              },
            ),
            const SizedBox(height: 12),
          ] else if (_pointMode && !decided) ...[
            _pointPanel(m, current),
            const SizedBox(height: 12),
          ],
        ],
        // ── Marcador por set ──
        SectionCard(
          title: "Marcador por set",
          icon: Icons.grid_view_rounded,
          padding: const EdgeInsets.fromLTRB(12, 10, 12, 14),
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const SizedBox(width: 92),
                    for (var i = 0; i < _a.length; i++)
                      SizedBox(
                        width: 58,
                        child: Text("S${i + 1}",
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontFamily: AppTypography.body,
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              letterSpacing: 0.3,
                              color: i == current ? AppColors.scorifyMint : AppColors.scorifyTextMuted,
                            )),
                      ),
                  ],
                ),
                const SizedBox(height: 8),
                _row(1, m.player1Name, current),
                const SizedBox(height: 8),
                _row(2, m.player2Name, current),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        if (!_done)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: panelBox(color: hintColor),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(hintIcon, size: 18, color: hintColor),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(hintText,
                      style: TextStyle(fontFamily: AppTypography.body, fontSize: 13, height: 1.35, color: problem != null ? hintColor : AppColors.scorifyText)),
                ),
              ],
            ),
          ),
        const SizedBox(height: 16),
        if (_done)
          SectionCard(
            title: _thanked ? "¡Gracias por arbitrar!" : _closedByOther ? "El organizador cargó el resultado" : "Partido terminado",
            icon: _thanked ? Icons.favorite_rounded : Icons.check_circle_rounded,
            titleColor: AppColors.scorifyButterfly,
            gradient: _thanked ? AppColors.featuredGradient : AppColors.cardGradient,
            child: Text(
              _thanked
                  ? "${_resultLine(m, s1, s2, wo)} El resultado quedó guardado como oficial. Tu ayuda hace que el campeonato avance a tiempo."
                  : _closedByOther
                      ? "${_resultLine(m, s1, s2, wo)} Lo cargó el organizador desde el panel: ya no tienes que anotar nada."
                      : "${_resultLine(m, s1, s2, wo)} El resultado ya está cargado.",
              style: TextStyle(fontFamily: AppTypography.body, fontSize: 14, height: 1.4, color: AppColors.scorifyText),
            ),
          )
        else ...[
          AppButton(
            label: "Confirmar resultado",
            icon: Icons.check_rounded,
            onPressed: decided && problem == null && !_saving ? _confirm : null,
            loading: _saving,
            height: 48,
          ),
          const SizedBox(height: 10),
          AppButton.outline(
            label: "Partido no jugado (W.O.)",
            icon: Icons.person_off_rounded,
            onPressed: _saving ? null : _walkover,
          ),
        ],
      ],
    );
  }

  /// "Ganó Juan Pérez 3-1." o, si fue W.O., "Ganó Juan Pérez por W.O. (lesión)."
  String _resultLine(MatchDetail m, int s1, int s2, bool wo) {
    final p1 = wo ? m.winnerId == m.player1Id : s1 >= s2;
    final name = p1 ? m.player1Name : m.player2Name;
    if (wo) {
      final why = resultReasonLabel[m.resultReason];
      return "Ganó $name por W.O.${why != null ? " (${why.toLowerCase()})" : ""}.";
    }
    return "Ganó $name ${p1 ? s1 : s2}-${p1 ? s2 : s1}.";
  }

  Widget _chip(String text, Color c) => PanelChip(label: text, color: c, fontSize: 11);

  /// Jugador en el marcador: foto y nombre; el que va ganando en verde.
  Widget _player(String? id, String name, bool leading) => Column(
        children: [
          Container(
            padding: const EdgeInsets.all(2),
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: leading ? appButtonGradient : null,
              color: leading ? null : AppColors.scorifySurface2,
            ),
            child: UserAvatar(userId: id, size: 52),
          ),
          const SizedBox(height: 8),
          Text(
            name,
            maxLines: 2,
            textAlign: TextAlign.center,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontFamily: AppTypography.body,
              fontSize: 14,
              height: 1.25,
              fontWeight: FontWeight.w600,
              color: leading ? AppColors.scorifyButterfly : AppColors.scorifyText,
            ),
          ),
        ],
      );

  /// Set en juego: un botón grande por jugador (toca quien gana el punto) y deshacer.
  Widget _pointPanel(MatchDetail m, int current) {
    final (_, pa, pb) = _fromLog;
    final server = _server(current, pa, pb);
    final fresh = pa == 0 && pb == 0;
    // Cambio de lado (reglamento): al terminar cada set, y en el set decisivo
    // (el último posible) cuando el primero llega a 5 puntos.
    final decisive = current == (_m?.bestOfSets ?? 3) - 1;
    final last = _log.isEmpty ? null : _log.last;
    final reachedFive = decisive && last != null && (last == 1 ? pa == 5 && pb < 5 : pb == 5 && pa < 5);
    final left = _leftOf(current, pa, pb);
    String? ends;
    if (fresh && current > 0) {
      ends = "Fin del set $current · Cambio de lado";
    } else if (reachedFive) {
      final who = (last == 1 ? m.player1Name : m.player2Name).trim().split(RegExp(r"\s+")).first;
      ends = "¡Cambio de lado! · $who llegó a 5 en el set decisivo";
    }
    Widget side(int player, String name, int pts) {
      final serving = server == player;
      final short = name.trim().split(RegExp(r"\s+")).take(2).join(" ");
      return Expanded(
        child: Material(
          color: AppColors.scorifyCardFill,
          borderRadius: BorderRadius.circular(18),
          child: InkWell(
            borderRadius: BorderRadius.circular(18),
            onTap: _saving ? null : () => _point(player),
            child: Container(
              height: 188,
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 14),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(18),
                border: Border.all(
                  color: serving ? AppColors.scorifyButterfly : AppColors.scorifyMint.withValues(alpha: 0.45),
                  width: serving ? 2.4 : 1.4,
                ),
              ),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  // Quién saca: pastilla arriba del nombre (y la última tarjeta al lado).
                  Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                    decoration: BoxDecoration(
                      color: serving ? AppColors.scorifyButterfly : Colors.transparent,
                      borderRadius: BorderRadius.circular(99),
                    ),
                    child: Text(serving ? "SACA" : " ",
                        style: TextStyle(
                          fontFamily: AppTypography.body,
                          fontSize: 11,
                          letterSpacing: 0.8,
                          fontWeight: FontWeight.w800,
                          color: serving ? AppColors.scorifyBg : Colors.transparent,
                        )),
                  ),
                  if (_cards.any((c) => c.player == player)) ...[
                    const SizedBox(width: 6),
                    for (final c in _cards.where((c) => c.player == player)) ...[
                      _cardChip(c.kind == "yellow" ? const Color(0xFFF2C230) : AppColors.scorifyNegative),
                      const SizedBox(width: 3),
                    ],
                  ],
                  ]),
                  Text(short,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      textAlign: TextAlign.center,
                      style: TextStyle(fontFamily: AppTypography.body, fontSize: 14, fontWeight: FontWeight.w700, color: AppColors.scorifyText)),
                  Text("$pts",
                      style: TextStyle(
                        fontFamily: AppTypography.display,
                        fontSize: 64,
                        height: 1,
                        fontWeight: FontWeight.w700,
                        color: AppColors.scorifyText,
                      )),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(Icons.add_rounded, size: 16, color: AppColors.scorifyMint),
                      Text(" Punto",
                          style: TextStyle(fontFamily: AppTypography.body, fontSize: 12, fontWeight: FontWeight.w700, color: AppColors.scorifyMint)),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    }

    return SectionCard(
      title: "Set ${current + 1} en juego",
      icon: Icons.sports_tennis_rounded,
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
      child: Column(
        children: [
          if (ends != null) ...[
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              decoration: BoxDecoration(
                color: AppColors.scorifyMint.withValues(alpha: 0.14),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: AppColors.scorifyMint.withValues(alpha: 0.5)),
              ),
              child: Row(
                children: [
                  Icon(Icons.swap_horiz_rounded, color: AppColors.scorifyMint, size: 22),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(ends,
                        style: TextStyle(fontFamily: AppTypography.body, fontSize: 13.5, fontWeight: FontWeight.w800, color: AppColors.scorifyText)),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 10),
          ],
          // Ordenados como los ve el árbitro desde su silla (cambian solos de lado).
          Row(children: [
            side(left, left == 1 ? m.player1Name : m.player2Name, left == 1 ? pa : pb),
            const SizedBox(width: 10),
            side(3 - left, left == 1 ? m.player2Name : m.player1Name, left == 1 ? pb : pa),
          ]),
          const SizedBox(height: 4),
          Text("Ordenados como los ves desde tu silla",
              style: TextStyle(fontFamily: AppTypography.body, fontSize: 11, color: AppColors.scorifyTextMuted)),
          if (fresh) ...[
            const SizedBox(height: 4),
            Wrap(alignment: WrapAlignment.center, children: [
              TextButton.icon(
                onPressed: _swapServer,
                icon: Icon(Icons.swap_horiz_rounded, size: 18, color: AppColors.scorifyMint),
                label: Text("Cambiar quién saca",
                    style: TextStyle(fontFamily: AppTypography.body, fontSize: 13, fontWeight: FontWeight.w700, color: AppColors.scorifyMint)),
              ),
              TextButton.icon(
                onPressed: _swapSides,
                icon: Icon(Icons.compare_arrows_rounded, size: 18, color: AppColors.scorifyMint),
                label: Text("Invertir lados",
                    style: TextStyle(fontFamily: AppTypography.body, fontSize: 13, fontWeight: FontWeight.w700, color: AppColors.scorifyMint)),
              ),
            ]),
          ],
          const SizedBox(height: 10),
          if (_timeoutBy != null) _timeoutBanner(m, left) else _timeoutButtons(m, left),
          const SizedBox(height: 10),
          _cardButtons(m, left),
          const SizedBox(height: 10),
          AppButton.outline(
            label: "Deshacer",
            icon: Icons.undo_rounded,
            onPressed: !_canUndo || _saving ? null : _undo,
            height: 42,
          ),
        ],
      ),
    );
  }

  /// "Tiempo" de cada jugador (uno por partido).
  Widget _timeoutButtons(MatchDetail m, int left) {
    Widget btn(int player, String name) {
      final used = _timeoutUsed.contains(player);
      final short = name.trim().split(RegExp(r"\s+")).first;
      return Expanded(
        child: OutlinedButton.icon(
          onPressed: used ? null : () => _startTimeout(player),
          icon: Icon(used ? Icons.check_rounded : Icons.timer_outlined, size: 16),
          label: Text(used ? "Usó su tiempo" : "Tiempo · $short", maxLines: 1, overflow: TextOverflow.ellipsis),
          style: OutlinedButton.styleFrom(
            foregroundColor: AppColors.scorifyPending,
            side: BorderSide(color: AppColors.scorifyPending.withValues(alpha: used ? 0.2 : 0.6)),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(99)),
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
            textStyle: TextStyle(fontFamily: AppTypography.body, fontSize: 12, fontWeight: FontWeight.w700),
          ),
        ),
      );
    }

    final n1 = left == 1 ? m.player1Name : m.player2Name;
    final n2 = left == 1 ? m.player2Name : m.player1Name;
    return Row(children: [btn(left, n1), const SizedBox(width: 8), btn(3 - left, n2)]);
  }

  /// Una tarjetita dibujada (amarilla o roja), como las de verdad.
  static Widget _cardChip(Color color) => Container(
        width: 10,
        height: 14,
        decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(2)),
      );

  /// "Tarjeta" de cada jugador: al tocarla se elige amarilla o roja.
  Widget _cardButtons(MatchDetail m, int left) {
    Widget btn(int player, String name) {
      final short = name.trim().split(RegExp(r"\s+")).first;
      return Expanded(
        child: OutlinedButton(
          onPressed: _saving ? null : () => _giveCard(player),
          style: OutlinedButton.styleFrom(
            foregroundColor: AppColors.scorifyText,
            side: BorderSide(color: AppColors.scorifyCardBorder),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(99)),
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
            textStyle: TextStyle(fontFamily: AppTypography.body, fontSize: 12.5, fontWeight: FontWeight.w700),
          ),
          child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            _cardChip(const Color(0xFFF2C230)),
            const SizedBox(width: 2),
            _cardChip(AppColors.scorifyNegative),
            const SizedBox(width: 7),
            Flexible(child: Text("Tarjeta · $short", maxLines: 1, overflow: TextOverflow.ellipsis)),
          ]),
        ),
      );
    }

    final n1 = left == 1 ? m.player1Name : m.player2Name;
    final n2 = left == 1 ? m.player2Name : m.player1Name;
    return Row(children: [btn(left, n1), const SizedBox(width: 8), btn(3 - left, n2)]);
  }

  /// Tiempo en curso: quién lo pidió y cuánto queda.
  Widget _timeoutBanner(MatchDetail m, int left) {
    final left = _timeoutLeft;
    final over = left == Duration.zero;
    final who = _timeoutBy == 1 ? m.player1Name : m.player2Name;
    final clock = "${left.inMinutes}:${(left.inSeconds % 60).toString().padLeft(2, "0")}";
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 12, 10, 12),
      decoration: BoxDecoration(
        color: AppColors.scorifyPending.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.scorifyPending.withValues(alpha: 0.5)),
      ),
      child: Row(
        children: [
          Icon(Icons.timer_rounded, color: AppColors.scorifyPending, size: 28),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(over ? "Se acabó el tiempo" : "Tiempo de $who",
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontFamily: AppTypography.body, fontSize: 13, fontWeight: FontWeight.w700, color: AppColors.scorifyText)),
                Text(over ? "A jugar" : clock,
                    style: TextStyle(fontFamily: AppTypography.display, fontSize: 28, height: 1.1, fontWeight: FontWeight.w700, color: AppColors.scorifyPending)),
              ],
            ),
          ),
          TextButton(
            onPressed: _endTimeout,
            child: Text("Reanudar",
                style: TextStyle(fontFamily: AppTypography.body, fontSize: 13, fontWeight: FontWeight.w800, color: AppColors.scorifyMint)),
          ),
        ],
      ),
    );
  }

  Widget _row(int player, String name, int current) {
    final ctrls = player == 1 ? _a : _b;
    final short = name.trim().split(RegExp(r"\s+")).take(2).join(" ");
    return Row(
      children: [
        SizedBox(
          width: 92,
          child: Text(short,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontFamily: AppTypography.body, fontSize: 13, fontWeight: FontWeight.w600, color: AppColors.scorifyText)),
        ),
        for (var i = 0; i < ctrls.length; i++) SizedBox(width: 58, child: Center(child: _cell(i, player, ctrls[i], i == current))),
      ],
    );
  }

  Widget _cell(int i, int player, TextEditingController c, bool current) {
    final s = _set(i);
    final won = s != null && _legal(s.$1, s.$2) && (player == 1 ? s.$1 > s.$2 : s.$2 > s.$1);
    return SizedBox(
      width: 52,
      height: 52,
      child: TextField(
        controller: c,
        enabled: !_done && !_saving && !_pointMode,
        keyboardType: TextInputType.number,
        textAlign: TextAlign.center,
        maxLength: 2,
        inputFormatters: [FilteringTextInputFormatter.digitsOnly],
        onChanged: (_) => _onChanged(),
        style: TextStyle(
          fontFamily: AppTypography.body,
          fontSize: 20,
          fontWeight: FontWeight.w700,
          color: won ? AppColors.scorifyButterfly : AppColors.scorifyText,
        ),
        decoration: InputDecoration(
          counterText: "",
          isDense: true,
          contentPadding: const EdgeInsets.symmetric(vertical: 14),
          filled: true,
          // Set ganado: fondo verde suave; el que se juega: borde turquesa.
          fillColor: won ? AppColors.scorifyButterfly.withValues(alpha: 0.12) : AppColors.scorifyInput,
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(Panel.radius),
            borderSide: current ? BorderSide(color: AppColors.scorifyMint.withValues(alpha: 0.6), width: 1.2) : BorderSide.none,
          ),
          disabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(Panel.radius), borderSide: BorderSide.none),
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(Panel.radius), borderSide: BorderSide.none),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(Panel.radius),
            borderSide: BorderSide(color: AppColors.scorifyMint, width: 1.8),
          ),
        ),
      ),
    );
  }
}

/// "En vivo" con punto que late mientras se juega; "Decidido" al final.
class _LiveBadge extends StatefulWidget {
  final bool decided;
  final bool started;
  const _LiveBadge({required this.decided, required this.started});

  @override
  State<_LiveBadge> createState() => _LiveBadgeState();
}

class _LiveBadgeState extends State<_LiveBadge> with SingleTickerProviderStateMixin {
  late final AnimationController _p = AnimationController(vsync: this, duration: const Duration(milliseconds: 1000))..repeat(reverse: true);

  @override
  void dispose() {
    _p.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (widget.decided) {
      return Text("Decidido",
          style: TextStyle(fontFamily: AppTypography.body, fontSize: 11, fontWeight: FontWeight.w700, letterSpacing: 0.3, color: AppColors.scorifyButterfly));
    }
    if (!widget.started) return const SizedBox.shrink();
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        FadeTransition(
          opacity: Tween(begin: 0.3, end: 1.0).animate(_p),
          child: Container(width: 8, height: 8, decoration: BoxDecoration(shape: BoxShape.circle, color: AppColors.scorifyNegative)),
        ),
        const SizedBox(width: 6),
        Text("En vivo",
            style: TextStyle(fontFamily: AppTypography.body, fontSize: 11, fontWeight: FontWeight.w700, letterSpacing: 0.3, color: AppColors.scorifyNegative)),
      ],
    );
  }
}

/// Elegir quién se lleva un partido no jugado y por qué.
class _WalkoverSheet extends StatefulWidget {
  final String player1;
  final String player2;
  const _WalkoverSheet({required this.player1, required this.player2});

  @override
  State<_WalkoverSheet> createState() => _WalkoverSheetState();
}

class _WalkoverSheetState extends State<_WalkoverSheet> {
  bool? _p1Wins;
  String _reason = "no_show";

  @override
  Widget build(BuildContext context) {
    Widget option(String label, bool selected, VoidCallback onTap) => Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: InkWell(
            onTap: onTap,
            borderRadius: BorderRadius.circular(Panel.buttonRadius),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              decoration: panelBox(selected: selected),
              child: Row(
                children: [
                  Icon(selected ? Icons.radio_button_checked_rounded : Icons.radio_button_off_rounded,
                      size: 20, color: selected ? AppColors.scorifyMint : AppColors.scorifyTextMuted),
                  const SizedBox(width: 10),
                  Expanded(child: Text(label, style: AppTypography.bodyText)),
                ],
              ),
            ),
          ),
        );
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text("Partido no jugado", style: AppTypography.h1.copyWith(fontSize: 18)),
            const SizedBox(height: 14),
            Text("¿Quién se lleva el partido?", style: AppTypography.bodyMuted),
            const SizedBox(height: 8),
            option(widget.player1, _p1Wins == true, () => setState(() => _p1Wins = true)),
            option(widget.player2, _p1Wins == false, () => setState(() => _p1Wins = false)),
            const SizedBox(height: 8),
            Text("Motivo", style: AppTypography.bodyMuted),
            const SizedBox(height: 8),
            for (final e in resultReasonLabel.entries) option(e.value, _reason == e.key, () => setState(() => _reason = e.key)),
            const SizedBox(height: 8),
            AppButton(
              label: "Continuar",
              onPressed: _p1Wins == null ? null : () => Navigator.pop(context, (_p1Wins!, _reason)),
            ),
          ],
        ),
      ),
    );
  }
}
/// Elegir la tarjeta: amarilla (advertencia) o roja (descalificación).
class _CardSheet extends StatelessWidget {
  final String name;
  const _CardSheet({required this.name});

  @override
  Widget build(BuildContext context) {
    Widget opt(String kind, String title, String sub, Color color) => Expanded(
          child: Material(
            color: color.withValues(alpha: 0.12),
            shape: RoundedRectangleBorder(side: BorderSide(color: color.withValues(alpha: 0.75), width: 2), borderRadius: BorderRadius.circular(14)),
            child: InkWell(
              borderRadius: BorderRadius.circular(14),
              onTap: () => Navigator.pop(context, kind),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 16),
                child: Column(children: [
                  Text(title, style: TextStyle(fontFamily: AppTypography.body, fontSize: 16, fontWeight: FontWeight.w800, color: AppColors.scorifyText)),
                  const SizedBox(height: 2),
                  Text(sub, style: TextStyle(fontFamily: AppTypography.body, fontSize: 12, fontWeight: FontWeight.w600, color: AppColors.scorifyTextMuted)),
                ]),
              ),
            ),
          ),
        );
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text("Tarjeta para $name", style: AppTypography.h1.copyWith(fontSize: 18)),
          const SizedBox(height: 14),
          Row(children: [
            opt("yellow", "🟨 Amarilla", "Advertencia", const Color(0xFFF2C230)),
            const SizedBox(width: 10),
            opt("red", "🟥 Roja", "Descalificación", AppColors.scorifyNegative),
          ]),
        ]),
      ),
    );
  }
}
