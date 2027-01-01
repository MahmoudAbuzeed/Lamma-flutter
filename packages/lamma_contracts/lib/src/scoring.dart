import 'dart:math' as math;

import 'mode_rules.dart';

/// JavaScript `Math.round` semantics (halves round toward +infinity), so the
/// mirror produces the server's integers for negative wager values too.
int jsRound(num x) => (x + 0.5).floor();

class ItemScoreInput {
  const ItemScoreInput({
    required this.isCorrect,
    required this.latencyMs,
    required this.difficulty,
    required this.streak,
    this.closeness,
    this.timeLimitMs,
    this.wager,
    this.finale = false,
  });

  final bool isCorrect;

  /// 0..1 for distance inputs (1 = within tolerance); null for discrete inputs.
  final double? closeness;
  final int latencyMs;

  /// Per-item time budget; null when the mode has a whole-quiz timer.
  final int? timeLimitMs;
  final Difficulty difficulty;

  /// Correct-answer streak BEFORE this item.
  final int streak;

  /// Wager placed for this item (wager modes).
  final int? wager;

  /// Party: the final question, where a wrong answer loses the bet.
  final bool finale;
}

class ItemScoreResult {
  const ItemScoreResult({
    required this.points,
    required this.speedMult,
    required this.streakMult,
    required this.streakAfter,
  });

  final int points;
  final double speedMult;
  final double streakMult;
  final int streakAfter;
}

double speedMultiplier(int latencyMs, int? timeLimitMs, ScoringConfig cfg) {
  if (timeLimitMs == null || timeLimitMs <= 0) return 1;
  final t = math.min(math.max(latencyMs, 0), timeLimitMs);
  final frac = 1 - t / timeLimitMs;
  return cfg.speed.minFraction + (1 - cfg.speed.minFraction) * math.pow(frac, cfg.speed.exponent);
}

double streakMultiplier(int streak, ScoringConfig cfg) {
  if (streak < cfg.streak.startAt) return 0;
  return math.min((streak - cfg.streak.startAt + 1) * cfg.streak.perStep, cfg.streak.cap);
}

/// Full points inside the tolerance, linear decay to zero at 3x the tolerance.
double closenessFromDistance(double distance, double tolerance) {
  if (tolerance <= 0) return distance == 0 ? 1 : 0;
  if (distance <= tolerance) return 1;
  final limit = tolerance * 3;
  if (distance >= limit) return 0;
  return 1 - (distance - tolerance) / (limit - tolerance);
}

/// A pin this near is on the spot: a thumb on a globe is no finer.
const mapOnTheSpotKm = 25.0;

/// How near a dropped pin is, 0..1: it falls all the way to [reachKm], fastest near the
/// place, so of two pins the nearer one always earns more.
double closenessFromPin(double km, double reachKm) {
  if (km <= mapOnTheSpotKm) return 1;
  if (km >= reachKm) return 0;
  return math.pow((reachKm - km) / (reachKm - mapOnTheSpotKm), 2).toDouble();
}

/// Jeopardy-style bet: never above the current score, but always at least
/// `min`, so a player at (or below) zero can still climb back.
int clampWager(num points, WagerRule cfg, int score) {
  final hi = math.min(cfg.max, math.max(score, cfg.min));
  return math.min(math.max(jsRound(points), cfg.min), hi);
}

/// Party points for one answer: a right answer earns its value, a wrong one on a main
/// question earns nothing (the value is still spent), and a wrong final answer loses the bet.
int partyPoints(bool isCorrect, num stake, {bool finale = false}) {
  final s = math.max(0, jsRound(stake));
  if (isCorrect) return s;
  return finale ? -s : 0;
}

ItemScoreResult scoreItem(ItemScoreInput input, ModeRules rules) {
  final cfg = rules.scoring;
  if (rules.party.enabled) {
    return ItemScoreResult(
      points: partyPoints(input.isCorrect, input.wager ?? 0, finale: input.finale),
      speedMult: 1,
      streakMult: 0,
      streakAfter: 0,
    );
  }
  if (rules.wager.enabled) {
    final wager = math.min(math.max(input.wager ?? 0, rules.wager.min), rules.wager.max);
    return input.isCorrect
        ? ItemScoreResult(points: wager, speedMult: 1, streakMult: 0, streakAfter: input.streak + 1)
        : ItemScoreResult(points: -wager, speedMult: 1, streakMult: 0, streakAfter: 0);
  }
  if (!input.isCorrect) {
    return ItemScoreResult(points: cfg.wrongPenalty, speedMult: 0, streakMult: 0, streakAfter: 0);
  }
  final speedMult = speedMultiplier(input.latencyMs, input.timeLimitMs, cfg);
  final streakMult = streakMultiplier(input.streak, cfg);
  final closeness = input.closeness ?? 1;
  final base = cfg.basePoints * cfg.multiplierFor(input.difficulty);
  final points = jsRound(base * speedMult * (1 + streakMult) * closeness);
  return ItemScoreResult(
    points: points,
    speedMult: speedMult,
    streakMult: streakMult,
    streakAfter: input.streak + 1,
  );
}

/// Maximum points reachable on an item (instant, full streak bonus, exact).
int maxItemPoints(Difficulty difficulty, ModeRules rules) {
  final cfg = rules.scoring;
  if (rules.party.enabled) return 0;
  if (rules.wager.enabled) return rules.wager.max;
  return jsRound(cfg.basePoints * cfg.multiplierFor(difficulty) * (1 + cfg.streak.cap));
}

class PlayScoreItem {
  const PlayScoreItem({
    required this.itemId,
    required this.isCorrect,
    required this.latencyMs,
    required this.difficulty,
    this.closeness,
    this.wager,
    this.extra = false,
  });

  final String itemId;
  final bool isCorrect;
  final double? closeness;
  final int latencyMs;
  final Difficulty difficulty;
  final int? wager;
  final bool extra;
}

class PerItemScore {
  const PerItemScore({
    required this.itemId,
    required this.points,
    required this.isCorrect,
    required this.streak,
  });

  final String itemId;
  final int points;
  final bool isCorrect;
  final int streak;
}

class PlayScore {
  const PlayScore({
    required this.score,
    required this.maxScore,
    required this.correct,
    required this.total,
    required this.bestStreak,
    required this.perItem,
  });

  final int score;
  final int maxScore;
  final int correct;
  final int total;
  final int bestStreak;
  final List<PerItemScore> perItem;
}

/// Scores a whole play in item order, carrying the streak across items.
PlayScore scorePlay(List<PlayScoreItem> items, ModeRules rules, {int? perItemTimeMs}) {
  var streak = 0;
  var bestStreak = 0;
  var score = 0;
  var maxScore = 0;
  var correct = 0;
  var total = 0;
  final perItem = <PerItemScore>[];
  for (final it in items) {
    final r = scoreItem(
      ItemScoreInput(
        isCorrect: it.isCorrect,
        closeness: it.closeness,
        latencyMs: it.latencyMs,
        timeLimitMs: perItemTimeMs,
        difficulty: it.difficulty,
        streak: streak,
        wager: rules.wager.enabled ? clampWager(it.wager ?? 0, rules.wager, score) : it.wager,
      ),
      rules,
    );
    streak = r.streakAfter;
    bestStreak = math.max(bestStreak, streak);
    score += r.points;
    if (!it.extra) {
      total += 1;
      maxScore += maxItemPoints(it.difficulty, rules);
      if (it.isCorrect) correct += 1;
    }
    perItem.add(
      PerItemScore(itemId: it.itemId, points: r.points, isCorrect: it.isCorrect, streak: streak),
    );
  }
  return PlayScore(
    score: rules.wager.enabled || rules.party.enabled ? score : math.max(score, 0),
    maxScore: maxScore,
    correct: correct,
    total: total,
    bestStreak: bestStreak,
    perItem: perItem,
  );
}
