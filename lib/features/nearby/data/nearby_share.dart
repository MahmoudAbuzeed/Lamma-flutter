import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../../../core/providers/core_providers.dart';
import '../../../core/socket/game_event.dart';
import '../../rooms/data/room_controller.dart';
import '../domain/nearby_code.dart';
import 'nearby_access.dart';
import 'nearby_memory.dart';
import 'nearby_radio.dart';

part 'nearby_share.g.dart';

/// What my room's broadcast is doing, for the switch in its lobby.
enum NearbyShareStatus {
  /// Not a room this phone puts on the air, or a phone that cannot.
  hidden,

  /// The system has not asked the player yet.
  ask,

  /// The player said no to the system.
  blocked,

  /// The player switched it off.
  off,

  /// The phone's Bluetooth is off.
  bluetoothOff,

  /// Nobody could come in to play now: the room is full, or its game takes nobody late.
  waiting,

  on,

  /// The phone would not broadcast.
  failed;

  /// How the switch stands: on also while something outside the player's choice holds it back.
  bool get switchedOn => this == bluetoothOff || this == waiting || this == on || this == failed;
}

/// Puts the code of [roomId] on the air while its lobby is mounted (under its match too), on the
/// phone that made the room, for as long as its player hosts it and somebody can still come in.
/// Every way out of that ends the broadcast: the room closing, the player leaving, the switch.
@riverpod
class NearbyShare extends _$NearbyShare {
  /// The last match that ended. The room keeps its id until the next one starts.
  String? _ended;

  @override
  NearbyShareStatus build(String roomId) {
    final made = ref.watch(createdRoomsProvider.select((ids) => ids.contains(roomId)));
    final matches = ref.watch(gameSocketProvider)?.events.listen(_onEvent);
    ref.onDispose(() => unawaited(matches?.cancel()));
    final room = ref.watch(
      roomControllerProvider(roomId).select(
        (s) => (
          hosting: s.status == RoomStatus.joined && s.iAmHost,
          code: s.state?.room.code ?? '',
          open: s.state?.takesPlayersWhile(playing: s.inMatch && s.matchId != _ended) ?? false,
        ),
      ),
    );
    final access = ref.watch(nearbyPermissionProvider(NearbyUse.share)).value;
    final wanted = ref.watch(nearbyWantedProvider(NearbyUse.share));
    if (!made || !room.hosting || NearbyCode.uuidFor(room.code) == null) {
      return NearbyShareStatus.hidden;
    }
    switch (access) {
      case null || NearbyAccess.unsupported:
        return NearbyShareStatus.hidden;
      case NearbyAccess.ask || NearbyAccess.askLocation:
        return NearbyShareStatus.ask;
      case NearbyAccess.blocked:
        return NearbyShareStatus.blocked;
      case _ when !wanted:
        return NearbyShareStatus.off;
      case NearbyAccess.off || NearbyAccess.locationOff:
        return NearbyShareStatus.bluetoothOff;
      case NearbyAccess.ready:
        if (!room.open) return NearbyShareStatus.waiting;
        _broadcast(room.code);
        return NearbyShareStatus.on;
    }
  }

  void _onEvent(GameEvent e) {
    if (e is! MatchEvent || e.name != 'match:phase') return;
    if (e.data['phase'] != 'ENDED' && e.data['phase'] != 'ABORTED') return;
    _ended = e.matchId;
    ref.invalidateSelf();
  }

  void _broadcast(String code) {
    final radio = ref.watch(nearbyRadioProvider);
    var live = true;
    Future<void> send() async {
      final sent = await radio.share(code);
      if (live) state = sent ? NearbyShareStatus.on : NearbyShareStatus.failed;
    }

    unawaited(send());
    // An iPhone goes off the air whenever Lamma is not in front, so it is put back on.
    final life = AppLifecycleListener(onResume: () => unawaited(send()));
    ref.onDispose(() {
      live = false;
      life.dispose();
      unawaited(radio.stopSharing(code));
    });
  }
}
