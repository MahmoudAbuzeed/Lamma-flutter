import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../../../core/flags/feature_flags.dart';
import '../../../core/providers/core_providers.dart';
import 'nearby_radio.dart';

part 'nearby_access.g.dart';

/// Whether this phone can do [use] now. Read again when Bluetooth is switched on or off and when
/// the player comes back, maybe from the phone's settings. Asks for nothing until [request].
@Riverpod(keepAlive: true)
class NearbyPermission extends _$NearbyPermission {
  @override
  Future<NearbyAccess> build(NearbyUse use) async {
    final on = ref.watch(
      featureFlagsControllerProvider.select(
        (flags) => flags.isOn(FlagKeys.rooms) && flags.isOn(FlagKeys.nearbyRooms),
      ),
    );
    if (!on) return NearbyAccess.unsupported;
    final radio = ref.watch(nearbyRadioProvider);
    final access = await radio.access(use);
    if (access == NearbyAccess.unsupported || !ref.mounted) return access;
    final changes = radio.changes.listen((_) => unawaited(refresh()), onError: (_) {});
    final life = AppLifecycleListener(onResume: () => unawaited(refresh()));
    ref
      ..onDispose(changes.cancel)
      ..onDispose(life.dispose);
    return access;
  }

  Future<void> refresh() async {
    final access = await ref.read(nearbyRadioProvider).access(use);
    if (ref.mounted && state.value != access) state = AsyncData(access);
  }

  Future<NearbyAccess> request() async {
    final access = await ref.read(nearbyRadioProvider).request(use);
    if (!ref.mounted) return access;
    state = AsyncData(access);
    // An iPhone has one answer for both uses, and so has Android from 12 on.
    final other = nearbyPermissionProvider(
      use == NearbyUse.share ? NearbyUse.find : NearbyUse.share,
    );
    if (ref.exists(other)) unawaited(ref.read(other.notifier).refresh());
    return access;
  }
}

/// The player's own switch for [use], kept on this phone. On until they turn it off: nothing
/// happens before the system's permission anyway, and that is asked only from a button.
@Riverpod(keepAlive: true)
class NearbyWanted extends _$NearbyWanted {
  @override
  bool build(NearbyUse use) => ref.watch(prefsProvider).nearbyWanted(use.name);

  Future<void> set({required bool on}) async {
    state = on;
    await ref.read(prefsProvider).setNearbyWanted(use.name, on: on);
  }
}

/// Whether looking for rooms is something this phone could do, whatever stands in the way now.
@riverpod
bool nearbyRoomsAvailable(Ref ref) {
  final access = ref.watch(nearbyPermissionProvider(NearbyUse.find)).value;
  return access != null && access != NearbyAccess.unsupported;
}
