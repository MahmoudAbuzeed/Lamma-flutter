import 'package:flutter_test/flutter_test.dart';
import 'package:lamma/features/play/engine/choice_matcher.dart';

void main() {
  final capitals = ChoiceMatcher({'a': 'القاهرة', 'b': 'الإسكندرية', 'c': 'أسوان', 'd': 'بورسعيد'});

  test('spelling folds as for typed answers: article, hamza, taa marbuta, tashkeel', () {
    expect(capitals.match('القاهرة'), 'a');
    expect(capitals.match('قاهره'), 'a');
    expect(capitals.match('اسكندرية'), 'b');
    expect(capitals.match('أَسْوَان'), 'c');
    expect(capitals.match('بور سعيد'), 'd');
  });

  test('a longer word may slip a letter, a short one may not', () {
    expect(capitals.match('القاهرا'), 'a');
    expect(capitals.match('اسكندريا'), 'b');
    final short = ChoiceMatcher({'a': 'روما', 'b': 'لندن'});
    expect(short.match('رما'), isNull);
  });

  test('a slip that lands as near two choices names neither', () {
    final close = ChoiceMatcher({'a': 'مالطا', 'b': 'مالطة الكبرى', 'c': 'مالي'});
    expect(close.match('مالطا'), 'a');
    expect(close.match('مالتا'), 'a');
    final twins = ChoiceMatcher({'a': 'سارة', 'b': 'سامة'});
    expect(twins.match('سالة'), isNull);
  });

  test('numbers count only as written', () {
    final years = ChoiceMatcher({'a': '1990', 'b': '1994', 'c': '11'});
    expect(years.match('١٩٩٤'), 'b');
    expect(years.match('1991'), isNull);
    expect(years.match('1'), isNull);
  });

  test('every word loses its article, and spaces do not count', () {
    final names = ChoiceMatcher({'a': 'جمال عبد الناصر', 'b': 'نهر النيل', 'c': 'أنور السادات'});
    expect(names.match('جمال عبدالناصر'), 'a');
    expect(names.match('نهر نيل'), 'b');
    expect(names.match('انور سادات'), 'c');
  });

  test('once sent, one word only one choice has names it', () {
    final people = ChoiceMatcher({
      'a': 'محمد صلاح',
      'b': 'محمد أبو تريكة',
      'c': 'حسام حسن',
      'd': 'أحمد حسن',
    });
    // Typing alone never answers with part of a choice.
    expect(people.match('صلاح'), isNull);
    expect(people.match('صلاح', words: true), 'a');
    expect(people.match('تريكه', words: true), 'b');
    // A word two choices share names neither.
    expect(people.match('محمد', words: true), isNull);
    expect(people.match('حسن', words: true), isNull);
  });

  test('nothing typed, or nothing near, names nothing', () {
    expect(capitals.match(''), isNull);
    expect(capitals.match('  '), isNull);
    expect(capitals.match('طنطا'), isNull);
  });

  test('a Latin choice folds case and articles', () {
    final en = ChoiceMatcher({'a': 'The Nile', 'b': 'Amazon', 'c': 'Danube'});
    expect(en.match('nile'), 'a');
    expect(en.match('AMAZON'), 'b');
    expect(en.match('Danub'), 'c');
  });
}
