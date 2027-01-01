import 'package:flutter/material.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/config/env.dart';
import '../../../core/errors/error_presenter.dart';
import '../../../core/l10n/l10n.dart';
import '../../../core/network/api_exception.dart';
import '../../../core/providers/core_providers.dart';
import '../../../core/theme/theme.dart';
import '../../../shared/widgets/widgets.dart';
import '../data/purchase_controller.dart';
import '../data/store_client.dart';
import '../data/subscription_repository.dart';
import '../domain/store_models.dart';

export '../domain/store_models.dart' show PaywallSource;

/// Offers a pass or the paid plan, for the moment a player wants what one
/// gives. Answers whether they bought. Does nothing while the store is closed
/// to this account, so callers need no check of their own.
Future<bool> showPaywall(
  BuildContext context,
  WidgetRef ref, {
  required PaywallSource source,
}) async {
  if (!ref.read(storeOpenProvider)) return false;
  if (!await ensureAccount(context, ref, AccountAction.subscribe)) return false;
  if (!context.mounted) return false;
  final bought = await showModalBottomSheet<bool>(
    context: context,
    useRootNavigator: true,
    isScrollControlled: true,
    builder: (_) => SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(LammaSpace.xl, 0, LammaSpace.xl, LammaSpace.xl),
        child: Paywall(source: source, onBought: (ctx) => Navigator.of(ctx).pop(true)),
      ),
    ),
  );
  return bought ?? false;
}

/// Shows the paywall in place of an error that means "this needs a bigger
/// plan". False when [error] is not one, or the store is closed: the caller
/// then shows the error as it would any other.
Future<bool> offerUpgrade(
  BuildContext context,
  WidgetRef ref,
  Object error, {
  required PaywallSource source,
}) async {
  if (error is! ApiHttpError || !error.isUpgrade) return false;
  if (!ref.read(storeOpenProvider)) return false;
  await showPaywall(context, ref, source: source);
  return true;
}

/// What is happening to a purchase, in words; null while there is nothing to say.
String? purchaseStatusLine(
  L10n l10n,
  PurchasePhase phase, {
  String account = '',
  bool kit = false,
}) => switch (phase) {
  PurchasePhase.confirming => l10n.purchaseConfirming,
  PurchasePhase.delayed => kit ? l10n.occasionDelayed : l10n.purchaseDelayed,
  PurchasePhase.pending => l10n.purchasePending,
  PurchasePhase.failed => l10n.purchaseFailed,
  PurchasePhase.nothingToRestore => l10n.restoreNothing(account),
  _ => null,
};

/// One thing the store sells here, with the store's own price text.
class _Offer {
  const _Offer({required this.id, required this.title, required this.price, required this.pass});

  final String id;
  final String title;
  final String price;

  /// Paid once, as opposed to a subscription that renews.
  final bool pass;
}

/// What the paid plan gives, what can be bought and for how much, and the
/// purchase itself. Prices are the store's own text for this country.
///
/// Laid out as a column for a sheet or a scrolling screen to hold.
class Paywall extends ConsumerStatefulWidget {
  const Paywall({required this.source, super.key, this.onBought});

  final PaywallSource source;

  /// Called once the server shows what was bought.
  final void Function(BuildContext context)? onBought;

  @override
  ConsumerState<Paywall> createState() => _PaywallState();
}

class _PaywallState extends ConsumerState<Paywall> {
  static const PaneHue _hue = PaneHue.teal;

  String? _selected;

  @override
  void initState() {
    super.initState();
    ref.read(analyticsProvider).track('paywall_view', props: {'source': widget.source.name});
  }

  List<_Offer> _offers(Catalogue catalogue, Map<String, StoreProductInfo> store) {
    final l10n = context.l10n;
    final plan = catalogue.paidPlan;
    final monthly = store[plan?.monthlyProductId];
    final annual = store[plan?.annualProductId];
    return [
      for (final pass in catalogue.passes)
        if (store[pass.productId] case final info?)
          _Offer(id: pass.productId!, title: pass.name, price: info.priceText, pass: true),
      if (monthly != null)
        _Offer(
          id: plan!.monthlyProductId!,
          title: l10n.monthly,
          price: l10n.pricePerMonth(monthly.priceText),
          pass: false,
        ),
      if (annual != null)
        _Offer(
          id: plan!.annualProductId!,
          title: l10n.yearly,
          price: l10n.pricePerYear(annual.priceText),
          pass: false,
        ),
    ];
  }

  Future<void> _open(String url) => launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final c = context.colors;
    final pane = context.pane(_hue);
    final catalogue = ref.watch(catalogueProvider).value ?? const Catalogue();
    final store = ref.watch(storeProductsProvider);
    final purchase = ref.watch(purchaseControllerProvider);
    final plan = catalogue.paidPlan;
    final planName = plan?.name ?? '';
    ref.listen(purchaseControllerProvider, (prev, next) {
      if (next.phase != PurchasePhase.done || prev?.phase == PurchasePhase.done) return;
      showToast(context, l10n.purchaseDone(planName));
      widget.onBought?.call(context);
    });

    final offers = _offers(catalogue, store.value ?? const {});
    final passes = offers.where((o) => o.pass).toList();
    final plans = offers.where((o) => !o.pass).toList();
    final selected = offers.where((o) => o.id == _selected).firstOrNull ?? offers.firstOrNull;
    final controller = ref.read(purchaseControllerProvider.notifier);
    final platform = ref.watch(storePlatformProvider);
    final status = purchaseStatusLine(l10n, purchase.phase, account: platform.accountName);
    final line =
        MediaQuery.textScalerOf(context).scale(LammaType.bodyMd.fontSize!) *
        LammaType.bodyMd.height!;

    Widget group(String title, List<_Offer> list) => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: LammaSpace.lg),
        Text(title, style: LammaType.labelLg.copyWith(color: c.textSecondary)),
        for (final offer in list) ...[
          const SizedBox(height: LammaSpace.sm),
          _OfferRow(
            offer: offer,
            selected: offer.id == selected?.id,
            onTap: purchase.busy ? null : () => setState(() => _selected = offer.id),
          ),
        ],
      ],
    );

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        GlassPane(
          hue: _hue,
          hero: true,
          radius: LammaRadius.xl,
          padding: const EdgeInsets.all(LammaSpace.lg + LammaSpace.xs),
          glowAt: AlignmentDirectional.topStart,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const LammaEmoji('👑', size: 40),
                  const SizedBox(width: LammaSpace.md),
                  Expanded(
                    // A plan's name comes from the server and may carry an emoji.
                    child: EmojiText(planName, style: LammaType.displaySm.copyWith(color: pane.on)),
                  ),
                ],
              ),
              const SizedBox(height: LammaSpace.sm),
              Text(l10n.paywallPitch, style: LammaType.bodyMd.copyWith(color: pane.onMuted)),
              if (plan != null && plan.features.isNotEmpty) const SizedBox(height: LammaSpace.md),
              for (final f in plan?.features ?? const <String>[])
                Padding(
                  padding: const EdgeInsets.only(bottom: LammaSpace.xs),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      SizedBox(
                        height: line,
                        child: Icon(LammaIcons.check, size: LammaIconSize.sm, color: pane.glow),
                      ),
                      const SizedBox(width: LammaSpace.sm),
                      Expanded(
                        child: EmojiText(f, style: LammaType.bodyMd.copyWith(color: pane.on)),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ),
        if (store.isLoading && offers.isEmpty)
          const Padding(
            padding: EdgeInsets.all(LammaSpace.xl),
            child: Center(child: CircularProgressIndicator()),
          )
        else if (offers.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: LammaSpace.xl),
            child: Text(
              l10n.storeUnavailable,
              style: LammaType.bodyMd.copyWith(color: c.textSecondary),
              textAlign: TextAlign.center,
            ),
          )
        else ...[
          if (passes.isNotEmpty) group(l10n.passSection, passes),
          if (plans.isNotEmpty) group(l10n.proSection, plans),
          const SizedBox(height: LammaSpace.lg),
          LammaButton(
            label: selected!.pass ? l10n.getPass : l10n.subscribe,
            loading: purchase.busy && purchase.productId != null,
            onPressed: purchase.busy
                ? null
                : () => controller.buy(selected.id, source: widget.source),
          ),
          const SizedBox(height: LammaSpace.sm),
          Text(
            selected.pass ? l10n.passNote : l10n.autoRenewNote(platform.storeName),
            style: LammaType.labelMd.copyWith(color: c.textMuted),
            textAlign: TextAlign.center,
          ),
        ],
        if (status != null) ...[
          const SizedBox(height: LammaSpace.md),
          Semantics(
            liveRegion: true,
            child: Text(
              status,
              style: LammaType.labelLg.copyWith(
                color: purchase.phase == PurchasePhase.failed ? c.wrong : c.textSecondary,
              ),
              textAlign: TextAlign.center,
            ),
          ),
        ],
        const SizedBox(height: LammaSpace.sm),
        Wrap(
          alignment: WrapAlignment.center,
          spacing: LammaSpace.sm,
          children: [
            LammaButton(
              label: l10n.restorePurchases,
              kind: LammaButtonKind.ghost,
              size: LammaButtonSize.md,
              expand: false,
              loading: purchase.busy && purchase.productId == null,
              onPressed: purchase.busy ? null : controller.restore,
            ),
            if (Env.termsUrl.isNotEmpty)
              LammaButton(
                label: l10n.termsOfUse,
                kind: LammaButtonKind.ghost,
                size: LammaButtonSize.md,
                expand: false,
                onPressed: () => _open(Env.termsUrl),
              ),
            if (Env.privacyUrl.isNotEmpty)
              LammaButton(
                label: l10n.privacyPolicy,
                kind: LammaButtonKind.ghost,
                size: LammaButtonSize.md,
                expand: false,
                onPressed: () => _open(Env.privacyUrl),
              ),
          ],
        ),
      ],
    );
  }
}

class _OfferRow extends StatelessWidget {
  const _OfferRow({required this.offer, required this.selected, required this.onTap});

  final _Offer offer;
  final bool selected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Semantics(
      selected: selected,
      button: true,
      child: GlowCard(
        onTap: onTap,
        padding: const EdgeInsets.symmetric(horizontal: LammaSpace.lg, vertical: LammaSpace.md),
        borderSide: selected ? BorderSide(color: c.saffron, width: 2) : null,
        child: Row(
          children: [
            Icon(
              selected ? LammaIcons.radioOn : LammaIcons.radioOff,
              size: LammaIconSize.md,
              color: selected ? c.saffron : c.textMuted,
            ),
            const SizedBox(width: LammaSpace.md),
            // The price sits at the far end, and drops under a long name
            // rather than squeeze it.
            Expanded(
              child: Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: LammaSpace.sm,
                runSpacing: LammaSpace.xs,
                children: [
                  EmojiText(offer.title, style: LammaType.titleMd.copyWith(color: c.textPrimary)),
                  Text(
                    offer.price,
                    style: LammaType.titleMd.copyWith(color: c.saffronText),
                    textDirection: TextDirection.ltr,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
