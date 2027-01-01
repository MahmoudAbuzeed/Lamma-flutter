import 'package:freezed_annotation/freezed_annotation.dart';
import 'package:lamma_contracts/lamma_contracts.dart';

part 'mode.freezed.dart';
part 'mode.g.dart';

/// A ruleset. `rules` is kept raw and parsed on demand so partial user modes
/// merge over the official defaults.
@freezed
abstract class Mode with _$Mode {
  const factory Mode({
    required String id,
    required String name,
    String? slug,
    String? description,
    @Default(false) bool isOfficial,
    @Default(<String, dynamic>{}) Map<String, dynamic> rules,
    @Default(<String>[]) List<String> applicableFormats,
    String? status,
    @Default(0) int plays,
    String? authorId,
  }) = _Mode;

  const Mode._();

  factory Mode.fromJson(Map<String, dynamic> json) => _$ModeFromJson(json);

  static final Map<String, ModeRules> _cache = {};

  ModeRules get parsed =>
      _cache.putIfAbsent('$id:${rules.hashCode}', () => ModeRules.fromJson(rules));

  /// The id or official slug the API accepts as `modeId`.
  String get ref => slug ?? id;

  /// Played only live in a room; solo play is refused (`MODE_LIVE_ONLY`).
  bool get isParty => slug == 'party' || parsed.party.enabled;

  /// Two teams answering together, a captain locking for each; solo play is refused too.
  bool get isTeams => parsed.isTeamPlay;

  /// Makes sense only against others: there is nobody to beat to the buzzer in a solo play.
  bool get isRoomOnly => isParty || isTeams || parsed.buzzer.enabled;

  /// Each question has its own clock, which a room's host sets.
  bool get timesQuestions => parsed.timer.kind == TimerKind.perItem;

  /// Emoji for the rule that defines this mode.
  String get emoji {
    final r = parsed;
    if (slug == 'live-5') return '5️⃣';
    if (slug == 'showdown') return '⚔️';
    if (slug == 'where-is-it') return '🌍';
    if (slug == 'hidden-picture') return '🧩';
    if (slug == 'party' || r.party.enabled) return '🎉';
    if (r.bingo.enabled) return '🎱';
    if (r.buzzer.enabled) return '🔔';
    if (r.wager.enabled) return '🎰';
    if (r.team.enabled) return '👥';
    if (r.suddenDeath) return '💀';
    if (r.minefield.enabled) return '💣';
    if (slug == 'speed-run') return '⚡';
    if (r.order == OrderKind.forced) return '🔢';
    if (r.order == OrderKind.random) return '🔀';
    return '⏱️';
  }

  /// Short rule chips shown under a mode name.
  List<String> ruleTags() => ruleTagsFor(parsed);
}

/// Short rule chips for any ruleset (a mode's own, or the rules under a level).
List<String> ruleTagsFor(ModeRules r) {
  return [
    switch (r.timer.kind) {
      TimerKind.quiz => '⏱️ ${r.timer.seconds}s',
      TimerKind.perItem => '⏱️ ${r.timer.seconds}s/❓',
      TimerKind.none => '⏱️ ∞',
    },
    if (r.order == OrderKind.forced) '🔢',
    if (r.order == OrderKind.random) '🔀',
    if (r.minefield.enabled) '💣 ${r.minefield.lives}',
    if (r.suddenDeath) '💀',
    if (r.wager.enabled) '🎰',
    if (r.party.enabled) '🎉',
    if (r.buzzer.enabled) '🔔',
    if (r.team.enabled) '👥 ${r.team.size}',
    if (r.bingo.enabled) '🎱 ${r.bingo.size}×${r.bingo.size}',
    if (r.hints == HintsKind.never) '🙈',
  ];
}
