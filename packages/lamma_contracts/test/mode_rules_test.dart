import 'package:lamma_contracts/lamma_contracts.dart';
import 'package:test/test.dart';

void main() {
  group('who answers in a team rule', () {
    Map<String, dynamic> team(Map<String, dynamic> rule) => {'team': rule};

    test("two teams answer together only with the captain's rule on", () {
      expect(ModeRules.fromJson(team({'enabled': true, 'answer': 'captain'})).isTeamPlay, isTrue);
      expect(ModeRules.fromJson(team({'enabled': false, 'answer': 'captain'})).isTeamPlay, isFalse);
      expect(ModeRules.fromJson(team({'enabled': true, 'answer': 'each'})).isTeamPlay, isFalse);
      // A mode made before the rule has no `answer`: its players answer alone.
      expect(ModeRules.fromJson(team({'enabled': true, 'size': 2})).isTeamPlay, isFalse);
    });

    test('the rule is written back as it was read', () {
      final json = ModeRules.fromJson(team({'enabled': true, 'size': 2, 'answer': 'captain'}))
          .toJson();
      expect(json['team'], {'enabled': true, 'size': 2, 'answer': 'captain'});
      expect(ModeRules.fromJson(json).isTeamPlay, isTrue);
    });
  });

  group("the host's seconds", () {
    ModeRules timed(String kind, int seconds) => ModeRules.fromJson({
      'timer': {'kind': kind, 'seconds': seconds},
    });

    test('replace the clock of a mode that times each question, Speed Run included', () {
      expect(timed('perItem', 5).withItemSeconds(20).timer.seconds, 20);
      expect(timed('perItem', 5).withItemSeconds(null).timer.seconds, 5);
    });

    test('leave a mode with one clock for the quiz, or none, as it is', () {
      expect(timed('quiz', 180).withItemSeconds(20).timer.seconds, 180);
      expect(timed('none', 0).withItemSeconds(20).timer.kind, TimerKind.none);
    });
  });
}
