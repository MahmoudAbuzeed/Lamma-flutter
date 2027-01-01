import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../../../core/flags/feature_flags.dart';
import '../../../core/providers/core_providers.dart';
import '../../../core/socket/game_event.dart';
import '../domain/room_reaction.dart';
import 'room_controller.dart';

part 'room_reactions.g.dart';

/// What the players of a room throw at each other, as it arrives: mine come back from the
/// server like everyone else's. Nothing is kept, so a screen that opens later shows none.
@riverpod
Stream<RoomReaction> roomReactions(Ref ref, String roomId) {
  final events = ref.watch(gameSocketProvider)?.events;
  if (events == null) return const Stream.empty();
  return events
      .where((e) => e is RoomEvent && e.name == 'room:reaction' && e.roomId == roomId)
      .map((e) => RoomReaction.tryParse(e.data))
      .where((r) => r != null)
      .cast<RoomReaction>();
}

/// Whether anything can be thrown in this room: the server's switch, and the host's.
@riverpod
bool roomReactionsOn(Ref ref, String roomId) =>
    ref.watch(flagProvider(FlagKeys.reactions)) &&
    ref.watch(
      roomControllerProvider(roomId).select((s) => s.state?.room.settings.reactions ?? false),
    );
