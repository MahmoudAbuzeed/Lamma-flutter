import 'package:lamma_contracts/lamma_contracts.dart';
import 'package:test/test.dart';

void main() {
  final rules = ModeRules.fromJson({});

  test('speed multiplier is linear by default and floors at minFraction', () {
    expect(speedMultiplier(0, 10000, rules.scoring), closeTo(1, 1e-9));
    expect(speedMultiplier(5000, 10000, rules.scoring), closeTo(0.75, 1e-9));
    expect(speedMultiplier(10000, 10000, rules.scoring), closeTo(0.5, 1e-9));
    expect(speedMultiplier(99000, 10000, rules.scoring), closeTo(0.5, 1e-9));
    expect(speedMultiplier(3000, null, rules.scoring), 1);
    expect(speedMultiplier(-500, 10000, rules.scoring), closeTo(1, 1e-9));
    expect(speedMultiplier(1000, 0, rules.scoring), 1);
    expect(speedMultiplier(1000, -5, rules.scoring), 1);
  });

  test('speed multiplier honours the exponent', () {
    final fast = ModeRules.fromJson({
      'scoring': {
        'speed': {'minFraction': 0.2, 'exponent': 2},
      },
    });
    expect(speedMultiplier(5000, 10000, fast.scoring), closeTo(0.4, 1e-9));
  });

  test('streak multiplier starts at 3 and caps', () {
    expect(streakMultiplier(2, rules.scoring), 0);
    expect(streakMultiplier(3, rules.scoring), closeTo(0.1, 1e-9));
    expect(streakMultiplier(7, rules.scoring), closeTo(0.5, 1e-9));
    expect(streakMultiplier(50, rules.scoring), closeTo(0.5, 1e-9));
  });

  test('streak multiplier follows a custom start and step', () {
    final cfg = ModeRules.fromJson({
      'scoring': {
        'streak': {'startAt': 1, 'perStep': 0.25, 'cap': 0.6},
      },
    }).scoring;
    expect(streakMultiplier(0, cfg), 0);
    expect(streakMultiplier(1, cfg), closeTo(0.25, 1e-9));
    expect(streakMultiplier(2, cfg), closeTo(0.5, 1e-9));
    expect(streakMultiplier(3, cfg), closeTo(0.6, 1e-9));
  });

  test('scores a medium item answered instantly', () {
    final r = scoreItem(
      const ItemScoreInput(
        isCorrect: true,
        latencyMs: 0,
        timeLimitMs: 10000,
        difficulty: Difficulty.medium,
        streak: 0,
      ),
      rules,
    );
    expect(r.points, 1250);
    expect(r.streakAfter, 1);
  });

  test('wrong answers reset the streak and apply the penalty', () {
    final r = scoreItem(
      const ItemScoreInput(isCorrect: false, latencyMs: 0, difficulty: Difficulty.hard, streak: 5),
      ModeRules.fromJson({
        'scoring': {'wrongPenalty': -100},
      }),
    );
    expect(r.points, -100);
    expect(r.streakAfter, 0);
  });

  test('wrong answers score the default zero penalty with no multipliers', () {
    final r = scoreItem(
      const ItemScoreInput(isCorrect: false, latencyMs: 0, difficulty: Difficulty.easy, streak: 9),
      rules,
    );
    expect(r.points, 0);
    expect(r.speedMult, 0);
    expect(r.streakMult, 0);
    expect(r.streakAfter, 0);
  });

  test('applies difficulty, speed, streak and closeness together', () {
    final r = scoreItem(
      const ItemScoreInput(
        isCorrect: true,
        difficulty: Difficulty.expert,
        latencyMs: 5000,
        timeLimitMs: 10000,
        streak: 4,
        closeness: 0.5,
      ),
      rules,
    );
    expect(r.points, 900);
    expect(r.speedMult, closeTo(0.75, 1e-9));
    expect(r.streakMult, closeTo(0.2, 1e-9));
    expect(r.streakAfter, 5);
  });

  test('wager modes pay or cost the wager', () {
    final w = ModeRules.fromJson({
      'timer': {'kind': 'perItem', 'seconds': 20},
      'wager': {'enabled': true, 'min': 0, 'max': 500},
    });
    expect(
      scoreItem(
        const ItemScoreInput(
          isCorrect: true,
          latencyMs: 0,
          difficulty: Difficulty.easy,
          streak: 0,
          wager: 900,
        ),
        w,
      ).points,
      500,
    );
    expect(
      scoreItem(
        const ItemScoreInput(
          isCorrect: false,
          latencyMs: 0,
          difficulty: Difficulty.easy,
          streak: 0,
          wager: 300,
        ),
        w,
      ).points,
      -300,
    );
  });

  test('wager mode clamps up to the minimum, ignores speed and carries the streak', () {
    final w = ModeRules.fromJson({
      'timer': {'kind': 'perItem', 'seconds': 20},
      'wager': {'enabled': true, 'min': 100, 'max': 500},
    });
    const base = ItemScoreInput(
      isCorrect: true,
      latencyMs: 0,
      difficulty: Difficulty.easy,
      streak: 0,
    );
    expect(
      scoreItem(
        const ItemScoreInput(
          isCorrect: true,
          latencyMs: 0,
          difficulty: Difficulty.easy,
          streak: 0,
          wager: 10,
        ),
        w,
      ).points,
      100,
    );
    expect(scoreItem(base, w).points, 100);
    expect(
      scoreItem(
        const ItemScoreInput(
          isCorrect: false,
          latencyMs: 0,
          difficulty: Difficulty.easy,
          streak: 0,
        ),
        w,
      ).points,
      -100,
    );
    final r = scoreItem(
      const ItemScoreInput(
        isCorrect: true,
        latencyMs: 19000,
        difficulty: Difficulty.easy,
        streak: 7,
        wager: 300,
        closeness: 0.1,
      ),
      w,
    );
    expect(r.points, 300);
    expect(r.speedMult, 1);
    expect(r.streakMult, 0);
    expect(r.streakAfter, 8);
  });

  test('clampWager keeps the bet between min and min(max, max(score, min))', () {
    final cfg = ModeRules.fromJson({
      'wager': {'enabled': true, 'min': 100, 'max': 1000},
    }).wager;
    expect(clampWager(5000, cfg, 350), 350);
    expect(clampWager(5000, cfg, 5000), 1000);
    expect(clampWager(0, cfg, -200), 100);
    expect(clampWager(249.5, cfg, 10000), 250);
  });

  test('closeness decays linearly to zero at three times the tolerance', () {
    expect(closenessFromDistance(0, 5), 1);
    expect(closenessFromDistance(5, 5), 1);
    expect(closenessFromDistance(10, 5), closeTo(0.5, 1e-9));
    expect(closenessFromDistance(15, 5), 0);
    expect(closenessFromDistance(1, 0), 0);
    expect(closenessFromDistance(0, 0), 1);
    expect(closenessFromDistance(0, -1), 1);
    expect(closenessFromDistance(0.001, -1), 0);
    expect(closenessFromDistance(100, 5), 0);
  });

  test('scores a whole play with streak carry and extras excluded from totals', () {
    final play = scorePlay(const [
      PlayScoreItem(itemId: 'a', isCorrect: true, latencyMs: 0, difficulty: Difficulty.easy),
      PlayScoreItem(itemId: 'b', isCorrect: true, latencyMs: 0, difficulty: Difficulty.easy),
      PlayScoreItem(itemId: 'c', isCorrect: true, latencyMs: 0, difficulty: Difficulty.easy),
      PlayScoreItem(itemId: 'd', isCorrect: false, latencyMs: 0, difficulty: Difficulty.easy),
      PlayScoreItem(
        itemId: 'e',
        isCorrect: true,
        latencyMs: 0,
        difficulty: Difficulty.easy,
        extra: true,
      ),
    ], rules);
    expect(play.total, 4);
    expect(play.correct, 3);
    expect(play.bestStreak, 3);
    expect(play.score, 4000);
    expect(play.maxScore, 4 * 1500);
  });

  test('maxItemPoints and jsRound', () {
    expect(maxItemPoints(Difficulty.hard, rules), 2250);
    expect(jsRound(2.5), 3);
    expect(jsRound(-2.5), -2);
    expect(jsRound(-0.4), 0);
  });

  test('mode rules merge partials over the defaults and round-trip', () {
    final m = ModeRules.fromJson({
      'timer': {'kind': 'perItem', 'seconds': 5},
      'minefield': {'enabled': true},
    });
    expect(m.timer.kind, TimerKind.perItem);
    expect(m.timer.seconds, 5);
    expect(m.minefield.enabled, isTrue);
    expect(m.minefield.lives, 1);
    expect(m.scoring.basePoints, 1000);
    expect(ModeRules.fromJson(m.toJson()).toJson(), m.toJson());
    expect(m.validateCombination(['CLASSIC']), isEmpty);
    expect(
      ModeRules.fromJson({
        'wager': {'enabled': true, 'min': 0, 'max': 10},
      }).validateCombination(['CLASSIC']),
      containsAll(['wager requires a per-item timer', 'wager.min must be at least 1']),
    );
  });
}
