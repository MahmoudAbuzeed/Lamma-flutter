import 'package:flutter/foundation.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../../../core/config/env.dart';
import '../domain/store_models.dart';
import 'revenuecat_store_client.dart';

part 'store_client.g.dart';

/// The platform's store, as much of it as the app needs. Buying here only
/// takes the payment: what it unlocks is read from the server afterwards.
///
/// The one implementation that talks to a store SDK is
/// [RevenueCatStoreClient]; tests override [storeClientProvider] with a fake.
abstract interface class StoreClient {
  /// Whether this build can sell at all. False means no call below reaches a
  /// store and the SDK is never started.
  bool get available;

  /// Signs the store in as the Lamma user, so a purchase reaches the server
  /// under that id. Safe to call again with the same id.
  Future<void> identify(String userId);

  /// Forgets the user: after sign-out or account deletion.
  Future<void> reset();

  /// The products of [ids] the store sells here; one it does not know is left out.
  Future<List<StoreProduct>> products(Set<String> ids);

  Future<PurchaseOutcome> buy(String productId);

  /// Asks the store for this account's purchases again. False when the store
  /// could not be asked.
  Future<bool> restore();

  /// The store's own page for managing a subscription, when it has one.
  Future<Uri?> manageUrl();
}

/// A build that sells nothing: no store key, or not a platform with a store.
class NoStoreClient implements StoreClient {
  const NoStoreClient();

  @override
  bool get available => false;

  @override
  Future<void> identify(String userId) async {}

  @override
  Future<void> reset() async {}

  @override
  Future<List<StoreProduct>> products(Set<String> ids) async => const [];

  @override
  Future<PurchaseOutcome> buy(String productId) async => PurchaseOutcome.failed;

  @override
  Future<bool> restore() async => false;

  @override
  Future<Uri?> manageUrl() async => null;
}

/// The store a phone buys from: the one its build came from sells to it, and no other.
enum StorePlatform {
  ios('App Store', 'Apple', 'https://apps.apple.com/account/subscriptions'),
  android('Google Play', 'Google', 'https://play.google.com/store/account/subscriptions');

  const StorePlatform(this.storeName, this.accountName, this._subscriptions);

  /// What the store and the account it bills are called, in every language.
  final String storeName;
  final String accountName;
  final String _subscriptions;

  /// Where the store lists an account's subscriptions.
  Uri get subscriptions => Uri.parse(_subscriptions);

  String get publicKey => this == android ? Env.revenueCatAndroidKey : Env.revenueCatIosKey;
}

@Riverpod(keepAlive: true)
StorePlatform storePlatform(Ref ref) => !kIsWeb && defaultTargetPlatform == TargetPlatform.android
    ? StorePlatform.android
    : StorePlatform.ios;

@Riverpod(keepAlive: true)
StoreClient storeClient(Ref ref) {
  final phone =
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.iOS ||
          defaultTargetPlatform == TargetPlatform.android);
  final key = ref.watch(storePlatformProvider).publicKey;
  if (!phone || key.isEmpty) return const NoStoreClient();
  return RevenueCatStoreClient(key);
}
