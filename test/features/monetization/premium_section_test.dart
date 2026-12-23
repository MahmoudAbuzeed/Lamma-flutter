import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:lamma/core/network/api_client.dart';
import 'package:lamma/core/network/paged.dart';
import 'package:lamma/core/router/routes.dart';
import 'package:lamma/core/theme/theme.dart';
import 'package:lamma/features/discover/data/discover_repository.dart';
import 'package:lamma/features/discover/presentation/discover_screens.dart';
import 'package:lamma/features/home/presentation/solo_home.dart';
import 'package:lamma/features/monetization/data/store_client.dart';
import 'package:lamma/features/monetization/data/subscription_repository.dart';
import 'package:lamma/features/monetization/presentation/paywall.dart';
import 'package:lamma/features/monetization/presentation/premium_section.dart';
import 'package:lamma/features/progress/data/progress_repository.dart';
import 'package:lamma/features/quiz/data/quiz_repository.dart';
import 'package:lamma/features/quiz/domain/quiz_card.dart';
import 'package:lamma/features/quiz/domain/quiz_enums.dart';
import 'package:mocktail/mocktail.dart';

import '../../helpers/fake_store_client.dart';
import '../../helpers/pump_screen.dart';
import '../../helpers/ui_fixtures.dart';

QuizCard _premium(String id, String title) => QuizCard(
  id: id,
  title: title,
  lang: 'en',
  format: QuizFormat.classic,
  plays: 12,
  estimatedSeconds: 120,
  isPremium: true,
);

final _packs = [_premium('x1', 'Golden age films'), _premium('x2', 'World cup finals')];

const _free = Entitlements();
const _freeOffered = Entitlements(providers: ['REVENUECAT']);
const _launch = Entitlements(
  capabilities: {Capability.premiumPacks: true},
  launchPerks: [Capability.premiumPacks],
);
const _pro = Entitlements(planSlug: 'pro', capabilities: {Capability.premiumPacks: true});

const _catalogue = Catalogue(
  plans: [
    Plan(slug: 'free', name: 'Free'),
    Plan(slug: 'pro', name: 'Pro', price: 79, monthlyProductId: 'pro_monthly'),
  ],
);

class _Server extends Fake implements SubscriptionRepository {
  _Server(this.plan);

  final Entitlements plan;

  @override
  Future<Entitlements> me() async => plan;

  @override
  Future<Catalogue> catalogue() async => _catalogue;
}

class _Discover extends Mock implements DiscoverRepository;

class _Api extends Mock implements ApiClient;

/// The plan as the server reads it, and the store when it is open to the account.
List<Object> _plan(Entitlements plan, {bool store = false}) => [
  subscriptionRepositoryProvider.overrideWithValue(_Server(plan)),
  if (store) storeClientProvider.overrideWithValue(FakeStoreClient()),
];

final _home = [
  discoverFeedProvider.overrideWith((ref) async => feedFixture),
  topicsPreviewProvider.overrideWith((ref) async => const <QuizCard>[]),
  dailyProvider.overrideWith((ref) async => dailyFixture),
  progressProvider.overrideWith((ref) async => progressFixture),
  playHistoryProvider.overrideWith((ref) async => historyFixture()),
  modesProvider().overrideWith((ref) async => officialModesFixture),
];

void main() {
  test('the topics list leaves premium packs to their own section', () async {
    final api = _Api();
    when(
      () => api.get<Paged<QuizCard>>(
        any(),
        parse: any(named: 'parse'),
        query: any(named: 'query'),
      ),
    ).thenAnswer((_) async => const Paged<QuizCard>(items: []));
    await DiscoverRepository(api).topics(lang: 'ar-EG');
    final query = verify(
      () => api.get<Paged<QuizCard>>(
        '/quizzes',
        parse: any(named: 'parse'),
        query: captureAny(named: 'query'),
      ),
    ).captured.single;
    expect(query, containsPair('tag', 'topic'));
    expect(query, containsPair('premium', 'false'));
  });

  test(
    'the premium list asks for premium packs only, most played first, in every language',
    () async {
      final api = _Api();
      when(
        () => api.get<Paged<QuizCard>>(
          any(),
          parse: any(named: 'parse'),
          query: any(named: 'query'),
        ),
      ).thenAnswer((_) async => const Paged<QuizCard>(items: []));
      await DiscoverRepository(api).premium(cursor: 'c1');
      final query = verify(
        () => api.get<Paged<QuizCard>>(
          '/quizzes',
          parse: any(named: 'parse'),
          query: captureAny(named: 'query'),
        ),
      ).captured.single;
      expect(query, {'premium': 'true', 'sort': 'popular', 'cursor': 'c1', 'limit': 20});
    },
  );

  test('the sections hold every pack while they are few, the new ones first', () async {
    final repo = _Discover();
    when(
      () => repo.premium(
        formats: any(named: 'formats'),
        limit: any(named: 'limit'),
        newest: true,
      ),
    ).thenAnswer((_) async => Paged(items: _packs));
    final container = ProviderContainer(
      overrides: [discoverRepositoryProvider.overrideWithValue(repo)],
    );
    addTearDown(container.dispose);
    expect(await container.read(premiumPreviewProvider.future), _packs);
    expect(await container.read(premiumPicksProvider().future), _packs);
    verify(() => repo.premium(limit: 30, newest: true)).called(1);
    verify(() => repo.premium(limit: 50, newest: true)).called(1);
  });

  group('Home', () {
    Future<NavLog> pumpHome(WidgetTester tester, List<QuizCard> premium, List<Object> plan) =>
        pumpScreen(
          tester,
          const CustomScrollView(slivers: [SoloHome()]),
          overrides: [
            ..._home,
            premiumPreviewProvider.overrideWith((ref) async => premium),
            ...plan,
          ],
        );

    testWidgets('has a premium section with the packs, and "See all" opens every one', (
      tester,
    ) async {
      final nav = await pumpHome(tester, _packs, _plan(_free));
      expect(find.text('Premium'), findsOneWidget);
      expect(find.text('Golden age films'), findsOneWidget);
      expect(find.text('World cup finals'), findsOneWidget);
      await tester.tap(
        find.descendant(of: find.byType(PremiumRail), matching: find.text('See all')),
      );
      await settle(tester);
      expect(nav, [Routes.premium]);
    });

    testWidgets('has no premium section while there are no premium packs', (tester) async {
      await pumpHome(tester, const [], _plan(_free));
      expect(find.byType(PremiumRail), findsNothing);
      expect(find.text('Premium'), findsNothing);
    });

    testWidgets('says under the section what premium packs are to this player', (tester) async {
      await pumpHome(tester, _packs, _plan(_pro));
      expect(find.text('All of it is open to you'), findsOneWidget);
    });

    testWidgets('says they are free for now while they are open to everyone', (tester) async {
      await pumpHome(tester, _packs, _plan(_launch));
      expect(find.text('Launch gift: all of it is free for now'), findsOneWidget);
      expect(find.byIcon(LammaIcons.lock), findsNothing);
    });

    testWidgets('a pack says how often it was played, or that it is new', (tester) async {
      await pumpHome(tester, [_packs.first, _packs.last.copyWith(plays: 0)], _plan(_launch));
      final rail = find.byType(PremiumRail);
      expect(find.descendant(of: rail, matching: find.text('12 plays')), findsOneWidget);
      expect(find.descendant(of: rail, matching: find.text('New')), findsOneWidget);
    });

    testWidgets('offers no subscription to an account the store is closed to', (tester) async {
      await pumpHome(tester, _packs, _plan(_freeOffered));
      expect(find.text('Not open to your account yet'), findsOneWidget);
      expect(find.textContaining('Subscribe'), findsNothing);
    });

    testWidgets('offers the subscription while the store is open to the account', (tester) async {
      await pumpHome(tester, _packs, _plan(_freeOffered, store: true));
      expect(find.text('Subscribe to open all of it'), findsOneWidget);
    });
  });

  testWidgets('Discover has the premium section too', (tester) async {
    await pumpScreen(
      tester,
      const DiscoverTab(),
      overrides: [
        discoverFeedProvider.overrideWith((ref) async => feedFixture),
        categoriesProvider.overrideWith((ref) async => categoriesFixture),
        premiumPreviewProvider.overrideWith((ref) async => _packs),
        ..._plan(_free),
      ],
    );
    expect(find.byType(PremiumRail), findsOneWidget);
    expect(find.text('Golden age films'), findsOneWidget);
  });

  group('the premium screen', () {
    late _Discover repo;

    setUp(() {
      repo = _Discover();
      when(
        () => repo.premium(
          cursor: any(named: 'cursor'),
          limit: any(named: 'limit'),
        ),
      ).thenAnswer((_) async => Paged(items: _packs));
    });

    Future<void> pumpPremium(WidgetTester tester, List<Object> plan, {Locale locale = en}) =>
        pumpScreen(
          tester,
          const PremiumScreen(),
          locale: locale,
          overrides: [discoverRepositoryProvider.overrideWithValue(repo), ...plan],
        );

    testWidgets('lists every premium pack, with a lock on each for a plan that does not open '
        'them, and no way to buy while the store is closed', (tester) async {
      await pumpPremium(tester, _plan(_freeOffered));
      expect(find.text('Golden age films'), findsOneWidget);
      expect(find.text('World cup finals'), findsOneWidget);
      expect(find.text('Not open to your account yet'), findsOneWidget);
      expect(find.text('Unlock premium'), findsNothing);
      for (final word in ['Subscribe', 'Pro', 'plan']) {
        expect(find.textContaining(word), findsNothing, reason: word);
      }
    });

    testWidgets('offers the paywall while the store is open to the account', (tester) async {
      await pumpPremium(tester, _plan(_freeOffered, store: true));
      expect(find.text('Subscribe to open all of it'), findsOneWidget);
      await tester.tap(find.text('Unlock premium'));
      await settle(tester);
      expect(find.byType(Paywall), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('says they are all open to a plan that opens them', (tester) async {
      await pumpPremium(tester, _plan(_pro));
      expect(find.text('All of it is open to you'), findsOneWidget);
      expect(find.text('Unlock premium'), findsNothing);
    });

    testWidgets('reads the next page as the list is scrolled', (tester) async {
      when(
        () => repo.premium(
          cursor: any(named: 'cursor'),
          limit: any(named: 'limit'),
        ),
      ).thenAnswer((i) async {
        final cursor = i.namedArguments[#cursor] as String?;
        return cursor == null
            ? Paged(items: _packs, nextCursor: 'x2')
            : Paged(items: [_premium('x3', 'Desert classics')]);
      });
      await pumpPremium(tester, _plan(_free));
      expect(find.text('Desert classics'), findsNothing);
      await tester.drag(find.byType(CustomScrollView), const Offset(0, -300));
      await settle(tester);
      expect(find.text('Desert classics'), findsOneWidget);
      verify(() => repo.premium(cursor: 'x2', limit: PremiumScreen.pageSize)).called(1);
    });

    testWidgets('says so when there is nothing premium', (tester) async {
      when(
        () => repo.premium(
          cursor: any(named: 'cursor'),
          limit: any(named: 'limit'),
        ),
      ).thenAnswer((_) async => const Paged<QuizCard>(items: []));
      await pumpPremium(tester, _plan(_free));
      expect(find.text('Nothing premium yet'), findsOneWidget);
    });

    testWidgets('speaks Egyptian Arabic', (tester) async {
      await pumpPremium(tester, _plan(_freeOffered), locale: arEG);
      expect(find.text('المحتوى المميز'), findsOneWidget);
      expect(find.text('مش مفتوح لحسابك دلوقتي'), findsOneWidget);
    });
  });
}
