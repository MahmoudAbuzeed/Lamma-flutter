import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../../../core/network/api_exception.dart';
import '../../../core/providers/core_providers.dart';
import '../../occasions/data/occasions_repository.dart';
import '../domain/store_models.dart';
import 'store_client.dart';
import 'subscription_repository.dart';

part 'purchase_controller.g.dart';

enum PurchasePhase {
  idle,

  /// The store's own sheet is up.
  buying,

  /// The store took the payment; the server is being asked what it unlocked.
  confirming,

  /// The server shows the plan.
  done,

  /// The store is waiting for someone else to approve the purchase.
  pending,

  /// Paid, and the server has not shown it yet: it will, and it is checked
  /// again whenever the plan is read.
  delayed,

  failed,

  /// A restore that found nothing for this store account.
  nothingToRestore,
}

class PurchaseState {
  const PurchaseState({this.phase = PurchasePhase.idle, this.productId});

  final PurchasePhase phase;

  /// The product being bought, so its own button shows the spinner.
  final String? productId;

  bool get busy => phase == PurchasePhase.buying || phase == PurchasePhase.confirming;
}

/// The waits between checks of the plan after the store took a payment: the
/// server learns of a purchase from the store within seconds, usually. Tests
/// override it with no waits.
@riverpod
List<Duration> purchaseConfirmWaits(Ref ref) => const [
  Duration.zero,
  Duration(seconds: 1),
  Duration(seconds: 2),
  Duration(seconds: 3),
  Duration(seconds: 5),
  Duration(seconds: 8),
  Duration(seconds: 13),
];

/// The checks that ask the server to read the store itself; the others only
/// read the plan. The server allows few of the first kind a minute.
const _storeChecks = {0, 4};

/// Buys through the store, then waits for the server to show what was bought.
/// Nothing here unlocks anything: the plan is only ever what the server says.
@riverpod
class PurchaseController extends _$PurchaseController {
  @override
  PurchaseState build() => const PurchaseState();

  Future<void> buy(String productId, {required PaywallSource source}) {
    final before = ref.read(entitlementsProvider).value ?? const Entitlements();
    return _buy(productId, source, () => _confirm(before, productId));
  }

  /// An occasion kit, which opens nothing by itself: it is there once the server counts it.
  Future<void> buyKit(String productId) async {
    final int before;
    try {
      before = (await ref.read(occasionKitsProvider.future)).available;
    } catch (_) {
      if (ref.mounted) state = PurchaseState(phase: PurchasePhase.failed, productId: productId);
      return;
    }
    if (!ref.mounted) return;
    await _buy(productId, PaywallSource.occasionKit, () => _confirmKit(before, productId));
  }

  Future<void> _buy(String productId, PaywallSource source, Future<void> Function() confirm) async {
    if (state.busy) return;
    final userId = ref.read(authControllerProvider).user?.id;
    if (userId == null || !ref.read(storeOpenProvider)) return;
    final analytics = ref.read(analyticsProvider);
    final store = ref.read(storeClientProvider);
    analytics.track('paywall_cta', props: {'product': productId, 'source': source.name});
    state = PurchaseState(phase: PurchasePhase.buying, productId: productId);
    PurchaseOutcome outcome;
    try {
      await store.identify(userId);
      outcome = await store.buy(productId);
    } catch (_) {
      outcome = PurchaseOutcome.failed;
    }
    analytics.track(
      'purchase_result',
      props: {'product': productId, 'source': source.name, 'outcome': outcome.name},
    );
    if (!ref.mounted) return;
    switch (outcome) {
      case PurchaseOutcome.cancelled:
        state = const PurchaseState();
      case PurchaseOutcome.pending:
        state = PurchaseState(phase: PurchasePhase.pending, productId: productId);
      case PurchaseOutcome.failed:
        state = PurchaseState(phase: PurchasePhase.failed, productId: productId);
      case PurchaseOutcome.purchased || PurchaseOutcome.alreadyOwned:
        await confirm();
    }
  }

  /// Asks the store for this account's purchases again, then the server.
  Future<void> restore() async {
    if (state.busy) return;
    final userId = ref.read(authControllerProvider).user?.id;
    if (userId == null || !ref.read(storeOpenProvider)) return;
    final store = ref.read(storeClientProvider);
    state = const PurchaseState(phase: PurchasePhase.confirming);
    try {
      await store.identify(userId);
      final asked = await store.restore();
      final plan = await ref.read(subscriptionRepositoryProvider).sync();
      if (!ref.mounted) return;
      if (plan.paid) return await _unlocked();
      state = PurchaseState(phase: asked ? PurchasePhase.nothingToRestore : PurchasePhase.failed);
    } catch (_) {
      if (ref.mounted) state = const PurchaseState(phase: PurchasePhase.failed);
    }
  }

  Future<void> _confirm(Entitlements before, String productId) async {
    state = PurchaseState(phase: PurchasePhase.confirming, productId: productId);
    final prefs = ref.read(prefsProvider);
    final repo = ref.read(subscriptionRepositoryProvider);
    // From here the payment is real: if the app is closed before the server
    // shows it, the next read of the plan asks the server to check the store.
    await prefs.setPurchasePendingSince(DateTime.now().millisecondsSinceEpoch);
    final waits = ref.read(purchaseConfirmWaitsProvider);
    for (final (i, wait) in waits.indexed) {
      if (wait > Duration.zero) await Future<void>.delayed(wait);
      if (!ref.mounted) return;
      try {
        final plan = await (_storeChecks.contains(i) ? repo.sync() : repo.me());
        if (!ref.mounted) return;
        if (_gained(before, plan)) return await _unlocked();
      } on ApiException {
        // A dropped connection or a busy server: the next check may get through.
      }
    }
    state = PurchaseState(phase: PurchasePhase.delayed, productId: productId);
  }

  /// The store tells the server of a kit by itself, within seconds; nothing here can hurry it.
  Future<void> _confirmKit(int before, String productId) async {
    state = PurchaseState(phase: PurchasePhase.confirming, productId: productId);
    final repo = ref.read(occasionsRepositoryProvider);
    for (final wait in ref.read(purchaseConfirmWaitsProvider)) {
      if (wait > Duration.zero) await Future<void>.delayed(wait);
      if (!ref.mounted) return;
      try {
        final kits = await repo.mine();
        if (!ref.mounted) return;
        if (kits.available > before) {
          ref.invalidate(occasionKitsProvider);
          state = PurchaseState(phase: PurchasePhase.done, productId: productId);
          return;
        }
      } on ApiException {
        // A dropped connection or a busy server: the next check may get through.
      }
    }
    state = PurchaseState(phase: PurchasePhase.delayed, productId: productId);
  }

  Future<void> _unlocked() async {
    await ref.read(prefsProvider).setPurchasePendingSince(null);
    if (!ref.mounted) return;
    ref.invalidate(entitlementsProvider);
    ref.read(authControllerProvider.notifier).refreshMe().ignore();
    state = PurchaseState(phase: PurchasePhase.done, productId: state.productId);
  }
}

/// Whether [after] shows more paid access than [before]: a first plan, more
/// days, or a subscription where there was a pass.
bool _gained(Entitlements before, Entitlements after) {
  if (!after.paid) return false;
  if (!before.paid) return true;
  final was = before.accessUntil;
  final now = after.accessUntil;
  if (was != null && now != null && now.isAfter(was)) return true;
  return after.renews && !before.renews;
}
