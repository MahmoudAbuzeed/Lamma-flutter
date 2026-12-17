import 'package:flutter/material.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

import '../../../core/errors/error_presenter.dart';
import '../../../core/l10n/l10n.dart';
import '../../../core/providers/core_providers.dart';
import '../../../core/theme/theme.dart';
import '../../../shared/motion/motion.dart';
import '../../../shared/widgets/quiz_card_tile.dart';
import '../../../shared/widgets/widgets.dart';
import '../../community/data/community_repository.dart';
import '../../community/presentation/community_widgets.dart';
import '../../moderation/data/moderation_repository.dart';
import '../../moderation/presentation/moderate_sheet.dart';
import '../data/discover_repository.dart';
import '../domain/discover.dart';

/// `GET /creators/:username`: who made it, their totals and their quizzes.
class CreatorScreen extends ConsumerWidget {
  const CreatorScreen({required this.username, super.key});

  final String username;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final page = ref.watch(creatorPageProvider(username));
    final moderator = ref.watch(isModeratorProvider);
    final me = ref.watch(authControllerProvider.select((s) => s.user?.id));
    return LammaScaffold(
      accent: context.colors.lilac,
      appBar: LammaAppBar(
        actions: [
          if (moderator && page.value != null && page.value!.id != me)
            IconButton(
              key: const ValueKey('creator-moderate'),
              tooltip: context.l10n.modModerate,
              icon: const Icon(LammaIcons.gavel),
              onPressed: () => showModerateSheet(
                context,
                userId: page.value!.id,
                name: page.value!.name,
                avatarUrl: page.value!.avatarUrl,
              ),
            ),
          if (page.value != null)
            IconButton(
              tooltip: context.l10n.report,
              icon: const Icon(LammaIcons.flag),
              onPressed: () =>
                  showReportSheet(context, target: ReportTarget.user, targetId: page.value!.id),
            ),
        ],
      ),
      body: page.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(
          child: Padding(
            padding: const EdgeInsets.all(LammaSpace.xl),
            child: Text(
              describeError(context, e),
              style: LammaType.bodyMd.copyWith(color: context.colors.textSecondary),
              textAlign: TextAlign.center,
            ),
          ),
        ),
        data: (p) => _Body(page: p),
      ),
    );
  }
}

class _Body extends StatelessWidget {
  const _Body({required this.page});

  final CreatorPage page;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final l10n = context.l10n;
    final totals = page.totals ?? const {};
    int total(String key) => (totals[key] as num?)?.toInt() ?? 0;
    final bio = page.bio;
    return ListView(
      padding: const EdgeInsets.fromLTRB(LammaSpace.gutter, 0, LammaSpace.gutter, LammaSpace.xxl),
      children: [
        GlowCard(
          padding: const EdgeInsets.all(LammaSpace.xl),
          child: Column(
            children: [
              PopIn(
                child: UserAvatar(name: page.name, imageUrl: page.avatarUrl, size: 88),
              ),
              const SizedBox(height: LammaSpace.md),
              Text(
                page.name,
                textAlign: TextAlign.center,
                style: LammaType.displayMd.copyWith(color: c.textPrimary),
              ),
              if (page.username != null)
                Text(
                  '@${page.username}',
                  textAlign: TextAlign.center,
                  textDirection: TextDirection.ltr,
                  style: LammaType.labelLg.copyWith(color: c.textMuted),
                ),
              if (bio != null && bio.isNotEmpty) ...[
                const SizedBox(height: LammaSpace.sm),
                EmojiText(
                  bio,
                  textAlign: TextAlign.center,
                  style: LammaType.bodyMd.copyWith(color: c.textSecondary),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: LammaSpace.md),
        Row(
          children: [
            Expanded(
              child: StatTile(emoji: '🧩', label: l10n.creatorQuizzes, value: total('quizzes')),
            ),
            const SizedBox(width: LammaSpace.sm),
            Expanded(
              child: StatTile(emoji: '🎮', label: l10n.totalPlays, value: total('plays')),
            ),
            const SizedBox(width: LammaSpace.sm),
            Expanded(
              child: StatTile(emoji: '❤️', label: l10n.favorites, value: total('favorites')),
            ),
          ],
        ),
        const SizedBox(height: LammaSpace.xxl),
        SectionHeader(title: l10n.creatorQuizzes, padding: EdgeInsets.zero),
        const SizedBox(height: LammaSpace.md),
        if (page.quizzes.isEmpty)
          EmptyState(mood: MascotMood.sleepy, mascotSize: 90, title: l10n.noQuizzesHere),
        for (final (i, q) in page.quizzes.indexed)
          StaggerIn(
            index: i,
            child: Padding(
              padding: const EdgeInsets.only(bottom: LammaSpace.md),
              child: QuizCardTile(card: q, horizontal: true),
            ),
          ),
      ],
    );
  }
}
