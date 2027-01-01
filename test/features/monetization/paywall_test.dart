import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:lamma/core/providers/core_providers.dart';
import 'package:lamma/features/monetization/data/purchase_controller.dart';
import 'package:lamma/features/monetization/data/store_client.dart';
import 'package:lamma/features/monetization/data/subscription_repository.dart';
import 'package:lamma/features/monetization/domain/store_models.dart';
import 'package:lamma/features/monetization/presentation/paywall.dart';
import 'package:lamma/features/monetization/presentation/plans_screen.dart';
import 'package:lamma/features/profile/presentation/settings_screen.dart';
import 'package:lamma/features/rooms/data/rooms_repository.dart';
import 'package:lamma/features/rooms/presentation/create_room_screen.dart';
import 'package:lamma/shared/widgets/widgets.dart';
import 'package:mocktail/mocktail.dart';
import 'package:package_info_plus/package_info_plus.dart';

import '../../helpers/fake_store_client.dart';
import '../../helpers/pump_screen.dart';

const _catalogue = Catalogue(
  plans: [
    Plan(slug: 'free', name: 'Free'),
    Plan(
      slug: 'pro',
      name: 'Pro',
      price: 79,
      features: ['Rooms with no player limit', 'Creator analytics 📈'],
      monthlyProductId: 'pro_monthly',
      annualProductId: 'pro_annual',
    ),
  ],
  passes: [
    PassOffer(slug: 'pass-3d', name: '3-day pass', days: 3, productId: 'pass_3d'),
    PassOffer(slug: 'pass-7d', name: '7-day pass', days: 7, productId: 'pass_7d'),
  ],
);

const _prices = {'pass_3d': 'EGP 24.99', 'pro_monthly': 'EGP 79.99', 'pro_annual': 'EGP 799.99'};

const _offered = Entitlements(providers: ['REVENUECAT']);

Entitlements _pro({bool renews = true}) => Entitlements(
  planSlug: 'pro',
  providers: const ['REVENUECAT'],
  subscription: {
    'paidAccess': true,
    'status': renews ? 'ACTIVE' : 'CANCELLED',
    'provider': 'REVENUECAT',
    'billingCycle': 'MONTHLY',
    'accessUntil': '2027-01-10T10:00:00.000Z',
  },
);

/// Answers the plan it was given until [paid] is set.
class _Server extends Fake implements SubscriptionRepository {
  Entitlements plan = _offered;

  @override
  Future<Entitlements> me() async => plan;

  @override
  Future<Entitlements> sync() async => plan;

  @override
  Future<Catalogue> catalogue() async => _catalogue;
}

class _Rooms extends Mock implements RoomsRepository;

List<dynamic> _overrides(
  FakeStoreClient store,
  _Server server, {
  StorePlatform platform = StorePlatform.ios,
}) => [
  storePlatformProvider.overrideWithValue(platform),
  storeClientProvider.overrideWithValue(store),
  subscriptionRepositoryProvider.overrideWithValue(server),
  purchaseConfirmWaitsProvider.overrideWithValue(const [Duration.zero]),
];

Widget _page(Widget child) =>
    SingleChildScrollView(padding: const EdgeInsets.all(16), child: child);

void main() {
  late FakeStoreClient store;
  late _Server server;

  setUp(() {
    store = FakeStoreClient(prices: _prices);
    server = _Server();
  });

  Future<void> pumpPaywall(
    WidgetTester tester, {
    Locale locale = en,
    StorePlatform platform = StorePlatform.ios,
  }) => pumpScreen(
    tester,
    _page(const Paywall(source: PaywallSource.settings)),
    locale: locale,
    overrides: _overrides(store, server, platform: platform),
  );

  group('the paywall', () {
    for (final locale in [en, arEG]) {
      testWidgets('lays out with the store prices (${locale.toLanguageTag()})', (tester) async {
        await pumpPaywall(tester, locale: locale);
        expect(tester.takeException(), isNull);
        expectNoEmojiText(tester);
        expect(find.byType(GlassPane), findsOneWidget);
        expect(find.text('EGP 24.99'), findsOneWidget);
      });
    }

    testWidgets('says what the plan gives and sells only what the store sells here', (
      tester,
    ) async {
      await pumpPaywall(tester);
      expect(find.text('Pro'), findsOneWidget);
      expect(find.text('The host pays. Everyone at the table plays free.'), findsOneWidget);
      expect(find.text('Rooms with no player limit'), findsOneWidget);
      expect(find.text('3-day pass'), findsOneWidget);
      expect(find.text('7-day pass'), findsNothing, reason: 'the store has no such product');
      expect(find.text('EGP 79.99 / month'), findsOneWidget);
      expect(find.text('EGP 799.99 / year'), findsOneWidget);
      expect(find.textContaining('79 EGP'), findsNothing, reason: 'never a price of our own');
      expect(store.calls, contains('identify:u1'));
    });

    testWidgets('leads with a pass, paid once, and says a subscription renews', (tester) async {
      await pumpPaywall(tester);
      expect(find.text('Get the pass'), findsOneWidget);
      expect(find.text('One payment. No renewal.'), findsOneWidget);

      await tester.tap(find.text('Monthly'));
      await settle(tester);
      expect(find.text('Subscribe'), findsOneWidget);
      expect(
        find.text('Renews automatically until you cancel it in your App Store settings.'),
        findsOneWidget,
      );
    });

    testWidgets('on Android it names Google Play and the Google account', (tester) async {
      await pumpPaywall(tester, platform: StorePlatform.android);
      await tester.tap(find.text('Monthly'));
      await settle(tester);
      expect(find.textContaining('in your Google Play settings'), findsOneWidget);
      await tester.tap(find.text('Restore purchases'));
      await settle(tester);
      expect(find.text('Nothing to restore on this Google account.'), findsOneWidget);
      expect(find.textContaining('Apple'), findsNothing);
      expect(find.textContaining('App Store'), findsNothing);
    });

    testWidgets('buys the chosen product and says so once the server shows it', (tester) async {
      await pumpPaywall(tester);
      await tester.tap(find.text('Yearly'));
      await settle(tester);
      server.plan = _pro();
      await tester.tap(find.text('Subscribe'));
      await settle(tester);
      expect(store.calls, contains('buy:pro_annual'));
      expect(find.text('Pro is on. Enjoy!'), findsOneWidget);
    });

    testWidgets('a payment the server has not shown yet is said to be on its way', (tester) async {
      await pumpPaywall(tester);
      await tester.tap(find.text('Get the pass'));
      await settle(tester);
      expect(store.calls, contains('buy:pass_3d'));
      expect(find.text('Payment received. It will turn on in a moment.'), findsOneWidget);
      expect(find.text('Pro is on. Enjoy!'), findsNothing);
    });

    testWidgets('a failed purchase says so, a cancelled one says nothing', (tester) async {
      await pumpPaywall(tester);
      store.outcome = PurchaseOutcome.cancelled;
      await tester.tap(find.text('Get the pass'));
      await settle(tester);
      expect(find.textContaining('did not go through'), findsNothing);

      store.outcome = PurchaseOutcome.failed;
      await tester.tap(find.text('Get the pass'));
      await settle(tester);
      expect(find.text('The purchase did not go through. Try again.'), findsOneWidget);
    });

    testWidgets('restores, and says when there is nothing to restore', (tester) async {
      await pumpPaywall(tester);
      await tester.tap(find.text('Restore purchases'));
      await settle(tester);
      expect(store.calls, contains('restore'));
      expect(find.text('Nothing to restore on this Apple account.'), findsOneWidget);
    });

    testWidgets('with no product from the store it offers nothing to buy, only a restore', (
      tester,
    ) async {
      store.prices = {};
      await pumpPaywall(tester);
      expect(find.text("The store can't be reached right now."), findsOneWidget);
      expect(find.text('Get the pass'), findsNothing);
      expect(find.text('Subscribe'), findsNothing);
      expect(find.text('Restore purchases'), findsOneWidget);
    });
  });

  group('the plans screen', () {
    testWidgets('shows a subscriber their plan and its renewal, and sells nothing more', (
      tester,
    ) async {
      server.plan = _pro();
      await pumpScreen(tester, const PlansScreen(), overrides: _overrides(store, server));
      expect(find.text('Your plan'), findsOneWidget);
      expect(find.text('Renews on Jan 10, 2027'), findsOneWidget);
      expect(find.text('Manage subscription'), findsOneWidget);
      expect(find.text('Subscribe'), findsNothing);
      expect(find.text('Get the pass'), findsNothing);
    });

    testWidgets('a subscription that will not renew shows its end and can be bought again', (
      tester,
    ) async {
      server.plan = _pro(renews: false);
      await pumpScreen(tester, const PlansScreen(), overrides: _overrides(store, server));
      expect(find.text('Until Jan 10, 2027'), findsOneWidget);
      expect(find.text('Manage subscription'), findsOneWidget);
      expect(find.text('Get the pass'), findsOneWidget);
    });
  });

  group('the ways in exist only while the store is open to the account', () {
    final settingsData = [
      packageInfoProvider.overrideWith(
        (ref) async => PackageInfo(
          appName: 'Lamma',
          packageName: 'app.lamma',
          version: '1.2.3',
          buildNumber: '7',
        ),
      ),
    ];

    testWidgets('Settings has a Plans row for an account the server offers the store to', (
      tester,
    ) async {
      final nav = await pumpScreen(
        tester,
        const SettingsScreen(),
        overrides: [...settingsData, ..._overrides(store, server)],
      );
      await tester.tap(find.text('Plans'));
      await settle(tester);
      expect(nav, contains('/plans'));
    });

    testWidgets(
      'Settings has no Plans row otherwise: closed by the server, or no store in the build',
      (tester) async {
        server.plan = const Entitlements();
        await pumpScreen(
          tester,
          const SettingsScreen(),
          overrides: [...settingsData, ..._overrides(store, server)],
        );
        expect(find.text('Plans'), findsNothing);
        expect(store.calls.where((c) => c.startsWith('identify')), isEmpty);
      },
    );

    testWidgets('no store in the build: nothing is offered whatever the server says', (
      tester,
    ) async {
      store.available = false;
      await pumpScreen(
        tester,
        const SettingsScreen(),
        overrides: [...settingsData, ..._overrides(store, server)],
      );
      expect(find.text('Plans'), findsNothing);
    });

    testWidgets(
      'the room size row leads to the paywall at the cap, and only says the cap otherwise',
      (tester) async {
        await pumpScreen(
          tester,
          const CreateRoomScreen(),
          overrides: [
            roomsRepositoryProvider.overrideWithValue(_Rooms()),
            ..._overrides(store, server),
          ],
        );
        await tester.tap(find.text('Up to 8 players. More with Pro'));
        await settle(tester);
        expect(find.text('The host pays. Everyone at the table plays free.'), findsOneWidget);
      },
    );

    testWidgets('with the store closed the row says the cap and leads nowhere', (tester) async {
      server.plan = const Entitlements();
      await pumpScreen(
        tester,
        const CreateRoomScreen(),
        overrides: [
          roomsRepositoryProvider.overrideWithValue(_Rooms()),
          ..._overrides(store, server),
        ],
      );
      expect(find.text('Up to 8 players'), findsOneWidget);
      expect(find.textContaining('Pro'), findsNothing);
      await tester.tap(find.text('Up to 8 players'));
      await settle(tester);
      expect(find.text('The host pays. Everyone at the table plays free.'), findsNothing);
    });

    testWidgets('showPaywall does nothing while the store is closed', (tester) async {
      server.plan = const Entitlements();
      late bool bought;
      await pumpScreen(
        tester,
        Consumer(
          builder: (context, ref, _) => TextButton(
            onPressed: () async =>
                bought = await showPaywall(context, ref, source: PaywallSource.aiDraft),
            child: const Text('open'),
          ),
        ),
        overrides: _overrides(store, server),
      );
      await tester.tap(find.text('open'));
      await settle(tester);
      expect(bought, isFalse);
      expect(find.byType(Paywall), findsNothing);
    });
  });
}
