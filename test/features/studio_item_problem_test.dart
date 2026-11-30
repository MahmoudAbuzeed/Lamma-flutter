import 'package:flutter_test/flutter_test.dart';
import 'package:lamma/features/studio/presentation/quiz_editor_screen.dart';

Map<String, dynamic> _mcq({String prompt = 'Capital of Egypt?', List<String>? options}) => {
  'id': 'q1',
  'prompt': {'kind': 'text', 'text': prompt},
  'input': {
    'kind': 'mcq',
    'options': [
      for (final (i, t) in (options ?? ['Cairo', 'Giza', 'Aswan', 'Luxor']).indexed)
        {'id': 'q1o$i', 'text': t},
    ],
    'correctOptionId': 'q1o0',
  },
};

void main() {
  group('a question can be saved only when it can be played', () {
    test('a full multiple-choice question passes', () {
      expect(itemProblem(_mcq(), 'MULTIPLE_CHOICE'), isNull);
    });

    test('no question, or the old "…" placeholder, is a missing question', () {
      expect(itemProblem(_mcq(prompt: ''), 'MULTIPLE_CHOICE'), ItemProblem.question);
      expect(itemProblem(_mcq(prompt: '…'), 'MULTIPLE_CHOICE'), ItemProblem.question);
    });

    test('a picture is a question on its own', () {
      final item = _mcq(prompt: '')..['mediaId'] = 'm1';
      expect(itemProblem(item, 'SLIDESHOW'), isNull);
    });

    test('an empty option is missing', () {
      expect(
        itemProblem(_mcq(options: ['Cairo', '', 'Aswan', 'Luxor']), 'MULTIPLE_CHOICE'),
        ItemProblem.options,
      );
    });

    test('a typed question needs its answer', () {
      final item = {
        'id': 'q2',
        'prompt': {'kind': 'text', 'text': 'Capital of Egypt?'},
        'input': {'kind': 'typed'},
        'answer': {'canonical': ' ', 'aliases': <String>[]},
      };
      expect(itemProblem(item, 'CLASSIC'), ItemProblem.answer);
      (item['answer']! as Map)['canonical'] = 'Cairo';
      expect(itemProblem(item, 'CLASSIC'), isNull);
    });

    test('a number must sit inside its range', () {
      Map<String, dynamic> slider(num value) => {
        'id': 'q3',
        'prompt': {'kind': 'text', 'text': 'Year?'},
        'input': {
          'kind': 'slider',
          'range': {'min': 1900, 'max': 2000, 'step': 1},
          'correctValue': value,
        },
      };
      expect(itemProblem(slider(1952), 'CLASSIC'), isNull);
      expect(itemProblem(slider(2050), 'CLASSIC'), ItemProblem.slider);
    });

    test('a clickable or sortable row needs its answer picked', () {
      final row = {
        'id': 'q4',
        'prompt': {'kind': 'text', 'text': 'Nile country'},
        'input': {'kind': 'tap_region'},
      };
      expect(itemProblem(row, 'CLICKABLE'), ItemProblem.answer);
      expect(itemProblem({...row, 'poolOptionId': 'p0'}, 'CLICKABLE'), isNull);
      expect(itemProblem(row, 'SORTABLE'), ItemProblem.answer);
    });
  });
}
