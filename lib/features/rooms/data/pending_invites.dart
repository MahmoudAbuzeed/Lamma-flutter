import 'dart:async';

import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../../../core/providers/core_providers.dart';
import '../../../core/socket/game_event.dart';

part 'pending_invites.g.dart';

/// A room invitation received while the app was open: a direct invite
/// (`social:invite`) or a room notification (`notify` invite,
/// room_opened_by_friend, match_starting, room_call).
class PendingInvite {
  const PendingInvite({
    required this.roomCode,
    required this.kind,
    required this.receivedAt,
    this.roomId,
    this.inviteCode,
    this.fromName,
    this.title,
    this.body,
  });

  final String roomCode;
  final String kind;
  final DateTime receivedAt;
  final String? roomId;
  final String? inviteCode;

  /// Set for direct invites; the tile builds its own localized line from it.
  final String? fromName;

  /// Server-localized text of a `notify`.
  final String? title;
  final String? body;
}

const _roomKinds = {'invite', 'room_opened_by_friend', 'match_starting', 'room_call'};
const _maxInvites = 10;
const _maxAge = Duration(minutes: 30);

/// Invitations kept past their banner, newest first, one per room.
@Riverpod(keepAlive: true)
class PendingInvites extends _$PendingInvites {
  @override
  List<PendingInvite> build() {
    final socket = ref.watch(gameSocketProvider);
    final sub = socket?.events.listen(_onEvent);
    ref.onDispose(() => unawaited(sub?.cancel()));
    return const [];
  }

  void _onEvent(GameEvent e) {
    switch (e) {
      case SocialInviteEvent():
        final invite = (e.data['invite'] as Map<String, dynamic>?) ?? const {};
        final code = invite['roomCode'] as String?;
        if (code == null) return;
        final from = invite['fromUser'] as Map<String, dynamic>?;
        add(
          PendingInvite(
            roomCode: code,
            kind: 'invite',
            receivedAt: DateTime.now(),
            roomId: invite['roomId'] as String?,
            inviteCode: invite['code'] as String?,
            fromName: (from?['name'] as String?)?.trim(),
            body: invite['title'] as String?,
          ),
        );
      case NotifyEvent(:final kind, :final payload) when _roomKinds.contains(kind):
        final code = payload['roomCode'] as String?;
        if (code == null) return;
        add(
          PendingInvite(
            roomCode: code,
            kind: kind,
            receivedAt: DateTime.now(),
            roomId: payload['roomId'] as String?,
            inviteCode: payload['inviteCode'] as String?,
            title: e.title,
            body: e.body,
          ),
        );
      default:
    }
  }

  void add(PendingInvite invite) {
    final fresh = DateTime.now().subtract(_maxAge);
    state = [
      invite,
      for (final i in state)
        if (i.roomCode != invite.roomCode && i.receivedAt.isAfter(fresh)) i,
    ].take(_maxInvites).toList(growable: false);
  }

  void dismiss(String roomCode) {
    if (state.every((i) => i.roomCode != roomCode)) return;
    state = [
      for (final i in state)
        if (i.roomCode != roomCode) i,
    ];
  }

  /// Drops invitations for a room the user just joined (by id or code).
  void joined({String? roomId, String? roomCode}) {
    if (state.every((i) => i.roomId != roomId && i.roomCode != roomCode)) return;
    state = [
      for (final i in state)
        if ((roomId == null || i.roomId != roomId) && (roomCode == null || i.roomCode != roomCode))
          i,
    ];
  }
}

extension FreshInvites on List<PendingInvite> {
  /// The invitations still worth showing now: an old one stays in the list until the next comes.
  List<PendingInvite> get fresh {
    final cutoff = DateTime.now().subtract(_maxAge);
    return [
      for (final i in this)
        if (i.receivedAt.isAfter(cutoff)) i,
    ];
  }
}
