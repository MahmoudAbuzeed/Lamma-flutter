import 'dart:async';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

import '../../../core/errors/error_presenter.dart';
import '../../../core/l10n/l10n.dart';
import '../../../core/providers/core_providers.dart';
import '../../../core/router/routes.dart';
import '../../../core/theme/theme.dart';
import '../../../shared/motion/motion.dart';
import '../../../shared/widgets/widgets.dart';
import '../data/pending_invites.dart';
import '../data/rooms_repository.dart';
import '../domain/room_models.dart';
import 'pinned_rooms.dart';

/// What is waiting for the player right now, above everything else on the party side:
/// invitations that just arrived and rooms of theirs with a game running. Built only while
/// there is one of either.
class WaitingStrip extends StatelessWidget {
  const WaitingStrip({required this.invites, required this.liveRooms, super.key});

  final List<PendingInvite> invites;

  /// The player's rooms that are in a match.
  final List<RoomSummary> liveRooms;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SectionHeader(
          title: context.l10n.waitingForYou,
          leading: const ExcludeSemantics(child: LiveDot()),
          badge: invites.length,
        ),
        const SizedBox(height: LammaSpace.sm),
        for (final invite in invites)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: LammaSpace.gutter),
            child: InviteTile(invite: invite),
          ),
        for (final room in liveRooms)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: LammaSpace.gutter),
            child: RoomTile(room: room),
          ),
      ],
    );
  }
}

/// A dot that breathes: something is happening now. Still with reduced motion.
class LiveDot extends StatefulWidget {
  const LiveDot({super.key, this.size = 10});

  final double size;

  @override
  State<LiveDot> createState() => _LiveDotState();
}

class _LiveDotState extends State<LiveDot> with SingleTickerProviderStateMixin {
  late final AnimationController _breath = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1600),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final live = context.motion.decor;
    if (live && !_breath.isAnimating) {
      _breath.repeat();
    } else if (!live && _breath.isAnimating) {
      _breath
        ..stop()
        ..value = 0;
    }
  }

  @override
  void dispose() {
    _breath.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final color = context.colors.coral;
    final size = widget.size;
    return RepaintBoundary(
      child: SizedBox.square(
        // Room for the ring at its widest.
        dimension: size * 2,
        child: AnimatedBuilder(
          animation: _breath,
          builder: (context, dot) {
            final t = Curves.easeOut.transform(_breath.value);
            return Stack(
              alignment: Alignment.center,
              children: [
                if (_breath.isAnimating)
                  Container(
                    width: size * (1 + t),
                    height: size * (1 + t),
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: color.withValues(alpha: 0.35 * (1 - t)),
                    ),
                  ),
                dot!,
              ],
            );
          },
          child: Container(
            width: size,
            height: size,
            decoration: BoxDecoration(shape: BoxShape.circle, color: color),
          ),
        ),
      ),
    );
  }
}

/// A room of the player's own: its name, code and how many are in it.
class RoomTile extends ConsumerWidget {
  const RoomTile({required this.room, super.key});

  final RoomSummary room;

  /// Off my home without going in: my own is unpinned, someone else's is only forgotten.
  Future<void> _drop(BuildContext context, WidgetRef ref, {required bool mine}) async {
    if (!await confirmDropRoom(context, mine: mine) || !context.mounted) return;
    final rooms = ref.read(roomsRepositoryProvider);
    try {
      await (mine ? rooms.unpin(room.id) : rooms.forget(room.id));
      if (context.mounted) ref.invalidate(myRoomsProvider);
    } catch (e) {
      if (context.mounted) showError(context, e);
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;
    final l10n = context.l10n;
    final live = room.status == 'IN_MATCH';
    final pinned = room.isPinned;
    final empty = pinned && room.connected == 0;
    final mine = pinned
        ? room.ownerUserId == ref.watch(authControllerProvider.select((s) => s.user?.id))
        : room.myRole == 'HOST';
    final tone = live ? c.coral : (empty ? c.saffronText : c.correct);
    final meta = LammaType.statSm.copyWith(color: c.textSecondary);
    return Padding(
      padding: const EdgeInsets.only(bottom: LammaSpace.sm),
      child: GlowCard(
        padding: const EdgeInsets.all(LammaSpace.md),
        onTap: () => context.push(Routes.room(room.id)),
        child: Row(
          children: [
            Container(
              width: 44,
              height: 44,
              alignment: Alignment.center,
              decoration: ShapeDecoration(
                color: tone.withValues(alpha: 0.14),
                shape: LammaShape.squircle(LammaRadius.inner(LammaRadius.lg, LammaSpace.md)),
              ),
              child: Icon(
                live ? LammaIcons.live : (pinned ? LammaIcons.pin : LammaIcons.users),
                size: LammaIconSize.md,
                color: tone,
              ),
            ),
            const SizedBox(width: LammaSpace.md),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    room.title ?? room.code,
                    style: LammaType.titleMd.copyWith(color: c.textPrimary),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  if (pinned)
                    Text(
                      empty ? l10n.roomEmptyNow : l10n.roomPlayersNow(room.connected),
                      style: LammaType.labelMd.copyWith(color: empty ? c.textSecondary : tone),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    )
                  else
                    Row(
                      children: [
                        Text(room.code, style: meta, textDirection: TextDirection.ltr),
                        const SizedBox(width: LammaSpace.md),
                        Icon(LammaIcons.users, size: LammaIconSize.xs, color: c.textMuted),
                        const SizedBox(width: LammaSpace.xs),
                        Text('${room.members}', style: meta, textDirection: TextDirection.ltr),
                      ],
                    ),
                ],
              ),
            ),
            if (mine) ...[
              const SizedBox(width: LammaSpace.sm),
              const LammaEmoji('👑', size: LammaIconSize.md),
            ],
            const SizedBox(width: LammaSpace.sm),
            if (pinned)
              PopupMenuButton<bool>(
                key: ValueKey('pinned-menu-${room.id}'),
                onSelected: (_) => unawaited(_drop(context, ref, mine: mine)),
                itemBuilder: (_) => [
                  PopupMenuItem(
                    value: true,
                    child: ListTile(
                      leading: const Icon(LammaIcons.pinOff),
                      title: Text(mine ? l10n.unpinRoom : l10n.forgetRoom),
                    ),
                  ),
                ],
              )
            else
              Icon(LammaIcons.chevronEnd, size: LammaIconSize.sm, color: c.textMuted),
          ],
        ),
      ),
    );
  }
}

/// An invitation that arrived while the app was open: who sent it, and the way in.
class InviteTile extends ConsumerWidget {
  const InviteTile({required this.invite, super.key});

  final PendingInvite invite;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;
    final l10n = context.l10n;
    final title =
        invite.title ??
        l10n.invitedBy(
          invite.fromName == null || invite.fromName!.isEmpty
              ? l10n.invitedSomeone
              : invite.fromName!,
        );
    return Padding(
      padding: const EdgeInsets.only(bottom: LammaSpace.sm),
      child: GlowCard(
        padding: const EdgeInsetsDirectional.fromSTEB(
          LammaSpace.md,
          LammaSpace.sm,
          LammaSpace.xs,
          LammaSpace.sm,
        ),
        child: Row(
          children: [
            LammaEmoji(invite.kind == 'match_starting' ? '⏱' : '🎉', size: 32),
            const SizedBox(width: LammaSpace.md),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: LammaType.titleMd.copyWith(color: c.textPrimary),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                  if (invite.body != null && invite.body!.isNotEmpty)
                    Text(
                      invite.body!,
                      style: LammaType.labelMd.copyWith(color: c.textSecondary),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                ],
              ),
            ),
            const SizedBox(width: LammaSpace.sm),
            LammaButton(
              label: l10n.join,
              size: LammaButtonSize.md,
              expand: false,
              onPressed: () =>
                  context.push(Routes.roomByCode(invite.roomCode, invite: invite.inviteCode)),
            ),
            IconButton(
              tooltip: l10n.dismiss,
              visualDensity: VisualDensity.compact,
              onPressed: () => ref.read(pendingInvitesProvider.notifier).dismiss(invite.roomCode),
              icon: Icon(LammaIcons.close, size: LammaIconSize.md, color: c.textMuted),
            ),
          ],
        ),
      ),
    );
  }
}
