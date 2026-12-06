import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../../../core/providers/core_providers.dart';

part 'choice_typing_controller.g.dart';

/// Whether the player answers choice questions by typing, per device: the way they last
/// picked stays for the next question and the next play.
@Riverpod(keepAlive: true)
class ChoiceTypingController extends _$ChoiceTypingController {
  @override
  bool build() => ref.watch(prefsProvider).typeChoices;

  Future<void> set({required bool typing}) async {
    state = typing;
    await ref.read(prefsProvider).setTypeChoices(typing);
  }
}
