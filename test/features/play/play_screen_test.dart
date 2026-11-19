import 'package:flutter_test/flutter_test.dart';
import 'package:lamma/features/play/domain/play_models.dart';
import 'package:lamma/features/play/engine/reveal_hold.dart';
import 'package:lamma/features/play/inputs/discrete_inputs.dart';
import 'package:lamma/features/play/presentation/play_screen.dart';
import 'package:lamma/features/progress/data/progress_repository.dart';
import 'package:lamma/features/quiz/data/quiz_repository.dart';
import 'package:lamma/shared/audio/sfx_service.dart';
import 'package:lamma/shared/motion/motion.dart';
import 'package:mocktail/mocktail.dart';

import '../../helpers/fixtures.dart';
import '../../helpers/pump_screen.dart';

class _Repo extends Mock implements QuizRepository;

class _Version extends ProgressVersion {
  @override
  int build() => 0;
}

class _Request extends Fake implements PlayRequest;

class _SoundOff extends SoundEnabled {
  @override
  bool build() => false;
}

void main() {
  setUpAll(() => registerFallbackValue(_Request()));

  for (final motion in MotionScale.values) {
    for (final locale in [arEG, en]) {
      testWidgets(
        'mcq play at ${motion.name} motion, ${locale.languageCode}: intro, flip, answers',
        (tester) async {
          final detail = fixtureDetail('mcq-1');
          final repo = _Repo();
          when(() => repo.submitPlay(any(), any())).thenAnswer(
            (_) async =>
                const PlayResult(playId: 'p1', score: 1, maxScore: 1, correct: 1, total: 1),
          );
          final log = await pumpScreen(
            tester,
            PlayScreen(quizId: detail.id, modeRef: 'classic'),
            locale: locale,
            motion: motion,
            overrides: [
              quizDetailProvider(detail.id).overrideWith((ref) async => detail),
              quizRepositoryProvider.overrideWithValue(repo),
              progressVersionProvider.overrideWith(_Version.new),
              soundEnabledProvider.overrideWith(_SoundOff.new),
              revealHoldPolicyProvider.overrideWithValue(const RevealHoldPolicy()),
            ],
          );
          // Preload, 3-2-1, go, then the intro turns into the first question.
          for (var i = 0; i < 40; i++) {
            await tester.pump(const Duration(milliseconds: 100));
          }
          expect(find.byType(McqOptions), findsOneWidget);
          expectNoEmojiText(tester);
          // Answer every question (mcq and true/false): tap the first choice, then let the reveal
          // beat, the "+N" flight and the page turn run.
          for (var q = 0; q < 12; q++) {
            final input = find.byWidgetPredicate((w) => w is McqOptions || w is TrueFalseInput);
            if (input.evaluate().isEmpty) break;
            expectNoEmojiText(tester);
            await tester.tap(
              find.descendant(of: input, matching: find.byType(Squishy)).first,
              warnIfMissed: false,
            );
            for (var i = 0; i < 20; i++) {
              await tester.pump(const Duration(milliseconds: 60));
            }
          }
          for (var i = 0; i < 20; i++) {
            await tester.pump(const Duration(milliseconds: 100));
          }
          expect(log.where((l) => l.contains('/results')), isNotEmpty, reason: '$log');
        },
      );
    }
  }
}
