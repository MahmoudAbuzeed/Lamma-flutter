import 'package:flutter_test/flutter_test.dart';
import 'package:lamma/features/play/domain/answer_payload.dart';
import 'package:lamma/features/play/domain/play_models.dart';
import 'package:lamma/features/play/presentation/review_answer_text.dart';
import 'package:lamma/features/quiz/domain/quiz_document.dart';
import 'package:lamma/features/quiz/domain/quiz_enums.dart';

QuizItem _item(String id, InputKind kind, {List<Option>? options, SliderRange? range}) => QuizItem(
  id: id,
  prompt: ItemPrompt(kind: PromptKind.text, text: id),
  input: ItemInput(kind: kind, options: options, range: range),
);

ReviewAnswerText _text(QuizItem item, [QuizDocument? doc]) => ReviewAnswerText(
  item: item,
  doc: doc,
  trueLabel: 'True',
  falseLabel: 'False',
  position: (n) => 'Position $n',
);

void main() {
  group('SORTABLE', () {
    final items = [_item('s0_0', InputKind.dragBucket), _item('s1_0', InputKind.dragBucket)];
    final doc = QuizDocument(
      format: QuizFormat.sortable,
      settings: const DocSettings(),
      items: items,
      buckets: const [
        Option(id: 'b0', text: '80s'),
        Option(id: 'b1', text: '90s'),
      ],
    );
    const board = BucketsAnswer({'s0_0': 'b1', 's1_0': 'b0'});

    test("shows only this item's bucket, by name", () {
      expect(_text(items[0], doc).given(board), '90s');
      expect(_text(items[1], doc).given(board), '80s');
    });

    test('names the right bucket', () {
      expect(_text(items[0], doc).right(const Reveal(bucketId: 'b0')), '80s');
    });
  });

  test('ORDER_UP shows positions, 1-based', () {
    final item = _item('b', InputKind.dragOrder);
    expect(_text(item).given(const OrderAnswer(['a', 'b', 'c'])), 'Position 2');
    expect(_text(item).right(const Reveal(orderIndex: 0)), 'Position 1');
  });

  test('MCQ shows option text, not its id', () {
    final item = _item(
      'q',
      InputKind.mcq,
      options: const [
        Option(id: 'o1', text: 'Cairo'),
        Option(id: 'o2', text: 'Giza'),
      ],
    );
    expect(_text(item).given(const OptionAnswer('o2')), 'Giza');
    expect(_text(item).right(const Reveal(optionId: 'o1')), 'Cairo');
  });

  test('true/false and slider values read as words and numbers', () {
    final tf = _item('t', InputKind.trueFalse);
    expect(_text(tf).given(const TrueFalseAnswer(false)), 'False');
    expect(_text(tf).right(const Reveal(value: true)), 'True');
    final slider = _item(
      's',
      InputKind.slider,
      range: const SliderRange(min: 0, max: 100, unit: 'km'),
    );
    expect(_text(slider).given(const SliderAnswer(42)), '42 km');
    expect(_text(slider).right(const Reveal(value: 12.5)), '12.50 km');
  });

  test('nothing to show yields null', () {
    final item = _item('x', InputKind.dragBucket);
    expect(_text(item).given(null), isNull);
    expect(_text(item).given(const BucketsAnswer({})), isNull);
    expect(_text(item).right(const Reveal()), isNull);
  });
}
