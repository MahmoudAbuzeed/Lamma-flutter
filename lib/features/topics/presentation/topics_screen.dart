import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

import '../../../core/errors/error_presenter.dart';
import '../../../core/l10n/l10n.dart';
import '../../../core/network/paged.dart';
import '../../../core/providers/core_providers.dart';
import '../../../core/router/routes.dart';
import '../../../core/theme/theme.dart';
import '../../../shared/widgets/quiz_card_tile.dart';
import '../../../shared/widgets/widgets.dart';
import '../../discover/data/discover_repository.dart';
import '../../quiz/data/quiz_repository.dart';
import '../../quiz/domain/bank.dart';
import '../../quiz/domain/quiz_card.dart';
import '../../quiz/presentation/format_label.dart';
import 'topic_progress.dart';

/// «المواضيع»: every topic in the app's language with how far the player is through each.
/// A topic is a quiz played a round at a time from a pool of questions; a tap opens its
/// quiz page.
class TopicsScreen extends ConsumerStatefulWidget {
  const TopicsScreen({super.key});

  /// The list endpoint's largest page: the category chips are built from what is loaded.
  static const pageSize = 50;

  @override
  ConsumerState<TopicsScreen> createState() => _TopicsScreenState();
}

class _TopicsScreenState extends ConsumerState<TopicsScreen> {
  Paged<QuizCard>? _page;
  Object? _error;
  bool _loading = false;

  /// The category chip in force; null shows every topic.
  String? _categoryId;

  /// Bumped on every reload so a slow page of the previous load is dropped.
  int _generation = 0;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load({bool more = false}) async {
    if (_loading && more) return;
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
          .topics(
            lang: ref.read(localeControllerProvider).wire,
            cursor: more ? _page?.nextCursor : null,
            limit: TopicsScreen.pageSize,
          );
      if (!mounted || generation != _generation) return;
      setState(() => _page = more && _page != null ? _page!.append(next) : next);
    } catch (e) {
      if (!mounted || generation != _generation) return;
      if (more) {
        showError(context, e);
      } else {
        setState(() => _error = e);
      }
      return;
    } finally {
      if (mounted && generation == _generation) setState(() => _loading = false);
    }
    // A chip filters what is loaded, and a short filtered list never scrolls far enough to
    // ask for the next page by itself.
    if (mounted && _categoryId != null && (_page?.hasMore ?? false)) await _load(more: true);
  }

  Future<void> _refresh() async {
    ref.invalidate(bankProgressProvider);
    await _load();
  }

  void _pickCategory(String? id) {
    if (id == _categoryId) return;
    setState(() => _categoryId = id);
    if (id != null && (_page?.hasMore ?? false) && !_loading) _load(more: true);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final arabic = Localizations.localeOf(context).languageCode == 'ar';
    final page = _page;
    final error = _error;
    final progress = ref.watch(bankProgressProvider).value ?? const <String, BankState>{};
    final categories = <String, TaxonomyRef>{
      for (final card in page?.items ?? const <QuizCard>[])
        if (card.category != null) card.category!.id: card.category!,
    };
    final shown = [
      for (final card in page?.items ?? const <QuizCard>[])
        if (_categoryId == null || card.category?.id == _categoryId) card,
    ];
    return LammaScaffold(
      appBar: LammaAppBar(title: l10n.topics),
      body: RefreshIndicator(
        onRefresh: _refresh,
        child: NotificationListener<ScrollNotification>(
          onNotification: (n) {
            if (n.metrics.extentAfter < 400 && (page?.hasMore ?? false) && !_loading) {
              _load(more: true);
            }
            return false;
          },
          child: CustomScrollView(
            physics: const AlwaysScrollableScrollPhysics(),
            slivers: [
              if (categories.length > 1)
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.only(top: LammaSpace.sm, bottom: LammaSpace.sm),
                    child: FilterChipRail<String>(
                      items: categories.keys.toList(),
                      selected: _categoryId,
                      allLabel: l10n.all,
                      label: (id) => categories[id]!.localized(arabic),
                      onSelected: _pickCategory,
                    ),
                  ),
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
                SliverToBoxAdapter(child: EmptyState(title: l10n.noTopics))
              else
                SliverPadding(
                  padding: const EdgeInsets.symmetric(horizontal: LammaSpace.gutter),
                  sliver: SliverList.separated(
                    itemCount: shown.length,
                    separatorBuilder: (_, _) => const SizedBox(height: LammaSpace.sm),
                    itemBuilder: (context, i) => TopicRow(
                      card: shown[i],
                      bank: progress[shown[i].id],
                      onTap: () => context.push(Routes.quiz(shown[i].id)),
                    ),
                  ),
                ),
              if (page != null && page.hasMore)
                const SliverToBoxAdapter(
                  child: Padding(
                    padding: EdgeInsets.all(LammaSpace.lg),
                    child: Center(child: CircularProgressIndicator()),
                  ),
                ),
              const SliverToBoxAdapter(child: SizedBox(height: LammaSpace.xxl)),
            ],
          ),
        ),
      ),
    );
  }
}

/// One topic on paper: its cover, category and name, then the player's progress, or the
/// size of the pool before the first round.
class TopicRow extends StatelessWidget {
  const TopicRow({required this.card, super.key, this.bank, this.onTap});

  final QuizCard card;

  /// Null until the player has played a round of it.
  final BankState? bank;
  final VoidCallback? onTap;

  static const double _pad = LammaSpace.sm;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final l10n = context.l10n;
    final arabic = Localizations.localeOf(context).languageCode == 'ar';
    final bank = this.bank;
    final category = card.category?.localized(arabic);
    Widget line(String text) => Text(
      text,
      style: LammaType.labelSm.copyWith(color: c.textMuted),
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
    );
    return GlowCard(
      onTap: onTap,
      padding: const EdgeInsets.all(_pad),
      child: Row(
        children: [
          SizedBox(
            width: 72,
            height: 72,
            child: QuizCover(
              card: card,
              radius: LammaRadius.inner(LammaRadius.lg, _pad),
              lattice: false,
            ),
          ),
          const SizedBox(width: LammaSpace.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                if (category != null && category.isNotEmpty)
                  Text(
                    category,
                    style: LammaType.labelSm.copyWith(color: c.saffronText),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                SizedBox(
                  width: double.infinity,
                  child: EmojiText(
                    card.title,
                    textDirection: AppLocale.directionFor(card.lang),
                    textAlign: Directionality.of(context) == TextDirection.rtl
                        ? TextAlign.right
                        : TextAlign.left,
                    style: LammaType.titleMd.copyWith(color: c.textPrimary),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                const SizedBox(height: 6),
                if (bank != null && (bank.started || bank.finished)) ...[
                  TopicProgressLine(bank: bank),
                  const SizedBox(height: 4),
                  line(card.playedLabel(l10n)),
                ] else
                  line('${l10n.items(card.itemCount)} · ${card.playedLabel(l10n)}'),
              ],
            ),
          ),
          const SizedBox(width: LammaSpace.xs),
          Icon(LammaIcons.chevronEnd, size: LammaIconSize.sm, color: c.textMuted),
        ],
      ),
    );
  }
}
