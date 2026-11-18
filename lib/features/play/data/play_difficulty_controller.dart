import 'package:lamma_contracts/lamma_contracts.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../../../core/providers/core_providers.dart';

part 'play_difficulty_controller.g.dart';

/// The level the player last picked for solo play and new rooms, per device.
@Riverpod(keepAlive: true)
class PlayDifficultyController extends _$PlayDifficultyController {
  @override
  PlayDifficulty build() =>
      PlayDifficulty.tryParse(ref.watch(prefsProvider).playDifficulty) ?? PlayDifficulty.medium;

  Future<void> set(PlayDifficulty value) async {
    state = value;
    await ref.read(prefsProvider).setPlayDifficulty(value.wire);
  }
}
