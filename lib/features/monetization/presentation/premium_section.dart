import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

import '../../../core/errors/error_presenter.dart';
import '../../../core/l10n/l10n.dart';
import '../../../core/network/paged.dart';
import '../../../core/router/routes.dart';
import '../../../core/theme/theme.dart';
import '../../../shared/widgets/quiz_card_tile.dart';
import '../../../shared/widgets/section_rail.dart';
import '../../../shared/widgets/widgets.dart';
import '../../discover/data/discover_repository.dart';
import '../../quiz/domain/quiz_card.dart';
import '../data/subscription_repository.dart';
import 'premium_gate.dart';
import 'premium_mark.dart';

/// What premium packs are to this player: open with their plan, open to everyone for now,
/// offered by the store, or closed to an account the store is closed to. Null until the
/// plan is read.
enum PremiumStanding {
  open,
  launch,
  offered,
  closed;

  bool get locked => this == offered || this == closed;
}

PremiumStanding? premiumStanding(WidgetRef ref) {
  final plan = ref.watch(entitlementsProvider).value;
  if (plan == null) return null;
  if (plan.has(Capability.premiumPacks)) {
    return plan.isLaunchPerk(Capability.premiumPacks)
        ? PremiumStanding.launch
        : PremiumStanding.open;
  }
  return ref.watch(storeOpenProvider) ? PremiumStanding.offered : PremiumStanding.closed;
}

String? _standingLine(L10n l10n, PremiumStanding? standing) => switch (standing) {
  PremiumStanding.open => l10n.premiumSectionOpen,
  PremiumStanding.launch => l10n.premiumSectionLaunch,
  PremiumStanding.offered => l10n.premiumSectionStore,
  PremiumStanding.closed => l10n.premiumSectionClosed,
  null => null,
};

/// Home's and Discover's section of premium packs, under a line on what they are to this
/// player. Its places build it only when [premiumPreviewProvider] has some.
class PremiumRail extends ConsumerWidget {
  const PremiumRail({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return _PremiumBand(
      cards: ref.watch(premiumPreviewProvider).value ?? const [],
      onSeeAll: () => context.push(Routes.premium),
    );
  }
}

/// Premium packs to pick one from: at the top of a quiz picker and on Home's party side.
/// Nothing while there are none.
class PremiumPicks extends ConsumerWidget {
  const PremiumPicks({
    required this.onPick,
    super.key,
    this.formats,
    this.onSeeAll,
    this.padding = const EdgeInsets.only(bottom: LammaSpace.lg),
  });

  final ValueChanged<QuizCard> onPick;

  /// The formats the picker takes, as the server reads them; null for any.
  final String? formats;
  final VoidCallback? onSeeAll;

  /// Around the section, only while there is one.
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final cards = ref.watch(premiumPicksProvider(formats: formats)).value ?? const <QuizCard>[];
    if (cards.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: padding,
      child: _PremiumBand(cards: cards, onPick: onPick, onSeeAll: onSeeAll),
    );
  }
}

/// A rail of premium packs on a band of gold, set apart from the other sections.
class _PremiumBand extends ConsumerWidget {
  const _PremiumBand({required this.cards, this.onSeeAll, this.onPick});

  final List<QuizCard> cards;
  final VoidCallback? onSeeAll;
  final ValueChanged<QuizCard>? onPick;

  /// Wider than the other rails' cards.
  static const double _cardWidth = 232;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final gold = context.colors.coin;
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [gold.withValues(alpha: 0.22), gold.withValues(alpha: 0.06)],
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: LammaSpace.lg),
        child: SectionRail(
          title: l10n.premiumSection,
          subtitle: _standingLine(l10n, premiumStanding(ref)),
          leading: const ExcludeSemantics(child: PremiumMark(size: 28)),
          cards: cards,
          onSeeAll: onSeeAll,
          onPick: onPick,
          cardWidth: _cardWidth,
        ),
      ),
    );
  }
}

/// Every premium pack, most played first, under what they are to this player and, while
/// the store is open to the account and the plan does not open them, the way to open them.
class PremiumScreen extends ConsumerStatefulWidget {
  const PremiumScreen({super.key});

  static const pageSize = 20;

  @override
  ConsumerState<PremiumScreen> createState() => _PremiumScreenState();
}

class _PremiumScreenState extends ConsumerState<PremiumScreen> {
  Paged<QuizCard>? _page;
  Object? _error;
  bool _loading = false;

  /// Bumped on every reload so a slow page of the previous load is dropped.
  int _generation = 0;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load({bool more = false}) async {
    // A scroll that ends after the last page arrived would otherwise ask for the first again.
    if (more && (_loading || !(_page?.hasMore ?? false))) return;
    final generation = more ? _generation : ++_generation;
    setState(() {
      _loading = true;
      if (!more) {
        _page = null;
        _error = null;
      }
    });
    try {
      final next = await ref
          .read(discoverRepositoryProvider)
          .premium(cursor: more ? _page!.nextCursor : null, limit: PremiumScreen.pageSize);
      if (!mounted || generation != _generation) return;
      setState(() => _page = more && _page != null ? _page!.append(next) : next);
    } catch (e) {
      if (!mounted || generation != _generation) return;
      if (more) {
        showError(context, e);
      } else {
        setState(() => _error = e);
      }
    } finally {
      if (mounted && generation == _generation) setState(() => _loading = false);
    }
  }

  Future<void> _refresh() async {
    ref.invalidate(premiumPreviewProvider);
    await _load();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final c = context.colors;
    final page = _page;
    final error = _error;
    final standing = premiumStanding(ref);
    return LammaScaffold(
      appBar: LammaAppBar(title: l10n.premiumSection),
      body: RefreshIndicator(
        color: c.saffron,
        backgroundColor: c.surface,
        onRefresh: _refresh,
        child: NotificationListener<ScrollNotification>(
          onNotification: (n) {
            if (n.metrics.extentAfter < 400) _load(more: true);
            return false;
          },
          child: CustomScrollView(
            physics: const AlwaysScrollableScrollPhysics(),
            slivers: [
              if (standing != null)
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(
                    LammaSpace.gutter,
                    LammaSpace.sm,
                    LammaSpace.gutter,
                    LammaSpace.md,
                  ),
                  sliver: SliverToBoxAdapter(child: _StandingCard(standing: standing)),
                )
              else
                const SliverToBoxAdapter(child: SizedBox(height: LammaSpace.sm)),
              if (error != null)
                SliverToBoxAdapter(child: EmptyState(title: describeError(context, error)))
              else if (page == null)
                const SliverToBoxAdapter(
                  child: Padding(
                    padding: EdgeInsets.all(LammaSpace.xl),
                    child: Center(child: CircularProgressIndicator()),
                  ),
                )
              else if (page.items.isEmpty)
                SliverToBoxAdapter(
                  child: EmptyState(mood: MascotMood.thinking, title: l10n.noPremium),
                )
              else
                SliverPadding(
                  padding: const EdgeInsets.symmetric(horizontal: LammaSpace.gutter),
                  sliver: SliverList.separated(
                    itemCount: page.items.length,
                    separatorBuilder: (_, _) => const SizedBox(height: LammaSpace.md),
                    itemBuilder: (context, i) =>
                        QuizCardTile(card: page.items[i], horizontal: true),
                  ),
                ),
              if (page != null && page.hasMore)
                const SliverToBoxAdapter(
                  child: Padding(
                    padding: EdgeInsets.all(LammaSpace.lg),
                    child: Center(child: CircularProgressIndicator()),
                  ),
                ),
              SliverToBoxAdapter(
                child: SizedBox(height: LammaSpace.xxl + MediaQuery.paddingOf(context).bottom),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _StandingCard extends ConsumerWidget {
  const _StandingCard({required this.standing});

  final PremiumStanding standing;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;
    final l10n = context.l10n;
    return GlowCard(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              PremiumMark(size: 40, locked: standing.locked),
              const SizedBox(width: LammaSpace.md),
              Expanded(
                child: Text(
                  _standingLine(l10n, standing)!,
                  style: LammaType.titleMd.copyWith(color: c.textPrimary),
                ),
              ),
            ],
          ),
          if (standing == PremiumStanding.offered) ...[
            const SizedBox(height: LammaSpace.md),
            LammaButton(
              label: l10n.premiumUnlock,
              icon: const Icon(LammaIcons.crown),
              onPressed: () => offerPremium(context, ref),
            ),
          ],
        ],
      ),
    );
  }
}
