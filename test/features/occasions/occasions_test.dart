import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lamma/core/flags/feature_flags.dart';
import 'package:lamma/core/l10n/l10n.dart';
import 'package:lamma/core/network/api_client.dart';
import 'package:lamma/core/network/api_exception.dart';
import 'package:lamma/core/network/error_codes.dart';
import 'package:lamma/core/network/error_envelope.dart';
import 'package:lamma/core/providers/core_providers.dart';
import 'package:lamma/core/router/routes.dart';
import 'package:lamma/features/monetization/data/purchase_controller.dart';
import 'package:lamma/features/monetization/data/store_client.dart';
import 'package:lamma/features/monetization/data/subscription_repository.dart';
import 'package:lamma/features/occasions/data/occasions_repository.dart';
import 'package:lamma/features/occasions/domain/occasion.dart';
import 'package:lamma/features/occasions/presentation/occasion_look.dart';
import 'package:lamma/features/occasions/presentation/occasion_screen.dart';
import 'package:lamma/features/party_packs/data/party_packs.dart';
import 'package:lamma/features/party_packs/presentation/my_packs_screen.dart';
import 'package:lamma/features/quiz/domain/quiz_card.dart';
import 'package:lamma/features/rooms/data/room_controller.dart';
import 'package:lamma/features/rooms/domain/room_models.dart';
import 'package:lamma/shared/widgets/widgets.dart';
import 'package:mocktail/mocktail.dart';

import '../../helpers/fake_store_client.dart';
import '../../helpers/pump_screen.dart';

class _MockApi extends Mock implements ApiClient;

class _Occasions extends Mock implements OccasionsRepository;

class _Plan extends Fake implements SubscriptionRepository {
  _Plan({this.providers = const []});

  final List<String> providers;

  @override
  Future<Entitlements> me() async => Entitlements(providers: providers);

  @override
  Future<Catalogue> catalogue() async => const Catalogue(
    kits: [KitOffer(slug: 'occasion-kit', productId: 'occasion_kit')],
  );
}

class _Room extends RoomController {
  _Room(this.occasion);

  final Occasion? occasion;

  @override
  RoomSession build(String roomId) => RoomSession(
    status: RoomStatus.joined,
    state: RoomState(
      room: const Room(id: 'r1', code: '123456'),
      occasion: occasion,
    ),
  );
}

const _sara = Occasion(quizId: 'p1', occasion: OccasionKind.birthday, name: 'Sara');

void main() {
  late _Occasions repo;

  setUpAll(() {
    registerFallbackValue(OccasionKind.birthday);
    registerFallbackValue(Uint8List(0));
  });
  setUp(() => repo = _Occasions());

  void answers(Occasion Function() answer) => when(
    () => repo.dress(
      any(),
      kind: any(named: 'kind'),
      name: any(named: 'name'),
      photoId: any(named: 'photoId'),
      dropPhoto: any(named: 'dropPhoto'),
    ),
  ).thenAnswer((_) async => answer());

  Future<NavLog> open(
    WidgetTester tester,
    OccasionKits kits, {
    FakeStoreClient? store,
    List<String> providers = const [],
  }) {
    when(() => repo.mine()).thenAnswer((_) async => kits);
    return pumpScreen(
      tester,
      const OccasionScreen(quizId: 'p1'),
      overrides: [
        occasionsRepositoryProvider.overrideWithValue(repo),
        flagProvider(FlagKeys.occasionKit).overrideWithValue(true),
        storePlatformProvider.overrideWithValue(StorePlatform.ios),
        storeClientProvider.overrideWithValue(
          store ?? FakeStoreClient(prices: {'occasion_kit': 'EGP 99.99'}),
        ),
        subscriptionRepositoryProvider.overrideWithValue(_Plan(providers: providers)),
        purchaseConfirmWaitsProvider.overrideWithValue(const [Duration.zero]),
      ],
    );
  }

  test('a picture is left alone, changed or taken off, each said its own way', () async {
    final api = _MockApi();
    when(
      () => api.put<Occasion>(
        any(),
        data: any(named: 'data'),
        parse: any(named: 'parse'),
      ),
    ).thenAnswer((_) async => _sara);
    final it = OccasionsRepository(api);
    await it.dress('p1', kind: OccasionKind.wedding, name: 'Sara');
    await it.dress('p1', kind: OccasionKind.wedding, name: 'Sara', photoId: 'a1');
    await it.dress('p1', kind: OccasionKind.wedding, name: 'Sara', dropPhoto: true);
    final sent = verify(
      () => api.put<Occasion>(
        '/occasions/p1',
        data: captureAny(named: 'data'),
        parse: any(named: 'parse'),
      ),
    ).captured;
    expect(sent, [
      {'occasion': 'wedding', 'name': 'Sara'},
      {'occasion': 'wedding', 'name': 'Sara', 'photoId': 'a1'},
      {'occasion': 'wedding', 'name': 'Sara', 'photoId': null},
    ]);
  });

  test('a day this build does not know is a gathering', () {
    final o = Occasion.fromJson(const {'quizId': 'p1', 'occasion': 'eid', 'name': 'Sara'});
    expect(o.occasion, OccasionKind.gathering);
  });

  testWidgets('a pack is dressed with a kit: whose day, and which', (tester) async {
    answers(() => _sara);
    await open(tester, const OccasionKits(available: 1));
    expect(find.textContaining('Uses one of your 1'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('occasion-graduation')));
    await tester.enterText(find.byType(EditableText), '  Sara ');
    await settle(tester);
    expect(
      tester.widget<OccasionBanner>(find.byType(OccasionBanner)).occasion.occasion,
      OccasionKind.graduation,
    );
    expect(find.text("Sara's graduation"), findsOneWidget, reason: 'the room as it will look');

    await tester.tap(find.byKey(const ValueKey('occasion-save')));
    await settle(tester);
    verify(() => repo.dress('p1', kind: OccasionKind.graduation, name: 'Sara')).called(1);
    await tester.pump(const Duration(seconds: 6));
  });

  testWidgets('a name is asked for before anything is used', (tester) async {
    answers(() => _sara);
    await open(tester, const OccasionKits(available: 1));
    await tester.tap(find.byKey(const ValueKey('occasion-save')));
    await settle(tester);
    verifyNever(
      () => repo.dress(
        any(),
        kind: any(named: 'kind'),
        name: any(named: 'name'),
        photoId: any(named: 'photoId'),
        dropPhoto: any(named: 'dropPhoto'),
      ),
    );
    await tester.pump(const Duration(seconds: 6));
  });

  testWidgets('a pack already dressed is changed without another kit', (tester) async {
    await open(tester, const OccasionKits(packs: [_sara]));
    expect(find.text("Sara's birthday"), findsOneWidget);
    expect(find.text('Save'), findsOneWidget);
    expect(find.textContaining('Uses one of your'), findsNothing);
    expect(find.byKey(const ValueKey('occasion-buy')), findsNothing);
  });

  testWidgets('the last kit used on another phone turns the button into the way to buy', (
    tester,
  ) async {
    when(
      () => repo.dress(
        any(),
        kind: any(named: 'kind'),
        name: any(named: 'name'),
        photoId: any(named: 'photoId'),
        dropPhoto: any(named: 'dropPhoto'),
      ),
    ).thenThrow(
      const ApiHttpError(
        ErrorEnvelope(statusCode: 403, code: ErrorCodes.occasionKitNeeded, message: 'No kit'),
      ),
    );
    await open(tester, const OccasionKits(available: 1));
    when(() => repo.mine()).thenAnswer((_) async => const OccasionKits());
    await tester.enterText(find.byType(EditableText), 'Sara');
    await tester.tap(find.byKey(const ValueKey('occasion-save')));
    await settle(tester);
    expect(find.byKey(const ValueKey('occasion-save')), findsNothing);
    expect(find.byKey(const ValueKey('occasion-none')), findsOneWidget);
    expect(find.text("Sara's birthday"), findsOneWidget, reason: 'what was written stays');
    await tester.pump(const Duration(seconds: 6));
  });

  testWidgets("with no kit, the store's own price is on the button", (tester) async {
    final store = FakeStoreClient(prices: {'occasion_kit': 'EGP 99.99'});
    await open(tester, const OccasionKits(), store: store, providers: const ['REVENUECAT']);
    expect(find.text('Get the kit for EGP 99.99'), findsOneWidget);
    when(() => repo.mine()).thenAnswer((_) async => const OccasionKits(available: 1));
    await tester.tap(find.byKey(const ValueKey('occasion-buy')));
    await settle(tester);
    expect(store.calls, contains('buy:occasion_kit'));
    expect(find.byKey(const ValueKey('occasion-save')), findsOneWidget);
  });

  testWidgets('nothing is for sale, and no price said, where the store is closed', (tester) async {
    await open(tester, const OccasionKits());
    expect(find.byKey(const ValueKey('occasion-none')), findsOneWidget);
    expect(find.byKey(const ValueKey('occasion-buy')), findsNothing);
    expect(find.textContaining('EGP'), findsNothing);
  });

  for (final locale in [en, arEG, const Locale('ar')]) {
    testWidgets('every day is named in a room, and in no other ($locale)', (tester) async {
      final l10n = await L10n.delegate.load(locale);
      for (final kind in OccasionKind.values) {
        expect(kind.line(l10n, 'Sara'), contains('Sara'));
        expect(kind.label(l10n), isNotEmpty);
      }
      await pumpScreen(
        tester,
        const RoomOccasionBanner(roomId: 'r1'),
        locale: locale,
        overrides: [roomControllerProvider('r1').overrideWith(() => _Room(_sara))],
      );
      expect(find.text(OccasionKind.birthday.line(l10n, 'Sara')), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('an ordinary room has no banner', (tester) async {
    await pumpScreen(
      tester,
      const RoomOccasionBanner(roomId: 'r1'),
      overrides: [roomControllerProvider('r1').overrideWith(() => _Room(null))],
    );
    expect(find.byType(OccasionBanner), findsNothing);
  });

  group('on my packs', () {
    QuizCard pack(String id, String status) => QuizCard(
      id: id,
      title: 'Pack $id',
      itemCount: 10,
      status: status,
      publishedVersion: status == 'DRAFT' ? null : 1,
    );

    Future<NavLog> packs(WidgetTester tester, List<QuizCard> mine, {bool on = true}) {
      when(() => repo.mine()).thenAnswer((_) async => const OccasionKits(packs: [_sara]));
      return pumpScreen(
        tester,
        const MyPacksScreen(),
        overrides: [
          occasionsRepositoryProvider.overrideWithValue(repo),
          flagProvider(FlagKeys.occasionKit).overrideWithValue(on),
          myPacksProvider.overrideWith((ref) async => mine),
        ],
      );
    }

    testWidgets('the kit is offered, and asks which pack it is for', (tester) async {
      final nav = await packs(tester, [pack('p1', 'PRIVATE'), pack('p2', 'DRAFT')]);
      await tester.tap(find.byKey(const ValueKey('occasion-entry')));
      await settle(tester);
      await tester.tap(find.widgetWithText(LammaListRow, 'Pack p2'));
      await settle(tester);
      expect(nav, [Routes.occasion('p2')]);
    });

    testWidgets('with no pack yet, one is made first', (tester) async {
      final nav = await packs(tester, const []);
      await tester.tap(find.byKey(const ValueKey('occasion-entry')));
      await settle(tester);
      expect(nav, [Routes.packNew]);
      await tester.pump(const Duration(seconds: 6));
    });

    testWidgets('nothing of it while it is switched off', (tester) async {
      await packs(tester, [pack('p1', 'PRIVATE')], on: false);
      expect(find.byKey(const ValueKey('occasion-entry')), findsNothing);
      verifyNever(() => repo.mine());
    });
  });
}
