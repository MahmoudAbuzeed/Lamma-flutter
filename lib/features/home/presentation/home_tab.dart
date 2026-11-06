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
import 'widgets/home_widgets.dart';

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
    final categories = ref.watch(categoriesProvider);
    final dailyOn = ref.watch(flagProvider(FlagKeys.dailyDose));
    final packsOn = ref.watch(flagProvider(FlagKeys.aiPacks));
    final name = user == null
        ? ''
        : (user.isGuest ? l10n.guest : user.displayName.split(' ').first);
    ref.listen(discoverFeedProvider, (_, next) {
      if (next.hasError && !next.isLoading) showError(context, next.error!);
    });
    return RefreshIndicator(
      color: c.saffron,
      backgroundColor: c.surface,
      onRefresh: () async {
        ref
          ..invalidate(discoverFeedProvider)
          ..invalidate(dailyProvider)
          ..invalidate(progressProvider);
        await ref.read(discoverFeedProvider.future);
      },
      child: CustomScrollView(
        slivers: [
          SliverSafeArea(
            bottom: false,
            sliver: SliverPadding(
              padding: const EdgeInsets.fromLTRB(LammaSpace.gutter, 8, LammaSpace.gutter, 0),
              sliver: SliverToBoxAdapter(
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        l10n.hello(name),
                        style: LammaType.displayMd.copyWith(color: c.textPrimary),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    StreakChip(
                      streak: progress.value?.streak,
                      onTap: () => context.push(Routes.me),
                    ),
                    const SizedBox(width: 8),
                    CoinWalletChip(coins: progress.value?.coins ?? user?.coins ?? 0),
                    IconButton(
                      onPressed: () => context.push(Routes.settings),
                      icon: Icon(Icons.settings_outlined, color: c.textSecondary),
                    ),
                  ],
                ),
              ),
            ),
          ),
          if (dailyOn)
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(LammaSpace.gutter, 12, LammaSpace.gutter, 0),
              sliver: SliverToBoxAdapter(
                child: StaggerIn(
                  index: 0,
                  child: DailyDoseHero(daily: daily.value, loading: daily.isLoading),
                ),
              ),
            ),
          if (packsOn)
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(LammaSpace.gutter, 12, LammaSpace.gutter, 0),
              sliver: SliverToBoxAdapter(
                child: StaggerIn(
                  index: 1,
                  child: GlowCard(
                    glow: GlowLevel.soft,
                    accent: c.lilac,
                    onTap: () => context.push(Routes.packs),
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                    child: Row(
                      children: [
                        const Text('🎁', style: TextStyle(fontSize: 28)),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                l10n.packs,
                                style: LammaType.titleLg.copyWith(color: c.textPrimary),
                              ),
                              Text(
                                l10n.packsSubtitle,
                                style: LammaType.labelMd.copyWith(color: c.textSecondary),
                              ),
                            ],
                          ),
                        ),
                        Icon(Icons.chevron_right_rounded, color: c.textMuted),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          if (dailyOn && (daily.value?.missions.isNotEmpty ?? false))
            SliverPadding(
              padding: const EdgeInsets.only(top: 20),
              sliver: SliverToBoxAdapter(child: MissionsStrip(missions: daily.value!.missions)),
            ),
          if (progress.value?.streak?.atRisk ?? false)
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(LammaSpace.gutter, 16, LammaSpace.gutter, 0),
              sliver: SliverToBoxAdapter(
                child: GlowCard(
                  glow: GlowLevel.soft,
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                  child: Row(
                    children: [
                      const Mascot(size: 40, mood: MascotMood.sleepy, animate: false),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          l10n.streakAtRisk,
                          style: LammaType.labelLg.copyWith(color: c.saffronText),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          const SliverToBoxAdapter(child: SizedBox(height: 20)),
          SliverToBoxAdapter(
            child: SectionRail(title: l10n.featured, emoji: '⭐', cards: feed.value?.featured),
          ),
          const SliverToBoxAdapter(child: SizedBox(height: 16)),
          SliverToBoxAdapter(
            child: SectionRail(title: l10n.popular, emoji: '🔥', cards: feed.value?.popular),
          ),
          const SliverToBoxAdapter(child: SizedBox(height: 16)),
          SliverToBoxAdapter(
            child: SectionRail(title: l10n.newest, emoji: '✨', cards: feed.value?.newest),
          ),
          if (feed.value?.forYou.isNotEmpty ?? false) ...[
            const SliverToBoxAdapter(child: SizedBox(height: 16)),
            SliverToBoxAdapter(
              child: SectionRail(title: l10n.forYou, emoji: '💜', cards: feed.value?.forYou),
            ),
          ],
          if (feed.value?.nearYou.isNotEmpty ?? false) ...[
            const SliverToBoxAdapter(child: SizedBox(height: 16)),
            SliverToBoxAdapter(
              child: SectionRail(title: l10n.nearYou, emoji: '📍', cards: feed.value?.nearYou),
            ),
          ],
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(LammaSpace.gutter, 24, LammaSpace.gutter, 8),
            sliver: SliverToBoxAdapter(
              child: Text(
                '🗂️ ${l10n.categories}',
                style: LammaType.displaySm.copyWith(color: c.textPrimary),
              ),
            ),
          ),
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(LammaSpace.gutter, 0, LammaSpace.gutter, 32),
            sliver: SliverGrid(
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 4,
                mainAxisSpacing: 10,
                crossAxisSpacing: 10,
                childAspectRatio: 0.95,
              ),
              delegate: SliverChildBuilderDelegate(
                (context, i) => CategoryTile(category: categories.value![i], index: i),
                childCount: categories.value?.length ?? 0,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
