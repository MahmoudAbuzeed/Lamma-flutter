import 'package:flutter_test/flutter_test.dart';
import 'package:lamma/core/network/paged.dart';
import 'package:lamma/features/discover/data/discover_repository.dart';
import 'package:lamma/features/party_packs/data/party_packs.dart';
import 'package:lamma/features/party_packs/presentation/players_packs_screen.dart';
import 'package:lamma/features/quiz/domain/quiz_card.dart';
import 'package:lamma/features/quiz/domain/quiz_enums.dart';
import 'package:mocktail/mocktail.dart';

import '../../helpers/pump_screen.dart';

class _Discover extends Mock implements DiscoverRepository;

QuizCard _pack(String id, String title, {int plays = 0}) => QuizCard(
  id: id,
  title: title,
  format: QuizFormat.classic,
  itemCount: 10,
  plays: plays,
  author: const Author(id: 'u9', name: 'Nor94'),
);

void main() {
  late _Discover repo;

  setUp(() {
    repo = _Discover();
    when(
      () => repo.community(
        sort: any(named: 'sort'),
        formats: any(named: 'formats'),
        cursor: any(named: 'cursor'),
      ),
    ).thenAnswer((inv) async {
      final sort = inv.namedArguments[#sort] as String;
      return Paged(
        items: sort == 'new'
            ? [_pack('n1', 'Made yesterday')]
            : [_pack('p1', 'Most played', plays: 900)],
      );
    });
  });

  testWidgets('most played first, and New asks again', (tester) async {
    await pumpScreen(
      tester,
      const PlayersPacksScreen(forParty: true),
      overrides: [discoverRepositoryProvider.overrideWithValue(repo)],
    );
    await settle(tester);
    expect(find.text('Most played'), findsWidgets);
    // The play icon names the count on a card; "900 plays" is what VoiceOver reads.
    expect(find.text('900 plays'), findsOneWidget);
    expect(find.text('by Nor94'), findsOneWidget);
    verify(() => repo.community(sort: 'popular', formats: partyFormatsQuery, cursor: null))
        .called(1);

    await tester.tap(find.text('New'));
    await settle(tester);
    expect(find.text('Made yesterday'), findsOneWidget);
    verify(() => repo.community(sort: 'new', formats: partyFormatsQuery, cursor: null)).called(1);
  });

  testWidgets('outside a picker a pack opens its quiz page', (tester) async {
    final nav = await pumpScreen(
      tester,
      const PlayersPacksScreen(),
      overrides: [discoverRepositoryProvider.overrideWithValue(repo)],
    );
    await settle(tester);
    await tester.tap(find.text('by Nor94'));
    await settle(tester);
    expect(nav, contains('/quiz/p1'));
  });

  testWidgets('nobody shared a pack yet: say so and offer to make one', (tester) async {
    when(
      () => repo.community(
        sort: any(named: 'sort'),
        formats: any(named: 'formats'),
        cursor: any(named: 'cursor'),
      ),
    ).thenAnswer((_) async => const Paged(items: []));
    await pumpScreen(
      tester,
      const PlayersPacksScreen(),
      overrides: [discoverRepositoryProvider.overrideWithValue(repo)],
    );
    await settle(tester);
    expect(find.textContaining('No players have shared a pack yet'), findsOneWidget);
    expect(find.text('New pack'), findsOneWidget);
  });
}
