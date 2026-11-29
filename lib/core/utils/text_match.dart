import 'dart:math';

/// Lower-cases, strips accents-free punctuation and collapses whitespace.
String normalizeText(String input) =>
    input.toLowerCase().replaceAll(RegExp(r"[^a-z0-9؀-ۿ\s]"), ' ').replaceAll(RegExp(r'\s+'), ' ').trim();

/// Very small English stemmer: good enough to match "chargers" ↔ "charger",
/// "boxes" ↔ "box", "batteries" ↔ "battery", "clothing" ↔ "cloth".
String stem(String word) {
  var w = word;
  if (w.length > 4 && w.endsWith('ies')) return '${w.substring(0, w.length - 3)}y';
  if (w.length > 4 && (w.endsWith('ches') || w.endsWith('shes') || w.endsWith('xes') || w.endsWith('sses'))) {
    return w.substring(0, w.length - 2);
  }
  if (w.length > 5 && w.endsWith('ing')) w = w.substring(0, w.length - 3);
  if (w.length > 3 && w.endsWith('s') && !w.endsWith('ss')) w = w.substring(0, w.length - 1);
  return w;
}

List<String> tokenize(String input) =>
    normalizeText(input).split(' ').where((t) => t.isNotEmpty).map(stem).toList();

/// Levenshtein edit distance.
int levenshtein(String a, String b) {
  if (a == b) return 0;
  if (a.isEmpty) return b.length;
  if (b.isEmpty) return a.length;
  var prev = List<int>.generate(b.length + 1, (i) => i);
  var cur = List<int>.filled(b.length + 1, 0);
  for (var i = 1; i <= a.length; i++) {
    cur[0] = i;
    for (var j = 1; j <= b.length; j++) {
      final cost = a[i - 1] == b[j - 1] ? 0 : 1;
      cur[j] = min(min(cur[j - 1] + 1, prev[j] + 1), prev[j - 1] + cost);
    }
    final t = prev;
    prev = cur;
    cur = t;
  }
  return prev[b.length];
}

/// Similarity in 0…1 based on normalized edit distance.
double similarity(String a, String b) {
  final x = normalizeText(a);
  final y = normalizeText(b);
  if (x.isEmpty && y.isEmpty) return 1;
  final d = levenshtein(x, y);
  return 1 - d / max(x.length, y.length);
}
