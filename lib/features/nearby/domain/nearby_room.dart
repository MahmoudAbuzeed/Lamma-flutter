import 'package:freezed_annotation/freezed_annotation.dart';

import '../../rooms/domain/room_models.dart';

part 'nearby_room.freezed.dart';

/// A room heard over Bluetooth, as the server described it a moment ago.
@freezed
abstract class NearbyRoom with _$NearbyRoom {
  const factory NearbyRoom({
    required String id,
    required String code,
    String? title,
    String? hostName,
    @Default(0) int players,
  }) = _NearbyRoom;

  /// Null when there is nothing to offer [userId]: they are in the room already, or it has no
  /// place for one more player.
  static NearbyRoom? offer(RoomState state, {required String code, required String? userId}) {
    final room = state.room;
    final mine = userId != null && (room.hostUserId == userId || state.player(userId) != null);
    if (mine || !state.takesPlayers) return null;
    final host = room.hostUserId == null ? null : state.player(room.hostUserId!);
    String? said(String? text) => (text?.trim().isEmpty ?? true) ? null : text!.trim();
    return NearbyRoom(
      id: room.id,
      code: code,
      title: said(room.title),
      hostName: said(host?.name),
      players: state.players.length,
    );
  }
}
