import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:purchases_flutter/purchases_flutter.dart' as rc;

import '../domain/store_models.dart';
import 'store_client.dart';

/// The App Store or Google Play through RevenueCat, which validates each purchase and tells
/// the server by webhook. The only file that imports the SDK.
///
/// The SDK is started by the first [identify], never before: a build where the
/// store is closed to the account does not run it at all.
class RevenueCatStoreClient implements StoreClient {
  RevenueCatStoreClient(this._apiKey);

  final String _apiKey;
  bool _started = false;
  String? _userId;
  final Map<String, rc.StoreProduct> _products = {};

  @override
  bool get available => true;

  @override
  Future<void> identify(String userId) async {
    if (_userId == userId) return;
    if (_started) {
      await rc.Purchases.logIn(userId);
    } else {
      await rc.Purchases.configure(rc.PurchasesConfiguration(_apiKey)..appUserID = userId);
      _started = true;
    }
    _userId = userId;
  }

  @override
  Future<void> reset() async {
    _userId = null;
    if (!_started) return;
    try {
      // Signing out an anonymous store user is an error in the SDK.
      if (!await rc.Purchases.isAnonymous) await rc.Purchases.logOut();
    } on PlatformException {
      // The next identify signs the store in as whoever is there then.
    }
  }

  @override
  Future<List<StoreProduct>> products(Set<String> ids) async {
    if (!_started || ids.isEmpty) return const [];
    // Google Play keeps what is bought once apart from what renews, and answers only for the
    // kind it is asked about; the App Store ignores the kind.
    final kinds = [
      rc.ProductCategory.subscription,
      if (defaultTargetPlatform == TargetPlatform.android) rc.ProductCategory.nonSubscription,
    ];
    final found = [
      for (final kind in kinds)
        ...await rc.Purchases.getProducts(ids.toList(), productCategory: kind),
    ];
    for (final p in found) {
      _products[p.identifier] = p;
    }
    return [
      for (final p in found)
        StoreProduct(id: p.identifier, title: p.title, priceText: p.priceString),
    ];
  }

  @override
  Future<PurchaseOutcome> buy(String productId) async {
    final userId = _userId;
    if (!_started || userId == null) return PurchaseOutcome.failed;
    try {
      // A purchase under another store user would reach the server as theirs.
      if (await rc.Purchases.appUserID != userId) return PurchaseOutcome.failed;
      if (!_products.containsKey(productId)) await products({productId});
      final product = _products[productId];
      if (product == null) return PurchaseOutcome.failed;
      await rc.Purchases.purchase(rc.PurchaseParams.storeProduct(product));
      return PurchaseOutcome.purchased;
    } on PlatformException catch (e) {
      return switch (rc.PurchasesErrorHelper.getErrorCode(e)) {
        rc.PurchasesErrorCode.purchaseCancelledError => PurchaseOutcome.cancelled,
        rc.PurchasesErrorCode.paymentPendingError => PurchaseOutcome.pending,
        rc.PurchasesErrorCode.productAlreadyPurchasedError => PurchaseOutcome.alreadyOwned,
        _ => PurchaseOutcome.failed,
      };
    }
  }

  @override
  Future<bool> restore() async {
    if (!_started) return false;
    try {
      await rc.Purchases.restorePurchases();
      return true;
    } on PlatformException {
      return false;
    }
  }

  @override
  Future<Uri?> manageUrl() async {
    if (!_started) return null;
    try {
      final url = (await rc.Purchases.getCustomerInfo()).managementURL;
      return url == null ? null : Uri.tryParse(url);
    } on PlatformException {
      return null;
    }
  }
}
