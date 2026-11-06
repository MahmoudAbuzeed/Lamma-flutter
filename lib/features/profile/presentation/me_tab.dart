import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

import '../../../core/flags/feature_flags.dart';
import '../../../core/l10n/l10n.dart';
import '../../../core/providers/core_providers.dart';
import '../../../core/router/routes.dart';
import '../../../core/theme/theme.dart';
import '../../../shared/motion/motion.dart';
import '../../../shared/widgets/widgets.dart';
import '../../progress/data/progress_repository.dart';
import '../../progress/presentation/badge_tile.dart';
import '../../progress/presentation/league_card.dart';

class MeTab extends ConsumerWidget {
  const MeTab({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final c = context.colors;
    final user = ref.watch(authControllerProvider.select((s) => s.user));
    final progress = ref.watch(progressProvider);
    final badgesOn = ref.watch(flagProvider(FlagKeys.badges));
    final leaguesOn = ref.watch(flagProvider(FlagKeys.leagues));
    final p = progress.value;
    return RefreshIndicator(
      color: c.saffron,
      backgroundColor: c.surface,
      onRefresh: () async {
        ref.read(progressVersionProvider.notifier).bump();
        await ref.read(progressProvider.future);
      },
      child: CustomScrollView(
        slivers: [
          SliverSafeArea(
            bottom: false,
            sliver: SliverPadding(
              padding: const EdgeInsets.fromLTRB(LammaSpace.gutter, 8, LammaSpace.gutter, 24),
              sliver: SliverList(
                delegate: SliverChildListDelegate([
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          l10n.tabMe,
                          style: LammaType.displayLg.copyWith(color: c.textPrimary),
                        ),
                      ),
                      IconButton(
                        onPressed: () => context.push(Routes.settings),
                        icon: Icon(Icons.settings_outlined, color: c.textSecondary),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  StaggerIn(
                    index: 0,
                    child: GlowCard(
                      glow: GlowLevel.card,
                      child: Row(
                        children: [
                          CircleAvatar(
                            radius: 30,
                            backgroundColor: c.surfaceRaised,
                            child: Text(
                              (user?.displayName.isNotEmpty ?? false)
                                  ? user!.displayName.characters.first
                                  : '🙂',
                              style: LammaType.displayMd.copyWith(color: c.saffronText),
                            ),
                          ),
                          const SizedBox(width: 14),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  user?.isGuest ?? true ? l10n.guest : user!.displayName,
                                  style: LammaType.displaySm.copyWith(color: c.textPrimary),
                                ),
                                if (user?.username != null)
                                  Text(
                                    '@${user!.username}',
                                    style: LammaType.labelMd.copyWith(color: c.textSecondary),
                                  ),
                                if (user?.isGuest ?? false)
                                  Text(
                                    l10n.guestNudge,
                                    style: LammaType.labelMd.copyWith(color: c.saffronText),
                                  ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  StaggerIn(
                    index: 1,
                    child: Row(
                      children: [
                        _StatTile(
                          emoji: '✨',
                          label: l10n.xp,
                          value: p?.xp ?? user?.xp ?? 0,
                          color: c.xp,
                        ),
                        const SizedBox(width: 10),
                        _StatTile(
                          emoji: '🪙',
                          label: l10n.coins,
                          value: p?.coins ?? user?.coins ?? 0,
                          color: c.coinText,
                        ),
                        const SizedBox(width: 10),
                        _StatTile(
                          emoji: (p?.streak?.currentStreak ?? 0) > 0 ? '🔥' : '🕯️',
                          label: l10n.streak,
                          value: p?.streak?.currentStreak ?? 0,
                          color: c.flameText,
                        ),
                      ],
                    ),
                  ),
                  if (p?.streak?.atRisk ?? false) ...[
                    const SizedBox(height: 10),
                    Text(
                      l10n.streakAtRisk,
                      style: LammaType.labelLg.copyWith(color: c.saffronText),
                    ),
                  ],
                  if (leaguesOn) ...[
                    const SizedBox(height: 16),
                    StaggerIn(
                      index: 2,
                      child: LeagueCard(
                        status: p?.league,
                        onTap: () => context.push(Routes.league),
                      ),
                    ),
                  ],
                  if (badgesOn) ...[
                    const SizedBox(height: 20),
                    StaggerIn(
                      index: 3,
                      child: Row(
                        children: [
                          Expanded(
                            child: Text(
                              '🎖️ ${l10n.badges}',
                              style: LammaType.displaySm.copyWith(color: c.textPrimary),
                            ),
                          ),
                          if (p != null)
                            Text(
                              l10n.badgesProgress(p.badgeCount, p.badgeTotal),
                              style: LammaType.labelLg.copyWith(color: c.textSecondary),
                            ),
                          IconButton(
                            onPressed: () => context.push(Routes.badges),
                            icon: Icon(Icons.arrow_forward_rounded, color: c.textSecondary),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 8),
                    StaggerIn(
                      index: 4,
                      child: SizedBox(
                        height: 110,
                        child: ListView.separated(
                          scrollDirection: Axis.horizontal,
                          itemCount: (p?.badges.length ?? 0).clamp(0, 12),
                          separatorBuilder: (_, _) => const SizedBox(width: 8),
                          itemBuilder: (context, i) =>
                              SizedBox(width: 96, child: BadgeTile(badge: p!.badges[i])),
                        ),
                      ),
                    ),
                  ],
                  const SizedBox(height: 20),
                  StaggerIn(
                    index: 5,
                    child: Row(
                      children: [
                        Expanded(
                          child: LammaButton(
                            label: '🕘',
                            kind: LammaButtonKind.secondary,
                            size: LammaButtonSize.md,
                            onPressed: () => context.push(Routes.history),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: LammaButton(
                            label: '🤝',
                            kind: LammaButtonKind.secondary,
                            size: LammaButtonSize.md,
                            onPressed: () => context.push(Routes.friends),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: LammaButton(
                            label: '📚',
                            kind: LammaButtonKind.secondary,
                            size: LammaButtonSize.md,
                            onPressed: () => context.push(Routes.playlists),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: LammaButton(
                            label: '✏️',
                            kind: LammaButtonKind.secondary,
                            size: LammaButtonSize.md,
                            onPressed: () => context.push(Routes.editProfile),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 8),
                  StaggerIn(
                    index: 6,
                    child: Row(
                      children: [
                        Expanded(
                          child: LammaButton(
                            label: '❤️  ${l10n.favorites}',
                            kind: LammaButtonKind.secondary,
                            size: LammaButtonSize.md,
                            onPressed: () => context.push(Routes.favorites),
                          ),
                        ),
                        if (!(user?.isGuest ?? true)) ...[
                          const SizedBox(width: 8),
                          Expanded(
                            child: LammaButton(
                              label: '🌱  ${l10n.curation}',
                              kind: LammaButtonKind.secondary,
                              size: LammaButtonSize.md,
                              onPressed: () => context.push(Routes.curation),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ]),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _StatTile extends StatelessWidget {
  const _StatTile({
    required this.emoji,
    required this.label,
    required this.value,
    required this.color,
  });

  final String emoji;
  final String label;
  final int value;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Expanded(
      child: GlowCard(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(emoji, style: const TextStyle(fontSize: 18)),
            const SizedBox(height: 4),
            CountUp(
              value: value,
              style: LammaType.displaySm.copyWith(color: color),
              duration: Motion.slow,
            ),
            Text(label, style: LammaType.labelSm.copyWith(color: c.textSecondary)),
          ],
        ),
      ),
    );
  }
}
