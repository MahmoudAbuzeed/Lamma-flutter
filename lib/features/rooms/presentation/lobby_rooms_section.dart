import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

import '../../../core/errors/error_presenter.dart';
import '../../../core/l10n/l10n.dart';
import '../../../core/router/routes.dart';
import '../../../core/theme/theme.dart';
import '../../../shared/widgets/widgets.dart';
import '../../community/data/community_repository.dart';
import '../../community/presentation/community_widgets.dart';
import '../data/rooms_repository.dart';
import '../domain/room_models.dart';

/// A room on Home's list (flag `room_lobby`): a public room opens, a private one is asked
/// for, and the host's answer shows on the row.
class LobbyRoomTile extends ConsumerStatefulWidget {
  const LobbyRoomTile({required this.room, super.key});

  final LobbyRoom room;

  @override
  ConsumerState<LobbyRoomTile> createState() => _LobbyRoomTileState();
}

class _LobbyRoomTileState extends ConsumerState<LobbyRoomTile> {
  bool _busy = false;

  Future<void> _act() async {
    final room = widget.room;
    if (room.access.canEnter) {
      await context.push(Routes.room(room.id));
      return;
    }
    if (room.access == LobbyAccess.rejected) return;
    final repo = ref.read(roomsRepositoryProvider);
    final l10n = context.l10n;
    if (room.access == LobbyAccess.request && !await ensureGuestName(context, ref)) return;
    if (!mounted) return;
    setState(() => _busy = true);
    try {
      if (room.access == LobbyAccess.pending) {
        await repo.cancelJoinRequest(room.id);
      } else {
        await repo.requestJoin(room.id);
        if (mounted) showToast(context, l10n.joinRequestSent);
      }
      ref.invalidate(lobbyRoomsProvider);
    } catch (e) {
      if (mounted) showError(context, e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final c = context.colors;
    final room = widget.room;
    final live = room.inMatch;
    final tone = live ? c.coral : c.correct;
    final meta = LammaType.statSm.copyWith(color: c.textSecondary);
    final seats = room.settings.maxPlayers;
    final label = switch (room.access) {
      LobbyAccess.open || LobbyAccess.approved => l10n.lobbyJoin,
      LobbyAccess.member => l10n.lobbyOpen,
      LobbyAccess.request => l10n.lobbyAsk,
      LobbyAccess.pending => l10n.lobbyCancel,
      LobbyAccess.rejected => l10n.lobbyDeclined,
    };
    return Padding(
      padding: const EdgeInsets.only(bottom: LammaSpace.sm),
      child: GlowCard(
        padding: const EdgeInsets.all(LammaSpace.md),
        onTap: room.access.canEnter ? _act : null,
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
                room.isPublic ? (live ? LammaIcons.live : LammaIcons.users) : LammaIcons.lock,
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
                    (room.title?.trim().isNotEmpty ?? false)
                        ? room.title!.trim()
                        : l10n.lobbyRoomOf(room.host?.name ?? ''),
                    style: LammaType.titleMd.copyWith(color: c.textPrimary),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  Row(
                    children: [
                      if (room.host != null)
                        Flexible(
                          child: Text(
                            room.host!.name,
                            style: LammaType.labelMd.copyWith(color: c.textSecondary),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      const SizedBox(width: LammaSpace.sm),
                      Icon(LammaIcons.users, size: LammaIconSize.xs, color: c.textMuted),
                      const SizedBox(width: LammaSpace.xs),
                      Flexible(
                        child: Text(
                          seats == null ? '${room.members}' : '${room.members}/$seats',
                          style: meta,
                          textDirection: TextDirection.ltr,
                          maxLines: 1,
                          overflow: TextOverflow.clip,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            if (room.access != LobbyAccess.member)
              IconButton(
                key: ValueKey('lobby-report-${room.id}'),
                tooltip: l10n.reportRoom,
                icon: Icon(LammaIcons.flag, size: LammaIconSize.sm, color: c.textMuted),
                onPressed: () =>
                    showReportSheet(context, target: ReportTarget.room, targetId: room.id),
              ),
            // A long label (Arabic, large text) shortens rather than crowding out the name.
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 136),
              child: LammaButton(
                key: ValueKey('lobby-${room.id}'),
                label: label,
                size: LammaButtonSize.md,
                expand: false,
                kind: switch (room.access) {
                  LobbyAccess.open ||
                  LobbyAccess.approved ||
                  LobbyAccess.member => LammaButtonKind.primary,
                  LobbyAccess.request => LammaButtonKind.secondary,
                  LobbyAccess.pending || LobbyAccess.rejected => LammaButtonKind.ghost,
                },
                loading: _busy,
                onPressed: room.access == LobbyAccess.rejected || _busy ? null : _act,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
