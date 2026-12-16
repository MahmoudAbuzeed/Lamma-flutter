import 'package:flutter_test/flutter_test.dart';
import 'package:lamma/features/match/data/match_controller.dart';
import 'package:lamma/features/match/domain/match_models.dart';

LiveMatchState _match(Map<String, dynamic> party, {int score = 0}) => LiveMatchState(
  me: 'u1',
  rules: {'party': party},
  standings: [Standing(userId: 'u1', name: 'U1', score: score)],
);

void main() {
  test('the final question offers the bets the rules name, whatever the score', () {
    final rules = {
      'enabled': true,
      'finale': {
        'bets': [0, 10, 20],
      },
    };
    expect(_match(rules, score: 140).finaleStakes, [0, 10, 20]);
    expect(_match(rules, score: -11).finaleStakes, [0, 10, 20]);
    expect(_match(rules).finaleMax, 20);
  });

  test('rules stored without bets read 0, 10 and 20', () {
    expect(_match({'enabled': true}).finaleStakes, [0, 10, 20]);
  });
}
