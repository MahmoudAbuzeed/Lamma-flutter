import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lamma/core/theme/lamma_icons.dart';
import 'package:lamma/features/discover/data/discover_repository.dart';
import 'package:lamma/features/home/presentation/widgets/mode_rail.dart';
import 'package:lamma/features/play/presentation/mode_intro_card.dart';
import 'package:lamma/features/quiz/data/quiz_repository.dart';
import 'package:lamma/features/quiz/presentation/mode_card.dart';
import 'package:lamma/shared/widgets/widgets.dart';
import 'package:mocktail/mocktail.dart';

import '../../helpers/fixtures.dart';
import '../../helpers/pump_screen.dart';
import '../../helpers/ui_fixtures.dart';

class _Discover extends Mock implements DiscoverRepository;

void main() {
  group('ModeCard', () {
    testWidgets('the front sells the mode; the back lists its rules and plays it', (tester) async {
      var played = false;
      await pumpScreen(
        tester,
        Center(
          child: ModeCard(mode: officialMode('speed-run'), onPlay: () => played = true),
        ),
      );
      expect(find.text('speed-run'), findsOneWidget);
      expect(find.text('5 seconds a question. Ready?'), findsOneWidget);
      expect(find.text("Let's play!"), findsNothing);
      await tester.tap(find.byTooltip('Flip for details'));
      await settle(tester);
      expect(find.textContaining('5s'), findsOneWidget);
      expect(find.text("Let's play!"), findsOneWidget);
      await tester.tap(find.text("Let's play!"));
      expect(played, isTrue);
      await tester.tap(find.byTooltip('Flip back'));
      await settle(tester);
      expect(find.text("Let's play!"), findsNothing);
    });

    testWidgets('with onSelect a tap selects and the check appears', (tester) async {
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
          child: ModeCard(mode: officialMode('speed-run'), onPlay: () {}),
        ),
        locale: arEG,
      );
      expect(tester.takeException(), isNull);
      expect(find.textContaining('يلا؟'), findsOneWidget);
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
      expect(find.text('speed-run'), findsOneWidget);
      await tester.tap(find.byTooltip('Flip for details').first);
      await settle(tester);
      await tester.tap(find.text("Let's play!").first);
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
      await tester.tap(find.byTooltip('Flip for details').first);
      await settle(tester);
      await tester.tap(find.text("Let's play!").first);
      await settle(tester);
      expect(find.text('No quiz fits this mode right now'), findsOneWidget);
      expect(nav, isEmpty);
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
