import 'package:lamma_contracts/lamma_contracts.dart';
import 'package:test/test.dart';

void main() {
  test('hashKey is sha256(salt:key) hex', () {
    expect(
      hashKey('القاهرة', 'salt123'),
      'eb67bc2967298355179f4f5c68450e9ac61f59ec4b4501256a064228ffbb1f64',
    );
    expect(
      hashKey('opt:a1', 's'),
      '03aa90e1688f6601c38124ae8719d595913339685ff0c6a30c5bab34504cef1d',
    );
  });
}
