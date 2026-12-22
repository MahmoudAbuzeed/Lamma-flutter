import 'dart:async';

import 'package:freezed_annotation/freezed_annotation.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../../../core/network/api_exception.dart';
import '../../../core/providers/core_providers.dart';
import '../../../core/socket/ack.dart';
import '../../../core/socket/game_event.dart';
import '../../match/domain/match_models.dart';
import '../../rooms/domain/room_models.dart';
import '../domain/moderation_models.dart';
import 'moderation_repository.dart';

part 'watch_room_controller.freezed.dart';
part 'watch_room_controller.g.dart';

/// [WatchStatus.ended]: the window a report gives ran out, or the report was closed.
enum WatchStatus { connecting, watching, closed, ended, failed }

@freezed
abstract class WatchView with _$WatchView {
  const factory WatchView({
    @Default(WatchStatus.connecting) WatchStatus status,
    RoomState? room,
    MatchSnapshot? match,

    /// The hidden call seat; null when calls are off on the server.
    WatchSeat? seat,
    String? errorCode,
  }) = _WatchView;
}

/// Watches one reported room unseen (`mod:watch`): nobody in it is told, the socket only listens, and
/// nothing is ever sent to the room. The view is read again on the room's events and every
/// few seconds, from the moderators' room route.
@riverpod
class WatchRoomController extends _$WatchRoomController {
  StreamSubscription<GameEvent>? _sub;
  Timer? _soon;
  Timer? _poll;

  static const pollEvery = Duration(seconds: 5);
  static const settle = Duration(milliseconds: 400);

  @override
  WatchView build(String roomId) {
    final socket = ref.watch(gameSocketProvider);
    _sub = socket?.events.listen(_onEvent);
    _poll = Timer.periodic(pollEvery, (_) => unawaited(_refresh()));
    ref.onDispose(() {
      unawaited(_sub?.cancel());
      _soon?.cancel();
      _poll?.cancel();
      if (socket != null && socket.watchingRoomId == roomId) {
        socket
          ..watchingRoomId = null
          ..onRewatched = null;
        unawaited(socket.emitAck('mod:unwatch', {'roomId': roomId}));
      }
    });
    Future.microtask(_start);
    return const WatchView();
  }

  Future<void> _start() async {
    final socket = ref.read(gameSocketProvider);
    if (socket == null) {
      state = state.copyWith(status: WatchStatus.failed, errorCode: 'NOT_CONNECTED');
      return;
    }
    final ack = await socket.emitAck('mod:watch', {'roomId': roomId});
    if (!ref.mounted) {
      if (ack is AckOk) unawaited(socket.emitAck('mod:unwatch', {'roomId': roomId}));
      return;
    }
    switch (ack) {
      case AckOk(:final data):
        socket
          ..watchingRoomId = roomId
          ..onRewatched = _apply;
        _apply(data);
      case AckErr(:final code):
        state = state.copyWith(
          status: code == 'ROOM_NOT_FOUND' ? WatchStatus.closed : WatchStatus.failed,
          errorCode: code,
        );
    }
  }

  void _apply(Map<String, dynamic> data) {
    if (!ref.mounted) return;
    final snapshot = data['snapshot'];
    final match = data['match'];
    final seat = data['livekit'];
    state = state.copyWith(
      status: WatchStatus.watching,
      room: snapshot is Map<String, dynamic> ? RoomState.fromJson(snapshot) : state.room,
      match: match is Map<String, dynamic> ? MatchSnapshot.fromWire(match) : null,
      seat: seat is Map<String, dynamic> ? WatchSeat.fromJson(seat) : state.seat,
    );
  }

  /// The call seat is gone on the server too: nothing is watched again on reconnect.
  void _end() {
    final socket = ref.read(gameSocketProvider);
    if (socket != null && socket.watchingRoomId == roomId) {
      socket
        ..watchingRoomId = null
        ..onRewatched = null;
    }
    state = state.copyWith(status: WatchStatus.ended, seat: null);
  }

  void _onEvent(GameEvent e) {
    if (state.status != WatchStatus.watching) return;
    if (e is WatchEndedEvent) {
      if (e.roomId == roomId) _end();
      return;
    }
    final String? eventRoom = switch (e) {
      RoomEvent(:final roomId) => roomId,
      MatchEvent(:final roomId) => roomId,
      _ => null,
    };
    final ours =
        eventRoom == roomId ||
        (e is MatchEvent && e.matchId != null && e.matchId == state.match?.matchId);
    if (!ours) return;
    if (e.name == 'room:closed') {
      state = state.copyWith(status: WatchStatus.closed);
      return;
    }
    _soon?.cancel();
    _soon = Timer(settle, () => unawaited(_refresh()));
  }

  /// Reads the room again now (pull to refresh, or after an event).
  Future<void> _refresh() async {
    if (state.status != WatchStatus.watching) return;
    try {
      final view = await ref.read(moderationRepositoryProvider).roomView(roomId);
      if (!ref.mounted || state.status != WatchStatus.watching) return;
      state = state.copyWith(
        status: view.room.room.status == 'CLOSED' ? WatchStatus.closed : WatchStatus.watching,
        room: view.room,
        match: view.match,
      );
    } on ApiHttpError catch (e) {
      if (!ref.mounted) return;
      if (e.code == 'ROOM_NOT_FOUND') state = state.copyWith(status: WatchStatus.closed);
      if (e.code == 'ROOM_NOT_REPORTED') _end();
    } on ApiException {
      // A missed read: the next event or poll tries again.
    }
  }

  Future<void> refresh() => _refresh();
}
