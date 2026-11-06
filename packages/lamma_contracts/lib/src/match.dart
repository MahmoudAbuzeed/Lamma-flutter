import 'edit_distance.dart';
import 'normalize.dart';

/// Canonical answer plus aliases, as authored in a quiz document.
class AnswerSpec {
  const AnswerSpec({required this.canonical, this.aliases = const []});

  factory AnswerSpec.fromJson(Map<String, dynamic> json) => AnswerSpec(
    canonical: json['canonical'] as String? ?? '',
    aliases: (json['aliases'] as List<dynamic>? ?? const [])
        .map((e) => e as String)
        .toList(growable: false),
  );

  final String canonical;
  final List<String> aliases;
}

/// [NormalizeOptions] plus the fuzzy switch (`settings.typedMatching`).
class MatchOptions extends NormalizeOptions {
  const MatchOptions({
    this.fuzzy = false,
    super.stripArticle,
    super.unifyHamza,
    super.foldTaaMarbuta,
    super.foldAlefMaqsura,
  });

  factory MatchOptions.fromJson(Map<String, dynamic>? json) {
    if (json == null) return defaults;
    final base = NormalizeOptions.fromJson(json);
    return MatchOptions(
      fuzzy: json['fuzzy'] as bool? ?? false,
      stripArticle: base.stripArticle,
      unifyHamza: base.unifyHamza,
      foldTaaMarbuta: base.foldTaaMarbuta,
      foldAlefMaqsura: base.foldAlefMaqsura,
    );
  }

  static const MatchOptions defaults = MatchOptions();

  /// Accept an edit distance of 1 when both sides are at least 5 characters.
  final bool fuzzy;

  @override
  Map<String, dynamic> toJson() => {...super.toJson(), 'fuzzy': fuzzy};
}

class MatchResult {
  const MatchResult({required this.matched, this.key, this.fuzzy = false});

  static const MatchResult none = MatchResult(matched: false);

  final bool matched;
  final String? key;
  final bool fuzzy;
}

/// All normalized keys that count as this answer (deduplicated, empty removed).
List<String> keysFor(AnswerSpec spec, [NormalizeOptions opts = NormalizeOptions.defaults]) {
  final out = <String>{};
  for (final v in [spec.canonical, ...spec.aliases]) {
    final k = normalize(v, opts);
    if (k.isNotEmpty) out.add(k);
  }
  return out.toList(growable: false);
}

/// Matches a typed answer against a spec the way the server does.
MatchResult matchTyped(String input, AnswerSpec spec, [MatchOptions opts = MatchOptions.defaults]) {
  final needle = normalize(input, opts);
  if (needle.isEmpty) return MatchResult.none;
  final keys = keysFor(spec, opts);
  for (final k in keys) {
    if (k == needle) return MatchResult(matched: true, key: k);
  }
  if (opts.fuzzy && needle.length >= 5) {
    for (final k in keys) {
      if (k.length >= 5 && editDistance(needle, k, max: 1) <= 1) {
        return MatchResult(matched: true, key: k, fuzzy: true);
      }
    }
  }
  return MatchResult.none;
}
