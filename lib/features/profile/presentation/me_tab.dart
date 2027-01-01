import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

import '../../../core/flags/feature_flags.dart';
import '../../../core/l10n/l10n.dart';
import '../../../core/providers/core_providers.dart';
import '../../../core/router/routes.dart';
import '../../../core/theme/theme.dart';
import '../../../shared/decor/avatar_frame.dart';
import '../../../shared/motion/motion.dart';
import '../../../shared/widgets/widgets.dart';
import '../../decor/data/decor_repository.dart';
import '../../progress/data/progress_repository.dart';
import '../../progress/domain/progress.dart';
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
    final unnamed = user == null || (isGuest && isDefaultGuestName(user.name));
    final canEdit =
        user != null && !needsAccount(ref.watch(authControllerProvider), AccountAction.editProfile);
    final progress = ref.watch(progressProvider);
    final badgesOn = ref.watch(flagProvider(FlagKeys.badges));
    final leaguesOn = ref.watch(flagProvider(FlagKeys.leagues));
    final playlistsOn = ref.watch(flagProvider(FlagKeys.playlists));
    final shopOn = ref.watch(flagProvider(FlagKeys.coinsStore));
    final moderator = user?.isSuperAdmin ?? false;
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
                icon: Icon(LammaIcons.settings, size: LammaIconSize.lg, color: c.textSecondary),
              ),
            ],
          ),
          _Gutter(
            child: StaggerIn(
              index: 0,
              child: _IdentityPane(
                name: unnamed ? '' : user.displayName,
                title: unnamed ? l10n.guest : user.displayName,
                username: user?.username,
                avatarUrl: user?.avatarUrl,
                frame: shopOn
                    ? AvatarFrame.of(ref.watch(decorControllerProvider).value?.wearing.frame)
                    : null,
                progress: p,
                // A guest changes only the name the others see; the rest of a profile needs
                // an account.
                onEdit: canEdit
                    ? () => context.push(Routes.editProfile)
                    : (isGuest && user != null ? () => renameGuest(context, ref) : null),
                editLabel: isGuest ? l10n.changeName : null,
              ),
            ),
          ),
          if (isGuest) ...[
            const SizedBox(height: LammaSpace.lg),
            const _Gutter(child: SignInBanner()),
          ],
          const SizedBox(height: LammaSpace.lg),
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
                      emoji: streak > 0 ? '🐈' : '🕯️',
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
                      onTap: shopOn ? () => context.push(Routes.decor) : null,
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
            if (p != null && p.badges.isEmpty)
              _Gutter(
                child: Padding(
                  padding: const EdgeInsets.only(top: LammaSpace.md),
                  child: GlowCard(
                    onTap: () => context.push(Routes.badges),
                    child: Row(
                      children: [
                        const LammaEmoji('🏅', size: 36),
                        const SizedBox(width: LammaSpace.md),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                l10n.badgesEmptyTitle,
                                style: LammaType.titleMd.copyWith(color: c.textPrimary),
                              ),
                              Text(
                                l10n.badgesEmptyBody,
                                style: LammaType.bodySm.copyWith(color: c.textSecondary),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              )
            else
              SizedBox(
                // The tiles plus room for their paper shadow, which the list would clip into a
                // visible band.
                height: BadgeTile.height(context) + 2 * LammaSpace.md,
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
                if (shopOn)
                  LammaListRow(
                    key: const ValueKey('decor-entry'),
                    icon: LammaIcons.palette,
                    accent: c.coinText,
                    title: l10n.decorShop,
                    subtitle: l10n.decorEntryLine,
                    onTap: () => context.push(Routes.decor),
                  ),
                LammaListRow(
                  icon: LammaIcons.history,
                  title: l10n.history,
                  onTap: () => context.push(Routes.history),
                ),
                LammaListRow(
                  icon: LammaIcons.heartFilled,
                  accent: c.coral,
                  title: l10n.favorites,
                  onTap: () => context.push(Routes.favorites),
                ),
                if (playlistsOn)
                  LammaListRow(
                    icon: LammaIcons.playlist,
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
                    icon: LammaIcons.users,
                    accent: c.lagoon,
                    title: l10n.friends,
                    badge: incoming,
                    onTap: () => context.push(Routes.friends),
                  ),
                  LammaListRow(
                    icon: LammaIcons.leaf,
                    accent: c.correct,
                    title: l10n.curation,
                    onTap: () => context.push(Routes.curation),
                  ),
                  if (moderator)
                    LammaListRow(
                      key: const ValueKey('moderation-entry'),
                      icon: LammaIcons.gavel,
                      accent: c.wrong,
                      title: l10n.moderation,
                      subtitle: l10n.moderationHint,
                      onTap: () => context.push(Routes.moderation),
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

/// Who is playing, and the screen's one lit pane: the avatar in its level ring, the name and
/// handle, and the way to the next level. Members tap it to edit their profile.
class _IdentityPane extends StatelessWidget {
  const _IdentityPane({
    required this.name,
    required this.title,
    this.username,
    this.avatarUrl,
    this.frame,
    this.progress,
    this.onEdit,
    this.editLabel,
  });

  /// Empty for a guest: the avatar shows an icon.
  final String name;
  final String title;
  final String? username;
  final String? avatarUrl;
  final AvatarFrame? frame;
  final Progress? progress;
  final VoidCallback? onEdit;

  /// What the edit chip says; Edit profile when null.
  final String? editLabel;

  static const PaneHue _hue = PaneHue.teal;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final pane = context.pane(_hue);
    final p = progress;
    final avatar = UserAvatar(name: name, imageUrl: avatarUrl, size: 64, frame: frame);
    return GlassPane(
      hue: _hue,
      hero: true,
      radius: LammaRadius.xl,
      padding: const EdgeInsets.all(LammaSpace.lg + LammaSpace.xs),
      glowAt: AlignmentDirectional.centerStart,
      onTap: onEdit,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              if (p != null && p.hasLevel)
                LevelRing(
                  level: p.level,
                  progress: p.levelFraction,
                  trackColor: pane.onFaint,
                  borderColor: pane.top,
                  badgeColor: context.colors.coin,
                  badgeTextColor: LammaPanes.ink,
                  child: avatar,
                )
              else
                avatar,
              const SizedBox(width: LammaSpace.lg),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      title,
                      style: LammaType.displayMd.copyWith(color: pane.on),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    if (username != null)
                      Text(
                        '@$username',
                        style: LammaType.labelLg.copyWith(color: pane.onMuted),
                        textDirection: TextDirection.ltr,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    if (onEdit != null) ...[
                      const SizedBox(height: LammaSpace.sm),
                      DecoratedBox(
                        decoration: ShapeDecoration(
                          color: pane.onFaint,
                          shape: const StadiumBorder(),
                        ),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: LammaSpace.sm + 2,
                            vertical: LammaSpace.xs,
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(LammaIcons.edit, size: LammaIconSize.xs, color: pane.onMuted),
                              const SizedBox(width: LammaSpace.xs),
                              Flexible(
                                child: Text(
                                  editLabel ?? l10n.editProfile,
                                  style: LammaType.labelMd.copyWith(color: pane.on),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
          if (p != null && p.hasLevel) ...[
            const SizedBox(height: LammaSpace.lg),
            Row(
              children: [
                Text(l10n.levelN(p.level), style: LammaType.titleMd.copyWith(color: pane.on)),
                const SizedBox(width: LammaSpace.md),
                Expanded(
                  child: Text(
                    l10n.xpToNext((p.xpForNextLevel - p.xpIntoLevel).clamp(0, p.xpForNextLevel)),
                    style: LammaType.labelMd.copyWith(color: pane.onMuted),
                    textAlign: TextAlign.end,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
            const SizedBox(height: LammaSpace.sm),
            LammaProgressBar(value: p.levelFraction, color: pane.glow, trackColor: pane.onFaint),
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
