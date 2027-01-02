import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../../../core/network/api_client.dart';
import '../../../core/providers/core_providers.dart';
import '../../../core/socket/game_event.dart';
import 'store_client.dart';

part 'subscription_repository.g.dart';

/// The capability keys the app words differently when they are a launch perk.
abstract final class Capability {
  static const biggerRooms = 'biggerRooms';
  static const creatorAnalytics = 'creatorAnalytics';

  /// Opens the packs marked premium, alone and as the host of a room.
  static const premiumPacks = 'premiumPacks';
}

/// `GET /subscription/me`: what the user's plan allows. Read limits from here,
/// never from a hard-coded plan, and never from what a store SDK reports.
class Entitlements {
  const Entitlements({
    this.planSlug = 'free',
    this.maxPlayers = 8,
    this.aiDraftsPerDay = 3,
    this.maxVideoHeight = 360,
    this.capabilities = const {},
    this.launchPerks = const [],
    this.providers = const [],
    this.subscription,
  });

  factory Entitlements.fromJson(Map<String, dynamic> json) => Entitlements(
    planSlug: json['planSlug'] as String? ?? 'free',
    // An explicit null is a plan with no limit; only a missing key falls back.
    maxPlayers: json.containsKey('maxPlayers') ? (json['maxPlayers'] as num?)?.toInt() : 8,
    aiDraftsPerDay: (json['aiDraftsPerDay'] as num?)?.toInt() ?? 3,
    maxVideoHeight: (json['maxVideoHeight'] as num?)?.toInt() ?? 360,
    capabilities: {
      for (final e in ((json['capabilities'] as Map<String, dynamic>?) ?? const {}).entries)
        e.key: e.value == true,
    },
    launchPerks: (json['launchPerks'] as List<dynamic>? ?? const []).map((e) => '$e').toList(),
    providers: [
      for (final p in json['providers'] as List<dynamic>? ?? const [])
        if (p is Map && p['id'] != null) '${p['id']}',
    ],
    subscription: json['subscription'] as Map<String, dynamic>?,
  );

  final String planSlug;

  /// The largest room the plan allows; null when the plan has no limit.
  final int? maxPlayers;
  final int aiDraftsPerDay;
  final int maxVideoHeight;

  /// `videoHd`, `biggerRooms`, `unlimitedAiDrafts`, `creatorAnalytics`,
  /// `customHostVoice`, `earlyEvents`, `premiumPacks`.
  final Map<String, bool> capabilities;

  /// Capabilities this user holds only because they are open to everyone for
  /// now. They are already counted in [capabilities] and the limits: this only
  /// changes the wording, never what the user may do.
  final List<String> launchPerks;

  /// The ways this account may pay, as the server lists them (`REVENUECAT`,
  /// `PAYMOB`); empty while nothing is sold to it.
  final List<String> providers;
  final Map<String, dynamic>? subscription;

  bool has(String capability) => capabilities[capability] ?? false;

  bool isLaunchPerk(String capability) => launchPerks.contains(capability);

  /// The server offers this account the store purchase.
  bool get offersStore => providers.contains('REVENUECAT');

  /// The server counts the user as paying right now.
  bool get paid => subscription?['paidAccess'] == true;

  /// When paid access ends as far as the server knows; null without any.
  DateTime? get accessUntil => DateTime.tryParse('${subscription?['accessUntil'] ?? ''}');

  /// A store subscription that renews by itself, as opposed to a pass.
  bool get renews =>
      paid &&
      subscription?['provider'] == 'REVENUECAT' &&
      subscription?['billingCycle'] != 'DAYS' &&
      subscription?['status'] == 'ACTIVE';

  /// A store subscription, renewing or not: only its store can change it.
  bool get managedInStore =>
      paid && subscription?['provider'] == 'REVENUECAT' && subscription?['billingCycle'] != 'DAYS';
}

/// One plan in the catalogue (`GET /subscription/plans`).
class Plan {
  const Plan({
    required this.slug,
    required this.name,
    this.description = '',
    this.price = 0,
    this.features = const [],
    this.monthlyProductId,
    this.annualProductId,
  });

  /// [store] is whose product ids to take: `ios` or `android`.
  factory Plan.fromJson(Map<String, dynamic> json, {String store = 'ios'}) {
    final ids = _productsIn(store, json);
    return Plan(
      slug: json['slug'] as String,
      name: json['name']?.toString() ?? json['slug'] as String,
      description: json['description']?.toString() ?? '',
      price: (json['price'] as num?) ?? 0,
      features: (json['features'] as List<dynamic>? ?? const []).map((e) => '$e').toList(),
      monthlyProductId: ids['monthly'] as String?,
      annualProductId: ids['annual'] as String?,
    );
  }

  final String slug;
  final String name;
  final String description;

  /// The web price in the catalogue's currency. Only tells a free plan from a
  /// paid one: the price shown is always the store's.
  final num price;
  final List<String> features;

  /// The store's products the plan is sold as, when they are configured.
  final String? monthlyProductId;
  final String? annualProductId;

  bool get isFree => price == 0;
}

/// A pass in the catalogue: everything Pro opens, for a few days, paid once. Its holder hosts
/// and the whole room plays with it.
class PassOffer {
  const PassOffer({required this.slug, required this.name, required this.days, this.productId});

  factory PassOffer.fromJson(Map<String, dynamic> json, {String store = 'ios'}) => PassOffer(
    slug: json['slug'] as String,
    name: json['name']?.toString() ?? json['slug'] as String,
    days: (json['days'] as num?)?.toInt() ?? 0,
    productId: _productsIn(store, json)['oneTime'] as String?,
  );

  final String slug;
  final String name;
  final int days;
  final String? productId;
}

/// «طقم المناسبة» in the catalogue: one private pack dressed for somebody's day, paid once.
class KitOffer {
  const KitOffer({required this.slug, this.productId});

  factory KitOffer.fromJson(Map<String, dynamic> json, {String store = 'ios'}) => KitOffer(
    slug: json['slug'] as String,
    productId: _productsIn(store, json)['oneTime'] as String?,
  );

  final String slug;
  final String? productId;
}

Map<String, dynamic> _productsIn(String store, Map<String, dynamic> json) =>
    ((json['store'] as Map<String, dynamic>?)?[store] as Map<String, dynamic>?) ?? const {};

/// What can be bought: the plans, the passes and the occasion kit.
class Catalogue {
  const Catalogue({this.plans = const [], this.passes = const [], this.kits = const []});

  factory Catalogue.fromJson(Map<String, dynamic> json, {String store = 'ios'}) => Catalogue(
    plans: (json['plans'] as List<dynamic>? ?? const [])
        .map((e) => Plan.fromJson(e as Map<String, dynamic>, store: store))
        .toList(),
    passes: (json['dayPasses'] as List<dynamic>? ?? const [])
        .map((e) => PassOffer.fromJson(e as Map<String, dynamic>, store: store))
        .toList(),
    kits: (json['kits'] as List<dynamic>? ?? const [])
        .map((e) => KitOffer.fromJson(e as Map<String, dynamic>, store: store))
        .toList(),
  );

  final List<Plan> plans;
  final List<PassOffer> passes;

  /// Empty while the occasion kit is switched off.
  final List<KitOffer> kits;

  /// The plan the paywall puts forward: the first one that is not free.
  Plan? get paidPlan => plans.where((p) => !p.isFree).firstOrNull;

  /// Every store product the catalogue names.
  Set<String> get productIds => {
    for (final p in plans) ...[?p.monthlyProductId, ?p.annualProductId],
    for (final p in passes) ?p.productId,
    for (final k in kits) ?k.productId,
  };
}

class SubscriptionRepository {
  SubscriptionRepository(this._api, {this.store = 'ios'});

  final ApiClient _api;

  /// Whose product ids the catalogue is read for (`ios`, `android`).
  final String store;

  Future<Entitlements> me() =>
      _api.get('/subscription/me', parse: (j) => Entitlements.fromJson(asJson(j)));

  /// The same answer, after the server checked the store itself: once the
  /// store took a payment, and for "Restore purchases".
  Future<Entitlements> sync() =>
      _api.post('/subscription/sync', parse: (j) => Entitlements.fromJson(asJson(j)));

  Future<Catalogue> catalogue() =>
      _api.get('/subscription/plans', parse: (j) => Catalogue.fromJson(asJson(j), store: store));

  /// Store subscriptions answer `MANAGE_IN_STORE`; a pass ends at its period end.
  Future<Map<String, dynamic>> cancel() => _api.post('/subscription/cancel', parse: asJson);
}

@Riverpod(keepAlive: true)
SubscriptionRepository subscriptionRepository(Ref ref) => SubscriptionRepository(
  ref.watch(apiClientProvider),
  store: ref.watch(storePlatformProvider).name,
);

/// How long a payment the server has not confirmed keeps being checked.
const purchaseRecheckFor = Duration(days: 2);

@Riverpod(keepAlive: true)
Future<Entitlements> entitlements(Ref ref) async {
  final userId = ref.watch(authControllerProvider.select((s) => s.user?.id));
  if (userId == null) return const Entitlements();
  final repo = ref.watch(subscriptionRepositoryProvider);
  final prefs = ref.watch(prefsProvider);
  final since = prefs.purchasePendingSince;
  if (since == null) return await repo.me();
  // The store took a payment that had not reached the server: ask it to look.
  final plan = await repo.sync();
  final waited = DateTime.now().millisecondsSinceEpoch - since;
  if (plan.paid || waited > purchaseRecheckFor.inMilliseconds) {
    await prefs.setPurchasePendingSince(null);
  }
  return plan;
}

/// Reads the plan again when the server says it changed: a purchase it has
/// now confirmed, a renewal, an expiry, a transfer to another account.
@Riverpod(keepAlive: true)
void planRefresh(Ref ref) {
  final socket = ref.watch(gameSocketProvider);
  if (socket == null) return;
  final sub = socket.events.listen((e) {
    if (e is SubscriptionChangedEvent) ref.invalidate(entitlementsProvider);
  });
  ref.onDispose(sub.cancel);
}

@riverpod
Future<Catalogue> catalogue(Ref ref) => ref.watch(subscriptionRepositoryProvider).catalogue();

/// Whether this account can buy in this build: a build with a store, and a
/// server that offers the store to this account. Every way into the paywall
/// watches it, so nothing about plans shows while it is false.
@Riverpod(keepAlive: true)
bool storeOpen(Ref ref) {
  if (!ref.watch(storeClientProvider).available) return false;
  return ref.watch(entitlementsProvider).value?.offersStore ?? false;
}

/// Whether the player's plan is known not to open premium packs. False until the plan is
/// read, so nothing shows a lock on a guess; the server decides at every play anyway.
@Riverpod(keepAlive: true)
bool premiumPacksLocked(Ref ref) {
  final plan = ref.watch(entitlementsProvider).value;
  return plan != null && !plan.has(Capability.premiumPacks);
}

/// Keeps the store signed in as the Lamma user while the store is open to
/// them, so a purchase that completes later (an approval, a slow bank) still
/// reaches the server under their id. A guest has a real id and keeps it when
/// they sign up.
@Riverpod(keepAlive: true)
Future<void> storeIdentity(Ref ref) async {
  final store = ref.watch(storeClientProvider);
  final userId = ref.watch(authControllerProvider.select((s) => s.user?.id));
  final open = ref.watch(storeOpenProvider);
  if (userId == null || !open) return await store.reset();
  await store.identify(userId);
}

/// The store's products for the catalogue, by product id; empty while the
/// store is closed or cannot be reached.
@riverpod
Future<Map<String, StoreProductInfo>> storeProducts(Ref ref) async {
  if (!ref.watch(storeOpenProvider)) return const {};
  await ref.watch(storeIdentityProvider.future);
  final ids = (await ref.watch(catalogueProvider.future)).productIds;
  final found = await ref.watch(storeClientProvider).products(ids);
  return {for (final p in found) p.id: (title: p.title, priceText: p.priceText)};
}

/// The store's own name and price text for a product.
typedef StoreProductInfo = ({String title, String priceText});
