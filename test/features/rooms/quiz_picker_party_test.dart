import 'package:flutter_test/flutter_test.dart';
import 'package:lamma/features/discover/data/discover_repository.dart';
import 'package:lamma/features/discover/domain/discover.dart';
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

void main() {
  List<Object> overrides() => [
    myDraftsProvider.overrideWith((ref) async => _mine),
    partyPacksProvider.overrideWith((ref) async => _lamma),
    categoriesProvider.overrideWith((ref) async => const <Category>[]),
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

  testWidgets('for any other room the picker is the categories alone', (tester) async {
    await pumpScreen(tester, QuizPickerBody(onPick: (_) {}), overrides: overrides());
    expect(find.text('My packs'), findsNothing);
    expect(find.text('From Lamma'), findsNothing);
  });
}
