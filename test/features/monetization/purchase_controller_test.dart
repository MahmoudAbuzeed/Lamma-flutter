import 'package:flutter_test/flutter_test.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:lamma/core/analytics/analytics_service.dart';
import 'package:lamma/core/auth/auth_state.dart';
import 'package:lamma/core/flags/feature_flags.dart';
import 'package:lamma/core/network/api_exception.dart';
import 'package:lamma/core/providers/core_providers.dart';
import 'package:lamma/core/storage/prefs.dart';
import 'package:lamma/features/monetization/data/purchase_controller.dart';
import 'package:lamma/features/monetization/data/store_client.dart';
import 'package:lamma/features/monetization/data/subscription_repository.dart';
import 'package:lamma/features/monetization/domain/store_models.dart';
import 'package:lamma/features/occasions/data/occasions_repository.dart';
import 'package:lamma/features/occasions/domain/occasion.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../helpers/fake_store_client.dart';
import '../../helpers/pump_screen.dart';

const _offered = ['REVENUECAT'];
const _free = Entitlements(providers: _offered);

Entitlements _paid({required int days, bool renews = false}) => Entitlements(
  planSlug: 'pro',
  providers: _offered,
  subscription: {
    'paidAccess': true,
    'status': 'ACTIVE',
    'provider': 'REVENUECAT',
    'billingCycle': renews ? 'MONTHLY' : 'DAYS',
    'accessUntil': DateTime.utc(2027).add(Duration(days: days)).toIso8601String(),
  },
);

/// The server's answers, in the order they are asked for; the last one repeats.
/// An [ApiException] among them is thrown.
class _Server extends Fake implements SubscriptionRepository {
  _Server(this.answers);

  final List<Object> answers;
  final calls = <String>[];

  Future<Entitlements> _next(String call) async {
    calls.add(call);
    final answer = answers.length > 1 ? answers.removeAt(0) : answers.single;
    if (answer is Entitlements) return answer;
    throw answer as ApiException;
  }

  @override
  Future<Entitlements> me() => _next('me');

  @override
  Future<Entitlements> sync() => _next('sync');

  @override
  Future<Catalogue> catalogue() async => const Catalogue(
    plans: [
      Plan(slug: 'free', name: 'Free'),
      Plan(slug: 'pro', name: 'Pro', price: 79, monthlyProductId: 'pro_monthly'),
    ],
    passes: [
      PassOffer(slug: 'pass-3d', name: '3-day pass', days: 3, productId: 'pass_3d'),
      PassOffer(slug: 'pass-7d', name: '7-day pass', days: 7, productId: 'pass_7d'),
      PassOffer(slug: 'pass-14d', name: '14-day pass', days: 14),
    ],
  );
}

class _Events extends Fake implements AnalyticsService {
  final sent = <String>[];

  @override
  void track(String name, {Map<String, dynamic>? props}) =>
      sent.add('$name ${props?['outcome'] ?? props?['product'] ?? ''}'.trim());
}

class _Purchase {
  _Purchase._(this.container, this.store, this.server, this.events, this.prefs);

  static Future<_Purchase> start({
    required List<Object> server,
    Entitlements before = _free,
    FakeStoreClient? store,
    bool signedIn = true,
    _Kits? kits,
  }) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await Prefs.load();
    final fakeStore = store ?? FakeStoreClient();
    final fakeServer = _Server([before, ...server]);
    final events = _Events();
    final container = ProviderContainer(
      overrides: [
        prefsProvider.overrideWithValue(prefs),
        authControllerProvider.overrideWith(
          () => FixedAuth(signedIn ? memberAuth() : const SignedOut()),
        ),
        gameSocketProvider.overrideWithValue(null),
        analyticsProvider.overrideWithValue(events),
        storeClientProvider.overrideWithValue(fakeStore),
        subscriptionRepositoryProvider.overrideWithValue(fakeServer),
        purchaseConfirmWaitsProvider.overrideWithValue(List.filled(7, Duration.zero)),
        if (kits != null) ...[
          occasionsRepositoryProvider.overrideWithValue(kits),
          flagProvider(FlagKeys.occasionKit).overrideWithValue(true),
        ],
      ],
    );
    addTearDown(container.dispose);
    // The plan as it stood before the paywall opened.
    container.listen(entitlementsProvider, (_, _) {});
    container.listen(purchaseControllerProvider, (_, _) {});
    await container.read(entitlementsProvider.future);
    fakeServer.calls.clear();
    return _Purchase._(container, fakeStore, fakeServer, events, prefs);
  }

  final ProviderContainer container;
  final FakeStoreClient store;
  final _Server server;
  final _Events events;
  final Prefs prefs;

  PurchaseState get state => container.read(purchaseControllerProvider);
  PurchaseController get controller => container.read(purchaseControllerProvider.notifier);

  Future<void> buy([String product = 'pro_monthly']) =>
      controller.buy(product, source: PaywallSource.settings);
}

/// How many kits the server counts at each read; the last one repeats.
class _Kits extends Fake implements OccasionsRepository {
  _Kits(this.counts);

  final List<int> counts;

  @override
  Future<OccasionKits> mine() async =>
      OccasionKits(available: counts.length > 1 ? counts.removeAt(0) : counts.single);
}

void main() {
  test('a purchase unlocks only once the server shows it', () async {
    final p = await _Purchase.start(server: [_paid(days: 30, renews: true)]);

    await p.buy();

    expect(p.store.calls, ['identify:u1', 'buy:pro_monthly']);
    expect(p.server.calls.first, 'sync', reason: 'the server is asked to read the store itself');
    expect(p.state.phase, PurchasePhase.done);
    expect(p.prefs.purchasePendingSince, isNull);
    expect((await p.container.read(entitlementsProvider.future)).paid, isTrue);
    expect(p.events.sent, ['paywall_cta pro_monthly', 'purchase_result purchased']);
  });

  test('the server lagging behind the store is waited for, with few store checks', () async {
    final p = await _Purchase.start(
      server: [_free, _free, const ApiNetworkError(), _free, _paid(days: 3)],
    );

    await p.buy('pass_3d');

    expect(p.state.phase, PurchasePhase.done);
    expect(p.server.calls.take(5), ['sync', 'me', 'me', 'me', 'sync']);
  });

  test('a payment the server never shows is left as delayed, and checked again when the plan is next read', () async {
    final p = await _Purchase.start(server: [_free]);

    await p.buy();

    expect(p.state.phase, PurchasePhase.delayed);
    expect(p.state.productId, 'pro_monthly');
    expect(p.prefs.purchasePendingSince, isNotNull);
    expect(p.server.calls.where((c) => c == 'sync'), hasLength(2));

    // Later (the app comes back to the front): the store has told the server.
    p.server
      ..answers.clear()
      ..answers.add(_paid(days: 30, renews: true))
      ..calls.clear();
    p.container.invalidate(entitlementsProvider);
    expect((await p.container.read(entitlementsProvider.future)).paid, isTrue);
    expect(p.server.calls, ['sync'], reason: 'a waiting payment is looked for in the store');
    expect(p.prefs.purchasePendingSince, isNull);

    p.server.calls.clear();
    p.container.invalidate(entitlementsProvider);
    await p.container.read(entitlementsProvider.future);
    expect(p.server.calls, ['me']);
  });

  test('a waiting payment stops being looked for after two days', () async {
    final p = await _Purchase.start(server: [_free]);
    await p.prefs.setPurchasePendingSince(
      DateTime.now().subtract(const Duration(days: 3)).millisecondsSinceEpoch,
    );
    p.container.invalidate(entitlementsProvider);
    await p.container.read(entitlementsProvider.future);
    expect(p.server.calls, ['sync']);
    expect(p.prefs.purchasePendingSince, isNull);
  });

  for (final (outcome, phase) in [
    (PurchaseOutcome.cancelled, PurchasePhase.idle),
    (PurchaseOutcome.pending, PurchasePhase.pending),
    (PurchaseOutcome.failed, PurchasePhase.failed),
  ]) {
    test('the store answering ${outcome.name} asks the server nothing', () async {
      final p = await _Purchase.start(server: [_free]);
      p.store.outcome = outcome;

      await p.buy();

      expect(p.state.phase, phase);
      expect(p.server.calls, isEmpty);
      expect(p.prefs.purchasePendingSince, isNull, reason: 'nothing was paid');
      expect(p.events.sent.last, 'purchase_result ${outcome.name}');
    });
  }

  test('a store that throws is a failed purchase, not a crash', () async {
    final p = await _Purchase.start(server: [_free]);
    p.store.identifyError = Exception('no store');

    await p.buy();

    expect(p.state.phase, PurchasePhase.failed);
    expect(p.store.calls, ['identify:u1'], reason: 'nothing is bought under an unknown store user');
  });

  test('"already owned" is confirmed like a purchase: the server has something to learn', () async {
    final p = await _Purchase.start(server: [_paid(days: 30, renews: true)]);
    p.store.outcome = PurchaseOutcome.alreadyOwned;
    await p.buy();
    expect(p.state.phase, PurchasePhase.done);
  });

  test('a pass on top of a pass is confirmed by its extra days', () async {
    final p = await _Purchase.start(
      before: _paid(days: 2),
      server: [_paid(days: 2), _paid(days: 5)],
    );
    await p.buy('pass_3d');
    expect(p.state.phase, PurchasePhase.done);
    expect(p.server.calls.take(2), ['sync', 'me']);
  });

  test('subscribing over a longer pass is confirmed by the subscription itself', () async {
    final p = await _Purchase.start(
      before: _paid(days: 60),
      server: [_paid(days: 60, renews: true)],
    );
    await p.buy();
    expect(p.state.phase, PurchasePhase.done);
  });

  test(
    'nothing is bought while the store is closed to the account or nobody is signed in',
    () async {
      final closed = await _Purchase.start(before: const Entitlements(), server: [_free]);
      await closed.buy();
      expect(closed.store.calls, isEmpty);
      expect(closed.state.phase, PurchasePhase.idle);

      final nobody = await _Purchase.start(server: [_free], signedIn: false);
      await nobody.buy();
      expect(nobody.store.calls, isEmpty);
    },
  );

  group('restore', () {
    test('asks the store, then the server, and unlocks what the server shows', () async {
      final p = await _Purchase.start(server: [_paid(days: 30, renews: true)]);
      await p.controller.restore();
      expect(p.store.calls, ['identify:u1', 'restore']);
      expect(p.server.calls.first, 'sync');
      expect(p.state.phase, PurchasePhase.done);
    });

    test('says so when there is nothing to restore', () async {
      final p = await _Purchase.start(server: [_free]);
      await p.controller.restore();
      expect(p.state.phase, PurchasePhase.nothingToRestore);
    });

    test('fails when the store or the server cannot be asked', () async {
      final store = await _Purchase.start(server: [_free]);
      store.store.restores = false;
      await store.controller.restore();
      expect(store.state.phase, PurchasePhase.failed);

      final server = await _Purchase.start(server: [const ApiNetworkError()]);
      await server.controller.restore();
      expect(server.state.phase, PurchasePhase.failed);
    });
  });

  group('the store follows the person signed in', () {
    test('it is signed in as the Lamma user once the server offers the store', () async {
      final p = await _Purchase.start(server: [_free]);
      await p.container.read(storeIdentityProvider.future);
      expect(p.store.calls, ['identify:u1']);
      expect(p.container.read(storeOpenProvider), isTrue);
    });

    test('it is never started for an account the server does not offer it to', () async {
      final p = await _Purchase.start(before: const Entitlements(), server: [_free]);
      await p.container.read(storeIdentityProvider.future);
      expect(p.container.read(storeOpenProvider), isFalse);
      expect(p.store.calls, ['reset']);
      expect(await p.container.read(storeProductsProvider.future), isEmpty);
    });

    test('a build with no store sells nothing whatever the server says', () async {
      final p = await _Purchase.start(server: [_free], store: FakeStoreClient(available: false));
      expect(p.container.read(storeOpenProvider), isFalse);
    });

    test(
      'the catalogue is priced by the store, and a product it does not sell is left out',
      () async {
        final p = await _Purchase.start(server: [_free]);
        final prices = await p.container.read(storeProductsProvider.future);
        expect(prices.keys, unorderedEquals(['pass_3d', 'pro_monthly']));
        expect(prices['pass_3d']!.priceText, 'EGP 24.99');
        expect(p.store.calls, ['identify:u1', 'products'], reason: 'signed in before it is asked');
      },
    );
  });

  group('an occasion kit', () {
    test('is there once the server counts one more, and opens no plan', () async {
      final p = await _Purchase.start(server: [_free], kits: _Kits([1, 1, 1, 2]));
      await p.controller.buyKit('occasion_kit');
      expect(p.store.calls, ['identify:u1', 'buy:occasion_kit']);
      expect(p.state.phase, PurchasePhase.done);
      expect(p.server.calls, isNot(contains('sync')), reason: 'the plan has nothing to do with it');
      expect((await p.container.read(occasionKitsProvider.future)).available, 2);
      expect(p.prefs.purchasePendingSince, isNull);
    });

    test('paid and not counted yet is on its way', () async {
      final p = await _Purchase.start(server: [_free], kits: _Kits([0]));
      await p.controller.buyKit('occasion_kit');
      expect(p.state.phase, PurchasePhase.delayed);
    });

    test('cancelled in the store leaves nothing behind', () async {
      final store = FakeStoreClient()..outcome = PurchaseOutcome.cancelled;
      final p = await _Purchase.start(server: [_free], store: store, kits: _Kits([0]));
      await p.controller.buyKit('occasion_kit');
      expect(p.state.phase, PurchasePhase.idle);
    });
  });
}
