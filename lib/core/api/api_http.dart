import "dart:async";
import "dart:convert";

import "package:flutter/scheduler.dart";
import "package:http/http.dart" as http;
import "package:shared_preferences/shared_preferences.dart";

/// Cliente HTTP compartido por todas las APIs de la app.
///
/// `http.get(...)` suelto crea un cliente nuevo por pedido y lo cierra al
/// terminar: cada llamada abría otra conexión TCP + TLS con el servidor
/// (~100-300 ms extra en celular). Con un solo cliente la conexión queda
/// abierta (keep-alive) y se reutiliza entre pedidos.
///
/// Además cuenta los pedidos en curso (ApiActivity): así una pantalla nueva
/// se muestra recién cuando terminó de traer sus datos (ver CyberPageRoute).
final http.Client apiHttp = _CountingClient(http.Client());

class _CountingClient extends http.BaseClient {
  final http.Client _inner;
  _CountingClient(this._inner);

  // Tope para que llegue la respuesta: sin señal (un gimnasio lleno) la
  // pantalla muestra "Reintentar" en vez de quedar en el esqueleto. Eran
  // 30 s para cuando Render se dormía; con el plan pagado no se duerme.
  static const _timeout = Duration(seconds: 15);

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    final cacheable = request.method == "GET" && ResponseCache._storing;
    if (cacheable && ResponseCache._reading) {
      final hit = ResponseCache._get(request);
      if (hit != null) {
        return http.StreamedResponse(Stream.value(hit), 200, request: request, headers: const {"content-type": "application/json; charset=utf-8"});
      }
    }
    // "¿Cambió algo?": si ya tenemos esta respuesta, se manda su huella
    // (ETag) y el servidor contesta 304 sin datos cuando no cambió — no se
    // vuelven a bajar los 240 KB de 40 grupos cada 4 s.
    final isGet = request.method == "GET";
    final key = isGet ? _EtagStore.key(request) : null;
    final known = key != null ? _EtagStore.get(key) : null;
    // Pantalla recién abierta ([InstantLoad]): lo último que se vio, sin red.
    if (known != null && InstantLoad._reading && DateTime.now().difference(known.at) < InstantLoad.maxAge) {
      InstantLoad._hits++;
      return http.StreamedResponse(Stream.value(known.bytes), 200,
          request: request, headers: known.headers, contentLength: known.bytes.length);
    }
    if (known != null) request.headers["If-None-Match"] = known.etag;
    // Las actualizaciones de fondo no cuentan como "cargando": si contaran,
    // el esqueleto taparía la pantalla que ya se mostró con lo último visto.
    final background = Zone.current[#apiBackground] == true;
    final activity = background ? 0 : ApiActivity._started();
    try {
      final res = await _inner.send(request).timeout(_timeout);
      if (res.statusCode == 304 && known != null) {
        await res.stream.drain<void>();
        _EtagStore.put(key!, known.etag, known.bytes, known.headers);
        ApiFreshness._unchanged++;
        return http.StreamedResponse(Stream.value(known.bytes), 200,
            request: request, headers: known.headers, contentLength: known.bytes.length);
      }
      if (!isGet || res.statusCode != 200) return res;
      final bytes = await res.stream.toBytes();
      ApiFreshness._changed++;
      final etag = res.headers["etag"];
      if (key != null && etag != null) _EtagStore.put(key, etag, bytes, res.headers);
      if (cacheable) ResponseCache._put(request, bytes);
      return http.StreamedResponse(Stream.value(bytes), res.statusCode,
          request: request, headers: res.headers, reasonPhrase: res.reasonPhrase, contentLength: bytes.length);
    } finally {
      ApiActivity._finished(activity);
    }
  }

  @override
  void close() => _inner.close();
}

/// Últimas respuestas del Inicio guardadas en el teléfono. Al abrir la app
/// el Inicio se arma al tiro con lo de la vez anterior ([read]) y después
/// se actualiza con el servidor en silencio ([store]); antes esperaba dos
/// vueltas seguidas a Render (~0,25 s cada una, más la conexión) detrás de
/// la pantalla de carga. Solo se guardan los GET 200 hechos dentro de
/// [store]/[read]; al cerrar sesión se borran (SessionStorage.clearAll
/// limpia todas las preferencias). La clave incluye el token: otra cuenta
/// en el mismo teléfono no ve lo de la anterior.
class ResponseCache {
  ResponseCache._();

  static const _prefix = "http_cache:";
  static SharedPreferences? _prefs;

  static bool get _storing => Zone.current[#responseCacheStore] == true;
  static bool get _reading => Zone.current[#responseCacheRead] == true;

  /// Hay que llamarlo al arrancar (main), antes de usar [read].
  static Future<void> init() async {
    try {
      _prefs = await SharedPreferences.getInstance();
    } catch (_) {}
  }

  /// Pide al servidor y guarda las respuestas para la próxima vez.
  static Future<T> store<T>(Future<T> Function() body) => runZoned(body, zoneValues: {#responseCacheStore: true});

  /// Responde con lo guardado (sin red) lo que haya; lo que no, al servidor.
  static Future<T> read<T>(Future<T> Function() body) => runZoned(body, zoneValues: {#responseCacheStore: true, #responseCacheRead: true});

  /// Cuántas respuestas salieron de lo guardado (si sube durante [read], lo
  /// que se mostró es de la vez anterior y hay que actualizar).
  static int hits = 0;

  static String _key(http.BaseRequest r) => "$_prefix${_fnv(r.headers["Authorization"] ?? "")}:${r.url}";

  // Hash fijo (FNV-1a de 32 bits): el mismo token da la misma clave en cada
  // arranque de la app, cosa que String.hashCode no promete.
  static String _fnv(String s) {
    var h = 0x811c9dc5;
    for (final c in utf8.encode(s)) {
      h = ((h ^ c) * 0x01000193) & 0xffffffff;
    }
    return h.toRadixString(16);
  }

  static List<int>? _get(http.BaseRequest r) {
    final v = _prefs?.getString(_key(r));
    if (v == null) return null;
    hits++;
    return utf8.encode(v);
  }

  static void _put(http.BaseRequest r, List<int> bytes) {
    final p = _prefs;
    if (p == null) return;
    try {
      p.setString(_key(r), utf8.decode(bytes));
    } catch (_) {}
  }
}

/// Últimas respuestas GET con su ETag, en memoria (no en el teléfono). La
/// clave incluye el token, como [ResponseCache]. Tope de tamaño para no
/// crecer sin fin: se descarta la más antigua.
class _EtagStore {
  _EtagStore._();
  static const _maxBytes = 8 * 1024 * 1024;
  static final _map = <String, ({String etag, List<int> bytes, Map<String, String> headers, DateTime at})>{};
  static int _total = 0;

  static String key(http.BaseRequest r) => "${ResponseCache._fnv(r.headers["Authorization"] ?? "")}:${r.url}";

  static ({String etag, List<int> bytes, Map<String, String> headers, DateTime at})? get(String k) {
    final v = _map.remove(k);
    if (v != null) _map[k] = v; // queda como la más reciente
    return v;
  }

  static void put(String k, String etag, List<int> bytes, Map<String, String> headers) {
    final old = _map.remove(k);
    if (old != null) _total -= old.bytes.length;
    if (bytes.length > _maxBytes ~/ 4) return;
    _map[k] = (etag: etag, bytes: bytes, headers: headers, at: DateTime.now());
    _total += bytes.length;
    while (_total > _maxBytes && _map.isNotEmpty) {
      final first = _map.keys.first;
      _total -= _map.remove(first)!.bytes.length;
    }
  }
}

/// Abrir una pantalla al instante: primero con lo último que se vio de ella
/// (en memoria, sin esperar a Render, ~0,25 s por viaje desde Chile) y en
/// seguida se pregunta al servidor; si algo cambió, [run] entrega lo nuevo
/// por `onFresh` para redibujar. Si nunca se vio, va al servidor como siempre.
class InstantLoad {
  InstantLoad._();
  static const maxAge = Duration(minutes: 10);
  static int _hits = 0;
  static bool get _reading => Zone.current[#instantLoadRead] == true;

  /// Pedido de fondo: no hace esperar el esqueleto de la pantalla.
  static Future<T> background<T>(Future<T> Function() fetch) => runZoned(fetch, zoneValues: {#apiBackground: true});

  static Future<T> run<T>(Future<T> Function() fetch, void Function(T fresh) onFresh) async {
    final before = _hits;
    final first = await runZoned(fetch, zoneValues: {#instantLoadRead: true});
    if (_hits > before) {
      unawaited(runZoned(() async {
        try {
          final mark = ApiFreshness.mark;
          final fresh = await fetch();
          if (ApiFreshness.changedSince(mark)) onFresh(fresh);
        } catch (_) {}
      }, zoneValues: {#apiBackground: true}));
    }
    return first;
  }
}

/// Cuenta respuestas nuevas vs. "no cambió" (304). Una pantalla que se
/// refresca sola mira [changedSince] para no redibujar si nada cambió.
class ApiFreshness {
  ApiFreshness._();
  static int _changed = 0;
  static int _unchanged = 0;

  /// Marca para comparar después con [changedSince].
  static int get mark => _changed;

  /// ¿Llegó alguna respuesta con datos nuevos desde [mark]?
  static bool changedSince(int mark) => _changed != mark;

  static int get unchangedCount => _unchanged;
}

class ApiActivity {
  ApiActivity._();

  // Numerados: cada pantalla espera solo los pedidos que empezaron después de
  // abrirla (los de la pantalla de atrás no la demoran).
  static final _inFlight = <int>{};
  static int _startedCount = 0;

  static int _started() {
    _inFlight.add(++_startedCount);
    return _startedCount;
  }

  static void _finished(int id) => _inFlight.remove(id);

  /// Espera a que la pantalla recién armada termine de traer sus datos:
  /// hasta que no quede ningún pedido en curso (un instante seguido, por si
  /// encadena otro), o [max] como tope. Si en los
  /// primeros ~80 ms no pidió
  /// nada, no espera más (pantallas sin datos del servidor).
  static Future<void> settle({required Duration max}) async {
    final sw = Stopwatch()..start();
    final startedBefore = _startedCount;
    await SchedulerBinding.instance.endOfFrame;
    var quietSince = -1;
    while (sw.elapsedMilliseconds < max.inMilliseconds) {
      final any = _startedCount > startedBefore;
      if (!any && sw.elapsedMilliseconds >= 80) return;
      if (any && !_inFlight.any((id) => id > startedBefore)) {
        if (quietSince < 0) quietSince = sw.elapsedMilliseconds;
        if (sw.elapsedMilliseconds - quietSince >= 30) break;
      } else {
        quietSince = -1;
      }
      await Future.delayed(const Duration(milliseconds: 16));
    }
    // Un cuadro más: que la pantalla alcance a dibujar los datos recibidos.
    await SchedulerBinding.instance.endOfFrame;
  }
}
