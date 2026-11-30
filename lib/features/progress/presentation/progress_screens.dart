import 'package:flutter/material.dart' hide Badge;
import 'package:go_router/go_router.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

import '../../../core/errors/error_presenter.dart';
import '../../../core/l10n/l10n.dart';
import '../../../core/providers/core_providers.dart';
import '../../../core/router/routes.dart';
import '../../../core/theme/theme.dart';
import '../../../shared/motion/motion.dart';
import '../../../shared/widgets/quiz_card_tile.dart';
import '../../../shared/widgets/widgets.dart';
import '../../home/presentation/widgets/home_widgets.dart';
import '../../play/domain/play_models.dart';
import '../../quiz/data/quiz_repository.dart';
import '../../quiz/presentation/format_label.dart';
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
    'STREAK': '🐈',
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
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: LammaSpace.gutter),
              itemCount: _categories.length,
              separatorBuilder: (_, _) => const SizedBox(width: LammaSpace.sm),
              itemBuilder: (context, i) {
                final cat = _categories[i];
                return Center(
                  child: FilterChip(
                    label: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        LammaEmoji(_emoji[cat]!, size: LammaIconSize.sm + 2),
                        const SizedBox(width: LammaSpace.sm - 2),
                        Text(_categoryName(context.l10n, cat)),
                      ],
                    ),
                    selected: _category == cat,
                    showCheckmark: false,
                    onSelected: (v) => setState(() => _category = v ? cat : null),
                  ),
                );
              },
            ),
          ),
          Expanded(
            child: badges.when(
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (e, _) => Center(child: Text(describeError(context, e))),
              data: (all) {
                // A copy: sorting in place would reorder the provider's cached list.
                final list =
                    [
                      for (final b in all)
                        if (_category == null || b.category == _category) b,
                    ]..sort((a, b) {
                      if (a.unlocked != b.unlocked) return a.unlocked ? -1 : 1;
                      return b.progress.compareTo(a.progress);
                    });
                return GridView.builder(
                  padding: const EdgeInsets.all(LammaSpace.gutter),
                  gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: 3,
                    mainAxisSpacing: LammaSpace.md,
                    crossAxisSpacing: LammaSpace.md,
                    mainAxisExtent: BadgeTile.height(context) + LammaSpace.md,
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
    final description = b.descriptionFor(arabic: arabic);
    showModalBottomSheet<void>(
      context: context,
      builder: (ctx) => SafeArea(
        // Full width: the sheet would otherwise shrink to a short badge name.
        child: Container(
          width: double.infinity,
          padding: const EdgeInsets.fromLTRB(
            LammaSpace.xl,
            LammaSpace.sm,
            LammaSpace.xl,
            LammaSpace.xl,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              LammaEmoji(b.art, size: 80),
              const SizedBox(height: LammaSpace.sm),
              EmojiText(
                b.nameFor(arabic: arabic),
                style: LammaType.displayMd.copyWith(color: c.textPrimary),
                textAlign: TextAlign.center,
              ),
              if (description.isNotEmpty) ...[
                const SizedBox(height: LammaSpace.xs),
                EmojiText(
                  description,
                  style: LammaType.bodyLg.copyWith(color: c.textSecondary),
                  textAlign: TextAlign.center,
                ),
              ],
              const SizedBox(height: LammaSpace.lg),
              if (!b.unlocked && b.nextThreshold != null) ...[
                LammaProgressBar(value: b.progress),
                const SizedBox(height: LammaSpace.sm),
                Text(
                  '${b.value} / ${b.nextThreshold}',
                  style: LammaType.statMd.copyWith(color: c.textSecondary),
                  textDirection: TextDirection.ltr,
                ),
              ],
              if (b.unlocked)
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(LammaIcons.checkCircle, size: LammaIconSize.md, color: c.correct),
                    const SizedBox(width: LammaSpace.xs),
                    Text(
                      '${b.level} / ${b.maxLevel}',
                      style: LammaType.statLg.copyWith(color: c.correct),
                      textDirection: TextDirection.ltr,
                    ),
                  ],
                ),
            ],
          ),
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
            final guest = ref.watch(authControllerProvider.select((a) => a.isGuest));
            return EmptyState(
              mood: MascotMood.sleepy,
              mascotSize: 110,
              title: l10n.league,
              body: !s.enabled
                  ? l10n.leagueOff
                  : guest
                  ? l10n.leagueGuest
                  : l10n.leagueNotPlaced,
              actionLabel: !s.enabled
                  ? l10n.leagueTurnOn
                  : guest
                  ? l10n.joinLeague
                  : null,
              onAction: () async {
                if (!s.enabled) {
                  await ref.read(progressRepositoryProvider).setLeaguePreference(enabled: true);
                  ref.read(progressVersionProvider.notifier).bump();
                } else {
                  await ensureAccount(context, ref, AccountAction.joinLeague);
                }
              },
            );
          }
          return ListView(
            padding: const EdgeInsets.all(LammaSpace.gutter),
            children: [
              _LeagueHeader(league: league),
              const SizedBox(height: LammaSpace.lg),
              GlowCard(
                padding: EdgeInsets.zero,
                child: ClipPath(
                  clipper: ShapeBorderClipper(shape: LammaShape.card()),
                  child: Column(
                    children: [
                      for (final (i, m) in league.members.indexed) ...[
                        if (i > 0) Divider(height: 1, thickness: 1, color: c.hairline),
                        StaggerIn(
                          index: i,
                          child: _MemberRow(member: m, zone: LeagueZone.of(league, m.rank)),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
              const SizedBox(height: LammaSpace.lg),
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

/// The week at a glance, and the screen's one lit pane: the tier's art, its name, where the
/// player stands and how long the week has left.
class _LeagueHeader extends StatelessWidget {
  const _LeagueHeader({required this.league});

  final League league;

  static const PaneHue _hue = PaneHue.night;

  @override
  Widget build(BuildContext context) {
    final pane = context.pane(_hue);
    final rank = league.myRank;
    return GlassPane(
      hue: _hue,
      hero: true,
      radius: LammaRadius.xl,
      padding: const EdgeInsets.all(LammaSpace.lg + LammaSpace.xs),
      glowAt: AlignmentDirectional.centerStart,
      child: Row(
        children: [
          PopIn(child: LammaEmoji(tierEmoji(league.tier), size: 72)),
          const SizedBox(width: LammaSpace.lg),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  tierName(context.l10n, league.tier),
                  style: LammaType.displayMd.copyWith(color: pane.on),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: LammaSpace.sm),
                Wrap(
                  spacing: LammaSpace.sm,
                  runSpacing: LammaSpace.xs,
                  children: [
                    if (rank != null)
                      _PaneCapsule(
                        pane: pane,
                        icon: LammaIcons.ranking,
                        child: Text(
                          '#$rank / ${league.size}',
                          textDirection: TextDirection.ltr,
                          style: LammaType.statSm.copyWith(color: pane.on),
                        ),
                      ),
                    _PaneCapsule(
                      pane: pane,
                      icon: LammaIcons.clock,
                      child: Countdown(
                        until: league.finalizesAt,
                        style: LammaType.statSm.copyWith(color: pane.on),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// A fact on the pane in a frosted capsule.
class _PaneCapsule extends StatelessWidget {
  const _PaneCapsule({required this.pane, required this.icon, required this.child});

  final PanePalette pane;
  final IconData icon;
  final Widget child;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: ShapeDecoration(color: pane.onFaint, shape: const StadiumBorder()),
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: LammaSpace.sm + 2, vertical: LammaSpace.xs),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: LammaIconSize.xs, color: pane.onMuted),
          const SizedBox(width: LammaSpace.xs),
          child,
        ],
      ),
    ),
  );
}

/// One player in the weekly table. Rows in the promotion and demotion zones are tinted; the
/// player's own row carries the brand bar at its start edge.
class _MemberRow extends StatelessWidget {
  const _MemberRow({required this.member, required this.zone});

  final LeagueMember member;
  final LeagueZone zone;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: switch (zone) {
          LeagueZone.promote => c.correctSoft,
          LeagueZone.demote => c.wrongSoft,
          LeagueZone.hold => null,
        },
        border: member.isMe
            ? BorderDirectional(start: BorderSide(color: c.saffron, width: 3))
            : null,
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: LammaSpace.md, vertical: LammaSpace.sm),
        child: Row(
          children: [
            SizedBox(
              width: 28,
              child: Text(
                '${member.rank}',
                textAlign: TextAlign.center,
                textDirection: TextDirection.ltr,
                style: LammaType.statMd.copyWith(
                  color: member.isMe ? c.saffronText : c.textSecondary,
                ),
              ),
            ),
            SizedBox(
              width: LammaIconSize.sm,
              child: zone == LeagueZone.hold
                  ? null
                  : Icon(zone.icon, size: LammaIconSize.xs, color: zone.color(c)),
            ),
            const SizedBox(width: LammaSpace.sm),
            UserAvatar(name: member.name, imageUrl: member.avatarUrl, size: 32),
            const SizedBox(width: LammaSpace.md),
            Expanded(
              child: Text(
                member.name,
                style: LammaType.titleMd.copyWith(color: c.textPrimary),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            const SizedBox(width: LammaSpace.sm),
            StatChip(StatKind.xp, '${member.weeklyXp}', small: true),
          ],
        ),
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
                      separatorBuilder: (_, _) => const SizedBox(height: LammaSpace.sm),
                      itemBuilder: (context, index) {
                        if (history.fromCache && index == 0) {
                          return EmojiText(
                            '📴 ${l10n.offlineCached}',
                            textAlign: TextAlign.center,
                            style: LammaType.labelMd.copyWith(color: c.textMuted),
                          );
                        }
                        final i = history.fromCache ? index - 1 : index;
                        return StaggerIn(
                          index: i,
                          child: _HistoryRow(entry: history.page.items[i]),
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

/// One past play, framed like the horizontal quiz card: cover, what it was, how it went and
/// the score it earned.
class _HistoryRow extends StatelessWidget {
  const _HistoryRow({required this.entry});

  final PlayHistoryEntry entry;

  static const double _pad = LammaSpace.sm;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final l10n = context.l10n;
    final quiz = entry.quiz;
    final arabic = Localizations.localeOf(context).languageCode == 'ar';
    final result = entry.total > 0
        ? l10n.scoreOf(entry.correct, entry.total)
        : quiz == null || quiz.itemCount == 0
        ? null
        : l10n.items(quiz.itemCount);
    return GlowCard(
      padding: const EdgeInsets.all(_pad),
      onTap: quiz == null ? null : () => context.push(Routes.quiz(quiz.id)),
      child: Row(
        children: [
          if (quiz != null)
            SizedBox.square(
              dimension: 72,
              child: QuizCover(
                card: quiz,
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
                if (quiz != null)
                  Text(
                    quiz.category?.localized(arabic) ?? quiz.format.label(l10n),
                    style: LammaType.labelSm.copyWith(color: c.saffronText),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                SizedBox(
                  width: double.infinity,
                  child: Text(
                    quiz?.title ?? '',
                    textDirection: quiz == null ? null : AppLocale.directionFor(quiz.lang),
                    style: LammaType.titleMd.copyWith(color: c.textPrimary),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                if (result != null) ...[
                  const SizedBox(height: LammaSpace.sm - 2),
                  Row(
                    children: [
                      Icon(
                        entry.total > 0 ? LammaIcons.checkCircle : LammaIcons.question,
                        size: LammaIconSize.xs,
                        color: c.textMuted,
                      ),
                      const SizedBox(width: 3),
                      Flexible(
                        child: Text(
                          result,
                          style: LammaType.labelSm.copyWith(color: c.textMuted),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(width: LammaSpace.sm),
          Text(
            '${entry.score}',
            textDirection: TextDirection.ltr,
            style: LammaType.statLg.copyWith(color: c.saffronText),
          ),
          const SizedBox(width: LammaSpace.sm),
        ],
      ),
    );
  }
}
