import 'package:flutter_test/flutter_test.dart';
import 'package:lamma/features/party_packs/domain/pack_question.dart';

void main() {
  group('a question', () {
    test('starts with four empty choices', () {
      final q = PackQuestion(id: 'q1');
      expect(q.blank, isTrue);
      expect(q.options, ['', '', '', '']);
      expect(q.complete, isFalse);
      expect(q.saved, isFalse);
    });

    test('needs something to ask, a filled right choice and a wrong one', () {
      final q = PackQuestion(id: 'q2', text: 'Largest planet?');
      expect(q.complete, isFalse);
      q.options = ['Mars', '', 'Jupiter'];
      q.correct = 1;
      expect(q.complete, isFalse);
      q.correct = 2;
      expect(q.complete, isTrue);
      q.text = '';
      expect(q.complete, isFalse);
    });

    test('drops the empty choices and points at the right one', () {
      final q = PackQuestion(
        id: 'q2',
        text: 'Largest planet?',
        options: ['Mars', '', 'Jupiter'],
        correct: 2,
      );
      expect(q.toItem()['input'], {
        'kind': 'mcq',
        'options': [
          {'id': 'q2o0', 'text': 'Mars'},
          {'id': 'q2o2', 'text': 'Jupiter'},
        ],
        'correctOptionId': 'q2o2',
      });
    });

    test('a picture alone is something to ask', () {
      final q = PackQuestion(id: 'q1', options: ['Egypt', 'Sudan'], mediaId: 'pq1', assetId: 'a1');
      expect(q.complete, isTrue);
      expect(q.toItem()['prompt'], {'kind': 'image', 'mediaId': 'pq1'});
    });
  });

  group('a question known only by its right answer', () {
    test('puts it in the first choice and waits for a wrong one', () {
      final q = PackQuestion(id: 'q1', text: 'عاصمة مصر؟')..withAnswer('القاهرة', ['Cairo']);
      expect(q.options, ['القاهرة', '', '', '']);
      expect(q.correct, 0);
      expect(q.complete, isFalse);
      expect(q.needsChoices, isTrue);
      q.options[1] = 'الإسكندرية';
      expect(q.complete, isTrue);
      expect(q.needsChoices, isFalse);
      expect((q.toItem()['input'] as Map)['kind'], 'mcq');
    });

    test('is saved as its typed answer until then, with the right box as typed now', () {
      final q = PackQuestion(id: 'q1', text: 'عاصمة مصر؟')
        ..withAnswer('القاهره', ['Cairo', 'القاهرة', 'Cairo']);
      q.options[0] = 'القاهرة';
      expect(q.toItem(), {
        'id': 'q1',
        'prompt': {'kind': 'text', 'text': 'عاصمة مصر؟'},
        'input': {'kind': 'typed'},
        'answer': {
          'canonical': 'القاهرة',
          'aliases': ['Cairo'],
        },
      });
    });
  });

  test('a pack document holds the saved questions and their pictures only', () {
    final doc = packDocument([
      PackQuestion(id: 'a', text: 'One?', options: ['1', '2']),
      PackQuestion(id: 'b', text: 'Half done', options: ['x', '']),
      PackQuestion(id: 'c', options: ['Egypt', 'Iraq'], mediaId: 'pc', assetId: 'asset-c'),
    ]);
    expect(doc['format'], 'CLASSIC');
    expect((doc['settings'] as Map)['defaultInput'], 'mcq');
    expect((doc['settings'] as Map)['allowedInputs'], ['mcq']);
    expect((doc['settings'] as Map)['layout'], 'paged', reason: 'a pack is asked one at a time');
    expect([for (final i in doc['items'] as List) (i as Map)['id']], ['a', 'c']);
    expect(doc['media'], [
      {'id': 'pc', 'assetId': 'asset-c', 'kind': 'image'},
    ]);
    expect(
      packDocument([
        PackQuestion(id: 'a', text: 'One?', options: ['1', '2']),
      ]),
      isNot(contains('media')),
    );
  });

  test('the allowed inputs follow what the pack holds', () {
    final doc = packDocument(
      [PackQuestion(id: 'a', text: 'One?')..withAnswer('1')],
      keep: [
        {
          'id': 'tf',
          'prompt': {'kind': 'text', 'text': 'True?'},
          'input': {'kind': 'true_false', 'correct': true},
        },
      ],
    );
    expect((doc['settings'] as Map)['allowedInputs'], ['mcq', 'typed', 'true_false']);
  });

  test('a saved pack reads back, keeping what the editor does not make', () {
    final saved = packDocument(
      [
        PackQuestion(id: 'a', text: 'One?')..withAnswer('1', ['one']),
        PackQuestion(
          id: 'b',
          text: 'Pick',
          options: ['x', 'y'],
          correct: 1,
          mediaId: 'pb',
          assetId: 'asset-b',
        ),
      ],
      keep: [
        {
          'id': 'tf',
          'prompt': {'kind': 'text', 'text': 'True?'},
          'input': {'kind': 'true_false', 'correct': true},
        },
      ],
      keepMedia: [
        {'id': 'loose', 'assetId': 'asset-loose', 'kind': 'image'},
      ],
    );
    final back = packQuestions(saved);
    expect(back.questions.map((q) => q.id), ['a', 'b']);
    expect(back.questions[0].needsChoices, isTrue);
    expect(back.questions[0].aliases, 'one');
    expect(back.questions[1].complete, isTrue);
    expect(back.questions[1].correct, 1);
    expect(back.questions[1].assetId, 'asset-b');
    expect(back.keep.single['id'], 'tf');
    expect(back.keepMedia.single['id'], 'loose');
    expect(packDocument(back.questions, keep: back.keep, keepMedia: back.keepMedia), saved);
  });
}
