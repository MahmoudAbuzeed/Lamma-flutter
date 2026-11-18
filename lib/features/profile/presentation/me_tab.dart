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
import '../../social/data/social_repository.dart';

/// Me: who I am, how I'm doing, my library and my people. Settings sit behind
/// the gear.
class MeTab extends ConsumerWidget {
  const MeTab({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final c = context.colors;
    final user = ref.watch(authControllerProvider.select((s) => s.user));
    final isGuest = user?.isGuest ?? true;
    final progress = ref.watch(progressProvider);
    final badgesOn = ref.watch(flagProvider(FlagKeys.badges));
    final leaguesOn = ref.watch(flagProvider(FlagKeys.leagues));
    final playlistsOn = ref.watch(flagProvider(FlagKeys.playlists));
    final incoming = isGuest ? 0 : (ref.watch(friendRequestsProvider).value?.incoming.length ?? 0);
    final p = progress.value;
    final streak = p?.streak?.currentStreak ?? 0;
    return RefreshIndicator(
      color: c.saffron,
      backgroundColor: c.surface,
      onRefresh: () async {
        ref.read(progressVersionProvider.notifier).bump();
        await ref.read(progressProvider.future);
      },
      child: ListView(
        padding: EdgeInsets.only(bottom: LammaSpace.lg + MediaQuery.paddingOf(context).bottom),
        children: [
          PageHeader(
            title: l10n.tabMe,
            actions: [
              IconButton(
                tooltip: l10n.settings,
                onPressed: () => context.push(Routes.settings),
                icon: Icon(Icons.settings_rounded, color: c.textSecondary),
              ),
            ],
          ),
          _Gutter(
            child: StaggerIn(
              index: 0,
              child: GlowCard(
                glow: GlowLevel.card,
                onTap: isGuest ? null : () => context.push(Routes.editProfile),
                child: Row(
                  children: [
                    UserAvatar(name: isGuest ? '' : user!.displayName, size: 60),
                    const SizedBox(width: LammaSpace.md),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            isGuest ? l10n.guest : user!.displayName,
                            style: LammaType.displaySm.copyWith(color: c.textPrimary),
                          ),
                          if (user?.username != null)
                            Text(
                              '@${user!.username}',
                              style: LammaType.labelMd.copyWith(color: c.textSecondary),
                              textDirection: TextDirection.ltr,
                            ),
                          if (!isGuest)
                            Text(
                              l10n.editProfile,
                              style: LammaType.labelMd.copyWith(color: c.saffronText),
                            ),
                        ],
                      ),
                    ),
                    if (!isGuest) Icon(Icons.chevron_right_rounded, color: c.textMuted),
                  ],
                ),
              ),
            ),
          ),
          if (isGuest) ...[
            const SizedBox(height: LammaSpace.md),
            const _Gutter(child: SignInBanner()),
          ],
          const SizedBox(height: LammaSpace.md),
          _Gutter(
            child: StaggerIn(
              index: 1,
              child: Row(
                children: [
                  Expanded(
                    child: StatTile(
                      emoji: '✨',
                      label: l10n.xp,
                      value: p?.xp ?? user?.xp ?? 0,
                      color: c.xp,
                      onTap: leaguesOn
                          ? () => context.push(Routes.league)
                          : badgesOn
                          ? () => context.push(Routes.badges)
                          : null,
                    ),
                  ),
                  const SizedBox(width: LammaSpace.sm),
                  Expanded(
                    child: StatTile(
                      emoji: streak > 0 ? '🔥' : '🕯️',
                      label: l10n.streak,
                      value: streak,
                      color: c.flameText,
                      onTap: () => context.push(Routes.history),
                    ),
                  ),
                  const SizedBox(width: LammaSpace.sm),
                  Expanded(
                    child: StatTile(
                      emoji: '🪙',
                      label: l10n.coins,
                      value: p?.coins ?? user?.coins ?? 0,
                      color: c.coinText,
                    ),
                  ),
                ],
              ),
            ),
          ),
          if (leaguesOn) ...[
            const SizedBox(height: LammaSpace.md),
            _Gutter(
              child: StaggerIn(
                index: 2,
                child: LeagueCard(status: p?.league, onTap: () => context.push(Routes.league)),
              ),
            ),
          ],
          if (badgesOn) ...[
            const SizedBox(height: LammaSpace.xl),
            SectionHeader(
              title: l10n.badges,
              subtitle: p == null ? null : l10n.badgesProgress(p.badgeCount, p.badgeTotal),
              onSeeAll: () => context.push(Routes.badges),
            ),
            SizedBox(
              // 110 for the tiles plus room for their 12 pt glow, which the list would clip
              // into a visible band.
              height: 110 + 2 * LammaSpace.md,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(
                  horizontal: LammaSpace.gutter,
                  vertical: LammaSpace.md,
                ),
                itemCount: (p?.badges.length ?? 0).clamp(0, 12),
                separatorBuilder: (_, _) => const SizedBox(width: LammaSpace.sm),
                itemBuilder: (context, i) => SizedBox(
                  width: 96,
                  child: BadgeTile(badge: p!.badges[i], onTap: () => context.push(Routes.badges)),
                ),
              ),
            ),
          ],
          const SizedBox(height: LammaSpace.xl),
          _Gutter(
            child: RowGroup(
              title: l10n.library,
              children: [
                LammaListRow(
                  icon: Icons.history_rounded,
                  title: l10n.history,
                  onTap: () => context.push(Routes.history),
                ),
                LammaListRow(
                  icon: Icons.favorite_rounded,
                  accent: c.coral,
                  title: l10n.favorites,
                  onTap: () => context.push(Routes.favorites),
                ),
                if (playlistsOn)
                  LammaListRow(
                    icon: Icons.playlist_play_rounded,
                    accent: c.lilac,
                    title: l10n.playlists,
                    onTap: () => context.push(Routes.playlists),
                  ),
              ],
            ),
          ),
          if (!isGuest) ...[
            const SizedBox(height: LammaSpace.lg),
            _Gutter(
              child: RowGroup(
                title: l10n.community,
                children: [
                  LammaListRow(
                    icon: Icons.group_rounded,
                    accent: c.lagoon,
                    title: l10n.friends,
                    badge: incoming,
                    onTap: () => context.push(Routes.friends),
                  ),
                  LammaListRow(
                    icon: Icons.eco_rounded,
                    accent: c.correct,
                    title: l10n.curation,
                    onTap: () => context.push(Routes.curation),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _Gutter extends StatelessWidget {
  const _Gutter({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: LammaSpace.gutter),
    child: child,
  );
}
