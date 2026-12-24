import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/errors/error_presenter.dart';
import '../../../core/l10n/l10n.dart';
import '../../../core/providers/core_providers.dart';
import '../../../core/theme/theme.dart';
import '../../../shared/widgets/widgets.dart';
import '../../social/data/social_repository.dart';
import '../../social/domain/social_models.dart';
import '../../social/presentation/friend_widgets.dart';
import '../../stickers/presentation/sticker_invite_sheet.dart';
import '../data/room_controller.dart';
import '../domain/room_models.dart';

/// Shares the room's invite link, by WhatsApp when asked. The invite is
/// created once per lobby visit and again after it expires. [codeLine] goes under the link:
/// the room's code in words, for an invite that goes with a sticker.
Future<void> shareRoomInvite(
  WidgetRef ref,
  String roomId, {
  bool whatsapp = false,
  String? codeLine,
}) async {
  final cached = ref.read(roomControllerProvider(roomId)).invite;
  final fresh = cached?.expiresAt == null || cached!.expiresAt!.isAfter(DateTime.now());
  final invite = cached != null && fresh
      ? cached
      : await ref.read(roomControllerProvider(roomId).notifier).createInvite();
  if (invite == null) return;
  ref
      .read(analyticsProvider)
      .track(
        'invite_share',
        props: {
          'roomId': roomId,
          'channel': whatsapp ? 'whatsapp' : 'share',
          if (codeLine != null) 'sticker': true,
        },
      );
  final text = codeLine == null ? invite.link : '${invite.message}\n$codeLine';
  if (whatsapp && invite.whatsapp != null) {
    final uri = codeLine == null
        ? Uri.parse(invite.whatsapp!)
        // Encoded by hand: a query built by Uri writes a space as "+", which WhatsApp shows.
        : Uri.parse('https://wa.me/?text=${Uri.encodeComponent(text)}');
    if (await canLaunchUrl(uri)) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
      return;
    }
  }
  await SharePlus.instance.share(ShareParams(text: text));
}

Future<void> showInviteFriendsSheet(BuildContext context, {required String roomId}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    builder: (ctx) => DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.75,
      maxChildSize: 0.95,
      builder: (ctx, controller) => Consumer(
        builder: (ctx, ref, _) => InviteFriendsBody(
          roomId: roomId,
          controller: controller,
          onInvite: (userId) =>
              ref.read(roomControllerProvider(roomId).notifier).createInvite(toUserId: userId),
        ),
      ),
    ),
  );
}

enum _SendState { sending, sent, failed }

/// Copy / WhatsApp / share rows, then the friend list with an Invite button
/// per friend that reports how the invitation was delivered.
class InviteFriendsBody extends ConsumerStatefulWidget {
  const InviteFriendsBody({
    required this.roomId,
    required this.onInvite,
    super.key,
    this.controller,
  });

  final String roomId;
  final Future<RoomInvite?> Function(String userId) onInvite;
  final ScrollController? controller;

  @override
  ConsumerState<InviteFriendsBody> createState() => _InviteFriendsBodyState();
}

class _InviteFriendsBodyState extends ConsumerState<InviteFriendsBody> {
  final _state = <String, _SendState>{};
  final _delivery = <String, String?>{};

  Future<void> _invite(Friend f) async {
    setState(() => _state[f.id] = _SendState.sending);
    RoomInvite? invite;
    try {
      invite = await widget.onInvite(f.id);
    } catch (_) {
      invite = null;
    }
    if (!mounted) return;
    setState(() {
      _state[f.id] = invite == null ? _SendState.failed : _SendState.sent;
      _delivery[f.id] = invite?.delivery;
    });
    if (invite != null) {
      ref
          .read(analyticsProvider)
          .track('invite_share', props: {'roomId': widget.roomId, 'channel': 'friend'});
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final c = context.colors;
    final guest = ref.watch(authControllerProvider.select((s) => s.isGuest));
    final code = ref.watch(roomControllerProvider(widget.roomId).select((s) => s.state?.room.code));
    final friends = guest ? null : ref.watch(friendsProvider);
    final list = [...?friends?.value]..sort((a, b) => a.presenceRank.compareTo(b.presenceRank));
    return ListView(
      controller: widget.controller,
      padding: const EdgeInsets.fromLTRB(
        LammaSpace.gutter,
        LammaSpace.sm,
        LammaSpace.gutter,
        LammaSpace.xl,
      ),
      children: [
        Text(l10n.inviteFriends, style: LammaType.displaySm.copyWith(color: c.textPrimary)),
        const SizedBox(height: LammaSpace.md),
        RowGroup(
          children: [
            if (code != null)
              LammaListRow(
                icon: LammaIcons.copy,
                title: l10n.copyCode,
                trailing: Text(
                  code,
                  style: LammaType.statMd.copyWith(color: c.textSecondary, letterSpacing: 2),
                  textDirection: TextDirection.ltr,
                ),
                onTap: () {
                  Clipboard.setData(ClipboardData(text: code));
                  showToast(context, l10n.codeCopied);
                },
              ),
            LammaListRow(
              icon: LammaIcons.chat,
              title: l10n.whatsapp,
              onTap: () => shareRoomInvite(ref, widget.roomId, whatsapp: true),
            ),
            LammaListRow(
              icon: LammaIcons.sticker,
              title: l10n.whatsappSticker,
              onTap: () => showStickerInviteSheet(context, roomId: widget.roomId),
            ),
            LammaListRow(
              icon: LammaIcons.share,
              title: l10n.shareLink,
              onTap: () => shareRoomInvite(ref, widget.roomId),
            ),
          ],
        ),
        const SizedBox(height: LammaSpace.lg),
        if (guest)
          const SignInBanner()
        else ...[
          SectionHeader(title: l10n.friends, padding: EdgeInsets.zero),
          const SizedBox(height: LammaSpace.sm),
          if (friends?.isLoading == true && list.isEmpty)
            const Padding(
              padding: EdgeInsets.all(LammaSpace.lg),
              child: Center(child: CircularProgressIndicator()),
            )
          else if (list.isEmpty)
            EmptyState(
              mascotSize: 72,
              title: l10n.noFriendsYet,
              actionLabel: l10n.addFriend,
              actionIcon: LammaIcons.userAdd,
              onAction: () => shareFriendInvite(context, ref),
            )
          else
            for (final f in list)
              FriendRow(
                friend: f,
                trailing: _InviteButton(
                  state: _state[f.id],
                  delivery: _delivery[f.id],
                  onTap: () => _invite(f),
                ),
              ),
        ],
      ],
    );
  }
}

class _InviteButton extends StatelessWidget {
  const _InviteButton({required this.state, required this.delivery, required this.onTap});

  final _SendState? state;
  final String? delivery;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final l10n = context.l10n;
    switch (state) {
      case _SendState.sending:
        return const SizedBox(
          width: 22,
          height: 22,
          child: CircularProgressIndicator(strokeWidth: 2),
        );
      case _SendState.sent:
        final label = switch (delivery) {
          'socket' => l10n.inviteDelivered,
          'push' => l10n.inviteSentPush,
          _ => l10n.inviteSent,
        };
        return Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(LammaIcons.checkCircle, color: c.correct, size: LammaIconSize.md),
            const SizedBox(width: LammaSpace.xs),
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 110),
              child: Text(
                label,
                style: LammaType.labelMd.copyWith(color: c.textSecondary),
                maxLines: 2,
              ),
            ),
          ],
        );
      case _SendState.failed:
        return LammaButton(
          label: l10n.retry,
          kind: LammaButtonKind.ghost,
          size: LammaButtonSize.md,
          expand: false,
          onPressed: onTap,
        );
      case null:
        return LammaButton(
          label: l10n.invite,
          icon: const Icon(LammaIcons.send, size: LammaIconSize.md),
          kind: LammaButtonKind.secondary,
          size: LammaButtonSize.md,
          expand: false,
          onPressed: onTap,
        );
    }
  }
}
