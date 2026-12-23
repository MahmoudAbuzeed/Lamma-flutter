import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

import '../../../core/errors/error_presenter.dart';
import '../../../core/flags/feature_flags.dart';
import '../../../core/l10n/l10n.dart';
import '../../../core/providers/core_providers.dart';
import '../../../core/router/routes.dart';
import '../../../core/theme/theme.dart';
import '../../../shared/widgets/widgets.dart';
import '../../call/data/call_controller.dart';
import '../../community/data/community_repository.dart';
import '../../community/presentation/community_widgets.dart';
import '../../moderation/data/moderation_repository.dart';
import '../../moderation/presentation/moderate_sheet.dart';
import '../../social/data/head_to_head_repository.dart';
import '../../social/data/social_repository.dart';
import '../../social/domain/social_models.dart';
import '../data/room_controller.dart';
import '../data/rooms_repository.dart';

/// What I can do about another player in a room: read the score between us,
/// report or block them, and as the host also move, mute or remove them.
/// Opened from their row in the lobby or their video tile on any screen of
/// the room.
Future<void> showRoomPlayerSheet(
  BuildContext context,
  WidgetRef ref, {
  required String roomId,
  required String userId,
}) async {
  final myId = ref.read(authControllerProvider).user?.id;
  if (userId == myId) return;
  final session = ref.read(roomControllerProvider(roomId));
  final p = session.state?.player(userId);
  final name = p?.name ?? '';
  final callOff =
      !ref.read(flagProvider(FlagKeys.voiceCalls)) ||
      ref.read(callControllerProvider(roomId)).status == CallStatus.unavailable;
  final inCall = session.media[userId]?.inCall ?? false;
  final host = session.iAmHost && p != null;
  final room = ref.read(roomControllerProvider(roomId).notifier);
  final moderator = ref.read(isModeratorProvider);
  RoomsRepository repo() => ref.read(roomsRepositoryProvider);

  final action = await showModalBottomSheet<Future<void> Function()>(
    context: context,
    builder: (ctx) {
      final l10n = ctx.l10n;
      return Consumer(
        // Only watches: every action below runs on the caller's [ref], which
        // outlives this sheet.
        builder: (ctx, sheetRef, _) {
          final blocked = sheetRef.watch(blockedIdsProvider).contains(userId);
          final record = sheetRef.watch(headToHeadWithProvider(userId)).value?.record;
          return SafeArea(
            child: Padding(
              padding: const EdgeInsets.all(LammaSpace.gutter),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      UserAvatar(name: name, imageUrl: p?.avatarUrl, size: 40),
                      const SizedBox(width: LammaSpace.md),
                      Expanded(
                        child: Text(
                          name,
                          style: LammaType.titleLg.copyWith(color: ctx.colors.textPrimary),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: LammaSpace.md),
                  RowGroup(
                    children: [
                      LammaListRow(
                        icon: LammaIcons.ranking,
                        title: l10n.h2hScoreWith,
                        // Mine first; the numbers wait for the read, the row does not.
                        trailing: record == null
                            ? null
                            : Text(
                                '${record.wins} : ${record.losses}',
                                style: LammaType.statLg.copyWith(color: ctx.colors.textPrimary),
                              ),
                        onTap: () => Navigator.pop(ctx, () async {
                          if (context.mounted) await context.push(Routes.headToHeadWith(userId));
                        }),
                      ),
                    ],
                  ),
                  const SizedBox(height: LammaSpace.md),
                  if (host) ...[
                    RowGroup(
                      children: [
                        LammaListRow(
                          icon: p.isSpectator ? LammaIcons.gamepad : LammaIcons.eye,
                          title: p.isSpectator ? l10n.makePlayer : l10n.makeSpectator,
                          onTap: () => Navigator.pop(
                            ctx,
                            () => room.promote(userId, p.isSpectator ? 'PLAYER' : 'SPECTATOR'),
                          ),
                        ),
                        if (!callOff && inCall) ...[
                          LammaListRow(
                            icon: LammaIcons.micOff,
                            title: l10n.muteMic,
                            onTap: () => Navigator.pop(
                              ctx,
                              () => repo().livekitMute(roomId, userId: userId),
                            ),
                          ),
                          LammaListRow(
                            icon: LammaIcons.phoneOff,
                            title: l10n.removeFromCall,
                            onTap: () =>
                                Navigator.pop(ctx, () => repo().livekitKick(roomId, userId)),
                          ),
                        ],
                        // Whoever runs a pinned room for now cannot put its owner out.
                        if (userId != session.state?.room.ownerUserId)
                          LammaListRow(
                            icon: LammaIcons.userRemove,
                            title: l10n.kick,
                            danger: true,
                            onTap: () => Navigator.pop(ctx, () => room.kick(userId)),
                          ),
                      ],
                    ),
                    const SizedBox(height: LammaSpace.md),
                  ],
                  RowGroup(
                    children: [
                      if (moderator)
                        LammaListRow(
                          icon: LammaIcons.gavel,
                          title: l10n.modModerate,
                          onTap: () => Navigator.pop(ctx, () async {
                            if (context.mounted) {
                              await showModerateSheet(
                                context,
                                userId: userId,
                                name: name,
                                avatarUrl: p?.avatarUrl,
                                roomId: roomId,
                              );
                            }
                          }),
                        ),
                      LammaListRow(
                        icon: LammaIcons.flag,
                        title: l10n.report,
                        onTap: () => Navigator.pop(ctx, () async {
                          if (context.mounted) {
                            await showReportSheet(
                              context,
                              target: ReportTarget.user,
                              targetId: userId,
                            );
                          }
                        }),
                      ),
                      LammaListRow(
                        icon: LammaIcons.block,
                        title: blocked ? l10n.unblock : l10n.block,
                        danger: !blocked,
                        onTap: () => Navigator.pop(
                          ctx,
                          () => blocked
                              ? ref.read(blockedUsersProvider.notifier).unblock(userId)
                              : _block(
                                  context,
                                  ref,
                                  userId: userId,
                                  name: name,
                                  avatar: p?.avatarUrl,
                                ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          );
        },
      );
    },
  );
  if (action == null) return;
  try {
    await action();
  } catch (e) {
    if (context.mounted) showError(context, e);
  }
}

/// Asks first, then blocks: they go from my call at once and the server keeps
/// us out of each other's rooms. Nobody is put out of the room it happens in.
Future<void> _block(
  BuildContext context,
  WidgetRef ref, {
  required String userId,
  required String name,
  String? avatar,
}) async {
  if (!context.mounted) return;
  final l10n = context.l10n;
  final ok = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(l10n.blockConfirmTitle(name)),
      content: Text(l10n.blockConfirmBody),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(l10n.cancel)),
        TextButton(onPressed: () => Navigator.pop(ctx, true), child: Text(l10n.block)),
      ],
    ),
  );
  if (ok != true) return;
  await ref
      .read(blockedUsersProvider.notifier)
      .block(Friend(id: userId, name: name, avatarUrl: avatar));
  if (context.mounted) showToast(context, l10n.blockedToast(name));
}
