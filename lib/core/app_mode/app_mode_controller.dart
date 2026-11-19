import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../flags/feature_flags.dart';
import '../providers/core_providers.dart';
import 'app_mode.dart';

export 'app_mode.dart';

part 'app_mode_controller.g.dart';

/// The player's stored choice, per device; null until they pick a door.
@Riverpod(keepAlive: true)
class AppModeController extends _$AppModeController {
  @override
  AppMode? build() => AppMode.tryParse(ref.watch(prefsProvider).appMode);

  Future<void> set(AppMode value) async {
    // The router can ask twice for one navigation.
    if (state == value) return;
    state = value;
    await ref.read(prefsProvider).setAppMode(value.name);
  }

  Future<void> clear() async {
    state = null;
    await ref.read(prefsProvider).setAppMode(null);
  }
}

/// Whether there is a party side at all. Wider than the `party` flag, which only gates the
/// hosted party game: rooms or Showdown alone are enough.
@riverpod
bool partyAvailable(Ref ref) =>
    ref.watch(flagProvider(FlagKeys.rooms)) || ref.watch(flagProvider(FlagKeys.showdown));

/// The mode screens follow: solo until the player chooses, and whenever party is unavailable.
@riverpod
AppMode effectiveAppMode(Ref ref) {
  if (!ref.watch(partyAvailableProvider)) return AppMode.solo;
  return ref.watch(appModeControllerProvider) ?? AppMode.solo;
}

/// Whether the entry still owes the player the two doors.
@riverpod
bool appModeChoiceNeeded(Ref ref) =>
    ref.watch(partyAvailableProvider) && ref.watch(appModeControllerProvider) == null;
