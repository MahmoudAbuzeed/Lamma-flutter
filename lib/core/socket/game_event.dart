/// Every server → client event, parsed from its name. Payloads stay as maps
/// at this layer; feature code maps the ones it needs into models.
sealed class GameEvent {
  const GameEvent(this.name, this.data);

  final String name;
  final Map<String, dynamic> data;

  int? get serverNow => (data['serverNow'] as num?)?.toInt();
}

class HelloEvent extends GameEvent {
  const HelloEvent(super.name, super.data);
}

/// `room:*` events (player joined/left, presence, host changed, settings,
/// role changed, kicked, closed, rematch scheduled/cancelled).
class RoomEvent extends GameEvent {
  const RoomEvent(super.name, super.data);

  String? get roomId => data['roomId'] as String?;
}

/// `match:*` events; carry `matchId` and a monotonic `seq`.
class MatchEvent extends GameEvent {
  const MatchEvent(super.name, super.data);

  String? get matchId => data['matchId'] as String?;
  String? get roomId => data['roomId'] as String?;
  int? get seq => (data['seq'] as num?)?.toInt();
}

/// `match:answer_corrected`: the party host flipped a verdict.
class AnswerCorrectedEvent extends MatchEvent {
  const AnswerCorrectedEvent(super.name, super.data);

  int get itemIdx => (data['itemIdx'] as num?)?.toInt() ?? 0;
  String get userId => data['userId'] as String? ?? '';
  bool get isCorrect => data['isCorrect'] == true;
  int get points => (data['points'] as num?)?.toInt() ?? 0;
  int get score => (data['score'] as num?)?.toInt() ?? 0;
  String? get byUserId => data['byUserId'] as String?;
}

/// `match:finale_vote`: the running difficulty tally.
class FinaleVoteEvent extends MatchEvent {
  const FinaleVoteEvent(super.name, super.data);

  Map<String, int> get tally => _tally(data['tally']);
  int get voted => (data['voted'] as num?)?.toInt() ?? 0;
  int get total => (data['total'] as num?)?.toInt() ?? 0;
}

/// `match:finale`: the difficulty the vote settled on.
class FinaleEvent extends MatchEvent {
  const FinaleEvent(super.name, super.data);

  String get difficulty => data['difficulty'] as String? ?? 'MEDIUM';
  Map<String, int> get tally => _tally(data['tally']);
}

Map<String, int> _tally(dynamic raw) => raw is Map
    ? {for (final e in raw.entries) '${e.key}': (e.value as num?)?.toInt() ?? 0}
    : const {};

/// `media:*` events mirrored from LiveKit.
class MediaEvent extends GameEvent {
  const MediaEvent(super.name, super.data);
}

class SocialInviteEvent extends GameEvent {
  const SocialInviteEvent(super.name, super.data);
}

class SocialFriendRequestEvent extends GameEvent {
  const SocialFriendRequestEvent(super.name, super.data);
}

class SocialFriendAcceptedEvent extends GameEvent {
  const SocialFriendAcceptedEvent(super.name, super.data);
}

/// `social:head_to_head_reset`: the other player asked for, agreed to,
/// declined or took back a reset of our record (handoff 12.2).
class HeadToHeadResetEvent extends GameEvent {
  const HeadToHeadResetEvent(super.name, super.data);

  /// `REQUESTED`, `RESET`, `DECLINED` or `WITHDRAWN`.
  String get status => data['status'] as String? ?? '';

  /// The pair as I see it now; its `user` is the player who acted.
  Map<String, dynamic>? get headToHead => data['headToHead'] as Map<String, dynamic>?;
  String? get userId => (headToHead?['user'] as Map<String, dynamic>?)?['id'] as String?;
}

class ShowdownMatchedEvent extends GameEvent {
  const ShowdownMatchedEvent(super.name, super.data);

  String get roomId => data['roomId'] as String;
  String? get code => data['code'] as String?;
  String? get quizId => data['quizId'] as String?;
  bool get isBot => data['isBot'] == true;
  Map<String, dynamic>? get opponent => data['opponent'] as Map<String, dynamic>?;
}

class NotifyEvent extends GameEvent {
  const NotifyEvent(super.name, super.data);

  String get kind => data['kind'] as String? ?? 'generic';
  String get title => data['title'] as String? ?? '';
  String get body => data['body'] as String? ?? '';
  Map<String, dynamic> get payload => (data['data'] as Map<String, dynamic>?) ?? const {};
}

class BadgeUnlockedEvent extends GameEvent {
  const BadgeUnlockedEvent(super.name, super.data);

  List<Map<String, dynamic>> get badges =>
      (data['badges'] as List<dynamic>? ?? const []).cast<Map<String, dynamic>>();
  int get xpGain => (data['xpGain'] as num?)?.toInt() ?? 0;
}

class ProgressEvent extends GameEvent {
  const ProgressEvent(super.name, super.data);
}

/// The player's plan changed on the server (`subscription:changed`): bought,
/// renewed, ended, moved to another account. It says that, not what the
/// player may do now, which is read again from `GET /subscription/me`.
class SubscriptionChangedEvent extends GameEvent {
  const SubscriptionChangedEvent(super.name, super.data);
}

class ServerRestartEvent extends GameEvent {
  const ServerRestartEvent(super.name, super.data);

  int get inSeconds => (data['inSeconds'] as num?)?.toInt() ?? 5;
}

class SocketErrorEvent extends GameEvent {
  const SocketErrorEvent(super.name, super.data);

  String get code => data['code'] as String? ?? 'UNKNOWN';
  String get message => data['message'] as String? ?? '';
  String? get reason => data['reason'] as String?;

  /// With `reason: 'banned'`: the moderator's reason, when they gave one.
  String? get banReason => data['banReason'] as String?;
}

/// `account:suspended { reason }`: the account was banned while connected; the server
/// closes the socket next.
class AccountSuspendedEvent extends GameEvent {
  const AccountSuspendedEvent(super.name, super.data);

  String? get reason => data['reason'] as String?;
}

/// `moderation:warning { warning: { id, reason, createdAt }, warningCount }`.
class ModerationWarningEvent extends GameEvent {
  const ModerationWarningEvent(super.name, super.data);

  Map<String, dynamic> get warning => (data['warning'] as Map<String, dynamic>?) ?? const {};
  int get warningCount => (data['warningCount'] as num?)?.toInt() ?? 0;
}

/// `mod:watch_ended { roomId }`: a room watched unseen is closed to moderators again.
class WatchEndedEvent extends GameEvent {
  const WatchEndedEvent(super.name, super.data);

  String? get roomId => data['roomId'] as String?;
}

class UnknownEvent extends GameEvent {
  const UnknownEvent(super.name, super.data);
}

/// One switch on the event name; unknown names are not errors.
GameEvent parseGameEvent(String name, dynamic raw) {
  final data = raw is Map<String, dynamic>
      ? raw
      : (raw is Map ? Map<String, dynamic>.from(raw) : <String, dynamic>{});
  if (name == 'hello') return HelloEvent(name, data);
  if (name.startsWith('room:')) return RoomEvent(name, data);
  if (name.startsWith('match:')) {
    return switch (name) {
      'match:answer_corrected' => AnswerCorrectedEvent(name, data),
      'match:finale_vote' => FinaleVoteEvent(name, data),
      'match:finale' => FinaleEvent(name, data),
      _ => MatchEvent(name, data),
    };
  }
  if (name.startsWith('media:')) return MediaEvent(name, data);
  return switch (name) {
    'social:invite' => SocialInviteEvent(name, data),
    'social:friend_request' => SocialFriendRequestEvent(name, data),
    'social:friend_accepted' => SocialFriendAcceptedEvent(name, data),
    'social:head_to_head_reset' => HeadToHeadResetEvent(name, data),
    'showdown:matched' => ShowdownMatchedEvent(name, data),
    'notify' => NotifyEvent(name, data),
    'badge:unlocked' => BadgeUnlockedEvent(name, data),
    'progress' => ProgressEvent(name, data),
    'subscription:changed' => SubscriptionChangedEvent(name, data),
    'server:restart' => ServerRestartEvent(name, data),
    'error' => SocketErrorEvent(name, data),
    'account:suspended' => AccountSuspendedEvent(name, data),
    'moderation:warning' => ModerationWarningEvent(name, data),
    'mod:watch_ended' => WatchEndedEvent(name, data),
    _ => UnknownEvent(name, data),
  };
}
