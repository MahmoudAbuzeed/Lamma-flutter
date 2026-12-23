import 'package:flutter/material.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:share_plus/share_plus.dart';

import '../../../core/errors/error_presenter.dart';
import '../../../core/l10n/l10n.dart';
import '../../../core/theme/theme.dart';
import '../../../shared/widgets/widgets.dart';
import '../data/social_repository.dart';
import '../domain/social_models.dart';

extension FriendPresence on Friend {
  Color dotColor(LammaColors c) => switch (status) {
    'online' => c.correct,
    'in_room' => c.coral,
    'in_match' => c.lilac,
    _ => c.textMuted,
  };

  String statusLabel(L10n l10n) => switch (status) {
    'online' => l10n.presenceOnline,
    'in_room' => l10n.presenceInRoom,
    'in_match' => l10n.presenceInMatch,
    _ => l10n.presenceOffline,
  };

  /// Sort key: people you can play with right now come first.
  int get presenceRank => switch (status) {
    'online' => 0,
    'in_room' => 1,
    'in_match' => 2,
    _ => 3,
  };
}

/// Avatar with a presence dot.
class FriendAvatar extends StatelessWidget {
  const FriendAvatar({required this.friend, super.key, this.size = 40});

  final Friend friend;
  final double size;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final dot = size * 0.3;
    return SizedBox(
      width: size,
      height: size,
      child: Stack(
        children: [
          UserAvatar(name: friend.name, imageUrl: friend.avatarUrl, size: size),
          PositionedDirectional(
            end: 0,
            bottom: 0,
            child: Container(
              width: dot,
              height: dot,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: friend.dotColor(c),
                border: Border.all(color: c.surface, width: 2),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// A friend (or search result) as a row: avatar, name, presence, action.
class FriendRow extends StatelessWidget {
  const FriendRow({
    required this.friend,
    super.key,
    this.trailing,
    this.showPresence = true,
    this.onTap,
  });

  final Friend friend;
  final Widget? trailing;
  final bool showPresence;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final l10n = context.l10n;
    final handle = friend.username == null ? null : '@${friend.username}';
    final subtitle = [if (showPresence) friend.statusLabel(l10n), ?handle].join(' · ');
    return Padding(
      padding: const EdgeInsets.only(bottom: LammaSpace.sm),
      child: GlowCard(
        onTap: onTap,
        padding: const EdgeInsets.symmetric(horizontal: LammaSpace.md, vertical: LammaSpace.sm),
        child: Row(
          children: [
            FriendAvatar(friend: friend),
            const SizedBox(width: LammaSpace.md),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    friend.name,
                    style: LammaType.titleMd.copyWith(color: c.textPrimary),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  if (subtitle.isNotEmpty)
                    Text(
                      subtitle,
                      style: LammaType.labelMd.copyWith(color: c.textSecondary),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                ],
              ),
            ),
            const SizedBox(width: LammaSpace.sm),
            StatChip(StatKind.xp, '${friend.xp}', small: true),
            ?trailing,
          ],
        ),
      ),
    );
  }
}

/// Creates a friend invite link and opens the share sheet.
Future<void> shareFriendInvite(BuildContext context, WidgetRef ref) async {
  try {
    final res = await ref.read(socialRepositoryProvider).createInviteLink();
    final link = res['link']?.toString();
    if (link != null) await SharePlus.instance.share(ShareParams(text: link));
  } catch (e) {
    if (context.mounted) showError(context, e);
  }
}
