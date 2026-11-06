import 'package:lamma_contracts/lamma_contracts.dart';
import 'package:test/test.dart';

void main() {
  test('OSA distance counts substitutions, insertions, deletions and transpositions', () {
    expect(editDistance('london', 'london'), 0);
    expect(editDistance('lodnon', 'london', max: 1), 1);
    expect(editDistance('londn', 'london', max: 1), 1);
    expect(editDistance('lndn', 'london', max: 1), 2);
    expect(editDistance('cairo', 'kairo', max: 2), 1);
    expect(editDistance('abc', 'xyz', max: 2), 3);
    expect(editDistance('', 'abc', max: 5), 3);
  });

  test('caps early', () {
    expect(editDistance('aaaaaaaa', 'bbbbbbbb', max: 1), 2);
  });
}
