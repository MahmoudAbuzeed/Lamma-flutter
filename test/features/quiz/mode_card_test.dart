import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lamma/core/l10n/l10n.dart';
import 'package:lamma/core/theme/lamma_icons.dart';
import 'package:lamma/features/discover/data/discover_repository.dart';
import 'package:lamma/features/home/presentation/widgets/mode_rail.dart';
import 'package:lamma/features/play/presentation/mode_intro_card.dart';
import 'package:lamma/features/quiz/data/quiz_repository.dart';
import 'package:lamma/features/quiz/presentation/mode_card.dart';
import 'package:lamma/features/quiz/presentation/mode_explainer.dart';
import 'package:lamma/shared/widgets/widgets.dart';
import 'package:lamma_contracts/lamma_contracts.dart';
import 'package:mocktail/mocktail.dart';

import '../../helpers/fixtures.dart';
import '../../helpers/pump_screen.dart';
import '../../helpers/ui_fixtures.dart';

class _Discover extends Mock implements DiscoverRepository;

void main() {
  group('ModeCard', () {
    testWidgets('it names the mode and says one line about it', (tester) async {
      await pumpScreen(tester, Center(child: ModeCard(mode: officialMode('speed-run'))));
      expect(find.text('speed-run'), findsOneWidget);
      expect(find.text('The faster you answer, the more you score.'), findsOneWidget);
    });

    testWidgets('a tap picks it and the check appears', (tester) async {
      var selected = false;
      await pumpScreen(
        tester,
        Center(
          child: ModeCard(mode: officialMode('minefield'), onSelect: () => selected = true),
        ),
      );
      await tester.tap(find.text('minefield'));
      expect(selected, isTrue);
      expect(find.byIcon(LammaIcons.checkCircle), findsNothing);
      await pumpScreen(
        tester,
        Center(
          child: ModeCard(mode: officialMode('minefield'), selected: true, onSelect: () {}),
        ),
      );
      expect(find.byIcon(LammaIcons.checkCircle), findsOneWidget);
      expect(find.text("1 life. Don't step on a mine."), findsOneWidget);
    });

    testWidgets('renders in Egyptian Arabic', (tester) async {
      await pumpScreen(
        tester,
        Center(
          child: ModeCard(mode: officialMode('speed-run'), onSelect: () {}),
        ),
        locale: arEG,
      );
      expect(tester.takeException(), isNull);
      expect(find.textContaining('كل ما تجاوب أسرع'), findsOneWidget);
    });
  });

  group('ModeRail', () {
    testWidgets('Play draws a quiz the mode applies to and opens it with the mode', (tester) async {
      final repo = _Discover();
      when(
        () => repo.random(
          lang: any(named: 'lang'),
          format: any(named: 'format'),
          difficulty: any(named: 'difficulty'),
        ),
      ).thenAnswer((_) async => quiz('x'));
      final nav = await pumpScreen(
        tester,
        const ModeRail(),
        overrides: [
          modesProvider().overrideWith((ref) async => officialModesFixture),
          discoverRepositoryProvider.overrideWithValue(repo),
        ],
      );
      expect(find.text('Play your way'), findsOneWidget);
      expect(find.text("Let's play!"), findsNothing);
      await tester.tap(find.text('speed-run'));
      await settle(tester);
      expect(find.text('5 seconds for each question.'), findsOneWidget);
      await tester.tap(find.text("Let's play!"));
      await settle(tester);
      expect(nav, contains('/quiz/x?mode=speed-run'));
    });

    testWidgets('no quiz for the mode shows a toast and stays', (tester) async {
      final repo = _Discover();
      when(
        () => repo.random(
          lang: any(named: 'lang'),
          format: any(named: 'format'),
          difficulty: any(named: 'difficulty'),
        ),
      ).thenAnswer((_) async => null);
      final nav = await pumpScreen(
        tester,
        const ModeRail(),
        overrides: [
          modesProvider().overrideWith((ref) async => officialModesFixture),
          discoverRepositoryProvider.overrideWithValue(repo),
        ],
      );
      await tester.tap(find.text('classic'));
      await settle(tester);
      await tester.tap(find.text("Let's play!"));
      await settle(tester);
      expect(find.text('No quiz fits this mode right now'), findsOneWidget);
      expect(nav, isEmpty);
    });
  });

  group('ModeExplainer', () {
    ModeWords words(String slug, {DifficultyLevel? level, bool live = false}) {
      final mode = officialMode(slug);
      return modeWordsOf(
        lookupL10n(en),
        mode,
        level == null ? mode.parsed : applyDifficulty(mode.parsed, level),
        live: live,
      );
    }

    test('says the time and how each mode is won or lost', () {
      expect(words('classic').time, 'One clock for all the questions together.');
      expect(words('classic', live: true).time, startsWith('8 to 30 seconds'));
      expect(words('classic').ends.last, 'A wrong answer costs nothing.');
      expect(words('sudden-death').time, '10 seconds for each question.');
      expect(words('sudden-death').ends.last, 'Your first wrong answer ends the game for you.');
      expect(words('wager-party').what, contains('points'));
      expect(words('wager-party').ends, [
        'Right wins you the points you bet, and wrong loses them.',
      ]);
    });

    test('follows the level: less time, and a wrong answer costs points', () {
      expect(words('speed-run').time, '5 seconds for each question.');
      expect(words('speed-run', level: DifficultyLevel.hard).time, isNot(words('speed-run').time));
      expect(
        words('classic', level: DifficultyLevel.hard).ends.last,
        'A wrong answer takes points away.',
      );
    });

    testWidgets('fits every language at a large text size', (tester) async {
      for (final locale in [en, arEG]) {
        for (final mode in officialModesFixture) {
          await pumpScreen(
            tester,
            SingleChildScrollView(
              child: ModeExplainer(mode: mode, onPlay: () {}),
            ),
            locale: locale,
          );
          expect(tester.takeException(), isNull);
        }
      }
    });
  });

  group('play intro', () {
    testWidgets('the intro card names the mode, its rules and the count', (tester) async {
      await pumpScreen(
        tester,
        ModeIntroCard(
          card: quiz('q', title: 'Capitals'),
          mode: officialMode('speed-run'),
          countdown: 3,
        ),
      );
      expect(tester.takeException(), isNull);
      expect(find.text('speed-run'), findsOneWidget);
      expect(find.textContaining('5s'), findsOneWidget);
      expect(find.text('3'), findsOneWidget);
      expectNoEmojiText(tester);
      await pumpScreen(
        tester,
        ModeIntroCard(card: quiz('q'), mode: officialMode('classic'), countdown: 0),
      );
      expect(find.text('Go!'), findsOneWidget);
    });

    testWidgets('the star rating fills the earned stars', (tester) async {
      await pumpScreen(tester, const Center(child: StarRating(stars: 2)));
      expect(find.byIcon(LammaIcons.starFilled), findsNWidgets(2));
      expect(find.byIcon(LammaIcons.star), findsOneWidget);
    });
  });
}
