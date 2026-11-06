import 'package:lamma_contracts/lamma_contracts.dart';
import 'package:test/test.dart';

import 'helpers.dart';

void main() {
  test('contractsVersion matches the vendored contracts/VERSION', () {
    expect(contractsVersion, contractsFile('VERSION').readAsStringSync().trim());
  });
}
