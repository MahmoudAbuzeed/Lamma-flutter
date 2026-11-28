import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

import '../../../core/errors/error_presenter.dart';
import '../../../core/l10n/l10n.dart';
import '../../../core/network/paged.dart';
import '../../../core/router/routes.dart';
import '../../../core/theme/theme.dart';
import '../../../shared/widgets/quiz_card_tile.dart';
import '../../../shared/widgets/widgets.dart';
import '../../discover/data/discover_repository.dart';
import '../../quiz/domain/quiz_card.dart';
import '../data/party_packs.dart';

enum _Sort { popular, newest }

/// «حزم اللاعبين»: every pack players made public, most played first. With
/// [pick] a tap pops with the card (a room's picker); otherwise it opens the
/// quiz page.
class PlayersPacksScreen extends ConsumerStatefulWidget {
  const PlayersPacksScreen({super.key, this.pick = false, this.forParty = false});

  final bool pick;

  /// Only the formats a party plays in full.
  final bool forParty;

  @override
  ConsumerState<PlayersPacksScreen> createState() => _PlayersPacksScreenState();
}

class _PlayersPacksScreenState extends ConsumerState<PlayersPacksScreen> {
  _Sort _sort = _Sort.popular;
  Paged<QuizCard>? _page;
  Object? _error;
  bool _loading = false;

  /// Bumped on every reload so a slow page of the previous sort is dropped.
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
          .community(
            sort: _sort == _Sort.newest ? 'new' : 'popular',
            formats: widget.forParty ? partyFormatsQuery : null,
            cursor: more ? _page?.nextCursor : null,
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
    } finally {
      if (mounted && generation == _generation) setState(() => _loading = false);
    }
  }

  void _open(QuizCard card) => widget.pick ? context.pop(card) : context.push(Routes.quiz(card.id));

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final page = _page;
    final error = _error;
    return LammaScaffold(
      appBar: LammaAppBar(title: l10n.playersPacks),
      body: RefreshIndicator(
        onRefresh: _load,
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
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.only(top: LammaSpace.sm, bottom: LammaSpace.sm),
                  child: FilterChipRail<_Sort>(
                    items: _Sort.values,
                    selected: _sort,
                    label: (s) => s == _Sort.popular ? l10n.popular : l10n.newest,
                    onSelected: (s) {
                      if (s == null || s == _sort) return;
                      setState(() => _sort = s);
                      _load();
                    },
                  ),
                ),
              ),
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
                  child: EmptyState(
                    title: l10n.noPlayersPacks,
                    actionLabel: l10n.newQuestionPack,
                    actionIcon: LammaIcons.add,
                    onAction: () => context.push(Routes.packNew),
                  ),
                )
              else
                SliverPadding(
                  padding: const EdgeInsets.symmetric(horizontal: LammaSpace.gutter),
                  sliver: SliverList.separated(
                    itemCount: page.items.length,
                    separatorBuilder: (_, _) => const SizedBox(height: LammaSpace.sm),
                    itemBuilder: (context, i) => QuizCardTile(
                      card: page.items[i],
                      horizontal: true,
                      byline: true,
                      onTap: () => _open(page.items[i]),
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
