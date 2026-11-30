import 'package:flutter_test/flutter_test.dart';
import 'package:lamma/shared/widgets/nour_buddy.dart';

void main() {
  test('a closing emoji is split from the words, to sit beside the last line', () {
    expect(splitTrailingEmoji('Let me nap 🐈'), ('Let me nap', '🐈'));
    expect(splitTrailingEmoji('يلا بينا 🎉'), ('يلا بينا', '🎉'));
  });

  test('a line that ends in a word is left whole', () {
    expect(splitTrailingEmoji('🐈 hello there'), ('🐈 hello there', null));
    expect(splitTrailingEmoji('hello'), ('hello', null));
  });
}
