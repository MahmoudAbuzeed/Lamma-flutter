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
import '../../../shared/widgets/section_rail.dart';
import '../../../shared/widgets/widgets.dart';
import '../../discover/data/discover_repository.dart';
import '../../progress/data/progress_repository.dart';
import '../../quiz/data/quiz_repository.dart';
import '../../quiz/domain/quiz_card.dart';
import 'widgets/home_widgets.dart';
import 'widgets/mode_rail.dart';
import 'widgets/mystery_card.dart';

/// Home answers "what do I play now": today's dose, missions, what you were
/// playing, and a short pick of quizzes. Browsing lives in Discover.
class HomeTab extends ConsumerWidget {
  const HomeTab({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final c = context.colors;
    final user = ref.watch(authControllerProvider.select((s) => s.user));
    final feed = ref.watch(discoverFeedProvider);
    final daily = ref.watch(dailyProvider);
    final progress = ref.watch(progressProvider);
    final history = ref.watch(playHistoryProvider);
    final dailyOn = ref.watch(flagProvider(FlagKeys.dailyDose));
    final packsOn = ref.watch(flagProvider(FlagKeys.aiPacks));
    final partyOn =
        ref.watch(flagProvider(FlagKeys.rooms)) && ref.watch(flagProvider(FlagKeys.party));
    final togetherOn =
        ref.watch(flagProvider(FlagKeys.rooms)) || ref.watch(flagProvider(FlagKeys.showdown));
    final name = user == null
        ? ''
        : (user.isGuest ? l10n.guest : user.displayName.split(' ').first);
    ref
      ..listen(discoverFeedProvider, (_, next) {
        if (next.hasError && !next.isLoading) showError(context, next.error!);
      })
      // A finished play bumps progress; the Continue rail should follow.
      ..listen(progressVersionProvider, (_, _) => ref.invalidate(playHistoryProvider));

    void playToday() {
      final d = daily.value;
      final quiz = d?.quiz;
      if (dailyOn && quiz != null && !d!.isPlayed) {
        context.push(Routes.quiz(quiz.id, context: 'DAILY', modeId: d.modeId));
      } else {
        context.go(Routes.discover);
      }
    }

    final missions = daily.value?.missions ?? const [];
    final forYou = feed.value?.forYou ?? const <QuizCard>[];
    final recent = _recentQuizzes(history.value?.page.items.map((e) => e.quiz));
    return RefreshIndicator(
      color: c.saffron,
      backgroundColor: c.surface,
      onRefresh: () async {
        ref
          ..invalidate(discoverFeedProvider)
          ..invalidate(dailyProvider)
          ..invalidate(progressProvider)
          ..invalidate(playHistoryProvider);
        await ref.read(discoverFeedProvider.future);
      },
      child: CustomScrollView(
        slivers: [
          SliverToBoxAdapter(
            child: PageHeader(
              large: false,
              title: l10n.hello(name),
              leading: UserAvatar(
                name: user?.isGuest ?? true ? '' : user!.displayName,
                semanticLabel: l10n.tabMe,
                onTap: () => context.go(Routes.me),
              ),
              actions: [
                const MascotReaction(
                  base: MascotMood.idle,
                  initial: MascotMood.wave,
                  size: 36,
                  animate: false,
                ),
                const SizedBox(width: LammaSpace.sm),
                StreakChip(streak: progress.value?.streak, onTap: () => context.go(Routes.me)),
              ],
            ),
          ),
          if (dailyOn)
            _Padded(
              top: 0,
              child: StaggerIn(
                index: 0,
                child: DailyDoseReveal(daily: daily.value, loading: daily.isLoading),
              ),
            ),
          if (progress.value?.streak?.atRisk ?? false)
            _Padded(
              top: LammaSpace.md,
              child: GlowCard(
                glow: GlowLevel.soft,
                accent: c.timerWarn,
                onTap: playToday,
                padding: const EdgeInsets.symmetric(
                  horizontal: LammaSpace.md,
                  vertical: LammaSpace.sm,
                ),
                child: Row(
                  children: [
                    const Mascot(size: 40, mood: MascotMood.sleepy, animate: false),
                    const SizedBox(width: LammaSpace.md),
                    Expanded(
                      child: Text(
                        l10n.streakAtRisk,
                        style: LammaType.labelLg.copyWith(color: c.textPrimary),
                      ),
                    ),
                    Text(
                      l10n.streakAtRiskCta,
                      style: LammaType.labelLg.copyWith(color: c.saffronText),
                    ),
                    Icon(Icons.chevron_right_rounded, color: c.saffronText),
                  ],
                ),
              ),
            ),
          if (user?.isGuest ?? false)
            const _Padded(top: LammaSpace.md, child: SignInBanner(compact: true)),
          if (dailyOn && missions.isNotEmpty)
            _Section(
              child: MissionsStrip(missions: missions, onPlay: playToday),
            ),
          if (recent.isNotEmpty)
            _Section(
              child: SectionRail(
                title: l10n.continuePlaying,
                cards: recent,
                onSeeAll: () => context.push(Routes.history),
              ),
            ),
          const _Section(child: ModeRail()),
          const _Padded(child: MysteryCard()),
          if (partyOn)
            _Padded(
              child: FeatureCard(
                emoji: '🎉',
                hero: true,
                accent: c.coral,
                title: l10n.hostParty,
                subtitle: l10n.hostPartyBody,
                onTap: () => context.push(Routes.createRoom()),
              ),
            )
          else if (togetherOn)
            _Padded(
              child: FeatureCard(
                icon: Icons.groups_rounded,
                accent: c.coral,
                title: l10n.playTogether,
                subtitle: l10n.playTogetherBody,
                onTap: () => context.go(Routes.live),
              ),
            ),
          if (forYou.isNotEmpty)
            _Section(
              child: SectionRail(
                title: l10n.forYou,
                cards: forYou,
                onSeeAll: () => context.push(Routes.discoverList('forYou')),
              ),
            ),
          _Section(
            child: SectionRail(
              title: l10n.featured,
              cards: feed.value?.featured,
              onSeeAll: () => context.push(Routes.discoverList('featured')),
            ),
          ),
          if (packsOn)
            _Padded(
              child: FeatureCard(
                emoji: '🎁',
                accent: c.lilac,
                title: l10n.packs,
                subtitle: l10n.packsSubtitle,
                onTap: () => context.push(Routes.packs),
              ),
            ),
          SliverToBoxAdapter(
            child: SizedBox(height: LammaSpace.lg + MediaQuery.paddingOf(context).bottom),
          ),
        ],
      ),
    );
  }

  /// Distinct quizzes from the newest plays; an empty list hides the rail.
  static List<QuizCard> _recentQuizzes(Iterable<QuizCard?>? quizzes) {
    if (quizzes == null) return const [];
    final seen = <String>{};
    return [
      for (final q in quizzes)
        if (q != null && seen.add(q.id)) q,
    ].take(8).toList();
  }
}

/// A gutter-padded box section.
class _Padded extends StatelessWidget {
  const _Padded({required this.child, this.top = LammaSpace.xl});

  final Widget child;
  final double top;

  @override
  Widget build(BuildContext context) => SliverPadding(
    padding: EdgeInsets.fromLTRB(LammaSpace.gutter, top, LammaSpace.gutter, 0),
    sliver: SliverToBoxAdapter(child: child),
  );
}

/// A full-bleed section (rails pad themselves).
class _Section extends StatelessWidget {
  const _Section({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => SliverPadding(
    padding: const EdgeInsets.only(top: LammaSpace.xl),
    sliver: SliverToBoxAdapter(child: child),
  );
}
