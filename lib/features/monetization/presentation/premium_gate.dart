import 'package:flutter/material.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

import '../../../core/errors/error_presenter.dart';
import '../../../core/l10n/l10n.dart';
import '../../../core/providers/core_providers.dart';
import '../../../core/theme/theme.dart';
import '../../../shared/widgets/widgets.dart';
import '../../quiz/domain/quiz_card.dart';
import '../data/subscription_repository.dart';
import 'paywall.dart';
import 'premium_mark.dart';

/// The player's plan, waiting a moment for a read under way. A read that fails keeps
/// being tried, and its future with it, so the wait is bounded: after it the plan is the
/// one last read, or null when there is none.
Future<Entitlements?> _plan(WidgetRef ref) async {
  try {
    return await ref.read(entitlementsProvider.future).timeout(const Duration(seconds: 4));
  } on Object {
    return ref.read(entitlementsProvider).value;
  }
}

/// Offers the plan that opens premium packs and answers whether the player's plan opens
/// them now. An account the store is closed to is only told the pack is not open to it.
Future<bool> offerPremium(BuildContext context, WidgetRef ref) async {
  if (!ref.read(storeOpenProvider)) {
    showToast(context, context.l10n.premiumLockedLine);
    return false;
  }
  await showPaywall(context, ref, source: PaywallSource.premiumPack);
  // What a plan opens is the server's word, never the store's.
  return (await _plan(ref))?.has(Capability.premiumPacks) ?? false;
}

/// Whether this player may host or play [card]: a pack that is not premium, their own, or
/// a premium one their plan opens. Otherwise the way to open it is offered. A plan that
/// cannot be read lets the pack through, since the server refuses the play itself.
Future<bool> ensurePremiumPack(BuildContext context, WidgetRef ref, QuizCard card) async {
  if (!card.isPremium) return true;
  if (card.author?.id == ref.read(authControllerProvider).user?.id) return true;
  final plan = await _plan(ref);
  if (plan == null || plan.has(Capability.premiumPacks)) return true;
  if (!context.mounted) return false;
  return await offerPremium(context, ref);
}

/// What a premium pack shows in place of its play buttons to a plan that does not open
/// it: that it is premium, and the way to open it while the store is open to the account.
class PremiumLockedPanel extends ConsumerWidget {
  const PremiumLockedPanel({required this.onOpened, super.key});

  /// The player's plan opens premium packs now: the pack is to be read again.
  final VoidCallback onOpened;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;
    final l10n = context.l10n;
    final storeOpen = ref.watch(storeOpenProvider);
    // A purchase the server confirms later (an approval, a slow bank) opens it too.
    ref.listen(premiumPacksLockedProvider, (was, locked) {
      if (was == true && !locked) onOpened();
    });
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            const PremiumMark(size: 40, locked: true),
            const SizedBox(width: LammaSpace.md),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    l10n.premiumLockedTitle,
                    style: LammaType.titleMd.copyWith(color: c.textPrimary),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    storeOpen ? l10n.premiumLockedBodyStore : l10n.premiumLockedBodyClosed,
                    style: LammaType.bodySm.copyWith(color: c.textSecondary),
                  ),
                ],
              ),
            ),
          ],
        ),
        if (storeOpen) ...[
          const SizedBox(height: LammaSpace.md),
          LammaButton(
            label: l10n.premiumUnlock,
            icon: const Icon(LammaIcons.crown),
            onPressed: () async {
              if (await offerPremium(context, ref)) onOpened();
            },
          ),
        ],
      ],
    );
  }
}
