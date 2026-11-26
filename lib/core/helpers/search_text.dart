// Búsqueda flexible para TODOS los buscadores de la app (igual que
// `matchesSearch` de la web): sin importar mayúsculas, tildes (ñ = n) ni el
// orden de las palabras — "perez jose" encuentra a "José Pérez".

const _from = "áàäâãéèëêíìïîóòöôõúùüûñçÁÀÄÂÃÉÈËÊÍÌÏÎÓÒÖÔÕÚÙÜÛÑÇ";
const _to = "aaaaaeeeeiiiiooooouuuuncaaaaaeeeeiiiiooooouuuunc";

/// Texto "plegado": minúsculas, sin tildes y con un solo espacio entre palabras.
String foldSearch(String? text) {
  final s = (text ?? "").trim();
  if (s.isEmpty) return "";
  final b = StringBuffer();
  for (final ch in s.split("")) {
    final i = _from.indexOf(ch);
    b.write(i >= 0 ? _to[i] : ch);
  }
  return b.toString().toLowerCase().replaceAll(RegExp(r"\s+"), " ");
}

/// ¿[text] contiene todas las palabras de [query]? (vacío = sí).
bool matchesSearch(String? text, String? query) {
  final q = foldSearch(query);
  if (q.isEmpty) return true;
  final hay = foldSearch(text);
  return q.split(" ").every(hay.contains);
}
