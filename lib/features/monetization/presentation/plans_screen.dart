import 'package:flutter/material.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:intl/intl.dart' show DateFormat;
import 'package:url_launcher/url_launcher.dart';

import '../../../core/l10n/l10n.dart';
import '../../../core/theme/theme.dart';
import '../../../shared/widgets/widgets.dart';
import '../data/store_client.dart';
import '../data/subscription_repository.dart';
import 'paywall.dart';

/// The player's plan, and what can be bought. Reached only while the store is
/// open to this account: the router sends everyone else Home.
class PlansScreen extends ConsumerWidget {
  const PlansScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final plan = ref.watch(entitlementsProvider).value ?? const Entitlements();
    return LammaScaffold(
      appBar: LammaAppBar(title: l10n.plans),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(LammaSpace.gutter, 0, LammaSpace.gutter, LammaSpace.xxl),
        children: [
          if (plan.paid) ...[_CurrentPlan(plan: plan), const SizedBox(height: LammaSpace.lg)],
          // A subscription that renews is changed in the store, not bought again.
          if (!plan.renews) const Paywall(source: PaywallSource.settings),
        ],
      ),
    );
  }
}

/// What the player holds now, until when, and the way to the store's own page
/// for a subscription.
class _CurrentPlan extends ConsumerStatefulWidget {
  const _CurrentPlan({required this.plan});

  final Entitlements plan;

  @override
  ConsumerState<_CurrentPlan> createState() => _CurrentPlanState();
}

class _CurrentPlanState extends ConsumerState<_CurrentPlan> {
  static final _appStoreSubscriptions = Uri.parse('https://apps.apple.com/account/subscriptions');

  bool _opening = false;

  Future<void> _manage() async {
    setState(() => _opening = true);
    try {
      final url = await ref.read(storeClientProvider).manageUrl();
      await launchUrl(url ?? _appStoreSubscriptions, mode: LaunchMode.externalApplication);
    } finally {
      if (mounted) setState(() => _opening = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final c = context.colors;
    final plan = widget.plan;
    final name =
        ref
            .watch(catalogueProvider)
            .value
            ?.plans
            .where((p) => p.slug == plan.planSlug)
            .firstOrNull
            ?.name ??
        '';
    final until = plan.accessUntil;
    final date = until == null
        ? null
        : DateFormat.yMMMd(Localizations.localeOf(context).toLanguageTag()).format(until.toLocal());
    return GlowCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(l10n.currentPlan, style: LammaType.labelLg.copyWith(color: c.textSecondary)),
          const SizedBox(height: LammaSpace.xs),
          Row(
            children: [
              const LammaEmoji('👑', size: LammaIconSize.xl),
              const SizedBox(width: LammaSpace.sm),
              Expanded(
                child: EmojiText(name, style: LammaType.displaySm.copyWith(color: c.textPrimary)),
              ),
            ],
          ),
          if (date != null) ...[
            const SizedBox(height: LammaSpace.xs),
            Text(
              plan.renews ? l10n.planRenewsOn(date) : l10n.planUntil(date),
              style: LammaType.bodyMd.copyWith(color: c.textSecondary),
            ),
          ],
          if (plan.managedInStore) ...[
            const SizedBox(height: LammaSpace.md),
            LammaButton(
              label: l10n.manageSubscription,
              kind: LammaButtonKind.secondary,
              size: LammaButtonSize.md,
              loading: _opening,
              onPressed: _opening ? null : _manage,
            ),
          ],
        ],
      ),
    );
  }
}
