import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

import '../../../core/flags/feature_flags.dart';
import '../../../core/l10n/l10n.dart';
import '../../../core/providers/core_providers.dart';
import '../../../core/router/routes.dart';
import '../../../core/theme/theme.dart';
import '../../../shared/widgets/quiz_card_tile.dart';
import '../../../shared/widgets/widgets.dart';
import '../../discover/data/discover_repository.dart';
import '../../discover/domain/discover.dart';
import '../../monetization/presentation/premium_gate.dart';
import '../../monetization/presentation/premium_section.dart';
import '../../party_packs/data/party_packs.dart';
import '../../party_packs/presentation/my_packs_screen.dart';
import '../../quiz/domain/quiz_card.dart';

/// The host's quiz picker: premium packs, then a category and one of its quizzes. Pops
/// with the chosen [QuizCard].
class QuizPickerScreen extends ConsumerStatefulWidget {
  const QuizPickerScreen({super.key, this.forParty = false});

  /// Picking for a party: my packs and Lamma's party packs come before the categories,
  /// and only the formats a party plays in full.
  final bool forParty;

  @override
  ConsumerState<QuizPickerScreen> createState() => _QuizPickerScreenState();
}

class _QuizPickerScreenState extends ConsumerState<QuizPickerScreen> {
  final _body = GlobalKey<QuizPickerBodyState>();
  String? _title;

  /// The host's plan opens a premium pack for the whole room, so it is asked of the one
  /// who picks.
  Future<void> _pick(QuizCard card) async {
    if (!await ensurePremiumPack(context, ref, card) || !mounted) return;
    context.pop(card);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return PopScope(
      canPop: _title == null,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _body.currentState?.back();
      },
      child: LammaScaffold(
        appBar: LammaAppBar(
          title: _title ?? (widget.forParty ? l10n.pickForParty : l10n.pickCategory),
        ),
        body: QuizPickerBody(
          key: _body,
          forParty: widget.forParty,
          onPick: _pick,
          onCategory: (name) => setState(() => _title = name),
        ),
      ),
    );
  }
}

class QuizPickerBody extends ConsumerStatefulWidget {
  const QuizPickerBody({required this.onPick, super.key, this.onCategory, this.forParty = false});

  final ValueChanged<QuizCard> onPick;
  final bool forParty;

  /// The open category's name, or null back on the category grid.
  final ValueChanged<String?>? onCategory;

  @override
  ConsumerState<QuizPickerBody> createState() => QuizPickerBodyState();
}

class QuizPickerBodyState extends ConsumerState<QuizPickerBody> {
  Category? _category;
  Subcategory? _sub;
  String _query = '';

  void back() => _open(null);

  void _open(Category? category) {
    setState(() {
      _category = category;
      _sub = null;
      _query = '';
    });
    final arabic = Localizations.localeOf(context).languageCode == 'ar';
    widget.onCategory?.call(category?.localized(arabic));
  }

  @override
  Widget build(BuildContext context) {
    final arabic = Localizations.localeOf(context).languageCode == 'ar';
    final category = _category;
    final searching = _query.trim().length >= 2;
    final formats = widget.forParty ? partyFormatsQuery : null;
    final results = searching
        ? ref.watch(
            searchQuizzesProvider(_query.trim(), categoryId: category?.id, formats: formats),
          )
        : null;
    return CustomScrollView(
      slivers: [
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(
              LammaSpace.gutter,
              LammaSpace.sm,
              LammaSpace.gutter,
              LammaSpace.md,
            ),
            child: SearchField.live(
              key: ValueKey('search-${category?.id}'),
              hint: context.l10n.searchHint,
              onChanged: (v) => setState(() => _query = v),
            ),
          ),
        ),
        if (results != null)
          _QuizList(cards: results.value, loading: results.isLoading, onPick: widget.onPick)
        else if (category == null) ...[
          SliverToBoxAdapter(
            child: PremiumPicks(formats: formats, onPick: widget.onPick),
          ),
          if (widget.forParty) ...[
            _MyPacksSection(onPick: widget.onPick),
            _LammaPacksSection(onPick: widget.onPick),
            _PlayersPacksSection(onPick: widget.onPick, forParty: true),
            SliverToBoxAdapter(
              child: SectionHeader(
                title: context.l10n.pickCategory,
                padding: const EdgeInsets.fromLTRB(
                  LammaSpace.gutter,
                  LammaSpace.lg,
                  LammaSpace.gutter,
                  LammaSpace.sm,
                ),
              ),
            ),
          ],
          CategoryGrid(categories: ref.watch(categoriesProvider).value, onPick: _open),
          if (!widget.forParty) _PlayersPacksSection(onPick: widget.onPick),
        ] else ...[
          if (category.subcategories.isNotEmpty)
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.only(bottom: LammaSpace.sm),
                child: FilterChipRail<Subcategory>(
                  items: category.subcategories,
                  selected: _sub,
                  label: (s) => s.localized(arabic),
                  allLabel: context.l10n.all,
                  onSelected: (s) => setState(() => _sub = s),
                ),
              ),
            ),
          Builder(
            builder: (context) {
              final page = ref.watch(
                categoryQuizzesProvider(category.id, subcategoryId: _sub?.id, formats: formats),
              );
              return _QuizList(
                cards: page.value?.items,
                loading: page.isLoading,
                onPick: widget.onPick,
              );
            },
          ),
        ],
        const SliverToBoxAdapter(child: SizedBox(height: LammaSpace.xxl)),
      ],
    );
  }
}

class _QuizList extends StatelessWidget {
  const _QuizList({required this.cards, required this.loading, required this.onPick});

  final List<QuizCard>? cards;
  final bool loading;
  final ValueChanged<QuizCard> onPick;

  @override
  Widget build(BuildContext context) {
    final list = cards ?? const <QuizCard>[];
    if (list.isEmpty) {
      return SliverToBoxAdapter(
        child: loading
            ? const Padding(
                padding: EdgeInsets.all(LammaSpace.xl),
                child: Center(child: CircularProgressIndicator()),
              )
            : EmptyState(mascotSize: 80, title: context.l10n.noResults),
      );
    }
    return SliverPadding(
      padding: const EdgeInsets.symmetric(horizontal: LammaSpace.gutter),
      sliver: SliverList.separated(
        itemCount: list.length,
        separatorBuilder: (_, _) => const SizedBox(height: LammaSpace.sm),
        itemBuilder: (context, i) =>
            QuizCardTile(card: list[i], horizontal: true, onTap: () => onPick(list[i])),
      ),
    );
  }
}

/// «باكدجاتي»: my published packs to play, and a way to make one now.
class _MyPacksSection extends ConsumerWidget {
  const _MyPacksSection({required this.onPick});

  final ValueChanged<QuizCard> onPick;

  Future<void> _make(BuildContext context) async {
    final card = await context.push<QuizCard>(Routes.packNew);
    if (card != null) onPick(card);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    if (!ref.watch(flagProvider(FlagKeys.studio))) {
      return const SliverToBoxAdapter(child: SizedBox.shrink());
    }
    final packs = [
      for (final q in ref.watch(myPacksProvider).value ?? const <QuizCard>[])
        if (q.published) q,
    ];
    return SliverPadding(
      padding: const EdgeInsets.symmetric(horizontal: LammaSpace.gutter),
      sliver: SliverList.list(
        children: [
          SectionHeader(title: l10n.myPacks, padding: EdgeInsets.zero),
          const SizedBox(height: LammaSpace.sm),
          for (final card in packs) ...[
            PackRow(card: card, onPick: onPick),
            const SizedBox(height: LammaSpace.sm),
          ],
          LammaListRow(
            icon: LammaIcons.add,
            title: l10n.newQuestionPack,
            subtitle: packs.isEmpty ? l10n.makePackBody : null,
            onTap: () => _make(context),
          ),
        ],
      ),
    );
  }
}

/// «حزم اللاعبين»: the most played packs other players made public, and
/// the way to all of them.
class _PlayersPacksSection extends ConsumerWidget {
  const _PlayersPacksSection({required this.onPick, this.forParty = false});

  final ValueChanged<QuizCard> onPick;
  final bool forParty;

  Future<void> _seeAll(BuildContext context) async {
    final card = await context.push<QuizCard>(Routes.playersPacks(pick: true, party: forParty));
    if (card != null) onPick(card);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final packs =
        ref.watch(topPlayersPacksProvider(formats: forParty ? partyFormatsQuery : null)).value ??
        const <QuizCard>[];
    if (packs.isEmpty) return const SliverToBoxAdapter(child: SizedBox.shrink());
    return SliverPadding(
      padding: const EdgeInsets.fromLTRB(LammaSpace.gutter, LammaSpace.lg, LammaSpace.gutter, 0),
      sliver: SliverList.list(
        children: [
          SectionHeader(
            title: l10n.playersPacks,
            subtitle: l10n.playersPacksBody,
            onSeeAll: () => _seeAll(context),
            padding: EdgeInsets.zero,
          ),
          const SizedBox(height: LammaSpace.sm),
          for (final card in packs) ...[
            QuizCardTile(card: card, horizontal: true, byline: true, onTap: () => onPick(card)),
            const SizedBox(height: LammaSpace.sm),
          ],
        ],
      ),
    );
  }
}

/// «من لمّة»: the starter packs made for parties, without the premium ones.
class _LammaPacksSection extends ConsumerWidget {
  const _LammaPacksSection({required this.onPick});

  final ValueChanged<QuizCard> onPick;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final packs = ref.watch(partyPacksProvider).value ?? const <QuizCard>[];
    if (packs.isEmpty) return const SliverToBoxAdapter(child: SizedBox.shrink());
    return SliverPadding(
      padding: const EdgeInsets.fromLTRB(LammaSpace.gutter, LammaSpace.lg, LammaSpace.gutter, 0),
      sliver: SliverList.list(
        children: [
          SectionHeader(title: context.l10n.fromLamma, padding: EdgeInsets.zero),
          const SizedBox(height: LammaSpace.sm),
          for (final card in packs) ...[
            QuizCardTile(card: card, horizontal: true, onTap: () => onPick(card)),
            const SizedBox(height: LammaSpace.sm),
          ],
        ],
      ),
    );
  }
}
