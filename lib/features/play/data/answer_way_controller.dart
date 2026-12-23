import 'package:lamma_contracts/lamma_contracts.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../../../core/providers/core_providers.dart';

part 'answer_way_controller.g.dart';

/// How the player last chose to answer choice questions in solo play, per device. It is
/// picked before a play starts and travels with it (`PlayArgs.answerWay`), so changing it
/// never touches a play that is on.
@Riverpod(keepAlive: true)
class AnswerWayController extends _$AnswerWayController {
  @override
  AnswerWay build() => ref.watch(prefsProvider).typeChoices ? AnswerWay.typing : AnswerWay.choices;

  Future<void> set(AnswerWay way) async {
    state = way;
    await ref.read(prefsProvider).setTypeChoices(way == AnswerWay.typing);
  }
}
