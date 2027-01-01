import 'dart:async';

import 'package:flutter/material.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

import '../../core/l10n/l10n.dart';
import '../../core/providers/core_providers.dart';
import '../../core/router/app_router.dart';
import '../../core/router/routes.dart';
import '../../core/socket/game_event.dart';
import '../../core/theme/theme.dart';
import '../../shared/audio/haptics_service.dart';
import '../../shared/audio/sfx_service.dart';
import '../../shared/motion/motion.dart';
import '../../shared/widgets/widgets.dart';
import '../rooms/data/rooms_repository.dart';
import '../studio/data/studio_repository.dart';

/// Where a `notify` event (or a push with the same `data`) leads, or null
/// when it only informs.
String? notifyPath(String kind, Map<String, dynamic> data) {
  final roomCode = data['roomCode'] as String?;
  final inviteCode = data['inviteCode'] as String?;
  final packId = data['packId'] as String?;
  final roomId = data['roomId'] as String?;
  final userId = data['userId'] as String?;
  final code = data['code'] as String?;
  return switch (kind) {
    'invite' ||
    'room_opened_by_friend' ||
    'room_call' ||
    'match_starting' when roomCode != null => Routes.roomByCode(roomCode, invite: inviteCode),
    'friend_request' || 'friend_accepted' || 'friend_joined_app' => Routes.friends,
    'pack_ready' || 'pack_failed' when packId != null => Routes.pack(packId),
    'quiz_approved' || 'quiz_declined' => Routes.myPacks,
    'dare_beaten' || 'dare_kept' || 'dare_tied' when code != null => Routes.dare(code),
    'join_request' || 'join_request_approved' when roomId != null => Routes.room(roomId),
    'head_to_head_reset_request' ||
    'head_to_head_reset_done' when userId != null => Routes.headToHeadWith(userId),
    _ => null,
  };
}

String _emojiFor(String kind) => switch (kind) {
  'invite' || 'room_opened_by_friend' => '🎉',
  'match_starting' => '⏱️',
  'friend_request' || 'friend_accepted' || 'friend_joined_app' => '🤝',
  'pack_ready' => '🎁',
  'pack_failed' => '😕',
  'quiz_approved' => '🎉',
  'quiz_declined' => '📝',
  'join_request' || 'room_call' => '🔔',
  'join_request_approved' => '🎉',
  'head_to_head_reset_request' => '🔔',
  'head_to_head_reset_done' => '🤝',
  'dare_beaten' => '🏁',
  'dare_kept' => '🏆',
  'dare_tied' => '🤝',
  _ => '🏮',
};

/// Shows `notify` socket events as a banner over every screen. While the
/// socket is connected the server sends these instead of a push.
class NotifyBannerHost extends ConsumerStatefulWidget {
  const NotifyBannerHost({super.key});

  @override
  ConsumerState<NotifyBannerHost> createState() => _NotifyBannerHostState();
}

class _NotifyBannerHostState extends ConsumerState<NotifyBannerHost> {
  static const _visibleFor = Duration(seconds: 5);

  final _queue = <NotifyEvent>[];
  NotifyEvent? _current;
  bool _shown = false;
  StreamSubscription<GameEvent>? _sub;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    ref.listenManual(gameSocketProvider, (_, socket) {
      unawaited(_sub?.cancel());
      _sub = socket?.events.listen((e) {
        switch (e) {
          case NotifyEvent():
            // The admins decided on one of my packs: its status changed.
            if (e.kind == 'quiz_approved' || e.kind == 'quiz_declined') {
              ref.invalidate(myDraftsProvider);
            }
            _enqueue(e);
          case SocialInviteEvent():
            _enqueue(_fromInvite(e));
          case RoomEvent(name: 'room:join_request_decided'):
            ref.invalidate(lobbyRoomsProvider);
            if (e.data['status'] == 'APPROVED') _enqueue(_approved(e));
          case RoomEvent(name: 'room:join_request'):
            final asking = _asking(e);
            if (asking != null) _enqueue(asking);
          default:
        }
      });
    }, fireImmediately: true);
  }

  @override
  void dispose() {
    _timer?.cancel();
    unawaited(_sub?.cancel());
    super.dispose();
  }

  /// A direct invite to an online friend arrives as `social:invite`, not
  /// `notify`; show it the same way.
  NotifyEvent _fromInvite(SocialInviteEvent e) {
    final l10n = context.l10n;
    final invite = (e.data['invite'] as Map<String, dynamic>?) ?? const {};
    final from = invite['fromUser'] as Map<String, dynamic>?;
    final name = (from?['name'] as String?)?.trim();
    return NotifyEvent('notify', {
      'kind': 'invite',
      'title': l10n.invitedBy(name == null || name.isEmpty ? l10n.invitedSomeone : name),
      'body': invite['title'] as String? ?? '',
      'data': {
        'roomId': invite['roomId'],
        'roomCode': invite['roomCode'],
        'inviteCode': invite['code'],
      },
    });
  }

  /// The host let me in: the banner opens the room.
  NotifyEvent _approved(RoomEvent e) {
    final l10n = context.l10n;
    return NotifyEvent('notify', {
      'kind': 'join_request_approved',
      'title': l10n.joinRequestApprovedTitle,
      'body': l10n.joinRequestApprovedBody,
      'data': {'roomId': e.roomId},
    });
  }

  /// Someone asks to come into my room. In that room's lobby the requests button counts
  /// them already, so only a host somewhere else hears it here.
  NotifyEvent? _asking(RoomEvent e) {
    final roomId = e.roomId;
    if (roomId == null) return null;
    final here = ref.read(routerProvider).routerDelegate.currentConfiguration.uri.path;
    if (here == Routes.room(roomId)) return null;
    // A host in that room's game reaches the list from its lobby; a tap must not stack a second one.
    final inRoom = ref.read(gameSocketProvider)?.currentRoomId == roomId;
    final user = (e.data['request'] as Map<String, dynamic>?)?['user'] as Map<String, dynamic>?;
    final name = (user?['name'] as String?)?.trim() ?? '';
    final l10n = context.l10n;
    return NotifyEvent('notify', {
      'kind': 'join_request',
      'title': l10n.joinRequestBannerTitle(name.isEmpty ? l10n.invitedSomeone : name),
      'body': inRoom ? l10n.joinRequestBannerInRoom : l10n.joinRequestBannerBody,
      'data': {if (!inRoom) 'roomId': roomId},
    });
  }

  void _enqueue(NotifyEvent e) {
    _queue.add(e);
    if (_current == null) _next();
  }

  void _next() {
    _timer?.cancel();
    if (_queue.isEmpty) {
      setState(() {
        _current = null;
        _shown = false;
      });
      return;
    }
    final e = _queue.removeAt(0);
    unawaited(ref.read(sfxServiceProvider).play(Sfx.notify, volume: 0.6));
    ref.read(hapticsProvider).light();
    setState(() {
      _current = e;
      _shown = true;
    });
    _timer = Timer(_visibleFor, _hide);
  }

  void _hide() {
    _timer?.cancel();
    if (!mounted) return;
    setState(() => _shown = false);
    _timer = Timer(Motion.base, () {
      if (mounted) _next();
    });
  }

  void _open(NotifyEvent e) {
    final path = notifyPath(e.kind, e.payload);
    _hide();
    if (path == null) return;
    final router = ref.read(routerProvider);
    // Already there (a record open when its reset is answered): nothing to stack.
    if (router.routerDelegate.currentConfiguration.uri.path == path) return;
    unawaited(router.push(path));
  }

  @override
  Widget build(BuildContext context) {
    final e = _current;
    if (e == null) return const SizedBox.shrink();
    final c = context.colors;
    final motion = context.motion;
    final leadsSomewhere = notifyPath(e.kind, e.payload) != null;
    return Positioned(
      top: 0,
      left: 0,
      right: 0,
      child: SafeArea(
        bottom: false,
        child: AnimatedSlide(
          offset: _shown ? Offset.zero : const Offset(0, -1.4),
          duration: motion.structure ? Motion.enter : Duration.zero,
          curve: _shown ? Motion.back : Motion.exit,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(LammaSpace.md, LammaSpace.sm, LammaSpace.md, 0),
            child: Dismissible(
              key: ValueKey(e),
              direction: DismissDirection.up,
              onDismissed: (_) => _hide(),
              child: Material(
                type: MaterialType.transparency,
                child: GlowCard(
                  glow: GlowLevel.card,
                  color: c.surfaceRaised,
                  onTap: () => _open(e),
                  padding: const EdgeInsets.all(LammaSpace.md),
                  child: Row(
                    children: [
                      Container(
                        width: 44,
                        height: 44,
                        alignment: Alignment.center,
                        decoration: ShapeDecoration(
                          color: c.surface,
                          shape: LammaShape.squircle(
                            LammaRadius.inner(LammaRadius.lg, LammaSpace.md),
                          ),
                        ),
                        child: LammaEmoji(_emojiFor(e.kind), size: 28),
                      ),
                      const SizedBox(width: LammaSpace.md),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            if (e.title.isNotEmpty)
                              EmojiText(
                                e.title,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: LammaType.titleMd.copyWith(color: c.textPrimary),
                              ),
                            if (e.body.isNotEmpty)
                              EmojiText(
                                e.body,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: LammaType.bodySm.copyWith(color: c.textSecondary),
                              ),
                          ],
                        ),
                      ),
                      if (leadsSomewhere) ...[
                        const SizedBox(width: LammaSpace.sm),
                        Icon(LammaIcons.chevronEnd, size: LammaIconSize.sm, color: c.textMuted),
                      ],
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
