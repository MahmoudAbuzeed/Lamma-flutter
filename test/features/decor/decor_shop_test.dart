import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lamma/core/network/api_client.dart';
import 'package:lamma/core/network/api_exception.dart';
import 'package:lamma/core/network/error_envelope.dart';
import 'package:lamma/features/decor/data/decor_repository.dart';
import 'package:lamma/features/decor/domain/decor.dart';
import 'package:lamma/features/decor/presentation/decor_shop_screen.dart';
import 'package:lamma/shared/decor/avatar_frame.dart';
import 'package:lamma/shared/widgets/widgets.dart';
import 'package:mocktail/mocktail.dart';

import '../../helpers/pump_screen.dart';

class _MockApi extends Mock implements ApiClient;

class _Decor extends Mock implements DecorRepository;

Map<String, dynamic> _shop({
  int coins = 100,
  bool owned = false,
  Map<String, dynamic> wearing = const {'frame': null, 'table': null, 'celebration': null},
}) => {
  'coins': coins,
  'items': [
    {'key': 'frame-beads', 'kind': 'frame', 'name': 'Beads', 'price': 60, 'owned': owned},
    {'key': 'table-copper', 'kind': 'table', 'name': 'Copper tray', 'price': 180, 'owned': false},
    {'key': 'win-petals', 'kind': 'celebration', 'name': 'Petals', 'price': 90, 'owned': false},
    // From a later server: a frame this build has no drawing of, and a kind it does not know.
    {'key': 'frame-diamonds', 'kind': 'frame', 'name': 'Diamonds', 'price': 5, 'owned': false},
    {'key': 'hat-fez', 'kind': 'hat', 'name': 'Fez', 'price': 5, 'owned': false},
  ],
  'wearing': wearing,
};

const _frameOn = {'frame': 'frame-beads', 'table': null, 'celebration': null};

void main() {
  late _Decor repo;

  setUpAll(() => registerFallbackValue(const Decor(key: '')));
  setUp(() => repo = _Decor());

  Future<void> open(WidgetTester tester, Map<String, dynamic> shop) async {
    when(() => repo.shop()).thenAnswer((_) async => DecorShop.fromJson(shop));
    await pumpScreen(
      tester,
      const DecorShopScreen(),
      overrides: [decorRepositoryProvider.overrideWithValue(repo)],
    );
  }

  Future<void> tap(WidgetTester tester, String key) async {
    await tester.tap(find.byKey(ValueKey(key)));
    await settle(tester);
  }

  test('what this build cannot draw is not for sale in it', () {
    final shop = DecorShop.fromJson(_shop());
    expect([for (final d in shop.of(DecorKind.frame)) d.key], ['frame-beads']);
    expect(shop.items.last.kind, DecorKind.other);
    expect(shop.items.last.drawable, isFalse);
  });

  test('putting a thing on names its kind, and taking it off sends null', () async {
    final api = _MockApi();
    when(
      () => api.put<DecorShop>(
        any(),
        data: any(named: 'data'),
        parse: any(named: 'parse'),
      ),
    ).thenAnswer((_) async => const DecorShop());
    final decor = DecorShop.fromJson(_shop()).items.first;
    await DecorRepository(api).wear(decor, on: true);
    await DecorRepository(api).wear(decor, on: false);
    final sent = verify(
      () => api.put<DecorShop>(
        '/decor/wearing',
        data: captureAny(named: 'data'),
        parse: any(named: 'parse'),
      ),
    ).captured;
    expect(sent, [
      {'frame': 'frame-beads'},
      {'frame': null},
    ]);
  });

  testWidgets('a frame is bought with coins and is on at once', (tester) async {
    when(
      () => repo.buy('frame-beads'),
    ).thenAnswer((_) async => DecorShop.fromJson(_shop(coins: 40, owned: true, wearing: _frameOn)));
    await open(tester, _shop());
    expect(find.byKey(const ValueKey('decor-frame-diamonds')), findsNothing);

    await tap(tester, 'decor-frame-beads');
    expect(find.text('Get it for 60 coins'), findsOneWidget);
    await tap(tester, 'decor-go');

    verify(() => repo.buy('frame-beads')).called(1);
    expect(find.byKey(const ValueKey('decor-go')), findsNothing, reason: 'the sheet closed');
    expect(find.text('In use'), findsOneWidget);
    expect(find.text('40'), findsOneWidget);
  });

  testWidgets('too few coins says how many are missing, with nothing to pay with', (tester) async {
    await open(tester, _shop(coins: 50));
    await tap(tester, 'decor-table-copper');
    expect(find.textContaining('130 more coins'), findsOneWidget);
    expect(find.byKey(const ValueKey('decor-go')), findsNothing);
  });

  testWidgets('what is on is taken off, and is still owned', (tester) async {
    when(() => repo.wear(any(), on: false))
        .thenAnswer((_) async => DecorShop.fromJson(_shop(owned: true)));
    await open(tester, _shop(owned: true, wearing: _frameOn));
    await tap(tester, 'decor-frame-beads');
    await tester.tap(find.text('Take it off'));
    await settle(tester);
    final sent = verify(() => repo.wear(captureAny(), on: false)).captured.single as Decor;
    expect(sent.key, 'frame-beads');
    expect(find.text('Yours'), findsOneWidget);
    verifyNever(() => repo.buy(any()));
  });

  testWidgets('a refusal leaves the sheet open and the coins as they were', (tester) async {
    when(() => repo.buy(any())).thenThrow(
      const ApiHttpError(ErrorEnvelope(statusCode: 409, code: 'CONFLICT', message: 'Not now')),
    );
    await open(tester, _shop());
    await tap(tester, 'decor-frame-beads');
    await tap(tester, 'decor-go');
    expect(
      tester.widget<LammaButton>(find.byKey(const ValueKey('decor-go'))).onPressed,
      isNotNull,
      reason: 'it can be tried again',
    );
    expect(find.text('In use'), findsNothing);
    await tester.pump(const Duration(seconds: 6));
  });

  testWidgets("a frame is shown around the player's own picture", (tester) async {
    await open(tester, _shop());
    final face = tester.widget<UserAvatar>(
      find.descendant(
        of: find.byKey(const ValueKey('decor-frame-beads')),
        matching: find.byType(UserAvatar),
      ),
    );
    expect(face.frame, AvatarFrame.beads);
    expect(face.name, 'Mona Adel');
  });
}
