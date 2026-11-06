import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

import '../../../core/l10n/l10n.dart';
import '../../../core/theme/theme.dart';
import '../../../shared/widgets/quiz_card_tile.dart';
import '../../../shared/widgets/widgets.dart';
import '../../discover/data/discover_repository.dart';
import '../../discover/domain/discover.dart';
import '../../quiz/domain/quiz_card.dart';

/// The host's quiz picker: a category, then one of its quizzes. Pops with the
/// chosen [QuizCard].
class QuizPickerScreen extends StatefulWidget {
  const QuizPickerScreen({super.key});

  @override
  State<QuizPickerScreen> createState() => _QuizPickerScreenState();
}

class _QuizPickerScreenState extends State<QuizPickerScreen> {
  final _body = GlobalKey<QuizPickerBodyState>();
  String? _title;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return PopScope(
      canPop: _title == null,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _body.currentState?.back();
      },
      child: LammaScaffold(
        appBar: LammaAppBar(title: _title ?? l10n.pickCategory),
        body: QuizPickerBody(
          key: _body,
          onPick: (card) => context.pop(card),
          onCategory: (name) => setState(() => _title = name),
        ),
      ),
    );
  }
}

class QuizPickerBody extends ConsumerStatefulWidget {
  const QuizPickerBody({required this.onPick, super.key, this.onCategory});

  final ValueChanged<QuizCard> onPick;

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
    final results = searching
        ? ref.watch(searchQuizzesProvider(_query.trim(), categoryId: category?.id))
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
        else if (category == null)
          CategoryGrid(categories: ref.watch(categoriesProvider).value, onPick: _open)
        else ...[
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
              final page = ref.watch(categoryQuizzesProvider(category.id, subcategoryId: _sub?.id));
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
