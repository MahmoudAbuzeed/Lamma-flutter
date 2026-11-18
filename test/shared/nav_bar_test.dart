import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lamma/shared/motion/motion.dart';
import 'package:lamma/shared/widgets/widgets.dart';

import '../helpers/pump_screen.dart';

const _home = LammaNavItem(
  label: 'Home',
  icon: Icons.home_outlined,
  activeIcon: Icons.home_rounded,
);
const _discover = LammaNavItem(
  label: 'Discover',
  icon: Icons.explore_outlined,
  activeIcon: Icons.explore_rounded,
);
LammaNavItem _me({int badge = 0}) => LammaNavItem(
  label: 'Me',
  icon: Icons.account_circle_outlined,
  activeIcon: Icons.account_circle_rounded,
  badge: badge,
);

/// Pumps the bar at the bottom of a page. [move] re-selects a tab from outside,
/// the way a router does; taps only land in [taps].
Future<({List<int> taps, void Function(int) move})> _pumpBar(
  WidgetTester tester, {
  int selected = 0,
  int badge = 0,
  MotionScale motion = MotionScale.off,
  Locale locale = en,
}) async {
  final taps = <int>[];
  var current = selected;
  late StateSetter set;
  await pumpScreen(
    tester,
    StatefulBuilder(
      builder: (context, setState) {
        set = setState;
        return Align(
          alignment: Alignment.bottomCenter,
          child: LammaNavBar(
            items: [
              _home,
              _discover,
              _me(badge: badge),
            ],
            selectedIndex: current,
            onSelect: taps.add,
          ),
        );
      },
    ),
    motion: motion,
    locale: locale,
  );
  return (taps: taps, move: (int i) => set(() => current = i));
}

Finder get _chip => find.byKey(LammaNavBar.chipKey);

/// The tappable slot around an icon; the icons themselves are not hit targets.
Finder _slotOf(IconData icon) =>
    find.ancestor(of: find.byIcon(icon), matching: find.byType(Squishy));

double _labelWidthFactor(WidgetTester tester, String label) => tester
    .widget<Align>(find.ancestor(of: find.text(label), matching: find.byType(Align)).first)
    .widthFactor!;

void main() {
  group('LammaNavBar', () {
    testWidgets('the chip sits on the selected tab and only that tab shows its label', (
      tester,
    ) async {
      await _pumpBar(tester);
      expect(
        tester.getRect(_chip).contains(tester.getCenter(find.byIcon(Icons.home_rounded))),
        isTrue,
      );
      expect(_labelWidthFactor(tester, 'Home'), 1);
      expect(_labelWidthFactor(tester, 'Me'), 0);
      final handle = tester.ensureSemantics();
      expect(
        tester.getSemantics(find.bySemanticsLabel('Home')),
        isSemantics(label: 'Home', isButton: true, isSelected: true),
      );
      expect(
        tester.getSemantics(find.bySemanticsLabel('Me')),
        isSemantics(label: 'Me', isButton: true, isSelected: false),
      );
      handle.dispose();
    });

    testWidgets('a tap reports its index and the chip glides over to it', (tester) async {
      final bar = await _pumpBar(tester, motion: MotionScale.full);
      final startX = tester.getCenter(_chip).dx;
      await tester.tap(_slotOf(Icons.account_circle_outlined));
      expect(bar.taps, [2]);

      bar.move(2);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 90));
      final midX = tester.getCenter(_chip).dx;
      await tester.pump(const Duration(milliseconds: 600));
      final endX = tester.getCenter(_chip).dx;
      expect(startX, lessThan(midX), reason: 'the chip is on its way');
      expect(midX, lessThan(endX), reason: 'and has not landed yet');
      expect(
        tester.getRect(_chip).contains(tester.getCenter(find.byIcon(Icons.account_circle_rounded))),
        isTrue,
      );
      expect(_labelWidthFactor(tester, 'Me'), 1);
      expect(_labelWidthFactor(tester, 'Home'), 0);

      // Re-tapping the selected tab still reports, so the shell can pop to the root.
      await tester.tap(_slotOf(Icons.account_circle_rounded));
      expect(bar.taps, [2, 2]);
      await tester.pump(const Duration(milliseconds: 600));
    });

    testWidgets('with motion off the chip jumps', (tester) async {
      final bar = await _pumpBar(tester);
      bar.move(1);
      await tester.pump();
      expect(
        tester.getRect(_chip).contains(tester.getCenter(find.byIcon(Icons.explore_rounded))),
        isTrue,
      );
    });

    testWidgets('slots and the chip follow RTL', (tester) async {
      await _pumpBar(tester, locale: arEG);
      final homeX = tester.getCenter(find.byIcon(Icons.home_rounded)).dx;
      final meX = tester.getCenter(find.byIcon(Icons.account_circle_outlined)).dx;
      expect(homeX, greaterThan(meX));
      expect(tester.getRect(_chip).contains(Offset(homeX, tester.getCenter(_chip).dy)), isTrue);
    });

    testWidgets('a badge shows the count and caps at 9+', (tester) async {
      await _pumpBar(tester, badge: 3);
      expect(find.text('3'), findsOneWidget);
      await _pumpBar(tester, badge: 12);
      expect(find.text('9+'), findsOneWidget);
      await _pumpBar(tester);
      expect(find.text('9+'), findsNothing);
    });
  });
}
