import 'package:flutter_test/flutter_test.dart';
import 'package:lamma/features/progress/domain/progress.dart';

void main() {
  test('the server flame is drawn as the streak cat', () {
    expect(badgeArt('🔥'), '🐈');
    expect(badgeArt('🔥️'), '🐈');
    expect(const Badge(slug: 'streak-3', icon: '🔥').art, '🐈');
  });

  test('other icons pass through and a missing one is a medal', () {
    expect(badgeArt('🗓️'), '🗓️');
    expect(badgeArt(''), '🏅');
    expect(badgeArt(null), '🏅');
    expect(const Badge(slug: 'x').art, '🏅');
  });
}
