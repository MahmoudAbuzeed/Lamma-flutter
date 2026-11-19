import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

import '../../../core/errors/error_presenter.dart';
import '../../../core/flags/feature_flags.dart';
import '../../../core/l10n/l10n.dart';
import '../../../core/providers/core_providers.dart';
import '../../../core/router/routes.dart';
import '../../../core/theme/theme.dart';
import '../../../shared/widgets/section_rail.dart';
import '../../../shared/widgets/widgets.dart';
import '../../discover/data/discover_repository.dart';
import '../../play/domain/play_models.dart';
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
    final isGuest = user?.isGuest ?? true;
    final name = user == null ? '' : (isGuest ? l10n.guest : user.displayName.split(' ').first);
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
    final recent = _recentPlays(history.value?.page.items);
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
            child: HomeHeader(
              name: isGuest ? '' : user!.displayName,
              greeting: l10n.hello(name),
              avatarUrl: user?.avatarUrl,
              progress: progress.value,
              onProfile: () => context.go(Routes.me),
            ),
          ),
          if (dailyOn)
            _Padded(
              top: 0,
              child: DailyDoseReveal(daily: daily.value, loading: daily.isLoading),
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
                    const SizedBox(width: 2),
                    Icon(LammaIcons.chevronEnd, size: LammaIconSize.xs, color: c.saffronText),
                  ],
                ),
              ),
            ),
          if (isGuest && user != null)
            const _Padded(top: LammaSpace.md, child: SignInBanner(compact: true)),
          if (dailyOn && missions.isNotEmpty)
            _Section(
              child: MissionsCard(missions: missions, onPlay: playToday),
            ),
          if (recent.isNotEmpty)
            _Section(
              child: ResumeRail(
                title: l10n.continuePlaying,
                plays: recent,
                onSeeAll: () => context.push(Routes.history),
              ),
            ),
          const _Section(child: ModeRail()),
          const _Padded(child: MysteryCard()),
          if (partyOn)
            _Padded(
              top: LammaSpace.md,
              child: FeatureCard(
                emoji: '🎉',
                hue: PaneHue.ruby,
                title: l10n.hostParty,
                subtitle: l10n.hostPartyBody,
                onTap: () => context.push(Routes.createRoom()),
              ),
            )
          else if (togetherOn)
            _Padded(
              top: LammaSpace.md,
              child: FeatureCard(
                icon: LammaIcons.togetherActive,
                hue: PaneHue.ruby,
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
                hue: PaneHue.amethyst,
                title: l10n.packs,
                subtitle: l10n.packsSubtitle,
                onTap: () => context.push(Routes.packs),
              ),
            ),
          SliverToBoxAdapter(
            child: SizedBox(height: LammaSpace.xl + MediaQuery.paddingOf(context).bottom),
          ),
        ],
      ),
    );
  }

  /// The newest play of each quiz; an empty list hides the rail.
  static List<PlayHistoryEntry> _recentPlays(Iterable<PlayHistoryEntry>? plays) {
    if (plays == null) return const [];
    final seen = <String>{};
    return [
      for (final p in plays)
        if (p.quiz != null && seen.add(p.quiz!.id)) p,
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
    padding: const EdgeInsets.only(top: LammaSpace.xxl),
    sliver: SliverToBoxAdapter(child: child),
  );
}
