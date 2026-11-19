import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lamma/core/app_mode/app_mode.dart';
import 'package:lamma/features/home/presentation/widgets/app_mode_switch.dart';
import 'package:lamma/shared/motion/motion.dart';
import 'package:lamma/shared/widgets/widgets.dart';

import '../../helpers/pump_screen.dart';

Finder get _solo => find.byKey(AppModeSwitch.soloKey);
Finder get _party => find.byKey(AppModeSwitch.partyKey);
Finder get _thumb => find.byKey(AppModeSwitch.thumbKey);

/// The thumb is inset from the pill's edge, so its centre sits a few points off the side's.
Matcher _under(WidgetTester tester, Finder side) =>
    moreOrLessEquals(tester.getCenter(side).dx, epsilon: 4);

/// Pumps the switch alone; [asked] collects what it asked for, and the switch follows it the
/// way Home does.
Future<List<AppMode>> _pumpSwitch(
  WidgetTester tester, {
  AppMode value = AppMode.solo,
  int invites = 0,
  bool streakAtRisk = false,
  Locale locale = en,
  MotionScale motion = MotionScale.off,
}) async {
  final asked = <AppMode>[];
  var current = value;
  await pumpScreen(
    tester,
    StatefulBuilder(
      builder: (context, setState) => Align(
        alignment: Alignment.topCenter,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: AppModeSwitch(
            value: current,
            invites: invites,
            streakAtRisk: streakAtRisk,
            onChanged: (next) {
              asked.add(next);
              setState(() => current = next);
            },
          ),
        ),
      ),
    ),
    locale: locale,
    motion: motion,
  );
  return asked;
}

void main() {
  testWidgets('a tap asks for the other side; the chosen side asks for nothing', (tester) async {
    final asked = await _pumpSwitch(tester);
    await tester.tap(_solo);
    await settle(tester);
    expect(asked, isEmpty);

    await tester.tap(_party);
    await settle(tester);
    expect(asked, [AppMode.party]);

    await tester.tap(_party);
    await settle(tester);
    expect(asked, [AppMode.party]);

    await tester.tap(_solo);
    await settle(tester);
    expect(asked, [AppMode.party, AppMode.solo]);
  });

  testWidgets('the thumb sits under the chosen side and follows a tap', (tester) async {
    await _pumpSwitch(tester);
    expect(tester.getCenter(_thumb).dx, _under(tester, _solo));
    await tester.tap(_party);
    await settle(tester);
    expect(tester.getCenter(_thumb).dx, _under(tester, _party));
  });

  testWidgets('with motion on, the thumb glides and comes to rest', (tester) async {
    await _pumpSwitch(tester, motion: MotionScale.full);
    final from = tester.getCenter(_thumb).dx;
    await tester.tap(_party);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    final midway = tester.getCenter(_thumb).dx;
    expect(midway, greaterThan(from));
    expect(midway, lessThan(tester.getCenter(_party).dx));
    await settle(tester);
    expect(tester.getCenter(_thumb).dx, _under(tester, _party));
    expect(tester.takeException(), isNull);
  });

  testWidgets('each side is a full-size touch target', (tester) async {
    await _pumpSwitch(tester);
    for (final side in [_solo, _party]) {
      final size = tester.getSize(side);
      expect(size.height, greaterThanOrEqualTo(44));
      expect(size.width, greaterThanOrEqualTo(44));
    }
  });

  testWidgets('Party wears the waiting invitations only while Solo is chosen', (tester) async {
    await _pumpSwitch(tester, invites: 2);
    final badge = find.descendant(of: _party, matching: find.byType(CountBadge));
    expect(badge, findsOneWidget);
    expect(find.descendant(of: badge, matching: find.text('2')), findsOneWidget);
    expect(find.descendant(of: _solo, matching: find.byType(CountBadge)), findsNothing);

    await tester.tap(_party);
    await settle(tester);
    // On the party side the invitations themselves are on screen.
    expect(find.byType(CountBadge), findsNothing);
  });

  testWidgets('each side says what is waiting on it', (tester) async {
    final handle = tester.ensureSemantics();
    await _pumpSwitch(tester, invites: 2, streakAtRisk: true);
    expect(
      tester.getSemantics(_solo),
      isSemantics(isButton: true, isSelected: true, label: 'Solo'),
    );
    expect(
      tester.getSemantics(_party),
      isSemantics(
        isButton: true,
        isSelected: false,
        hasTapAction: true,
        label: 'Party, 2 invitations',
      ),
    );

    await tester.tap(_party);
    await settle(tester);
    expect(
      tester.getSemantics(_solo),
      isSemantics(
        isButton: true,
        isSelected: false,
        hasTapAction: true,
        label: 'Solo, Your streak is at risk today, play one quiz',
      ),
    );
    expect(
      tester.getSemantics(_party),
      isSemantics(isButton: true, isSelected: true, label: 'Party'),
    );
    handle.dispose();
  });

  testWidgets('in Arabic, Solo starts from the right and the thumb with it', (tester) async {
    await _pumpSwitch(tester, locale: arEG);
    expect(find.text('لوحدك'), findsOneWidget);
    expect(find.text('لمّة'), findsOneWidget);
    expect(tester.getCenter(_solo).dx, greaterThan(tester.getCenter(_party).dx));
    expect(tester.getCenter(_thumb).dx, _under(tester, _solo));
    await tester.tap(_party);
    await settle(tester);
    expect(tester.getCenter(_thumb).dx, _under(tester, _party));
  });

  for (final locale in [en, arEG]) {
    testWidgets('fits a narrow phone at a large text size with a badge on '
        '(${locale.languageCode})', (tester) async {
      final asked = <AppMode>[];
      await pumpScreen(
        tester,
        Builder(
          builder: (context) => MediaQuery(
            data: MediaQuery.of(context).copyWith(textScaler: const TextScaler.linear(1.3)),
            child: Align(
              alignment: Alignment.topCenter,
              child: SizedBox(
                width: 320,
                child: AppModeSwitch(value: AppMode.solo, invites: 12, onChanged: asked.add),
              ),
            ),
          ),
        ),
        locale: locale,
      );
      expect(tester.takeException(), isNull);
    });
  }
}
