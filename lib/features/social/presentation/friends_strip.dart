import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

import '../../../core/l10n/l10n.dart';
import '../../../core/providers/core_providers.dart';
import '../../../core/router/routes.dart';
import '../../../core/theme/theme.dart';
import '../../../shared/motion/motion.dart';
import '../../../shared/widgets/widgets.dart';
import '../data/social_repository.dart';
import 'friend_widgets.dart';

/// Friends section of the Together tab: who is around, pending requests and
/// the invite link. Guests get the sign-in pitch instead.
class FriendsStrip extends ConsumerWidget {
  const FriendsStrip({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final c = context.colors;
    final isGuest = ref.watch(authControllerProvider.select((s) => s.isGuest));
    if (isGuest) {
      return const Padding(
        padding: EdgeInsets.symmetric(horizontal: LammaSpace.gutter),
        child: SignInBanner(),
      );
    }
    final friends = ref.watch(friendsProvider).value;
    final incoming = ref.watch(friendRequestsProvider).value?.incoming.length ?? 0;
    final sorted = [...?friends]..sort((a, b) => a.presenceRank.compareTo(b.presenceRank));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SectionHeader(
          title: l10n.friends,
          badge: incoming,
          onSeeAll: () => context.push(Routes.friends),
        ),
        const SizedBox(height: LammaSpace.sm),
        if (friends != null && friends.isEmpty)
          EmptyState(
            mascotSize: 72,
            title: l10n.noFriendsYet,
            actionLabel: l10n.inviteFriends,
            actionIcon: Icons.share_rounded,
            onAction: () => shareFriendInvite(context, ref),
          )
        else ...[
          SizedBox(
            height: 92,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: LammaSpace.gutter),
              itemCount: sorted.take(8).length,
              separatorBuilder: (_, _) => const SizedBox(width: LammaSpace.md),
              itemBuilder: (context, i) {
                final f = sorted[i];
                return Squishy(
                  onTap: () => context.push(Routes.friends),
                  semanticLabel: '${f.name}, ${f.statusLabel(l10n)}',
                  child: SizedBox(
                    width: 64,
                    child: Column(
                      children: [
                        FriendAvatar(friend: f, size: 56),
                        const SizedBox(height: LammaSpace.xs),
                        Text(
                          f.name.split(' ').first,
                          style: LammaType.labelSm.copyWith(color: c.textPrimary),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: LammaSpace.gutter),
            child: LammaButton(
              label: l10n.inviteFriends,
              kind: LammaButtonKind.ghost,
              size: LammaButtonSize.md,
              icon: const Icon(Icons.person_add_alt_1_rounded),
              onPressed: () => shareFriendInvite(context, ref),
            ),
          ),
        ],
      ],
    );
  }
}
