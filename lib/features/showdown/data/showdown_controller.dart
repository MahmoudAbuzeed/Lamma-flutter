import 'dart:async';

import 'package:freezed_annotation/freezed_annotation.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../../../core/providers/core_providers.dart';
import '../../../core/socket/ack.dart';
import '../../../core/socket/game_event.dart';

part 'showdown_controller.freezed.dart';
part 'showdown_controller.g.dart';

enum ShowdownStatus { idle, queued, matched, error }

@freezed
abstract class ShowdownState with _$ShowdownState {
  const factory ShowdownState({
    @Default(ShowdownStatus.idle) ShowdownStatus status,
    String? roomId,
    String? code,
    String? quizId,
    String? matchId,
    Map<String, dynamic>? opponent,
    @Default(false) bool isBot,
    String? errorCode,
    DateTime? queuedAt,
  }) = _ShowdownState;

  const ShowdownState._();

  String get opponentName => opponent?['name'] as String? ?? '';
}

/// `showdown:queue` → `showdown:matched` (a bot steps in after 10 s) → `match:pending`.
///
/// Both events are taken here, by one listener that is there from the start: the second can
/// come right behind the first, before anything on the screen listens to the room.
@Riverpod(keepAlive: true)
class ShowdownController extends _$ShowdownController {
  StreamSubscription<GameEvent>? _sub;

  @override
  ShowdownState build() {
    final socket = ref.watch(gameSocketProvider);
    _sub = socket?.events.listen((e) {
      if (e is ShowdownMatchedEvent) {
        state = state.copyWith(
          status: ShowdownStatus.matched,
          roomId: e.roomId,
          // The queue's own answer may have named the match of this same room already.
          matchId: e.roomId == state.roomId ? state.matchId : null,
          code: e.code,
          quizId: e.quizId,
          opponent: e.opponent,
          isBot: e.isBot,
        );
      } else if (e is MatchEvent &&
          e.name == 'match:pending' &&
          state.roomId != null &&
          e.roomId == state.roomId) {
        state = state.copyWith(matchId: e.matchId);
      }
    });
    ref.onDispose(() => _sub?.cancel());
    return const ShowdownState();
  }

  Future<void> queue({String? lang, String? quizId}) async {
    final socket = ref.read(gameSocketProvider);
    if (socket == null) {
      state = state.copyWith(status: ShowdownStatus.error, errorCode: 'NOT_CONNECTED');
      return;
    }
    state = ShowdownState(status: ShowdownStatus.queued, queuedAt: DateTime.now());
    final ack = await socket.emitAck('showdown:queue', {'lang': ?lang, 'quizId': ?quizId});
    switch (ack) {
      case AckOk(:final data):
        final matched = data['matched'];
        if (matched is Map<String, dynamic>) {
          state = state.copyWith(
            status: ShowdownStatus.matched,
            roomId: matched['roomId'] as String?,
            matchId: matched['matchId'] as String?,
          );
        }
      case AckErr(:final code):
        state = state.copyWith(status: ShowdownStatus.error, errorCode: code);
    }
  }

  Future<void> cancel() async {
    await ref.read(gameSocketProvider)?.emitAck('showdown:cancel', {});
    state = const ShowdownState();
  }

  void reset() => state = const ShowdownState();

  /// The room the server made could not be entered.
  void failed(String? code) =>
      state = state.copyWith(status: ShowdownStatus.error, errorCode: code);
}
