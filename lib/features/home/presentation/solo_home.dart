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
import '../../dares/data/dares_repository.dart';
import '../../dares/presentation/dare_widgets.dart';
import '../../discover/data/discover_repository.dart';
import '../../games/data/games_repository.dart';
import '../../games/presentation/games_shelf.dart';
import '../../monetization/presentation/premium_section.dart';
import '../../play/domain/play_models.dart';
import '../../progress/data/progress_repository.dart';
import '../../progress/domain/progress.dart';
import '../../quiz/data/quiz_repository.dart';
import '../../quiz/domain/quiz_card.dart';
import '../../riddles/data/riddles_repository.dart';
import '../../riddles/presentation/riddles_card.dart';
import 'widgets/home_widgets.dart';
import 'widgets/mode_rail.dart';
import 'widgets/mystery_card.dart';

/// Home in solo mode answers "what do I play now": today's dose first, then the premium
/// packs, missions, what you were playing, and a short pick of quizzes. Browsing lives in
/// Discover. A sliver, so it sits under Home's header and switch.
class SoloHome extends ConsumerWidget {
  const SoloHome({super.key});

  /// Pull-to-refresh for this side of Home.
  static Future<void> refresh(WidgetRef ref) async {
    ref
      ..invalidate(discoverFeedProvider)
      ..invalidate(dailyProvider)
      ..invalidate(playHistoryProvider)
      ..invalidate(topicsPreviewProvider)
      ..invalidate(gamesProvider)
      ..invalidate(riddleMonthProvider)
      ..invalidate(myDaresProvider)
      ..invalidate(premiumPreviewProvider);
    await ref.read(discoverFeedProvider.future);
  }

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
    // Hidden until the catalogue has topics in this language.
    final hasTopics = ref.watch(topicsPreviewProvider).value?.isNotEmpty ?? false;
    final hasPremium = ref.watch(premiumPreviewProvider).value?.isNotEmpty ?? false;
    final hasGames = ref.watch(gamesProvider).value?.any((g) => g.solo) ?? false;
    final hasRiddles = ref.watch(riddleMonthProvider).value != null;
    final hasDares = ref.watch(myDaresProvider).value?.isNotEmpty ?? false;
    final isGuest = user?.isGuest ?? true;
    ref.listen(discoverFeedProvider, (_, next) {
      if (next.hasError && !next.isLoading) showError(context, next.error!);
    });

    void playToday() {
      final d = daily.value;
      final quiz = d?.quiz;
      if (dailyOn && quiz != null && !d!.isPlayed) {
        context.push(Routes.quiz(quiz.id, context: 'DAILY', modeId: d.modeId));
      } else {
        context.go(Routes.discover);
      }
    }

    // A Solo player isn't sent to win a showdown or play a live match from here.
    final missions = [
      for (final m in daily.value?.missions ?? const <Mission>[])
        if (!m.isPartySide) m,
    ];
    final forYou = feed.value?.forYou ?? const <QuizCard>[];
    final recent = _recentPlays(history.value?.page.items);
    // Sections are dealt in the order they are listed.
    var order = 0;
    Widget entry(Widget child, {bool edgeToEdge = false}) =>
        HomeEntry(index: order++, edgeToEdge: edgeToEdge, child: child);
    return SliverMainAxisGroup(
      slivers: [
        if (dailyOn)
          _Padded(
            top: 0,
            child: entry(DailyDoseReveal(daily: daily.value, loading: daily.isLoading)),
          ),
        if (progress.value?.streak?.atRisk ?? false)
          _Padded(
            top: LammaSpace.md,
            child: entry(
              GlowCard(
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
          ),
        if (isGuest && user != null)
          _Padded(top: LammaSpace.md, child: entry(const SignInBanner(compact: true))),
        // One a night, so it stands beside today's dose while its month lasts.
        if (hasRiddles) _Padded(top: LammaSpace.md, child: entry(const RiddlesCard())),
        if (hasDares) _Padded(top: LammaSpace.md, child: entry(const DaresCard())),
        // The games say at a glance what they are, so they come before anything to browse.
        if (hasGames) _Section(child: entry(const SoloGamesSection())),
        // High up, so it leads the page once today's dose is played and has shrunk to a row.
        if (hasPremium)
          SliverPadding(
            padding: EdgeInsets.only(top: dailyOn || hasGames || hasRiddles ? LammaSpace.xl : 0),
            sliver: SliverToBoxAdapter(child: entry(const PremiumRail(), edgeToEdge: true)),
          ),
        if (dailyOn && missions.isNotEmpty)
          _Section(
            child: entry(MissionsCard(missions: missions, onPlay: playToday)),
          ),
        if (recent.isNotEmpty)
          _Section(
            child: entry(
              ResumeRail(
                title: l10n.continuePlaying,
                plays: recent,
                onSeeAll: () => context.push(Routes.history),
              ),
            ),
          ),
        if (hasTopics)
          _Padded(
            child: entry(
              FeatureCard(
                emoji: '🧠',
                hue: PaneHue.sapphire,
                title: l10n.topics,
                subtitle: l10n.topicsSubtitle,
                onTap: () => context.push(Routes.topics),
              ),
            ),
          ),
        _Section(child: entry(const ModeRail())),
        _Padded(child: entry(const MysteryCard())),
        if (forYou.isNotEmpty)
          _Section(
            child: entry(
              SectionRail(
                title: l10n.forYou,
                cards: forYou,
                onSeeAll: () => context.push(Routes.discoverList('forYou')),
              ),
            ),
          ),
        _Section(
          child: entry(
            SectionRail(
              title: l10n.featured,
              cards: feed.value?.featured,
              onSeeAll: () => context.push(Routes.discoverList('featured')),
            ),
          ),
        ),
        if (packsOn)
          _Padded(
            child: entry(
              FeatureCard(
                emoji: '🎁',
                hue: PaneHue.amethyst,
                title: l10n.packs,
                subtitle: l10n.packsSubtitle,
                onTap: () => context.push(Routes.packs),
              ),
            ),
          ),
      ],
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
