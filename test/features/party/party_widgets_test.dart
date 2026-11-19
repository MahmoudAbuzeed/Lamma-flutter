import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lamma/core/network/paged.dart';
import 'package:lamma/features/discover/data/discover_repository.dart';
import 'package:lamma/features/match/domain/match_models.dart';
import 'package:lamma/features/match/presentation/party_widgets.dart';
import 'package:lamma/features/monetization/data/subscription_repository.dart';
import 'package:lamma/features/quiz/domain/quiz_card.dart';
import 'package:lamma/features/rooms/data/rooms_repository.dart';
import 'package:lamma/features/rooms/domain/room_models.dart';
import 'package:lamma/features/rooms/presentation/create_room_screen.dart';
import 'package:lamma/features/rooms/presentation/invite_friends_sheet.dart';
import 'package:lamma/features/rooms/presentation/quiz_picker_screen.dart';
import 'package:lamma/features/social/data/social_repository.dart';
import 'package:lamma/shared/widgets/lamma_progress_bar.dart';
import 'package:mocktail/mocktail.dart';

import '../../helpers/pump_screen.dart';
import '../../helpers/ui_fixtures.dart';

class _Rooms extends Mock implements RoomsRepository;

/// Narrow phone width and 1.3× text.
Widget _stressed(Widget child) => Builder(
  builder: (context) => MediaQuery(
    data: MediaQuery.of(context).copyWith(textScaler: const TextScaler.linear(1.3)),
    child: Align(
      alignment: Alignment.topCenter,
      child: SizedBox(width: 360, child: child),
    ),
  ),
);

Widget _page(Widget child) => Material(type: MaterialType.transparency, child: child);

void main() {
  group('ConfidencePicker', () {
    for (final locale in [en, arEG]) {
      testWidgets('20 values fit and spent ones are disabled (${locale.toLanguageTag()})', (
        tester,
      ) async {
        final picked = <int>[];
        await pumpScreen(
          tester,
          _stressed(
            _page(
              ConfidencePicker(
                count: 20,
                used: const [2, 4],
                picked: null,
                enabled: true,
                onPick: picked.add,
              ),
            ),
          ),
          locale: locale,
        );
        expect(tester.takeException(), isNull);
        for (var v = 1; v <= 20; v++) {
          expect(find.text('$v'), findsOneWidget);
        }
        await tester.tap(find.text('2'));
        await tester.tap(find.text('3'));
        await settle(tester);
        expect(picked, [3]);
      });
    }

    testWidgets('a chosen value shows what the player is playing for', (tester) async {
      await pumpScreen(
        tester,
        _page(
          ConfidencePicker(count: 5, used: const [], picked: 4, enabled: false, onPick: (_) {}),
        ),
      );
      expect(find.text('Playing for 4'), findsOneWidget);
    });
  });

  group('PartyReviewBody', () {
    List<Widget> rows({VoidCallback? onFlip}) => [
      ReviewRow(name: 'Omar', answer: 'Cairo', isCorrect: true, points: 3, onFlip: onFlip),
      ReviewRow(name: 'Salma', answer: 'No answer', isCorrect: false, points: 0, onFlip: onFlip),
      ReviewRow(name: 'Hana', answer: 'Giza', isCorrect: false, points: -2, onFlip: onFlip),
    ];

    testWidgets('the referee sees every answer, can flip one and moves on', (tester) async {
      var flips = 0;
      var next = 0;
      await pumpScreen(
        tester,
        _stressed(
          _page(
            PartyReviewBody(
              correctCard: const Text('Cairo'),
              rows: rows(onFlip: () => flips++),
              isHost: true,
              onNext: () => next++,
            ),
          ),
        ),
      );
      expect(tester.takeException(), isNull);
      expect(find.text('Omar'), findsOneWidget);
      expect(find.text('+3'), findsOneWidget);
      expect(find.text('-2'), findsOneWidget);
      expect(find.text('No answer'), findsOneWidget);
      await tester.tap(find.byTooltip('Flip verdict').first);
      await tester.tap(find.text('Next'));
      await settle(tester);
      expect(flips, 1);
      expect(next, 1);
    });

    testWidgets('players wait for the host', (tester) async {
      await pumpScreen(
        tester,
        _page(
          PartyReviewBody(
            correctCard: const Text('Cairo'),
            rows: rows(),
            isHost: false,
            onNext: () {},
          ),
        ),
      );
      expect(find.text('The host is reviewing the answers…'), findsOneWidget);
      expect(find.byTooltip('Flip verdict'), findsNothing);
      expect(find.text('Next'), findsNothing);
    });
  });

  group('Finale', () {
    const finale = FinaleState(tally: {'EASY': 1, 'MEDIUM': 0, 'HARD': 2}, voted: 3, total: 4);

    testWidgets('players vote a difficulty and see the tally', (tester) async {
      final votes = <String>[];
      await pumpScreen(
        tester,
        _stressed(
          _page(
            FinaleVoteBody(
              finale: finale,
              myVote: null,
              isHost: false,
              onVote: votes.add,
              onNext: () {},
            ),
          ),
        ),
        locale: arEG,
      );
      expect(tester.takeException(), isNull);
      expect(find.byType(LammaProgressBar), findsNWidgets(3));
      await pumpScreen(
        tester,
        _page(
          FinaleVoteBody(
            finale: finale,
            myVote: null,
            isHost: false,
            onVote: votes.add,
            onNext: () {},
          ),
        ),
      );
      expect(find.text('3 of 4 voted'), findsOneWidget);
      await tester.tap(find.text('Hard'));
      await settle(tester);
      expect(votes, ['HARD']);
      expect(find.text('Close the vote'), findsNothing);
    });

    testWidgets('the referee closes the vote', (tester) async {
      var next = 0;
      await pumpScreen(
        tester,
        _page(
          FinaleVoteBody(
            finale: finale,
            myVote: null,
            isHost: true,
            onVote: (_) => fail('the referee does not vote'),
            onNext: () => next++,
          ),
        ),
      );
      await tester.tap(find.text('Hard'));
      await scrollTo(tester, find.text('Close the vote'));
      await tester.tap(find.text('Close the vote'));
      await settle(tester);
      expect(next, 1);
    });

    testWidgets('a player locks a bet up to the larger of score and item count', (tester) async {
      final bets = <int>[];
      await pumpScreen(
        tester,
        _stressed(
          _page(
            FinaleWagerBody(
              difficulty: 'HARD',
              max: 12,
              score: 12,
              bet: null,
              isHost: false,
              onWager: bets.add,
              onNext: () {},
            ),
          ),
        ),
      );
      expect(tester.takeException(), isNull);
      expect(find.text('12'), findsOneWidget);
      await scrollTo(tester, find.text('Lock it in'));
      await tester.tap(find.text('Lock it in'));
      await settle(tester);
      expect(bets, [0]);
    });

    testWidgets('a locked bet is shown instead of the slider', (tester) async {
      await pumpScreen(
        tester,
        _page(
          FinaleWagerBody(
            difficulty: 'EASY',
            max: 5,
            score: 3,
            bet: 4,
            isHost: false,
            onWager: (_) {},
            onNext: () {},
          ),
        ),
      );
      expect(find.text('Bet locked: 4'), findsOneWidget);
      expect(find.byType(Slider), findsNothing);
    });
  });

  group('CreateRoomScreen', () {
    late _Rooms rooms;

    setUp(() {
      rooms = _Rooms();
      when(
        () => rooms.create(
          title: any(named: 'title'),
          lang: any(named: 'lang'),
          visibility: any(named: 'visibility'),
          settings: any(named: 'settings'),
        ),
      ).thenAnswer(
        (_) async => const RoomState(
          room: Room(id: 'room1', code: 'ABCD'),
        ),
      );
      when(() => rooms.mine()).thenAnswer((_) async => const []);
    });

    testWidgets('creates a private room and opens its lobby', (tester) async {
      final nav = await pumpScreen(
        tester,
        const CreateRoomScreen(),
        overrides: [
          roomsRepositoryProvider.overrideWithValue(rooms),
          entitlementsProvider.overrideWith((ref) async => const Entitlements()),
        ],
      );
      expect(find.text('Only people with the code or an invitation can join'), findsOneWidget);
      await tester.enterText(find.byType(TextField), 'Friday night');
      await tester.tap(find.text('Create the party'));
      await settle(tester);
      final captured = verify(
        () => rooms.create(
          title: captureAny(named: 'title'),
          lang: any(named: 'lang'),
          visibility: captureAny(named: 'visibility'),
          settings: captureAny(named: 'settings'),
        ),
      ).captured;
      expect(captured[0], 'Friday night');
      expect(captured[1], 'PRIVATE');
      expect((captured[2] as Map)['maxPlayers'], 8);
      expect(nav, contains('/room/room1'));
    });

    testWidgets('a plan with a limit stops the size picker there', (tester) async {
      await pumpScreen(
        tester,
        const CreateRoomScreen(),
        overrides: [
          roomsRepositoryProvider.overrideWithValue(rooms),
          entitlementsProvider.overrideWith((ref) async => const Entitlements()),
        ],
      );
      expect(tester.widget<Slider>(find.byType(Slider)).max, 8);
      expect(find.text('Your plan allows up to 8 players'), findsOneWidget);
      expect(find.text('No limit'), findsNothing);
    });

    testWidgets('a plan with no limit opens a room with no limit, audio-only', (tester) async {
      await pumpScreen(
        tester,
        const CreateRoomScreen(),
        overrides: [
          roomsRepositoryProvider.overrideWithValue(rooms),
          entitlementsProvider.overrideWith(
            (ref) async => const Entitlements(planSlug: 'pro', maxPlayers: null),
          ),
        ],
      );
      expect(find.textContaining('Your plan allows'), findsNothing);
      expect(tester.widget<Slider>(find.byType(Slider)).max, 13);
      expect(find.text('8'), findsOneWidget);
      expect(find.text('Rooms with no player limit are audio-only'), findsNothing);

      await tester.drag(find.byType(Slider), const Offset(600, 0));
      await settle(tester);
      expect(tester.takeException(), isNull);
      expect(find.text('No limit'), findsOneWidget);
      expect(find.text('Rooms with no player limit are audio-only'), findsOneWidget);

      await tester.tap(find.text('Create the party'));
      await settle(tester);
      final settings =
          verify(
                () => rooms.create(
                  title: any(named: 'title'),
                  lang: any(named: 'lang'),
                  visibility: any(named: 'visibility'),
                  settings: captureAny(named: 'settings'),
                ),
              ).captured.single
              as Map;
      expect(settings.containsKey('maxPlayers'), isTrue);
      expect(settings['maxPlayers'], isNull);
      expect(settings['videoEnabled'], isFalse);
    });

    testWidgets('a public room is audio-only', (tester) async {
      await pumpScreen(
        tester,
        _stressed(const CreateRoomScreen()),
        overrides: [
          roomsRepositoryProvider.overrideWithValue(rooms),
          entitlementsProvider.overrideWith((ref) async => const Entitlements()),
        ],
      );
      await tester.tap(find.text('Public'));
      await settle(tester);
      expect(tester.takeException(), isNull);
      expect(find.text('Anyone can find the room and join'), findsOneWidget);
      expect(find.text('Public rooms are audio-only'), findsOneWidget);
    });
  });

  testWidgets('the quiz picker goes from a category to one of its quizzes', (tester) async {
    QuizCard? picked;
    await pumpScreen(
      tester,
      _page(QuizPickerBody(onPick: (c) => picked = c)),
      overrides: [
        categoriesProvider.overrideWith((ref) async => categoriesFixture),
        categoryQuizzesProvider('c1')
            .overrideWith((ref) async => Paged(items: [quiz('q1', title: 'Capitals of Africa')])),
      ],
    );
    await tester.tap(find.text('Geography'));
    await settle(tester);
    await tester.tap(find.text('Capitals of Africa'));
    await settle(tester);
    expect(picked?.id, 'q1');
  });

  group('InviteFriendsBody', () {
    testWidgets('invites a friend in the app and shows how it was delivered', (tester) async {
      final asked = <String>[];
      await pumpScreen(
        tester,
        _stressed(
          _page(
            InviteFriendsBody(
              roomId: 'r1',
              onInvite: (id) async {
                asked.add(id);
                return const RoomInvite(code: 'INV', link: 'x', delivery: 'socket');
              },
            ),
          ),
        ),
        overrides: [friendsProvider.overrideWith((ref) async => friendsFixture)],
      );
      expect(tester.takeException(), isNull);
      expect(find.text('WhatsApp'), findsOneWidget);
      expect(find.text('Share link'), findsOneWidget);
      expect(find.text('Omar'), findsOneWidget);
      expect(find.text('Salma'), findsOneWidget);
      await tester.tap(find.text('Invite').first);
      await settle(tester);
      expect(asked, ['f1']);
      expect(find.text('Delivered'), findsOneWidget);
    });

    testWidgets('a failed invite can be retried', (tester) async {
      await pumpScreen(
        tester,
        _page(InviteFriendsBody(roomId: 'r1', onInvite: (_) async => null)),
        overrides: [friendsProvider.overrideWith((ref) async => friendsFixture)],
      );
      await tester.tap(find.text('Invite').first);
      await settle(tester);
      expect(find.text('Try again'), findsOneWidget);
    });

    testWidgets('a guest is asked to sign in', (tester) async {
      await pumpScreen(
        tester,
        _page(InviteFriendsBody(roomId: 'r1', onInvite: (_) async => null)),
        auth: guestAuth(),
      );
      expect(find.text('Save your progress'), findsOneWidget);
      expect(find.text('Omar'), findsNothing);
    });
  });
}
