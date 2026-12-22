import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lamma/shared/motion/motion.dart';
import 'package:lamma/shared/widgets/widgets.dart';
import 'package:lamma_contracts/lamma_contracts.dart';

import '../helpers/pump_screen.dart';

void main() {
  for (final locale in [en, arEG]) {
    testWidgets('picker shows the four levels and reports a tap (${locale.languageCode})', (
      tester,
    ) async {
      PlayDifficulty? picked;
      await pumpScreen(
        tester,
        Padding(
          padding: const EdgeInsets.all(16),
          child: DifficultyPicker(value: PlayDifficulty.medium, onChanged: (d) => picked = d),
        ),
        locale: locale,
      );
      expect(find.byType(LevelMark), findsNWidgets(4));
      expectNoEmojiText(tester);
      expect(find.text(locale == en ? 'Play level' : 'صعوبة اللعب'), findsOneWidget);
      await tester.tap(find.text(locale == en ? 'Hard' : 'صعب'));
      await tester.pump();
      expect(picked, PlayDifficulty.hard);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('random shows its hint, badge names a level', (tester) async {
    await pumpScreen(
      tester,
      const Column(
        children: [
          DifficultyPicker(value: PlayDifficulty.random, onChanged: _ignore),
          DifficultyBadge(level: DifficultyLevel.hard),
          DifficultyBadge(choice: PlayDifficulty.random),
        ],
      ),
    );
    expect(find.text('Drawn when the game starts'), findsOneWidget);
    expect(
      find.descendant(of: find.byType(DifficultyBadge), matching: find.text('Hard')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: find.byType(DifficultyBadge), matching: find.text('Random')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: find.byType(DifficultyBadge), matching: find.byType(LevelMark)),
      findsNWidgets(2),
    );
    expectNoEmojiText(tester);
    expect(tester.takeException(), isNull);
  });

  for (final locale in [en, arEG]) {
    testWidgets('the pane glides to the chosen level (${locale.languageCode})', (tester) async {
      final value = ValueNotifier(PlayDifficulty.easy);
      addTearDown(value.dispose);
      var changes = 0;
      await pumpScreen(
        tester,
        ValueListenableBuilder(
          valueListenable: value,
          builder: (_, v, _) => DifficultyPicker(
            value: v,
            onChanged: (d) {
              changes++;
              value.value = d;
            },
          ),
        ),
        locale: locale,
        motion: MotionScale.full,
      );
      double thumb() => tester.getCenter(find.byKey(DifficultyPicker.thumbKey)).dx;
      double mark(PlayDifficulty d) =>
          tester.getCenter(find.byWidgetPredicate((w) => w is LevelMark && w.level == d)).dx;
      expect(thumb(), closeTo(mark(PlayDifficulty.easy), 2));

      await tester.tap(find.text(locale == en ? 'Random' : 'عشوائي'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 60));
      final lo = mark(PlayDifficulty.easy);
      final hi = mark(PlayDifficulty.random);
      expect((thumb() - lo) / (hi - lo), inExclusiveRange(0, 1));
      await tester.pumpAndSettle();
      expect(thumb(), closeTo(mark(PlayDifficulty.random), 2));

      // The chosen level again: its die rolls, and nothing is reported.
      await tester.tap(find.text(locale == en ? 'Random' : 'عشوائي'));
      await tester.pump();
      expect(tester.hasRunningAnimations, isTrue);
      await tester.pumpAndSettle();
      expect(changes, 1);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('each level is one named button of a group, the chosen one selected', (tester) async {
    final handle = tester.ensureSemantics();
    await pumpScreen(
      tester,
      const DifficultyPicker(value: PlayDifficulty.hard, onChanged: _ignore),
    );
    expect(
      tester.getSemantics(find.bySemanticsLabel('Hard')),
      isSemantics(isButton: true, isSelected: true, isInMutuallyExclusiveGroup: true),
    );
    expect(
      tester.getSemantics(find.bySemanticsLabel('Easy')),
      isSemantics(isButton: true, isSelected: false, hasTapAction: true),
    );
    handle.dispose();
  });
}

void _ignore(PlayDifficulty _) {}
