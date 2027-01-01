import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../../../core/network/api_exception.dart';
import '../../../core/providers/core_providers.dart';
import '../../rooms/data/rooms_repository.dart';
import '../domain/nearby_room.dart';
import 'nearby_access.dart';
import 'nearby_memory.dart';
import 'nearby_radio.dart';

part 'nearby_rooms.g.dart';

class _Heard {
  /// Ticks since the code was last heard.
  int quiet = 0;

  /// Ticks until the server is asked about it again.
  int wait = 0;
  NearbyRoom? room;
}

/// The rooms around this phone that have a place for this player.
///
/// What comes over Bluetooth is only a code, and anyone can send one: a room is here because the
/// server said it is open, a moment ago, and is asked again while it stays. The phone listens only
/// while a screen shows the result ([NearbyRooms] is watched) and Lamma is in front.
@Riverpod(keepAlive: true)
class NearbyRooms extends _$NearbyRooms {
  static const tick = Duration(seconds: 5);

  /// How long a room stays after its phone goes quiet.
  static const _quietTicks = 5;
  static const _openTicks = 6;
  static const _closedTicks = 12;
  static const _failedTicks = 3;

  /// Codes followed at once. More than a gathering has; a phone making codes up gets no further.
  static const mostCodes = 12;

  /// The scan outlives the last screen by this much, so going in and out of pages does not
  /// restart it: Android stops answering an app that starts five scans in half a minute.
  static const linger = Duration(seconds: 10);
  static const _retryAfter = Duration(seconds: 30);

  final _heard = <String, _Heard>{};

  /// Held since the last build: `ref` cannot be read where Riverpod says a screen is back.
  late NearbyRadio _radio;
  StreamSubscription<String>? _scan;
  Timer? _ticker;
  Timer? _lingering;
  Timer? _retry;
  bool _asking = false;
  bool _watched = true;
  bool _inFront = true;

  @override
  List<NearbyRoom> build() {
    _radio = ref.watch(nearbyRadioProvider);
    // Somebody else signing in changes whose rooms are left out.
    ref.watch(authControllerProvider.select((s) => s.user?.id));
    final ready =
        ref.watch(nearbyPermissionProvider(NearbyUse.find)).value == NearbyAccess.ready &&
        ref.watch(nearbyWantedProvider(NearbyUse.find));
    if (!ready) return const [];
    final life = AppLifecycleListener(
      onHide: () {
        _inFront = false;
        _stop();
      },
      onShow: () {
        _inFront = true;
        _start();
      },
    );
    ref
      ..onCancel(() {
        _watched = false;
        _lingering?.cancel();
        _lingering = Timer(linger, _stop);
      })
      ..onResume(() {
        _watched = true;
        _lingering?.cancel();
        _start();
      })
      ..onDispose(() {
        life.dispose();
        _silence();
      });
    _watched = true;
    _start();
    return const [];
  }

  void _start() {
    if (_scan != null || !_watched || !_inFront) return;
    _retry?.cancel();
    _scan = _radio.codes.listen(_hear, onError: (_) => _failed());
    _ticker = Timer.periodic(tick, (_) => _tick());
  }

  /// Nothing heard before a pause is shown after it: a room may have closed meanwhile.
  void _stop() {
    _silence();
    _publish();
  }

  void _silence() {
    unawaited(_scan?.cancel());
    _scan = null;
    _ticker?.cancel();
    _lingering?.cancel();
    _retry?.cancel();
    _heard.clear();
  }

  void _failed() {
    _stop();
    _retry = Timer(_retryAfter, _start);
  }

  void _hear(String code) {
    final heard = _heard[code];
    if (heard != null) {
      heard.quiet = 0;
    } else if (_heard.length < mostCodes) {
      _heard[code] = _Heard();
    } else {
      return;
    }
    unawaited(_ask());
  }

  void _tick() {
    for (final heard in _heard.values) {
      heard
        ..quiet += 1
        ..wait -= 1;
    }
    _heard.removeWhere((_, heard) => heard.quiet >= _quietTicks);
    _publish();
    unawaited(_ask());
  }

  /// Asks the server about the codes that are due, one at a time.
  Future<void> _ask() async {
    if (_asking) return;
    _asking = true;
    try {
      while (ref.mounted) {
        final due = _heard.entries.where((e) => e.value.wait <= 0).firstOrNull;
        if (due == null) return;
        await _read(due.key, due.value);
      }
    } finally {
      _asking = false;
    }
  }

  Future<void> _read(String code, _Heard heard) async {
    try {
      final room = await ref.read(roomsRepositoryProvider).byCode(code);
      if (!ref.mounted) return;
      heard
        ..room = NearbyRoom.offer(
          room,
          code: code,
          userId: ref.read(authControllerProvider).user?.id,
        )
        ..wait = _openTicks;
    } on ApiHttpError catch (e) {
      final gone = e.statusCode == 404;
      if (gone) heard.room = null;
      heard.wait = gone ? _closedTicks : _failedTicks;
    } on ApiException {
      // No connection: what the server said last stands until it can be asked.
      heard.wait = _failedTicks;
    }
    if (ref.mounted && identical(_heard[code], heard)) _publish();
  }

  void _publish() {
    if (!ref.mounted) return;
    final rooms = [for (final heard in _heard.values) ?heard.room];
    final same = rooms.length == state.length && rooms.indexed.every((r) => r.$2 == state[r.$1]);
    if (!same) state = rooms;
  }
}

/// The nearby rooms to bring up by themselves: not those the player closed or has been in.
@riverpod
List<NearbyRoom> nearbyOffers(Ref ref) {
  final settled = ref.watch(settledRoomsProvider);
  return [
    for (final room in ref.watch(nearbyRoomsProvider))
      if (!settled.contains(room.id)) room,
  ];
}
