import 'package:flutter/material.dart' hide Badge;
import 'package:go_router/go_router.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

import '../../../core/errors/error_presenter.dart';
import '../../../core/l10n/l10n.dart';
import '../../../core/router/routes.dart';
import '../../../core/theme/theme.dart';
import '../../../shared/motion/motion.dart';
import '../../../shared/widgets/quiz_card_tile.dart';
import '../../../shared/widgets/widgets.dart';
import '../../quiz/data/quiz_repository.dart';
import '../data/progress_repository.dart';
import '../domain/progress.dart';
import 'badge_tile.dart';
import 'league_card.dart';

class BadgesScreen extends ConsumerStatefulWidget {
  const BadgesScreen({super.key});

  @override
  ConsumerState<BadgesScreen> createState() => _BadgesScreenState();
}

class _BadgesScreenState extends ConsumerState<BadgesScreen> {
  String? _category;

  static const _categories = [
    'PLAY',
    'STREAK',
    'LIVE',
    'SHOWDOWN',
    'SOCIAL',
    'CREATE',
    'DATE',
    'SPECIAL',
  ];
  static String _categoryName(L10n l10n, String cat) => switch (cat) {
    'PLAY' => l10n.badgeCatPlay,
    'STREAK' => l10n.badgeCatStreak,
    'LIVE' => l10n.badgeCatLive,
    'SHOWDOWN' => l10n.badgeCatShowdown,
    'SOCIAL' => l10n.badgeCatSocial,
    'CREATE' => l10n.badgeCatCreate,
    'DATE' => l10n.badgeCatDate,
    _ => l10n.badgeCatSpecial,
  };

  static const _emoji = {
    'PLAY': '🎮',
    'STREAK': '🔥',
    'LIVE': '🎙️',
    'SHOWDOWN': '⚔️',
    'SOCIAL': '🤝',
    'CREATE': '✍️',
    'DATE': '📅',
    'SPECIAL': '🌟',
  };

  @override
  Widget build(BuildContext context) {
    final badges = ref.watch(badgesProvider);
    return LammaScaffold(
      appBar: LammaAppBar(title: context.l10n.badges),
      body: Column(
        children: [
          SizedBox(
            height: 48,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: LammaSpace.gutter),
              children: [
                for (final cat in _categories)
                  Padding(
                    padding: const EdgeInsetsDirectional.only(end: 6),
                    child: FilterChip(
                      label: Text('${_emoji[cat]} ${_categoryName(context.l10n, cat)}'),
                      selected: _category == cat,
                      onSelected: (v) => setState(() => _category = v ? cat : null),
                    ),
                  ),
              ],
            ),
          ),
          Expanded(
            child: badges.when(
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (e, _) => Center(child: Text(describeError(context, e))),
              data: (all) {
                final list =
                    (_category == null ? all : all.where((b) => b.category == _category).toList())
                      ..sort((a, b) {
                        if (a.unlocked != b.unlocked) return a.unlocked ? -1 : 1;
                        return b.progress.compareTo(a.progress);
                      });
                return GridView.builder(
                  padding: const EdgeInsets.all(LammaSpace.gutter),
                  gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: 3,
                    mainAxisSpacing: 10,
                    crossAxisSpacing: 10,
                    childAspectRatio: 0.82,
                  ),
                  itemCount: list.length,
                  itemBuilder: (context, i) => StaggerIn(
                    index: i,
                    child: BadgeTile(badge: list[i], onTap: () => _showBadge(context, list[i])),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  void _showBadge(BuildContext context, Badge b) {
    final c = context.colors;
    final arabic = Localizations.localeOf(context).languageCode == 'ar';
    showModalBottomSheet<void>(
      context: context,
      builder: (ctx) => Padding(
        padding: const EdgeInsets.fromLTRB(24, 8, 24, 32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(b.icon, style: const TextStyle(fontSize: 56)),
            const SizedBox(height: 8),
            Text(
              b.nameFor(arabic: arabic),
              style: LammaType.displayMd.copyWith(color: c.textPrimary),
            ),
            const SizedBox(height: 6),
            Text(
              b.descriptionFor(arabic: arabic),
              style: LammaType.bodyLg.copyWith(color: c.textSecondary),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 12),
            if (!b.unlocked && b.nextThreshold != null)
              Text(
                '${b.value} / ${b.nextThreshold}',
                style: LammaType.titleLg.copyWith(color: c.saffronText),
                textDirection: TextDirection.ltr,
              ),
            if (b.unlocked)
              Text(
                '${b.level} / ${b.maxLevel}',
                style: LammaType.titleLg.copyWith(color: c.correct),
                textDirection: TextDirection.ltr,
              ),
          ],
        ),
      ),
    );
  }
}

class LeagueScreen extends ConsumerWidget {
  const LeagueScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;
    final l10n = context.l10n;
    final status = ref.watch(leagueProvider);
    return LammaScaffold(
      appBar: LammaAppBar(title: l10n.league),
      body: status.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: Text(describeError(context, e))),
        data: (s) {
          final league = s.league;
          if (!s.enabled || league == null) {
            return Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Mascot(size: 110, mood: MascotMood.sleepy),
                  const SizedBox(height: 12),
                  Text(l10n.comingSoon, style: LammaType.bodyLg.copyWith(color: c.textSecondary)),
                  if (!s.enabled)
                    TextButton(
                      onPressed: () async {
                        await ref
                            .read(progressRepositoryProvider)
                            .setLeaguePreference(enabled: true);
                        ref.read(progressVersionProvider.notifier).bump();
                      },
                      child: Text(l10n.ok),
                    ),
                ],
              ),
            );
          }
          return ListView(
            padding: const EdgeInsets.all(LammaSpace.gutter),
            children: [
              Center(
                child: PopIn(child: TierEmblem(tier: league.tier, size: 96)),
              ),
              const SizedBox(height: 8),
              Center(
                child: Text(
                  tierName(context.l10n, league.tier),
                  style: LammaType.displayMd.copyWith(color: c.textPrimary),
                ),
              ),
              const SizedBox(height: 16),
              for (final (i, m) in league.members.indexed)
                StaggerIn(
                  index: i,
                  child: Padding(
                    padding: const EdgeInsets.only(bottom: 6),
                    child: GlowCard(
                      glow: m.isMe ? GlowLevel.soft : GlowLevel.none,
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                      color: league.promotes(m.rank)
                          ? c.correct.withValues(alpha: 0.08)
                          : league.demotes(m.rank)
                          ? c.wrong.withValues(alpha: 0.08)
                          : null,
                      child: Row(
                        children: [
                          SizedBox(
                            width: 30,
                            child: Text(
                              '${m.rank}',
                              style: LammaType.titleLg.copyWith(
                                color: m.isMe ? c.saffronText : c.textSecondary,
                              ),
                            ),
                          ),
                          Text(
                            league.promotes(m.rank) ? '⬆️' : (league.demotes(m.rank) ? '⬇️' : '  '),
                            style: const TextStyle(fontSize: 14),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              m.name,
                              style: LammaType.titleMd.copyWith(color: c.textPrimary),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          Text('✨ ${m.weeklyXp}', style: LammaType.labelLg.copyWith(color: c.xp)),
                        ],
                      ),
                    ),
                  ),
                ),
              const SizedBox(height: 16),
              TextButton(
                onPressed: () async {
                  await ref.read(progressRepositoryProvider).setLeaguePreference(enabled: false);
                  ref.read(progressVersionProvider.notifier).bump();
                },
                child: Text(l10n.cancel, style: LammaType.labelLg.copyWith(color: c.textMuted)),
              ),
            ],
          );
        },
      ),
    );
  }
}

class HistoryScreen extends ConsumerStatefulWidget {
  const HistoryScreen({super.key});

  @override
  ConsumerState<HistoryScreen> createState() => _HistoryScreenState();
}

class _HistoryScreenState extends ConsumerState<HistoryScreen> {
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final l10n = context.l10n;
    final searching = _query.isNotEmpty;
    final history = searching
        ? ref.watch(historySearchProvider(_query))
        : ref.watch(playHistoryProvider);
    return LammaScaffold(
      appBar: LammaAppBar(title: l10n.history),
      body: Column(
        children: [
          ListSearchField(hint: l10n.searchPlaysHint, onQuery: (q) => setState(() => _query = q)),
          Expanded(
            child: history.when(
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (e, _) => Center(child: Text(describeError(context, e))),
              data: (history) => history.page.items.isEmpty
                  ? Center(
                      child: EmptyState(
                        mood: searching ? MascotMood.thinking : MascotMood.idle,
                        title: searching ? l10n.noResults : l10n.noHistory,
                      ),
                    )
                  : ListView.separated(
                      padding: const EdgeInsets.all(LammaSpace.gutter),
                      itemCount: history.page.items.length + (history.fromCache ? 1 : 0),
                      separatorBuilder: (_, _) => const SizedBox(height: 8),
                      itemBuilder: (context, index) {
                        if (history.fromCache && index == 0) {
                          return Text(
                            '📴 ${l10n.offlineCached}',
                            textAlign: TextAlign.center,
                            style: LammaType.labelMd.copyWith(color: c.textMuted),
                          );
                        }
                        final i = history.fromCache ? index - 1 : index;
                        final e = history.page.items[i];
                        final quiz = e.quiz;
                        return StaggerIn(
                          index: i,
                          child: GlowCard(
                            padding: const EdgeInsets.all(10),
                            onTap: quiz == null ? null : () => context.push(Routes.quiz(quiz.id)),
                            child: Row(
                              children: [
                                if (quiz != null)
                                  SizedBox(
                                    width: 56,
                                    height: 56,
                                    child: QuizCover(card: quiz, emojiSize: 24),
                                  ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        quiz?.title ?? '',
                                        style: LammaType.titleMd.copyWith(color: c.textPrimary),
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                      Text(
                                        '${e.correct} / ${e.total}',
                                        style: LammaType.labelMd.copyWith(color: c.textSecondary),
                                        textDirection: TextDirection.ltr,
                                      ),
                                    ],
                                  ),
                                ),
                                Text(
                                  '${e.score}',
                                  style: LammaType.displaySm.copyWith(color: c.saffronText),
                                ),
                              ],
                            ),
                          ),
                        );
                      },
                    ),
            ),
          ),
        ],
      ),
    );
  }
}
