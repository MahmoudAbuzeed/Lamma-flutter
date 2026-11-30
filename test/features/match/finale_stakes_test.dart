import 'package:flutter_test/flutter_test.dart';
import 'package:lamma/features/match/data/match_controller.dart';

void main() {
  test('the final bet reaches the score when it is above the question count', () {
    expect(finaleStakesFor(score: 14, itemCount: 5), [0, 7, 14]);
  });

  test('a low or negative score may still bet up to the question count', () {
    expect(finaleStakesFor(score: 4, itemCount: 5), [0, 3, 5]);
    expect(finaleStakesFor(score: -11, itemCount: 5), [0, 3, 5]);
  });
}
