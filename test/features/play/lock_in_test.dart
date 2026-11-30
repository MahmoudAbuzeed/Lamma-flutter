import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lamma/features/play/domain/answer_payload.dart';
import 'package:lamma/features/play/engine/play_session.dart';
import 'package:lamma/features/play/engine/play_session_state.dart';
import 'package:lamma/features/play/renderers/order_up_list.dart';

import '../../helpers/fixtures.dart';
import '../../helpers/pump_screen.dart';

class _Session extends PlaySession {
  _Session(this.preset);

  final PlaySessionState preset;
  final handed = <AnswerPayload>[];

  @override
  PlaySessionState build(PlayArgs args) => preset;

  @override
  void answerAll(AnswerPayload payload) => handed.add(payload);
}

void main() {
  testWidgets('an order is handed in only after the player confirms it', (tester) async {
    final detail = fixtureDetail('orderup-1');
    final args = PlayArgs(quizId: detail.id, modeRef: 'classic');
    final session = _Session(
      PlaySessionState(
        status: PlayStatus.running,
        detail: detail,
        mode: detail.modes.first,
        items: detail.doc!.items,
      ),
    );
    await pumpScreen(
      tester,
      OrderUpList(args: args),
      overrides: [playSessionProvider(args).overrideWith(() => session)],
      locale: en,
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Confirm'));
    await tester.pumpAndSettle();
    expect(find.text('Is this your final answer?'), findsOneWidget);
    await tester.tap(find.text('Keep checking'));
    await tester.pumpAndSettle();
    expect(session.handed, isEmpty);

    await tester.tap(find.text('Confirm'));
    await tester.pumpAndSettle();
    await tester.tap(find.descendant(of: find.byType(AlertDialog), matching: find.text('Confirm')));
    await tester.pumpAndSettle();
    expect(session.handed, hasLength(1));
  });
}
