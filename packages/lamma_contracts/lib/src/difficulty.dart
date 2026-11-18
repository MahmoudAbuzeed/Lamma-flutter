import 'dart:math' as math;

import 'mode_rules.dart';
import 'scoring.dart';

/// The player-chosen level of a play or match: an overlay on the mode's rules
/// (`contracts/difficulty.md`), not the content tag a quiz carries.
enum DifficultyLevel {
  easy,
  medium,
  hard;

  String get wire => name.toUpperCase();

  static DifficultyLevel? tryParse(String? raw) => switch (raw) {
    'EASY' => easy,
    'MEDIUM' => medium,
    'HARD' => hard,
    _ => null,
  };

  /// Content tags map onto the three levels: expert content plays as hard.
  static DifficultyLevel fromContent(Difficulty d) => switch (d) {
    Difficulty.easy => easy,
    Difficulty.medium => medium,
    Difficulty.hard || Difficulty.expert => hard,
  };

  /// Content tags this level prefers when the server picks the quiz.
  List<String> get contentWires => this == hard ? const ['HARD', 'EXPERT'] : [wire];
}

/// What a player asks for; random is drawn once per play or match, never per item.
enum PlayDifficulty {
  easy,
  medium,
  hard,
  random;

  String get wire => name.toUpperCase();

  static PlayDifficulty? tryParse(String? raw) => switch (raw) {
    'EASY' => easy,
    'MEDIUM' => medium,
    'HARD' => hard,
    'RANDOM' => random,
    _ => null,
  };

  /// The fixed level, or null for random.
  DifficultyLevel? get level => this == random ? null : DifficultyLevel.values[index];

  DifficultyLevel resolve(math.Random rng) =>
      level ?? DifficultyLevel.values[rng.nextInt(DifficultyLevel.values.length)];
}

const int _maxSeconds = 3600;
const int _minItemSeconds = 3;
const int _minQuizSeconds = 30;
const int _maxBasePoints = 100000;
const double _minExponent = 0.25;
const double _maxExponent = 4;
const int _maxLives = 10;

/// Timer scaling, also for a quiz document's own `timeLimitSec`: EASY ×1.5
/// (at most an hour), HARD ×0.7 (never under 3 s per item or 30 s per quiz).
int scaleSeconds(int seconds, DifficultyLevel level, {TimerKind kind = TimerKind.quiz}) =>
    switch (level) {
      DifficultyLevel.easy => math.min(_maxSeconds, jsRound(seconds * 1.5)),
      DifficultyLevel.hard => math.max(
        kind == TimerKind.perItem ? _minItemSeconds : _minQuizSeconds,
        jsRound(seconds * 0.7),
      ),
      DifficultyLevel.medium => seconds,
    };

/// The effective rules of a mode played at a level. Mirrors the server's
/// `applyDifficulty` (vectors in `contracts/difficulty-vectors.json`). Not
/// idempotent (HARD twice compounds), so the engine applies it once, in `_load`.
ModeRules applyDifficulty(ModeRules rules, DifficultyLevel level) {
  if (level == DifficultyLevel.medium) return rules;
  final base = rules.scoring.basePoints;
  final patch = <String, dynamic>{
    if (rules.timer.kind != TimerKind.none)
      'timer': {'seconds': scaleSeconds(rules.timer.seconds, level, kind: rules.timer.kind)},
  };
  if (level == DifficultyLevel.easy) {
    if (rules.minefield.enabled) {
      patch['minefield'] = {'lives': math.min(_maxLives, rules.minefield.lives + 2)};
    }
    patch['scoring'] = {
      'basePoints': math.max(1, jsRound(base * 0.8)),
      'wrongPenalty': 0,
      'speed': {'exponent': math.max(_minExponent, rules.scoring.speed.exponent * 0.5)},
    };
  } else {
    if (rules.minefield.enabled) patch['minefield'] = {'lives': 1};
    patch['hints'] = HintsKind.never.name;
    patch['scoring'] = {
      'basePoints': math.min(_maxBasePoints, jsRound(base * 1.3)),
      'wrongPenalty': math.min(rules.scoring.wrongPenalty, -jsRound(base * 0.25)),
      'speed': {'exponent': math.min(_maxExponent, rules.scoring.speed.exponent * 1.5)},
    };
  }
  return rules.merge(patch);
}
