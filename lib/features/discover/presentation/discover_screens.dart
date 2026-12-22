import 'dart:async';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

import '../../../core/errors/error_presenter.dart';
import '../../../core/flags/feature_flags.dart';
import '../../../core/l10n/l10n.dart';
import '../../../core/providers/core_providers.dart';
import '../../../core/router/routes.dart';
import '../../../core/theme/theme.dart';
import '../../../shared/motion/motion.dart';
import '../../../shared/widgets/quiz_card_tile.dart';
import '../../../shared/widgets/quiz_style.dart';
import '../../../shared/widgets/section_rail.dart';
import '../../../shared/widgets/widgets.dart';
import '../../monetization/presentation/premium_section.dart';
import '../../quiz/domain/quiz_card.dart';
import '../../quiz/domain/quiz_enums.dart';
import '../../quiz/presentation/format_label.dart';
import '../data/discover_repository.dart';
import '../domain/discover.dart';

/// Discover is for browsing: search, categories and the full feeds.
class DiscoverTab extends ConsumerWidget {
  const DiscoverTab({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final c = context.colors;
    final categories = ref.watch(categoriesProvider);
    final feed = ref.watch(discoverFeedProvider).value;
    final packsOn = ref.watch(flagProvider(FlagKeys.aiPacks));
    final hasPremium = ref.watch(premiumPreviewProvider).value?.isNotEmpty ?? false;
    return RefreshIndicator(
      color: c.saffron,
      backgroundColor: c.surface,
      onRefresh: () async {
        ref
          ..invalidate(discoverFeedProvider)
          ..invalidate(categoriesProvider)
          ..invalidate(premiumPreviewProvider);
        await ref.read(categoriesProvider.future);
      },
      child: CustomScrollView(
        slivers: [
          SliverToBoxAdapter(child: PageHeader(title: l10n.tabDiscover)),
          if (hasPremium)
            const SliverPadding(
              padding: EdgeInsets.only(bottom: LammaSpace.lg),
              sliver: SliverToBoxAdapter(child: PremiumRail()),
            ),
          SliverPadding(
            padding: const EdgeInsets.symmetric(horizontal: LammaSpace.gutter),
            sliver: SliverToBoxAdapter(
              child: Column(
                children: [
                  SearchField(onTap: () => context.push(Routes.search)),
                  const SizedBox(height: LammaSpace.md),
                  LammaButton(
                    label: l10n.random,
                    kind: LammaButtonKind.secondary,
                    size: LammaButtonSize.md,
                    icon: const Icon(LammaIcons.dice),
                    onPressed: () => _random(context, ref),
                  ),
                  if (packsOn) ...[
                    const SizedBox(height: LammaSpace.md),
                    FeatureCard(
                      emoji: '🎁',
                      hue: PaneHue.amethyst,
                      title: l10n.packs,
                      subtitle: l10n.packsSubtitle,
                      onTap: () => context.push(Routes.packs),
                    ),
                  ],
                ],
              ),
            ),
          ),
          SliverPadding(
            padding: const EdgeInsets.only(top: LammaSpace.xxl, bottom: LammaSpace.md),
            sliver: SliverToBoxAdapter(child: SectionHeader(title: l10n.categories)),
          ),
          CategoryGrid(categories: categories.value),
          for (final (title, slice, cards) in [
            (l10n.popular, 'popular', feed?.popular),
            (l10n.newest, 'newest', feed?.newest),
            (l10n.nearYou, 'nearYou', feed?.nearYou),
          ])
            if (cards == null || cards.isNotEmpty)
              SliverPadding(
                padding: const EdgeInsets.only(top: LammaSpace.xxl),
                sliver: SliverToBoxAdapter(
                  child: SectionRail(
                    title: title,
                    cards: cards,
                    onSeeAll: () => context.push(Routes.discoverList(slice)),
                  ),
                ),
              ),
          SliverToBoxAdapter(
            child: SizedBox(height: LammaSpace.xl + MediaQuery.paddingOf(context).bottom),
          ),
        ],
      ),
    );
  }

  Future<void> _random(BuildContext context, WidgetRef ref) async {
    try {
      final card = await ref
          .read(discoverRepositoryProvider)
          .random(lang: ref.read(localeControllerProvider).wire);
      if (card != null && context.mounted) unawaited(context.push(Routes.quiz(card.id)));
    } catch (e) {
      if (context.mounted) showError(context, e);
    }
  }
}

/// Vertical list of quiz cards with the shared loading, error and empty states.
class QuizResultList extends StatelessWidget {
  const QuizResultList({required this.value, required this.empty, super.key});

  final AsyncValue<List<QuizCard>> value;
  final Widget empty;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return value.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (e, _) => Center(
        child: Padding(
          padding: const EdgeInsets.all(LammaSpace.xl),
          child: Text(
            describeError(context, e),
            style: LammaType.bodyMd.copyWith(color: c.textSecondary),
            textAlign: TextAlign.center,
          ),
        ),
      ),
      data: (cards) => cards.isEmpty
          ? Center(child: SingleChildScrollView(child: empty))
          : ListView.separated(
              padding: const EdgeInsets.all(LammaSpace.gutter),
              itemCount: cards.length,
              separatorBuilder: (_, _) => const SizedBox(height: LammaSpace.md),
              itemBuilder: (context, i) => StaggerIn(
                index: i,
                child: QuizCardTile(card: cards[i], horizontal: true),
              ),
            ),
    );
  }
}

class SearchScreen extends ConsumerStatefulWidget {
  const SearchScreen({super.key});

  @override
  ConsumerState<SearchScreen> createState() => _SearchScreenState();
}

class _SearchScreenState extends ConsumerState<SearchScreen> {
  final _ctrl = TextEditingController();
  String _query = '';
  QuizFormat? _format;

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final results = ref.watch(searchQuizzesProvider(_query, format: _format?.wire));
    final idle = _query.isEmpty && _format == null;
    return LammaScaffold(
      appBar: LammaAppBar(
        titleWidget: SearchField.live(
          controller: _ctrl,
          autofocus: true,
          onSubmitted: (v) => setState(() => _query = v.trim()),
          onChanged: (v) {
            if (v.trim().length >= 2 || v.isEmpty) setState(() => _query = v.trim());
          },
        ),
      ),
      body: Column(
        children: [
          FilterChipRail<QuizFormat>(
            items: [...QuizFormat.values.where((f) => f != QuizFormat.unknown)],
            selected: _format,
            label: (f) => f.label(l10n),
            allLabel: l10n.all,
            onSelected: (f) => setState(() => _format = f),
          ),
          Expanded(
            child: results.hasValue && !results.isLoading && results.requireValue.isEmpty
                ? _SearchEmpty(idle: idle)
                : QuizResultList(value: results, empty: const SizedBox.shrink()),
          ),
        ],
      ),
    );
  }
}

/// Nothing typed or nothing found: the categories are the way on from here.
class _SearchEmpty extends ConsumerWidget {
  const _SearchEmpty({required this.idle});

  final bool idle;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    return CustomScrollView(
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      slivers: [
        SliverToBoxAdapter(
          child: EmptyState(
            mood: idle ? MascotMood.idle : MascotMood.thinking,
            mascotSize: 80,
            title: idle ? l10n.searchHint : l10n.noResults,
            body: idle ? l10n.searchEmptyHint : l10n.searchTryOther,
          ),
        ),
        SliverPadding(
          padding: const EdgeInsets.only(bottom: LammaSpace.md),
          sliver: SliverToBoxAdapter(child: SectionHeader(title: l10n.categories)),
        ),
        CategoryGrid(categories: ref.watch(categoriesProvider).value),
        const SliverToBoxAdapter(child: SizedBox(height: LammaSpace.xl)),
      ],
    );
  }
}

class CategoryScreen extends ConsumerStatefulWidget {
  const CategoryScreen({required this.categoryId, super.key});

  final String categoryId;

  @override
  ConsumerState<CategoryScreen> createState() => _CategoryScreenState();
}

class _CategoryScreenState extends ConsumerState<CategoryScreen> {
  String? _sub;
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final arabic = Localizations.localeOf(context).languageCode == 'ar';
    final categories = ref.watch(categoriesProvider).value ?? const [];
    final category = categories.where((x) => x.id == widget.categoryId).firstOrNull;
    final searching = _query.isNotEmpty;
    final list = searching
        ? ref.watch(searchQuizzesProvider(_query, categoryId: widget.categoryId))
        : ref
              .watch(categoryQuizzesProvider(widget.categoryId, subcategoryId: _sub))
              .whenData((page) => page.items);
    final subs = category?.subcategories ?? const [];
    return LammaScaffold(
      appBar: const LammaAppBar(),
      body: Column(
        children: [
          if (category != null) _CategoryStrip(category: category, arabic: arabic),
          ListSearchField(
            hint: l10n.searchInCategoryHint,
            onQuery: (q) => setState(() => _query = q),
          ),
          if (subs.isNotEmpty && !searching)
            FilterChipRail(
              items: subs,
              selected: subs.where((s) => s.id == _sub).firstOrNull,
              label: (s) => s.localized(arabic),
              allLabel: l10n.all,
              onSelected: (s) => setState(() => _sub = s?.id),
            ),
          Expanded(
            child: QuizResultList(
              value: list,
              empty: EmptyState(
                mood: MascotMood.thinking,
                title: searching ? l10n.noResults : l10n.noQuizzesHere,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// The category's name and picture on its own colour of glass, the same pane as its tile in
/// the grid.
class _CategoryStrip extends StatelessWidget {
  const _CategoryStrip({required this.category, required this.arabic});

  final Category category;
  final bool arabic;

  @override
  Widget build(BuildContext context) {
    final hue = categoryHue(category.slug);
    final icon = category.icon;
    return Padding(
      padding: const EdgeInsets.fromLTRB(LammaSpace.gutter, 0, LammaSpace.gutter, LammaSpace.xs),
      child: GlassPane(
        hue: hue,
        padding: const EdgeInsets.symmetric(horizontal: LammaSpace.lg, vertical: LammaSpace.md),
        child: Row(
          children: [
            Expanded(
              child: Semantics(
                header: true,
                child: Text(
                  category.localized(arabic),
                  style: LammaType.displaySm.copyWith(color: context.pane(hue).on),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ),
            const SizedBox(width: LammaSpace.md),
            LammaEmoji(icon == null || icon.isEmpty ? '🎲' : icon, size: 40),
          ],
        ),
      ),
    );
  }
}
