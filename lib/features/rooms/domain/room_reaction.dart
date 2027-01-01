/// What a player can throw in a room.
enum ReactionKind {
  tomato('🍅'),
  heart('❤️'),
  laugh('😂'),
  zaghrouta('🎉');

  const ReactionKind(this.emoji);

  final String emoji;

  static ReactionKind? tryParse(Object? wire) {
    for (final k in values) {
      if (k.name == wire) return k;
    }
    return null;
  }
}

/// One thing thrown, by [userId] at [toUserId], or at the whole room. Two of the same are
/// two throws, so it is compared by identity.
class RoomReaction {
  RoomReaction({required this.userId, required this.kind, this.toUserId, DateTime? at})
    : at = at ?? DateTime.now();

  final String userId;
  final ReactionKind kind;
  final String? toUserId;

  /// When it reached this phone.
  final DateTime at;

  /// Null for a kind this build does not know.
  static RoomReaction? tryParse(Map<String, dynamic> data) {
    final kind = ReactionKind.tryParse(data['kind']);
    final from = data['userId'];
    if (kind == null || from is! String) return null;
    return RoomReaction(userId: from, kind: kind, toUserId: data['toUserId'] as String?);
  }
}
