/// Damerau-Levenshtein (optimal string alignment) distance over UTF-16 code
/// units, capped early: returns `max + 1` as soon as the distance exceeds
/// [max]. Mirrors the server's `editDistance`.
int editDistance(String a, String b, {int max = 2}) {
  if (a == b) return 0;
  if ((a.length - b.length).abs() > max) return max + 1;
  final n = b.length;
  var prev2 = <int>[];
  var prev = List<int>.generate(n + 1, (i) => i);
  var cur = List<int>.filled(n + 1, 0);
  for (var i = 1; i <= a.length; i++) {
    cur[0] = i;
    var rowMin = cur[0];
    for (var j = 1; j <= n; j++) {
      final cost = a.codeUnitAt(i - 1) == b.codeUnitAt(j - 1) ? 0 : 1;
      var v = _min3(prev[j] + 1, cur[j - 1] + 1, prev[j - 1] + cost);
      if (i > 1 &&
          j > 1 &&
          a.codeUnitAt(i - 1) == b.codeUnitAt(j - 2) &&
          a.codeUnitAt(i - 2) == b.codeUnitAt(j - 1) &&
          prev2.isNotEmpty) {
        final t = prev2[j - 2] + 1;
        if (t < v) v = t;
      }
      cur[j] = v;
      if (v < rowMin) rowMin = v;
    }
    if (rowMin > max) return max + 1;
    prev2 = List<int>.of(prev);
    final swap = prev;
    prev = cur;
    cur = swap;
  }
  return prev[n];
}

int _min3(int a, int b, int c) {
  var m = a;
  if (b < m) m = b;
  if (c < m) m = c;
  return m;
}
