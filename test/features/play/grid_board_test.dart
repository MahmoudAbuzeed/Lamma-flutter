import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lamma/features/play/engine/reveal_hold.dart';
import 'package:lamma/features/play/presentation/play_screen.dart';
import 'package:lamma/features/progress/data/progress_repository.dart';
import 'package:lamma/features/quiz/data/quiz_repository.dart';
import 'package:lamma/shared/audio/sfx_service.dart';
import 'package:mocktail/mocktail.dart';

import '../../helpers/fixtures.dart';
import '../../helpers/pump_screen.dart';

class _Repo extends Mock implements QuizRepository;

class _Version extends ProgressVersion {
  @override
  int build() => 0;
}

class _SoundOff extends SoundEnabled {
  @override
  bool build() => false;
}

void main() {
  testWidgets('an Arabic crossword reads from the right: taps and clues follow', (tester) async {
    // grid-2: «اسد» runs across row 0 from column 0, «ارنب» down column 0.
    final detail = fixtureDetail('grid-2');
    await pumpScreen(
      tester,
      PlayScreen(quizId: detail.id, modeRef: 'classic'),
      locale: arEG,
      overrides: [
        quizDetailProvider(detail.id).overrideWith((ref) async => detail),
        quizRepositoryProvider.overrideWithValue(_Repo()),
        progressVersionProvider.overrideWith(_Version.new),
        soundEnabledProvider.overrideWith(_SoundOff.new),
        revealHoldPolicyProvider.overrideWithValue(const RevealHoldPolicy()),
      ],
    );
    for (var i = 0; i < 40; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    // The open clue points the way an Arabic word runs.
    expect(find.text('3← تسبح وتطير'), findsOneWidget);

    final board = find.byWidgetPredicate(
      (w) => w is CustomPaint && w.painter.runtimeType.toString() == '_GridPainter',
    );
    final box = tester.getRect(board);
    final cell = box.width / 4;
    // The rightmost cell of row 1 is column 0 («ر»), on the down word only.
    await tester.tapAt(box.topLeft + Offset(3.5 * cell, 1.5 * cell));
    await tester.pump();
    expect(find.text('2↓ يحب الجزر'), findsOneWidget);

    // A whole word arriving at once (a paste, a suggestion) fills the slot and solves it.
    await tester.enterText(find.byType(TextField), 'ارنب');
    await tester.pump();
    expect(find.text('2↓ يحب الجزر'), findsNothing);
  });
}
