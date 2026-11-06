import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../../../core/providers/core_providers.dart';
import '../../discover/data/discover_repository.dart';
import '../../quiz/domain/quiz_card.dart';

part 'mystery_card_controller.g.dart';

/// The quiz behind Home's lucky card: nothing until drawn, then whatever the server picked.
/// Home stays mounted in the tab shell, so a draw survives a trip to the quiz and back.
@riverpod
class MysteryCardController extends _$MysteryCardController {
  @override
  AsyncValue<QuizCard?> build() => const AsyncData(null);

  Future<void> draw() async {
    if (state.isLoading) return;
    state = const AsyncLoading();
    final lang = ref.read(localeControllerProvider).wire;
    state = await AsyncValue.guard(() => ref.read(discoverRepositoryProvider).random(lang: lang));
  }

  void reset() => state = const AsyncData(null);
}
