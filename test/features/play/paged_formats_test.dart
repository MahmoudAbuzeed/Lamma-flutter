import 'package:flutter_test/flutter_test.dart';
import 'package:lamma/features/play/engine/play_session_state.dart';
import 'package:lamma/features/quiz/domain/quiz_detail.dart';
import 'package:lamma/features/quiz/domain/quiz_enums.dart';

import '../../helpers/fixtures.dart';

PlaySessionState _state(QuizDetail detail) =>
    PlaySessionState(detail: detail, items: detail.doc?.items ?? const []);

void main() {
  test('a picture box of typed answers stays a grid of boxes', () {
    expect(_state(fixtureDetail('picturebox-1')).isPaged, isFalse);
  });

  test('a picture box of choices asks one clue at a time', () {
    final mcq = fixtureDetail('mcq-1');
    final box = QuizDetail(
      card: mcq.card.copyWith(format: QuizFormat.pictureBox),
      doc: mcq.doc,
      answerKeys: mcq.answerKeys,
      modes: mcq.modes,
    );
    expect(_state(box).isPaged, isTrue);
  });

  test('a CLASSIC quiz is paged by its layout, whatever its questions', () {
    expect(_state(fixtureDetail('classic-1')).isPaged, isFalse);
    expect(_state(fixtureDetail('classic-1', layout: 'paged')).isPaged, isTrue);
  });
}
