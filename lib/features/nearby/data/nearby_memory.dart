import 'dart:async';

import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../../../core/providers/core_providers.dart';

part 'nearby_memory.g.dart';

/// Rooms made on this phone. The server moves the host's seat when a host leaves and keeps no word
/// of who made the room, and only the phone that made it puts its code on the air.
@Riverpod(keepAlive: true)
class CreatedRooms extends _$CreatedRooms {
  static const _kept = 20;

  @override
  Set<String> build() => ref.watch(prefsProvider).createdRooms.toSet();

  void add(String roomId) {
    final next = [roomId, ...state.where((id) => id != roomId)].take(_kept).toList();
    state = next.toSet();
    unawaited(ref.read(prefsProvider).setCreatedRooms(next));
  }
}

/// Nearby rooms not to bring up again by themselves: the player closed the card, or has been in
/// the room. They stay in the list the player opens. Forgotten after half a day, when a code can
/// be another room's.
@Riverpod(keepAlive: true)
class SettledRooms extends _$SettledRooms {
  static const keptFor = Duration(hours: 12);
  static const _kept = 40;

  final _since = <String, int>{};

  @override
  Set<String> build() {
    final oldest = DateTime.now().subtract(keptFor).millisecondsSinceEpoch;
    _since.clear();
    for (final entry in ref.watch(prefsProvider).settledRooms) {
      final at = entry.lastIndexOf('|');
      final since = at < 0 ? null : int.tryParse(entry.substring(at + 1));
      if (since != null && since > oldest) _since[entry.substring(0, at)] = since;
    }
    return _since.keys.toSet();
  }

  void add(Iterable<String> roomIds) {
    if (roomIds.every(state.contains)) return;
    final now = DateTime.now().millisecondsSinceEpoch;
    for (final id in roomIds) {
      _since
        ..remove(id)
        ..[id] = now;
    }
    while (_since.length > _kept) {
      _since.remove(_since.keys.first);
    }
    state = _since.keys.toSet();
    unawaited(
      ref.read(prefsProvider).setSettledRooms([
        for (final e in _since.entries) '${e.key}|${e.value}',
      ]),
    );
  }
}
