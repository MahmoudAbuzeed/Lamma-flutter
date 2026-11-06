import 'dart:async';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

import '../../../core/errors/error_presenter.dart';
import '../../../core/l10n/l10n.dart';
import '../../../core/router/routes.dart';
import '../../../core/theme/theme.dart';
import '../../../shared/motion/motion.dart';
import '../../../shared/widgets/quiz_card_tile.dart';
import '../../../shared/widgets/widgets.dart';
import '../../home/presentation/widgets/home_widgets.dart';
import '../../quiz/domain/quiz_enums.dart';
import '../data/discover_repository.dart';

class DiscoverTab extends ConsumerWidget {
  const DiscoverTab({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final c = context.colors;
    final categories = ref.watch(categoriesProvider);
    return SafeArea(
      child: CustomScrollView(
        slivers: [
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(LammaSpace.gutter, 8, LammaSpace.gutter, 0),
            sliver: SliverToBoxAdapter(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(l10n.tabDiscover, style: LammaType.displayLg.copyWith(color: c.textPrimary)),
                  const SizedBox(height: 12),
                  Squishy(
                    onTap: () => context.push(Routes.search),
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
                      decoration: ShapeDecoration(
                        color: c.surface,
                        shape: LammaShape.squircle(
                          LammaRadius.md,
                          side: BorderSide(color: c.outline),
                        ),
                      ),
                      child: Row(
                        children: [
                          Icon(Icons.search_rounded, color: c.textMuted),
                          const SizedBox(width: 10),
                          Text(
                            l10n.searchHint,
                            style: LammaType.bodyLg.copyWith(color: c.textMuted),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  LammaButton(
                    label: l10n.random,
                    kind: LammaButtonKind.secondary,
                    icon: const Icon(Icons.casino_rounded),
                    onPressed: () async {
                      try {
                        final card = await ref.read(discoverRepositoryProvider).random();
                        if (card != null && context.mounted) {
                          unawaited(context.push(Routes.quiz(card.id)));
                        }
                      } catch (e) {
                        if (context.mounted) showError(context, e);
                      }
                    },
                  ),
                  const SizedBox(height: 20),
                  Text(l10n.categories, style: LammaType.displaySm.copyWith(color: c.textPrimary)),
                  const SizedBox(height: 8),
                ],
              ),
            ),
          ),
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(LammaSpace.gutter, 0, LammaSpace.gutter, 32),
            sliver: SliverGrid(
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 3,
                mainAxisSpacing: 10,
                crossAxisSpacing: 10,
                childAspectRatio: 1.15,
              ),
              delegate: SliverChildBuilderDelegate(
                (context, i) => CategoryTile(category: categories.value![i], index: i),
                childCount: categories.value?.length ?? 0,
              ),
            ),
          ),
        ],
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
    return LammaScaffold(
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        title: TextField(
          controller: _ctrl,
          autofocus: true,
          textInputAction: TextInputAction.search,
          decoration: InputDecoration(
            hintText: l10n.searchHint,
            isDense: true,
            prefixIcon: const Icon(Icons.search_rounded),
          ),
          onSubmitted: (v) => setState(() => _query = v),
          onChanged: (v) {
            if (v.length >= 2 || v.isEmpty) setState(() => _query = v);
          },
        ),
      ),
      body: Column(
        children: [
          SizedBox(
            height: 48,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: LammaSpace.gutter),
              children: [
                for (final f in QuizFormat.values.where((f) => f != QuizFormat.unknown))
                  Padding(
                    padding: const EdgeInsetsDirectional.only(end: 6),
                    child: FilterChip(
                      label: Text(f.emoji),
                      selected: _format == f,
                      onSelected: (v) => setState(() => _format = v ? f : null),
                    ),
                  ),
              ],
            ),
          ),
          Expanded(
            child: results.when(
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (e, _) => Center(child: Text(describeError(context, e))),
              data: (cards) => cards.isEmpty
                  ? Center(
                      child: Mascot(
                        size: 100,
                        mood: _query.isEmpty ? MascotMood.idle : MascotMood.thinking,
                      ),
                    )
                  : ListView.separated(
                      padding: const EdgeInsets.all(LammaSpace.gutter),
                      itemCount: cards.length,
                      separatorBuilder: (_, _) => const SizedBox(height: 10),
                      itemBuilder: (context, i) => StaggerIn(
                        index: i,
                        child: QuizCardTile(card: cards[i], horizontal: true),
                      ),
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

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final arabic = Localizations.localeOf(context).languageCode == 'ar';
    final categories = ref.watch(categoriesProvider).value ?? const [];
    final category = categories.where((x) => x.id == widget.categoryId).firstOrNull;
    final list = ref.watch(categoryQuizzesProvider(widget.categoryId, subcategoryId: _sub));
    return LammaScaffold(
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        title: Text('${category?.icon ?? ''} ${category?.localized(arabic) ?? ''}'),
      ),
      body: Column(
        children: [
          if (category != null && category.subcategories.isNotEmpty)
            SizedBox(
              height: 48,
              child: ListView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: LammaSpace.gutter),
                children: [
                  for (final s in category.subcategories)
                    Padding(
                      padding: const EdgeInsetsDirectional.only(end: 6),
                      child: FilterChip(
                        label: Text(s.localized(arabic)),
                        selected: _sub == s.id,
                        onSelected: (v) => setState(() => _sub = v ? s.id : null),
                      ),
                    ),
                ],
              ),
            ),
          Expanded(
            child: list.when(
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (e, _) => Center(
                child: Text(describeError(context, e), style: TextStyle(color: c.textSecondary)),
              ),
              data: (page) => page.items.isEmpty
                  ? const Center(child: Mascot(size: 100, mood: MascotMood.thinking))
                  : ListView.separated(
                      padding: const EdgeInsets.all(LammaSpace.gutter),
                      itemCount: page.items.length,
                      separatorBuilder: (_, _) => const SizedBox(height: 10),
                      itemBuilder: (context, i) => StaggerIn(
                        index: i,
                        child: QuizCardTile(card: page.items[i], horizontal: true),
                      ),
                    ),
            ),
          ),
        ],
      ),
    );
  }
}
