import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lamma/features/discover/data/discover_repository.dart';
import 'package:lamma/features/discover/domain/discover.dart';
import 'package:lamma/features/party_packs/data/party_packs.dart';
import 'package:lamma/features/quiz/domain/quiz_card.dart';
import 'package:lamma/features/quiz/domain/quiz_enums.dart';
import 'package:lamma/features/rooms/presentation/quiz_picker_screen.dart';
import 'package:lamma/features/studio/data/studio_repository.dart';

import '../../helpers/pump_screen.dart';

const _mine = [
  QuizCard(
    id: 'mine-1',
    title: 'Family night',
    format: QuizFormat.classic,
    status: 'PRIVATE',
    publishedVersion: 1,
    itemCount: 8,
  ),
  QuizCard(id: 'mine-2', title: 'Half written', format: QuizFormat.classic, status: 'DRAFT'),
  QuizCard(
    id: 'mine-3',
    title: 'My map',
    format: QuizFormat.map,
    status: 'LAB',
    publishedVersion: 1,
  ),
];

const _lamma = [
  QuizCard(id: 'gk-1', title: 'General knowledge 1', format: QuizFormat.classic, itemCount: 18),
];

const _players = [
  QuizCard(
    id: 'nour-1',
    title: 'New films',
    format: QuizFormat.classic,
    itemCount: 28,
    plays: 6249,
    author: Author(id: 'u9', name: 'Nor94'),
  ),
];

const _premium = [
  QuizCard(id: 'gold-1', title: 'Film quotes', format: QuizFormat.multipleChoice, isPremium: true),
];

void main() {
  List<Object> overrides({List<QuizCard> players = _players, List<QuizCard> premium = const []}) =>
      [
        premiumPicksProvider(formats: partyFormatsQuery).overrideWith((ref) async => premium),
        premiumPicksProvider().overrideWith((ref) async => premium),
        myDraftsProvider.overrideWith((ref) async => _mine),
        partyPacksProvider.overrideWith((ref) async => _lamma),
        categoriesProvider.overrideWith((ref) async => const <Category>[]),
        topPlayersPacksProvider(formats: partyFormatsQuery).overrideWith((ref) async => players),
        topPlayersPacksProvider().overrideWith((ref) async => players),
      ];

  testWidgets('for a party: my published packs, then Lamma’s, then the categories', (tester) async {
    QuizCard? picked;
    await pumpScreen(
      tester,
      QuizPickerBody(forParty: true, onPick: (c) => picked = c),
      overrides: overrides(),
    );
    expect(find.text('My packs'), findsOneWidget);
    expect(find.text('Family night'), findsOneWidget);
    // A draft cannot be played yet, and a map is not a pack.
    expect(find.text('Half written'), findsNothing);
    expect(find.text('My map'), findsNothing);
    expect(find.text('New pack'), findsOneWidget);
    expect(find.text('From Lamma'), findsOneWidget);
    expect(find.text('General knowledge 1'), findsOneWidget);

    await tester.tap(find.text('Family night'));
    expect(picked?.id, 'mine-1');
    await tester.tap(find.text('General knowledge 1'));
    expect(picked?.id, 'gk-1');
  });

  for (final forParty in [true, false]) {
    testWidgets('premium packs come first in a section of their own (party: $forParty)', (
      tester,
    ) async {
      QuizCard? picked;
      await pumpScreen(
        tester,
        QuizPickerBody(forParty: forParty, onPick: (c) => picked = c),
        overrides: overrides(premium: _premium),
      );
      final section = tester.getTopLeft(find.text('Premium')).dy;
      final next = find.text(forParty ? 'My packs' : "Players' packs", skipOffstage: false);
      expect(section, lessThan(tester.getTopLeft(next).dy));
      await tester.tap(find.text('Film quotes'));
      expect(picked?.id, 'gold-1');
    });
  }

  testWidgets('no premium packs: no premium section', (tester) async {
    await pumpScreen(
      tester,
      QuizPickerBody(forParty: true, onPick: (_) {}),
      overrides: overrides(),
    );
    expect(find.text('Premium'), findsNothing);
  });

  testWidgets('players’ packs show who made them, how often they were played and their size', (
    tester,
  ) async {
    QuizCard? picked;
    await pumpScreen(
      tester,
      QuizPickerBody(forParty: true, onPick: (c) => picked = c),
      overrides: overrides(),
    );
    await tester.scrollUntilVisible(
      find.text('New films'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text("Players' packs"), findsOneWidget);
    expect(find.text('See all'), findsOneWidget);
    expect(find.text('by Nor94'), findsOneWidget);
    expect(find.text('6.25K plays'), findsOneWidget);
    // Lamma's pack in the same list was never played.
    expect(find.text('New'), findsWidgets);
    expect(find.text('28 questions'), findsOneWidget);
    await tester.tap(find.text('New films'));
    expect(picked?.id, 'nour-1');
  });

  testWidgets('no players’ packs yet: no empty section', (tester) async {
    await pumpScreen(
      tester,
      QuizPickerBody(forParty: true, onPick: (_) {}),
      overrides: overrides(players: const []),
    );
    expect(find.text("Players' packs"), findsNothing);
  });

  testWidgets('for any other room: the categories, then players’ packs', (tester) async {
    await pumpScreen(tester, QuizPickerBody(onPick: (_) {}), overrides: overrides());
    expect(find.text('My packs'), findsNothing);
    expect(find.text('From Lamma'), findsNothing);
    await tester.scrollUntilVisible(
      find.text('New films'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('by Nor94'), findsOneWidget);
  });
}
