import 'package:flutter_test/flutter_test.dart';
import 'package:lamma/features/party_packs/domain/pack_question.dart';

void main() {
  group('a typed question', () {
    test('is ready once it asks something and has an answer', () {
      final q = PackQuestion(id: 'q1');
      expect(q.blank, isTrue);
      expect(q.complete, isFalse);
      q.text = 'Capital of France?';
      expect(q.complete, isFalse);
      q.answer = 'Paris';
      expect(q.complete, isTrue);
    });

    test('keeps every other spelling once, never the answer itself', () {
      final q = PackQuestion(
        id: 'q1',
        text: 'عاصمة مصر؟',
        answer: 'القاهرة',
        aliases: 'Cairo، القاهره , Cairo, القاهرة,  ',
      );
      expect(q.toItem(), {
        'id': 'q1',
        'prompt': {'kind': 'text', 'text': 'عاصمة مصر؟'},
        'input': {'kind': 'typed'},
        'answer': {
          'canonical': 'القاهرة',
          'aliases': ['Cairo', 'القاهره'],
        },
      });
    });

    test('a picture alone is something to ask', () {
      final q = PackQuestion(id: 'q1', answer: 'Egypt', mediaId: 'pq1', assetId: 'a1');
      expect(q.complete, isTrue);
      expect(q.toItem()['prompt'], {'kind': 'image', 'mediaId': 'pq1'});
    });
  });

  group('a question with choices', () {
    test('needs two filled choices and a filled right one', () {
      final q = PackQuestion(id: 'q2', text: 'Largest planet?', choices: true);
      expect(q.complete, isFalse);
      q.options = ['Mars', '', 'Jupiter'];
      q.correct = 1;
      expect(q.complete, isFalse);
      q.correct = 2;
      expect(q.complete, isTrue);
    });

    test('drops the empty choices and points at the right one', () {
      final q = PackQuestion(
        id: 'q2',
        text: 'Largest planet?',
        choices: true,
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
  });

  test('a pack document holds the ready questions and their pictures only', () {
    final doc = packDocument([
      PackQuestion(id: 'a', text: 'One?', answer: '1'),
      PackQuestion(id: 'b', text: 'Half done'),
      PackQuestion(id: 'c', answer: 'Egypt', mediaId: 'pc', assetId: 'asset-c'),
    ]);
    expect(doc['format'], 'CLASSIC');
    expect((doc['settings'] as Map)['allowedInputs'], ['typed', 'mcq']);
    expect((doc['settings'] as Map)['layout'], 'paged', reason: 'a pack is asked one at a time');
    expect([for (final i in doc['items'] as List) (i as Map)['id']], ['a', 'c']);
    expect(doc['media'], [
      {'id': 'pc', 'assetId': 'asset-c', 'kind': 'image'},
    ]);
    expect(
      packDocument([PackQuestion(id: 'a', text: 'One?', answer: '1')]),
      isNot(contains('media')),
    );
  });

  test('a saved pack reads back, keeping what the editor does not make', () {
    final saved = packDocument(
      [
        PackQuestion(id: 'a', text: 'One?', answer: '1', aliases: 'one'),
        PackQuestion(
          id: 'b',
          text: 'Pick',
          choices: true,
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
    expect(back.questions[0].aliases, 'one');
    expect(back.questions[1].choices, isTrue);
    expect(back.questions[1].correct, 1);
    expect(back.questions[1].assetId, 'asset-b');
    expect(back.keep.single['id'], 'tf');
    expect(back.keepMedia.single['id'], 'loose');
    expect(packDocument(back.questions, keep: back.keep, keepMedia: back.keepMedia), saved);
  });
}
