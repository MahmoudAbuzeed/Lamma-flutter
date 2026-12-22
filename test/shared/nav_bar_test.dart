import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lamma/core/theme/theme.dart';
import 'package:lamma/shared/motion/motion.dart';
import 'package:lamma/shared/widgets/widgets.dart';

import '../helpers/pump_screen.dart';

const _home = LammaNavItem(label: 'Home', icon: LammaIcons.home, activeIcon: LammaIcons.homeActive);
const _discover = LammaNavItem(
  label: 'Discover',
  icon: LammaIcons.discover,
  activeIcon: LammaIcons.discoverActive,
);
LammaNavItem _me({int badge = 0}) =>
    LammaNavItem(label: 'Me', icon: LammaIcons.me, activeIcon: LammaIcons.meActive, badge: badge);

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

Color _labelColor(WidgetTester tester, String label) =>
    tester.widget<Text>(find.text(label)).style!.color!;

void main() {
  group('LammaNavBar', () {
    testWidgets('every tab shows its name, and the chip sits under the selected one', (
      tester,
    ) async {
      await _pumpBar(tester);
      final bar = tester.getRect(find.byType(LammaNavBar));
      final chip = tester.getRect(_chip);
      expect(chip.contains(tester.getCenter(find.byIcon(LammaIcons.homeActive))), isTrue);
      for (final name in ['Home', 'Discover', 'Me']) {
        expect(find.text(name), findsOneWidget);
        expect(bar.contains(tester.getCenter(find.text(name))), isTrue, reason: name);
      }
      expect(chip.contains(tester.getCenter(find.text('Home'))), isTrue);
      expect(chip.contains(tester.getCenter(find.text('Me'))), isFalse);
      // Equal slots: no tab is wider for being selected.
      expect(
        tester.getSize(_slotOf(LammaIcons.homeActive)).width,
        moreOrLessEquals(tester.getSize(_slotOf(LammaIcons.me)).width),
      );
      final colors = tester.element(find.byType(LammaNavBar)).colors;
      expect(_labelColor(tester, 'Home'), colors.onSaffron);
      expect(_labelColor(tester, 'Me'), colors.textSecondary);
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
      await tester.tap(_slotOf(LammaIcons.me));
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
        tester.getRect(_chip).contains(tester.getCenter(find.byIcon(LammaIcons.meActive))),
        isTrue,
      );
      final colors = tester.element(find.byType(LammaNavBar)).colors;
      expect(_labelColor(tester, 'Me'), colors.onSaffron);
      expect(_labelColor(tester, 'Home'), colors.textSecondary);

      // Re-tapping the selected tab still reports, so the shell can pop to the root.
      await tester.tap(_slotOf(LammaIcons.meActive));
      expect(bar.taps, [2, 2]);
      await tester.pump(const Duration(milliseconds: 600));
    });

    testWidgets('with motion off the chip jumps', (tester) async {
      final bar = await _pumpBar(tester);
      bar.move(1);
      await tester.pump();
      expect(
        tester.getRect(_chip).contains(tester.getCenter(find.byIcon(LammaIcons.discoverActive))),
        isTrue,
      );
    });

    testWidgets('slots and the chip follow RTL', (tester) async {
      await _pumpBar(tester, locale: arEG);
      final homeX = tester.getCenter(find.byIcon(LammaIcons.homeActive)).dx;
      final meX = tester.getCenter(find.byIcon(LammaIcons.me)).dx;
      expect(homeX, greaterThan(meX));
      expect(tester.getRect(_chip).contains(Offset(homeX, tester.getCenter(_chip).dy)), isTrue);
    });

    testWidgets('four Arabic names fit a narrow phone at the largest text size', (tester) async {
      const items = [
        LammaNavItem(label: 'الرئيسية', icon: LammaIcons.home, activeIcon: LammaIcons.homeActive),
        LammaNavItem(
          label: 'اكتشف',
          icon: LammaIcons.discover,
          activeIcon: LammaIcons.discoverActive,
        ),
        LammaNavItem(
          label: 'الاستوديو',
          icon: LammaIcons.studio,
          activeIcon: LammaIcons.studioActive,
        ),
        LammaNavItem(
          label: 'حسابي',
          icon: LammaIcons.me,
          activeIcon: LammaIcons.meActive,
          badge: 3,
        ),
      ];
      await pumpScreen(
        tester,
        MediaQuery.withClampedTextScaling(
          minScaleFactor: 3,
          maxScaleFactor: 3,
          child: Align(
            alignment: Alignment.bottomCenter,
            child: SizedBox(
              width: 320,
              child: LammaNavBar(items: items, selectedIndex: 0, onSelect: (_) {}),
            ),
          ),
        ),
        locale: arEG,
      );
      expect(tester.takeException(), isNull);
      final bar = tester.getRect(find.byType(LammaNavBar));
      for (final item in items) {
        final name = tester.getRect(find.text(item.label));
        expect(bar.contains(name.topLeft) && bar.contains(name.bottomRight), isTrue);
      }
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
