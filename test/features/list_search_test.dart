import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lamma/core/network/paged.dart';
import 'package:lamma/features/community/data/community_repository.dart';
import 'package:lamma/features/community/presentation/favorites_screen.dart';
import 'package:lamma/features/discover/data/discover_repository.dart';
import 'package:lamma/features/discover/presentation/discover_screens.dart';
import 'package:lamma/features/play/domain/play_models.dart';
import 'package:lamma/features/progress/presentation/progress_screens.dart';
import 'package:lamma/features/quiz/data/quiz_repository.dart';
import 'package:lamma/features/social/data/social_repository.dart';
import 'package:lamma/features/social/domain/social_models.dart';
import 'package:lamma/features/social/presentation/friends_screen.dart';
import 'package:lamma/features/studio/data/studio_repository.dart';
import 'package:lamma/features/studio/presentation/studio_tab.dart';
import 'package:mocktail/mocktail.dart';

import '../helpers/pump_screen.dart';
import '../helpers/ui_fixtures.dart';

/// The friends screen reads its repository while building; nothing calls it here.
class _SocialRepository extends Mock implements SocialRepository;

/// Types [text] into the screen's search box and lets the debounce fire.
Future<void> search(WidgetTester tester, String text) async {
  await tester.enterText(find.byType(TextField), text);
  await tester.pump(const Duration(milliseconds: 300));
  await settle(tester);
}

void main() {
  group('lists search on the server', () {
    testWidgets('history asks the server once the query has two characters', (tester) async {
      final asked = <String>[];
      await pumpScreen(
        tester,
        const HistoryScreen(),
        overrides: [
          playHistoryProvider.overrideWith((ref) async => historyFixture()),
          historySearchProvider('Cap').overrideWith((ref) async {
            asked.add('Cap');
            return (
              page: Paged(
                items: [
                  PlayHistoryEntry(
                    id: 'h9',
                    quiz: quiz('c1', title: 'Capitals of Africa'),
                  ),
                ],
              ),
              fromCache: false,
            );
          }),
          historySearchProvider('zz').overrideWith(
            (ref) async => (page: const Paged<PlayHistoryEntry>(items: []), fromCache: false),
          ),
        ],
      );
      expect(find.text('Recently played'), findsNWidgets(2));

      await search(tester, 'C');
      expect(asked, isEmpty);
      expect(find.text('Recently played'), findsNWidgets(2));

      await search(tester, 'Cap');
      expect(asked, ['Cap']);
      expect(find.text('Capitals of Africa'), findsOneWidget);
      expect(find.text('Recently played'), findsNothing);

      await search(tester, 'zz');
      expect(find.text('Nothing found'), findsOneWidget);

      await search(tester, '');
      expect(find.text('Recently played'), findsNWidgets(2));
    });

    testWidgets('favorites swap to the search provider', (tester) async {
      await pumpScreen(
        tester,
        const FavoritesScreen(),
        overrides: [
          favoritesProvider.overrideWith(
            (ref) async => Paged(items: [quiz('f1', title: 'Egyptian films')]),
          ),
          favoritesSearchProvider('capital')
              .overrideWith((ref) async => Paged(items: [quiz('f2', title: 'Capitals of Africa')])),
        ],
      );
      expect(find.text('Egyptian films'), findsOneWidget);
      await search(tester, 'capital');
      expect(find.text('Capitals of Africa'), findsOneWidget);
      expect(find.text('Egyptian films'), findsNothing);
    });

    testWidgets('studio filters my quizzes on the server', (tester) async {
      await pumpScreen(
        tester,
        const StudioTab(),
        overrides: [
          myDraftsProvider.overrideWith(
            (ref) async => [
              quiz('s1', title: 'My draft', status: 'DRAFT'),
              quiz('s2', title: 'My hit', status: 'FEATURED'),
            ],
          ),
          myDraftsSearchProvider('hit')
              .overrideWith((ref) async => [quiz('s2', title: 'My hit', status: 'FEATURED')]),
        ],
      );
      expect(find.text('My draft'), findsOneWidget);
      await search(tester, 'hit');
      expect(find.text('My hit'), findsOneWidget);
      expect(find.text('My draft'), findsNothing);
    });

    testWidgets('friends search filters friends and lists people to add', (tester) async {
      await pumpScreen(
        tester,
        const FriendsScreen(),
        overrides: [
          socialRepositoryProvider.overrideWithValue(_SocialRepository()),
          friendsProvider.overrideWith((ref) async => friendsFixture),
          friendRequestsProvider.overrideWith((ref) async => const FriendRequests()),
          friendsSearchProvider('om').overrideWith((ref) async => [friendsFixture.first]),
          userSearchProvider('om').overrideWith(
            (ref) async => [friendsFixture.first, const Friend(id: 'x9', name: 'Omnia')],
          ),
        ],
      );
      expect(find.text('Omar'), findsOneWidget);
      expect(find.text('Salma'), findsOneWidget);
      await search(tester, 'om');
      expect(find.text('Omar'), findsOneWidget, reason: 'a matching friend shows once');
      expect(find.text('Salma'), findsNothing);
      expect(find.text('People you can add'), findsOneWidget);
      expect(find.text('Omnia'), findsOneWidget);
    });

    testWidgets('a category searches within itself', (tester) async {
      await pumpScreen(
        tester,
        const CategoryScreen(categoryId: 'c1'),
        overrides: [
          categoriesProvider.overrideWith((ref) async => categoriesFixture),
          categoryQuizzesProvider('c1')
              .overrideWith((ref) async => Paged(items: [quiz('q1', title: 'Rivers of Africa')])),
          searchQuizzesProvider(
            'cap',
            categoryId: 'c1',
          ).overrideWith((ref) async => [quiz('q2', title: 'Capitals of Africa')]),
        ],
      );
      expect(find.text('Rivers of Africa'), findsOneWidget);
      await search(tester, 'cap');
      expect(find.text('Capitals of Africa'), findsOneWidget);
      expect(find.text('Rivers of Africa'), findsNothing);
    });
  });
}
