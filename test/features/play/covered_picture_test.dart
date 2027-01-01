import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lamma/features/play/prompts/covered_picture.dart';
import 'package:lamma/shared/widgets/widgets.dart';

import '../../helpers/pump_screen.dart';

void main() {
  const total = Duration(seconds: 20);

  test('tiles lift from the first moment to just before the end', () {
    expect(CoveredPicture.liftedAt(Duration.zero, total), 1);
    expect(CoveredPicture.liftedAt(const Duration(seconds: 9), total), closeTo(15, 1));
    expect(CoveredPicture.liftedAt(const Duration(seconds: 18), total), CoveredPicture.tiles);
    expect(CoveredPicture.liftedAt(const Duration(seconds: 40), total), CoveredPicture.tiles);
    // A question that has not come up yet, or one with no clock, shows nothing.
    expect(CoveredPicture.liftedAt(const Duration(seconds: -1), total), 0);
    expect(CoveredPicture.liftedAt(const Duration(seconds: 5), Duration.zero), 0);
  });

  test('the order is the same for everyone, differs by question, and keeps the middle', () {
    final order = CoveredPicture.orderFor('item-1');
    expect(order, CoveredPicture.orderFor('item-1'));
    expect(order, isNot(CoveredPicture.orderFor('item-2')));
    expect([...order]..sort(), [for (var i = 0; i < CoveredPicture.tiles; i++) i]);
    // The same on every phone and in every release: two rooms would differ otherwise.
    expect(order.take(6), CoveredPicture.orderFor('item-1').take(6));
    // The six in the middle give the picture away, so most of them wait for the second half.
    const middle = {8, 9, 14, 15, 20, 21};
    var late = 0;
    for (var i = 0; i < 40; i++) {
      late += CoveredPicture.orderFor('q$i').skip(15).where(middle.contains).length;
    }
    expect(late / (40 * middle.length), greaterThan(0.8));
  });

  Widget picture({required DateTime? shownAt, required DateTime now, bool uncovered = false}) =>
      Center(
        child: CoveredPicture(
          url: 'https://x.test/p.webp',
          seed: 'item-1',
          shownAt: shownAt,
          total: total,
          uncovered: uncovered,
          credit: 'Someone, CC BY 4.0',
          now: () => now,
        ),
      );

  int covered(WidgetTester tester) => tester
      .widgetList<AnimatedOpacity>(
        find.descendant(of: find.byType(CoveredPicture), matching: find.byType(AnimatedOpacity)),
      )
      .where((o) => o.opacity == 1)
      .length;

  testWidgets('covers the picture by the clock it is given, and holds the credit back', (
    tester,
  ) async {
    final now = DateTime(2027);
    await pumpScreen(tester, picture(shownAt: now.subtract(const Duration(seconds: 9)), now: now));
    final up = CoveredPicture.liftedAt(const Duration(seconds: 9), total);
    expect(covered(tester), CoveredPicture.tiles - up);
    expect(find.byType(MediaCredit), findsNothing);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('no tile lifts before the question is up', (tester) async {
    await pumpScreen(tester, picture(shownAt: null, now: DateTime(2027)));
    expect(covered(tester), CoveredPicture.tiles);
  });

  testWidgets('once answered the whole picture shows, with its credit', (tester) async {
    await pumpScreen(tester, picture(shownAt: null, now: DateTime(2027), uncovered: true));
    expect(covered(tester), 0);
    expect(find.byType(MediaCredit), findsOneWidget);
  });
}
