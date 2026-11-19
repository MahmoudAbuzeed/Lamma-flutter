import 'package:flutter/material.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

import '../../../core/errors/error_presenter.dart';
import '../../../core/l10n/l10n.dart';
import '../../../core/theme/theme.dart';
import '../../../shared/motion/motion.dart';
import '../../../shared/widgets/quiz_card_tile.dart';
import '../../../shared/widgets/widgets.dart';
import '../data/community_repository.dart';

/// `GET /me/favorites`: the quizzes the user hearted, newest first, with a
/// server-side title search.
class FavoritesScreen extends ConsumerStatefulWidget {
  const FavoritesScreen({super.key});

  @override
  ConsumerState<FavoritesScreen> createState() => _FavoritesScreenState();
}

class _FavoritesScreenState extends ConsumerState<FavoritesScreen> {
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final l10n = context.l10n;
    final searching = _query.isNotEmpty;
    final favorites = searching
        ? ref.watch(favoritesSearchProvider(_query))
        : ref.watch(favoritesProvider);
    return LammaScaffold(
      accent: c.wrong,
      appBar: LammaAppBar(title: l10n.favorites),
      body: Column(
        children: [
          ListSearchField(
            hint: l10n.searchFavoritesHint,
            onQuery: (q) => setState(() => _query = q),
          ),
          Expanded(
            child: RefreshIndicator(
              color: c.saffron,
              backgroundColor: c.surface,
              onRefresh: () async {
                ref.invalidate(favoriteIdsProvider);
                await (searching
                    ? ref.read(favoritesSearchProvider(_query).future)
                    : ref.read(favoritesProvider.future));
              },
              child: favorites.when(
                loading: () => const Center(child: CircularProgressIndicator()),
                error: (e, _) => ListView(
                  children: [
                    const SizedBox(height: 120),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: LammaSpace.xl),
                      child: Text(
                        describeError(context, e),
                        style: LammaType.bodyMd.copyWith(color: c.textSecondary),
                        textAlign: TextAlign.center,
                      ),
                    ),
                  ],
                ),
                data: (page) => page.items.isEmpty
                    ? ListView(
                        padding: const EdgeInsets.all(LammaSpace.xl),
                        children: [
                          const SizedBox(height: 40),
                          EmptyState(
                            mood: searching ? MascotMood.thinking : MascotMood.sleepy,
                            title: searching ? l10n.noResults : l10n.noFavorites,
                          ),
                        ],
                      )
                    : ListView.separated(
                        padding: const EdgeInsets.all(LammaSpace.gutter),
                        itemCount: page.items.length,
                        separatorBuilder: (_, _) => const SizedBox(height: LammaSpace.md),
                        itemBuilder: (context, i) => StaggerIn(
                          index: i,
                          child: QuizCardTile(card: page.items[i], horizontal: true),
                        ),
                      ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
