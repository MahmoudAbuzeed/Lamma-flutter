import 'package:flutter/material.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

import '../../../core/l10n/l10n.dart';
import '../../../core/theme/theme.dart';
import '../../../shared/widgets/widgets.dart';
import '../../quiz/domain/quiz_card.dart';
import '../data/discover_repository.dart';
import '../domain/discover.dart';
import 'discover_screens.dart';

/// The full list behind one Discover feed rail ("See all").
class FeedListScreen extends ConsumerWidget {
  const FeedListScreen({required this.feed, super.key});

  /// One of `featured`, `popular`, `newest`, `forYou`, `nearYou`.
  final String feed;

  static List<QuizCard> slice(DiscoverFeed f, String feed) => switch (feed) {
    'featured' => f.featured,
    'newest' => f.newest,
    'forYou' => f.forYou,
    'nearYou' => f.nearYou,
    _ => f.popular,
  };

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final c = context.colors;
    final title = switch (feed) {
      'featured' => l10n.featured,
      'newest' => l10n.newest,
      'forYou' => l10n.forYou,
      'nearYou' => l10n.nearYou,
      _ => l10n.popular,
    };
    final value = ref.watch(discoverFeedProvider).whenData((f) => slice(f, feed));
    return LammaScaffold(
      appBar: LammaAppBar(title: title),
      body: RefreshIndicator(
        color: c.saffron,
        backgroundColor: c.surface,
        onRefresh: () async {
          ref.invalidate(discoverFeedProvider);
          await ref.read(discoverFeedProvider.future);
        },
        child: QuizResultList(
          value: value,
          empty: EmptyState(mood: MascotMood.thinking, title: l10n.noQuizzesHere),
        ),
      ),
    );
  }
}
