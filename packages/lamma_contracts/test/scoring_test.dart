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

  test('a pin scores by how near it is, and nothing past its reach', () {
    expect(closenessFromPin(0, 3000), 1);
    expect(closenessFromPin(mapOnTheSpotKm, 3000), 1);
    expect(closenessFromPin(3000, 3000), 0);
    expect(closenessFromPin(9000, 3000), 0);
    // ((3000 - km) / (3000 - 25))^2, as the server has it.
    expect(closenessFromPin(1512.5, 3000), closeTo(0.25, 1e-9));
    var last = 1.0;
    for (final km in [100, 400, 900, 1600, 2400, 2900]) {
      final now = closenessFromPin(km.toDouble(), 3000);
      expect(now, lessThan(last));
      last = now;
    }
  });

  test('the rules of the two photo games round-trip', () {
    final pin = ModeRules.fromJson(const {
      'tolerance': {'mapReachKm': 3000},
    });
    expect(pin.tolerance.mapReachKm, 3000);
    expect(ModeRules.fromJson(pin.toJson()).tolerance.mapReachKm, 3000);
    final hidden = ModeRules.fromJson(const {'pictureCover': 'tiles'});
    expect(hidden.coversPicture, isTrue);
    expect(ModeRules.fromJson(hidden.toJson()).coversPicture, isTrue);
    // A cover this build does not know shows the picture.
    expect(ModeRules.fromJson(const {'pictureCover': 'fog'}).coversPicture, isFalse);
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

  group('party', () {
    final party = ModeRules.fromJson({
      'timer': {'kind': 'perItem', 'seconds': 30},
      'hints': 'never',
      'party': {'enabled': true},
    });

    test('rules merge over the defaults and round-trip', () {
      expect(ModeRules.defaults.party.enabled, isFalse);
      expect(party.party.enabled, isTrue);
      expect(party.party.hostPlays, isFalse);
      expect(party.party.uniquePicks, isTrue);
      expect(party.party.reviewSeconds, 120);
      expect(party.party.finale.enabled, isTrue);
      expect(party.party.finale.voteSeconds, 15);
      expect(party.party.finale.wagerSeconds, 20);
      final partial = ModeRules.fromJson({
        'party': {
          'enabled': true,
          'finale': {'voteSeconds': 8},
        },
      });
      expect(partial.party.finale.voteSeconds, 8);
      expect(partial.party.finale.wagerSeconds, 20);
      expect(partial.party.finale.bets, [0, 10, 20]);
      final custom = ModeRules.fromJson({
        'party': {
          'enabled': true,
          'finale': {
            'bets': [20, 0, 10, 10, -5],
          },
        },
      });
      expect(custom.party.finale.bets, [0, 10, 20]);
      expect(
        ModeRules.fromJson({
          'party': {
            'finale': {
              'bets': [5, 50],
            },
          },
        }).party.finale.bets,
        [5, 50],
      );
      final again = ModeRules.fromJson(party.toJson());
      expect(again.toJson(), party.toJson());
    });

    test('answers are choices unless the host asked for typing, and round-trips', () {
      expect(party.answerWay, AnswerWay.choices);
      expect(party.toJson(), isNot(contains('answerWay')));
      final typed = ModeRules.fromJson({...party.toJson(), 'answerWay': 'typing'});
      expect(typed.answerWay, AnswerWay.typing);
      expect(typed.toJson()['answerWay'], 'typing');
      expect(applyDifficulty(typed, DifficultyLevel.hard).answerWay, AnswerWay.typing);
      // A way this build does not know shows the choices.
      expect(ModeRules.fromJson(const {'answerWay': 'voice'}).answerWay, AnswerWay.choices);
    });

    test('the flow is referee unless a match asks for the table, and round-trips', () {
      expect(party.party.flow, PartyFlow.referee);
      expect(party.party.isTable, isFalse);
      expect(party.toJson()['party'], isNot(contains('flow')));
      final table = ModeRules.fromJson({
        ...party.toJson(),
        'party': {...(party.toJson()['party'] as Map<String, dynamic>), 'flow': 'table'},
      });
      expect(table.party.flow, PartyFlow.table);
      expect(table.party.isTable, isTrue);
      expect((table.toJson()['party'] as Map<String, dynamic>)['flow'], 'table');
      expect(ModeRules.fromJson(table.toJson()).party.isTable, isTrue);
      // A flow this build does not know plays as the referee one.
      final unknown = ModeRules.fromJson({
        'party': {'enabled': true, 'flow': 'loud'},
      });
      expect(unknown.party.flow, PartyFlow.referee);
      // The flow alone does not make a party.
      final off = ModeRules.fromJson({
        'party': {'enabled': false, 'flow': 'table'},
      });
      expect(off.party.isTable, isFalse);
    });

    test('a wrong answer costs nothing on a main question and the bet on the final one', () {
      ItemScoreResult score(bool correct, {bool finale = false}) => scoreItem(
        ItemScoreInput(
          isCorrect: correct,
          latencyMs: 900,
          difficulty: Difficulty.medium,
          streak: 4,
          wager: 7,
          finale: finale,
        ),
        party,
      );
      expect(score(true).points, 7);
      expect(score(false).points, 0);
      expect(score(true, finale: true).points, 7);
      expect(score(false, finale: true).points, -7);
      expect(score(true).streakAfter, 0);
      expect(partyPoints(false, 0, finale: true), 0);
      expect(partyPoints(true, 2.6), 3);
    });

    test('combination checks mirror the server', () {
      expect(party.validateCombination(['CLASSIC']), isEmpty);
      final broken = ModeRules.fromJson({
        'timer': {'kind': 'quiz', 'seconds': 300},
        'wager': {'enabled': true, 'min': 1, 'max': 10},
        'buzzer': {'enabled': true},
        'team': {'enabled': true, 'size': 2},
        'suddenDeath': true,
        'party': {'enabled': true},
      });
      expect(
        broken.validateCombination(['CLASSIC']),
        containsAll([
          'party requires a per-item timer',
          'party is incompatible with wager',
          'party is incompatible with buzzer',
          'party is incompatible with team',
          'party is incompatible with suddenDeath',
        ]),
      );
    });

    test(
      'scores the stake on a right answer, nothing on a wrong one, no speed or streak bonus',
      () {
        ItemScoreResult score(bool ok, int? wager) => scoreItem(
          ItemScoreInput(
            isCorrect: ok,
            latencyMs: 9000,
            timeLimitMs: 30000,
            difficulty: Difficulty.hard,
            streak: 4,
            wager: wager,
          ),
          party,
        );
        expect(score(true, 7).points, 7);
        expect(score(false, 7).points, 0);
        expect(score(true, null).points, 0);
        expect(score(false, null).points, 0);
        expect(score(true, 7).streakAfter, 0);
        expect(maxItemPoints(Difficulty.hard, party), 0);
      },
    );

    test('a play total counts only what was won on main questions', () {
      final play = scorePlay(const [
        PlayScoreItem(
          itemId: 'a',
          isCorrect: false,
          latencyMs: 0,
          difficulty: Difficulty.medium,
          wager: 3,
        ),
        PlayScoreItem(
          itemId: 'b',
          isCorrect: true,
          latencyMs: 0,
          difficulty: Difficulty.medium,
          wager: 1,
        ),
      ], party);
      expect(play.score, 1);
    });
  });
}
