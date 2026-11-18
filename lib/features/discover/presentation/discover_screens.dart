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
import '../../../shared/widgets/section_rail.dart';
import '../../../shared/widgets/widgets.dart';
import '../../quiz/domain/quiz_card.dart';
import '../../quiz/domain/quiz_enums.dart';
import '../../quiz/presentation/format_label.dart';
import '../data/discover_repository.dart';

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
    return RefreshIndicator(
      color: c.saffron,
      backgroundColor: c.surface,
      onRefresh: () async {
        ref
          ..invalidate(discoverFeedProvider)
          ..invalidate(categoriesProvider);
        await ref.read(categoriesProvider.future);
      },
      child: CustomScrollView(
        slivers: [
          SliverToBoxAdapter(child: PageHeader(title: l10n.tabDiscover)),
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
                    icon: const Icon(Icons.casino_rounded),
                    onPressed: () => _random(context, ref),
                  ),
                  if (packsOn) ...[
                    const SizedBox(height: LammaSpace.md),
                    FeatureCard(
                      emoji: '🎁',
                      accent: c.lilac,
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
            padding: const EdgeInsets.only(top: LammaSpace.xl, bottom: LammaSpace.sm),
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
                padding: const EdgeInsets.only(top: LammaSpace.xl),
                sliver: SliverToBoxAdapter(
                  child: SectionRail(
                    title: title,
                    cards: cards,
                    onSeeAll: () => context.push(Routes.discoverList(slice)),
                  ),
                ),
              ),
          SliverToBoxAdapter(
            child: SizedBox(height: LammaSpace.lg + MediaQuery.paddingOf(context).bottom),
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
            label: (f) => f.chip(l10n),
            allLabel: l10n.all,
            onSelected: (f) => setState(() => _format = f),
          ),
          Expanded(
            child: QuizResultList(
              value: results,
              empty: EmptyState(
                mood: idle ? MascotMood.idle : MascotMood.thinking,
                title: idle ? l10n.searchHint : l10n.noResults,
                body: idle ? l10n.searchEmptyHint : null,
              ),
            ),
          ),
        ],
      ),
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
      appBar: LammaAppBar(
        title: category == null ? null : '${category.icon ?? ''} ${category.localized(arabic)}',
      ),
      body: Column(
        children: [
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
