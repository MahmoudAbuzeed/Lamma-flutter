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
    if (!await ensureAccount(context, ref, AccountAction.subscribe) || !mounted) return;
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
    final l10n = context.l10n;
    final plans = ref.watch(plansProvider);
    final mine = ref.watch(entitlementsProvider).value;
    final active = ref.watch(
      authControllerProvider.select((s) => s.user?.subscription?.isActive ?? false),
    );
    return LammaScaffold(
      appBar: LammaAppBar(title: l10n.plans),
      body: plans.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: Text(describeError(context, e))),
        data: (list) {
          // The first paid plan is the one the screen puts forward.
          final featured = list.indexWhere((p) => !p.isFree);
          return ListView(
            padding: const EdgeInsets.fromLTRB(
              LammaSpace.gutter,
              0,
              LammaSpace.gutter,
              LammaSpace.xxl,
            ),
            children: [
              SegmentedButton<String>(
                showSelectedIcon: false,
                segments: [
                  ButtonSegment(value: 'monthly', label: Text(l10n.monthly)),
                  ButtonSegment(value: 'annual', label: Text(l10n.yearly)),
                ],
                selected: {_billing},
                onSelectionChanged: (s) => setState(() => _billing = s.first),
              ),
              const SizedBox(height: LammaSpace.lg),
              for (final (i, p) in list.indexed)
                StaggerIn(
                  index: i,
                  child: _PlanCard(
                    plan: p,
                    billing: _billing,
                    featured: i == featured,
                    current: mine?.planSlug == p.slug,
                    busy: _busy == p.slug,
                    onSubscribe: p.isFree || mine?.planSlug == p.slug || _busy != null
                        ? null
                        : () => _subscribe(p),
                  ),
                ),
              if (active) ...[
                const SizedBox(height: LammaSpace.sm),
                LammaButton(
                  label: l10n.manageSubscription,
                  kind: LammaButtonKind.ghost,
                  loading: _busy == 'manage',
                  onPressed: _busy == null ? _manage : null,
                ),
              ],
            ],
          );
        },
      ),
    );
  }
}

class _PlanCard extends StatelessWidget {
  const _PlanCard({
    required this.plan,
    required this.billing,
    required this.featured,
    required this.current,
    required this.busy,
    required this.onSubscribe,
  });

  final Plan plan;
  final String billing;

  /// Drawn as the screen's lit pane; every other plan sits on paper.
  final bool featured;
  final bool current;
  final bool busy;
  final VoidCallback? onSubscribe;

  static const PaneHue _hue = PaneHue.teal;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final l10n = context.l10n;
    final pane = LammaPanes.of(_hue);
    final annual = billing == 'annual' && plan.annualPrice != null;
    final price = annual ? plan.annualPrice! : plan.price;
    final on = featured ? pane.on : c.textPrimary;
    final muted = featured ? pane.onMuted : c.textSecondary;
    // One line of feature text, so the tick sits centred on the first line.
    final line =
        MediaQuery.textScalerOf(context).scale(LammaType.bodyMd.fontSize!) *
        LammaType.bodyMd.height!;
    final body = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            if (featured) ...[
              const LammaEmoji('👑', size: 40),
              const SizedBox(width: LammaSpace.md),
            ],
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  EmojiText(plan.name, style: LammaType.displaySm.copyWith(color: on)),
                  if (!plan.isFree)
                    Text(
                      annual ? l10n.pricePerYear('$price') : l10n.pricePerMonth('$price'),
                      style: LammaType.titleMd.copyWith(color: featured ? pane.on : c.saffronText),
                    ),
                ],
              ),
            ),
            if (current) ...[
              const SizedBox(width: LammaSpace.sm),
              DecoratedBox(
                decoration: ShapeDecoration(
                  color: featured ? pane.onFaint : c.correctSoft,
                  shape: const StadiumBorder(),
                ),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: LammaSpace.sm + 2,
                    vertical: LammaSpace.xs,
                  ),
                  child: Text(
                    l10n.currentPlan,
                    style: LammaType.labelSm.copyWith(color: featured ? pane.on : c.correct),
                  ),
                ),
              ),
            ],
          ],
        ),
        if (plan.description.isNotEmpty) ...[
          const SizedBox(height: LammaSpace.sm),
          EmojiText(plan.description, style: LammaType.bodyMd.copyWith(color: muted)),
        ],
        if (plan.features.isNotEmpty) const SizedBox(height: LammaSpace.md),
        for (final f in plan.features)
          Padding(
            padding: const EdgeInsets.only(bottom: LammaSpace.xs),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(
                  height: line,
                  child: Icon(
                    LammaIcons.check,
                    size: LammaIconSize.sm,
                    color: featured ? pane.glow : c.correct,
                  ),
                ),
                const SizedBox(width: LammaSpace.sm),
                Expanded(
                  child: EmojiText(f, style: LammaType.bodyMd.copyWith(color: on)),
                ),
              ],
            ),
          ),
        if (!plan.isFree && !current) ...[
          const SizedBox(height: LammaSpace.md),
          LammaButton(
            label: l10n.subscribe,
            kind: featured ? LammaButtonKind.accent : LammaButtonKind.primary,
            loading: busy,
            onPressed: onSubscribe,
          ),
        ],
      ],
    );
    return Padding(
      padding: EdgeInsets.only(bottom: featured ? LammaSpace.lg : LammaSpace.md),
      child: featured
          ? GlassPane(
              hue: _hue,
              hero: true,
              radius: LammaRadius.xl,
              padding: const EdgeInsets.all(LammaSpace.lg + LammaSpace.xs),
              glowAt: AlignmentDirectional.topStart,
              child: body,
            )
          : GlowCard(child: body),
    );
  }
}
