import 'package:lamma_contracts/lamma_contracts.dart';

/// A choice question answered by typing. The player does not see the choices, so what they
/// type names a choice loosely: spelling folds as for typed answers, every word loses its
/// article, spaces do not count, a longer word may slip a letter or two (never a number),
/// and once sent one word of a longer choice that no other choice has names it too
/// ("صلاح" for "محمد صلاح").
class ChoiceMatcher {
  ChoiceMatcher(Map<String, String> choices, {NormalizeOptions opts = NormalizeOptions.defaults})
    : _opts = opts,
      _choices = [
        for (final MapEntry(:key, :value) in choices.entries) _Choice.of(key, value, opts),
      ];

  final NormalizeOptions _opts;
  final List<_Choice> _choices;

  /// The id of the choice [text] names, or null. With [words], a word that only one
  /// choice of several words has counts as that choice.
  String? match(String text, {bool words = false}) {
    final typed = _Choice.of('', text, _opts);
    if (typed.bare.isEmpty) return null;
    for (final c in _choices) {
      if (c.bare == typed.bare || c.tight == typed.tight) return c.id;
    }
    String? best;
    var bestDistance = 1 << 20;
    var tie = false;
    for (final c in _choices) {
      final allow = _slips(c.bare.length < typed.bare.length ? c.bare : typed.bare);
      if (allow == 0 || _digit.hasMatch(c.bare) || _digit.hasMatch(typed.bare)) continue;
      final d = editDistance(typed.bare, c.bare, max: allow);
      if (d > allow) continue;
      if (d < bestDistance) {
        best = c.id;
        bestDistance = d;
        tie = false;
      } else if (d == bestDistance) {
        tie = true;
      }
    }
    if (best != null && !tie) return best;
    if (!words || typed.words.length != 1) return null;
    final word = typed.words.single;
    if (word.length < 3) return null;
    final owners = [
      for (final c in _choices)
        if (c.words.contains(word)) c,
    ];
    return owners.length == 1 && owners.single.words.length > 1 ? owners.single.id : null;
  }

  static final RegExp _digit = RegExp('[0-9]');

  /// Letters a slip may cost: none under four letters, one from four, two from eight.
  static int _slips(String s) => s.length >= 8
      ? 2
      : s.length >= 4
      ? 1
      : 0;
}

class _Choice {
  _Choice(this.id, this.words, this.tight) : bare = words.join();

  factory _Choice.of(String id, String text, NormalizeOptions opts) {
    final whole = normalize(text, opts);
    return _Choice(id, [
      for (final w in whole.split(' '))
        if (w.isNotEmpty) normalize(w, opts),
    ], whole.replaceAll(' ', ''));
  }

  final String id;

  /// Each word normalized on its own, so every word loses its article.
  final List<String> words;

  /// The words run together.
  final String bare;

  /// The whole text normalized, without its spaces: "عبد الناصر" is "عبدالناصر".
  final String tight;
}
