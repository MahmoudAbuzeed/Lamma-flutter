import 'package:flutter/material.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/errors/error_presenter.dart';
import '../../../core/flags/feature_flags.dart';
import '../../../core/l10n/l10n.dart';
import '../../../core/network/api_exception.dart';
import '../../../core/providers/core_providers.dart';
import '../../../core/theme/theme.dart';
import '../../../shared/motion/motion.dart';
import '../../../shared/widgets/widgets.dart';
import '../data/subscription_repository.dart';

/// Plan catalogue and the current plan. Reached only when the `subscription`
/// flag is explicitly on; checkout answers `PAYMENTS_OFF` until a payment
/// flag is on too.
class PlansScreen extends ConsumerStatefulWidget {
  const PlansScreen({super.key});

  @override
  ConsumerState<PlansScreen> createState() => _PlansScreenState();
}

class _PlansScreenState extends ConsumerState<PlansScreen> {
  static final _storeSubscriptions = Uri.parse('https://apps.apple.com/account/subscriptions');

  String _billing = 'monthly';
  String? _busy;

  Future<void> _subscribe(Plan plan) async {
    final l10n = context.l10n;
    final paymob = ref.read(flagProvider(FlagKeys.paymentPaymob));
    setState(() => _busy = plan.slug);
    try {
      final res = await ref
          .read(subscriptionRepositoryProvider)
          .checkout(
            provider: paymob ? 'PAYMOB' : 'REVENUECAT',
            planSlug: plan.slug,
            billing: _billing,
          );
      final url = res['checkoutUrl'] as String?;
      if (url != null) {
        await launchUrl(Uri.parse(url), mode: LaunchMode.inAppBrowserView);
        ref.invalidate(entitlementsProvider);
      } else if (mounted) {
        // Store purchases need the RevenueCat SDK, which ships with the store setup.
        showToast(context, l10n.comingSoon);
      }
    } on ApiHttpError catch (e) {
      if (mounted) showToast(context, e.code == 'PAYMENTS_OFF' ? l10n.featureOff : e.message);
    } catch (e) {
      if (mounted) showError(context, e);
    } finally {
      if (mounted) setState(() => _busy = null);
    }
  }

  Future<void> _manage() async {
    setState(() => _busy = 'manage');
    try {
      await ref.read(subscriptionRepositoryProvider).cancel();
      ref
        ..invalidate(entitlementsProvider)
        ..read(authControllerProvider.notifier).refreshMe().ignore();
    } on ApiHttpError catch (e) {
      if (e.code == 'MANAGE_IN_STORE') {
        await launchUrl(_storeSubscriptions, mode: LaunchMode.externalApplication);
      } else if (mounted) {
        showError(context, e);
      }
    } catch (e) {
      if (mounted) showError(context, e);
    } finally {
      if (mounted) setState(() => _busy = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final l10n = context.l10n;
    final plans = ref.watch(plansProvider);
    final mine = ref.watch(entitlementsProvider).value;
    final active = ref.watch(
      authControllerProvider.select((s) => s.user?.subscription?.isActive ?? false),
    );
    return LammaScaffold(
      accent: c.lilac,
      appBar: AppBar(title: Text('💎 ${l10n.plans}'), backgroundColor: Colors.transparent),
      body: plans.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: Text(describeError(context, e))),
        data: (list) => ListView(
          padding: const EdgeInsets.fromLTRB(LammaSpace.gutter, 0, LammaSpace.gutter, 32),
          children: [
            SegmentedButton<String>(
              segments: [
                ButtonSegment(value: 'monthly', label: Text(l10n.monthly)),
                ButtonSegment(value: 'annual', label: Text(l10n.yearly)),
              ],
              selected: {_billing},
              onSelectionChanged: (s) => setState(() => _billing = s.first),
            ),
            const SizedBox(height: 12),
            for (final (i, p) in list.indexed)
              StaggerIn(
                index: i,
                child: _PlanCard(
                  plan: p,
                  billing: _billing,
                  current: mine?.planSlug == p.slug,
                  busy: _busy == p.slug,
                  onSubscribe: p.isFree || mine?.planSlug == p.slug || _busy != null
                      ? null
                      : () => _subscribe(p),
                ),
              ),
            if (active) ...[
              const SizedBox(height: 8),
              LammaButton(
                label: l10n.manageSubscription,
                kind: LammaButtonKind.ghost,
                loading: _busy == 'manage',
                onPressed: _busy == null ? _manage : null,
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _PlanCard extends StatelessWidget {
  const _PlanCard({
    required this.plan,
    required this.billing,
    required this.current,
    required this.busy,
    required this.onSubscribe,
  });

  final Plan plan;
  final String billing;
  final bool current;
  final bool busy;
  final VoidCallback? onSubscribe;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final l10n = context.l10n;
    final annual = billing == 'annual' && plan.annualPrice != null;
    final price = annual ? plan.annualPrice! : plan.price;
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: GlowCard(
        glow: plan.isFree ? GlowLevel.none : GlowLevel.card,
        accent: c.lilac,
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(plan.name, style: LammaType.displaySm.copyWith(color: c.textPrimary)),
                ),
                if (current)
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
                    decoration: ShapeDecoration(
                      color: c.correct.withValues(alpha: 0.18),
                      shape: StadiumBorder(side: BorderSide(color: c.correct)),
                    ),
                    child: Text(
                      l10n.currentPlan,
                      style: LammaType.labelSm.copyWith(color: c.correct),
                    ),
                  ),
              ],
            ),
            if (!plan.isFree)
              Text(
                annual ? l10n.pricePerYear('$price') : l10n.pricePerMonth('$price'),
                style: LammaType.titleLg.copyWith(color: c.saffronText),
              ),
            if (plan.description.isNotEmpty) ...[
              const SizedBox(height: 4),
              Text(plan.description, style: LammaType.bodyMd.copyWith(color: c.textSecondary)),
            ],
            const SizedBox(height: 8),
            for (final f in plan.features)
              Padding(
                padding: const EdgeInsets.only(bottom: 2),
                child: Text('✓ $f', style: LammaType.bodyMd.copyWith(color: c.textPrimary)),
              ),
            if (!plan.isFree && !current) ...[
              const SizedBox(height: 10),
              LammaButton(label: l10n.subscribe, loading: busy, onPressed: onSubscribe),
            ],
          ],
        ),
      ),
    );
  }
}
