/// A product as the store sells it in this country: the store's own name for
/// it and the store's own price text, never a price computed by the app.
class StoreProduct {
  const StoreProduct({required this.id, required this.title, required this.priceText});

  final String id;
  final String title;
  final String priceText;
}

/// What the store said about one attempt to buy.
enum PurchaseOutcome {
  /// The store took the payment. The server still decides what it unlocks.
  purchased,

  /// The store says this account already owns it: there is something to restore.
  alreadyOwned,

  /// The player closed the store's sheet. Nothing to say about it.
  cancelled,

  /// Waiting for someone else (Ask to Buy, a bank check): it may complete later.
  pending,

  /// The store, the network or the product failed.
  failed,
}

/// Where a paywall was opened from, for the funnel.
enum PaywallSource { settings, roomSize, aiDraft, premiumPack, occasionKit }
