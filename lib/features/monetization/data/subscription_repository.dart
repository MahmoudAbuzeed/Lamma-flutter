import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../../../core/network/api_client.dart';
import '../../../core/providers/core_providers.dart';

part 'subscription_repository.g.dart';

/// `GET /subscription/me`: what the user's plan allows. Read limits from here,
/// never from a hard-coded plan.
class Entitlements {
  const Entitlements({
    this.planSlug = 'free',
    this.maxPlayers = 8,
    this.aiDraftsPerDay = 3,
    this.maxVideoHeight = 360,
    this.capabilities = const {},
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
    subscription: json['subscription'] as Map<String, dynamic>?,
  );

  final String planSlug;

  /// The largest room the plan allows; null when the plan has no limit.
  final int? maxPlayers;
  final int aiDraftsPerDay;
  final int maxVideoHeight;

  /// `videoHd`, `biggerRooms`, `unlimitedAiDrafts`, `creatorAnalytics`,
  /// `customHostVoice`, `earlyEvents`.
  final Map<String, bool> capabilities;
  final Map<String, dynamic>? subscription;

  bool has(String capability) => capabilities[capability] ?? false;
}

/// One plan in the catalogue (`GET /subscription/plans`).
class Plan {
  const Plan({
    required this.slug,
    required this.name,
    this.description = '',
    this.price = 0,
    this.annualPrice,
    this.features = const [],
  });

  factory Plan.fromJson(Map<String, dynamic> json) => Plan(
    slug: json['slug'] as String,
    name: json['name']?.toString() ?? json['slug'] as String,
    description: json['description']?.toString() ?? '',
    price: (json['price'] as num?) ?? 0,
    annualPrice: json['annualPrice'] as num?,
    features: (json['features'] as List<dynamic>? ?? const []).map((e) => '$e').toList(),
  );

  final String slug;
  final String name;
  final String description;
  final num price;
  final num? annualPrice;
  final List<String> features;

  bool get isFree => price == 0;
}

class SubscriptionRepository {
  SubscriptionRepository(this._api);

  final ApiClient _api;

  Future<Entitlements> me() =>
      _api.get('/subscription/me', parse: (j) => Entitlements.fromJson(asJson(j)));

  Future<List<Plan>> plans() => _api.get(
    '/subscription/plans',
    parse: (j) => (asJson(j)['plans'] as List<dynamic>? ?? const [])
        .map((e) => Plan.fromJson(e as Map<String, dynamic>))
        .toList(),
  );

  /// `PAYMENTS_OFF` (403) while the payment flags are off. Paymob answers
  /// with a hosted `checkoutUrl`; RevenueCat purchases run in the store.
  Future<Map<String, dynamic>> checkout({
    required String provider,
    required String planSlug,
    required String billing,
  }) => _api.post(
    '/subscription/checkout',
    data: {'provider': provider, 'planSlug': planSlug, 'billing': billing},
    parse: asJson,
  );

  /// Store subscriptions answer `MANAGE_IN_STORE`; Paymob ends at period end.
  Future<Map<String, dynamic>> cancel() => _api.post('/subscription/cancel', parse: asJson);
}

@Riverpod(keepAlive: true)
SubscriptionRepository subscriptionRepository(Ref ref) =>
    SubscriptionRepository(ref.watch(apiClientProvider));

@Riverpod(keepAlive: true)
Future<Entitlements> entitlements(Ref ref) {
  final userId = ref.watch(authControllerProvider.select((s) => s.user?.id));
  if (userId == null) return Future.value(const Entitlements());
  return ref.watch(subscriptionRepositoryProvider).me();
}

@riverpod
Future<List<Plan>> plans(Ref ref) => ref.watch(subscriptionRepositoryProvider).plans();
