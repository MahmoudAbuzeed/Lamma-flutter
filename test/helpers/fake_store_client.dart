import 'package:lamma/features/monetization/data/store_client.dart';
import 'package:lamma/features/monetization/domain/store_models.dart';

/// A store with nothing behind it: what it sells, what a purchase answers and
/// whether a restore gets through are set by the test, and every call is kept.
class FakeStoreClient implements StoreClient {
  FakeStoreClient({this.available = true, Map<String, String>? prices})
    : prices = prices ?? {'pass_3d': 'EGP 24.99', 'pro_monthly': 'EGP 79.99'};

  @override
  bool available;

  /// Product id to the store's price text.
  Map<String, String> prices;
  PurchaseOutcome outcome = PurchaseOutcome.purchased;
  Exception? buyError;
  Exception? identifyError;
  bool restores = true;
  Uri? manage;

  /// `identify:u1`, `buy:pro_monthly`, `restore`, `reset`, in order.
  final calls = <String>[];
  String? userId;

  @override
  Future<void> identify(String userId) async {
    calls.add('identify:$userId');
    if (identifyError case final e?) throw e;
    this.userId = userId;
  }

  @override
  Future<void> reset() async {
    calls.add('reset');
    userId = null;
  }

  @override
  Future<List<StoreProduct>> products(Set<String> ids) async {
    calls.add('products');
    return [
      for (final id in ids)
        if (prices[id] case final price?) StoreProduct(id: id, title: id, priceText: price),
    ];
  }

  @override
  Future<PurchaseOutcome> buy(String productId) async {
    calls.add('buy:$productId');
    if (buyError case final e?) throw e;
    return outcome;
  }

  @override
  Future<bool> restore() async {
    calls.add('restore');
    return restores;
  }

  @override
  Future<Uri?> manageUrl() async => manage;
}
