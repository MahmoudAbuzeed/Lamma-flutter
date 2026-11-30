import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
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
      expect(find.byType(SegmentedButton<PlayDifficulty>), findsOneWidget);
      // One picture per level, and none of them written as text.
      expect(find.byType(LammaEmoji), findsNWidgets(4));
      expectNoEmojiText(tester);
      expect(find.text(locale == en ? 'Play level' : 'صعوبة اللعب'), findsOneWidget);
      await tester.tap(find.text(locale == en ? 'Hard' : 'صعب'));
      await tester.pump();
      expect(picked, PlayDifficulty.hard);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('random shows its hint, compact shows emoji only, badge names a level', (
    tester,
  ) async {
    await pumpScreen(
      tester,
      const Column(
        children: [
          DifficultyPicker(value: PlayDifficulty.random, onChanged: _ignore),
          DifficultyPicker(value: PlayDifficulty.easy, onChanged: _ignore, compact: true),
          DifficultyBadge(level: DifficultyLevel.hard),
          DifficultyBadge(choice: PlayDifficulty.random),
        ],
      ),
    );
    expect(find.text('Drawn when the game starts'), findsOneWidget);
    // The compact picker keeps its pictures and drops the names.
    expect(find.text('Easy'), findsOneWidget);
    expect(
      find.descendant(of: find.byType(DifficultyBadge), matching: find.text('Hard')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: find.byType(DifficultyBadge), matching: find.text('Random')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: find.byType(DifficultyBadge), matching: find.byType(LammaEmoji)),
      findsNWidgets(2),
    );
    expectNoEmojiText(tester);
    expect(tester.takeException(), isNull);
  });
}

void _ignore(PlayDifficulty _) {}
