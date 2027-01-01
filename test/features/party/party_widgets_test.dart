import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lamma/core/network/paged.dart';
import 'package:lamma/core/theme/theme.dart';
import 'package:lamma/features/discover/data/discover_repository.dart';
import 'package:lamma/features/match/presentation/party/party_judge_view.dart';
import 'package:lamma/features/match/presentation/party/party_parts.dart';
import 'package:lamma/features/match/presentation/party/wager_grid.dart';
import 'package:lamma/features/monetization/data/subscription_repository.dart';
import 'package:lamma/features/quiz/domain/quiz_card.dart';
import 'package:lamma/features/rooms/data/rooms_repository.dart';
import 'package:lamma/features/rooms/domain/room_models.dart';
import 'package:lamma/features/rooms/presentation/create_room_screen.dart';
import 'package:lamma/features/rooms/presentation/invite_friends_sheet.dart';
import 'package:lamma/features/rooms/presentation/quiz_picker_screen.dart';
import 'package:lamma/features/social/data/social_repository.dart';
import 'package:lamma/shared/motion/motion.dart';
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
  group('WagerGrid', () {
    Color fillOf(WidgetTester tester, int value) {
      final box = tester.widget<Container>(
        find.descendant(of: find.byKey(ValueKey('wager-$value')), matching: find.byType(Container)),
      );
      return (box.decoration! as ShapeDecoration).color!;
    }

    for (final locale in [en, arEG]) {
      testWidgets('20 values sit in rows of five, left to right (${locale.toLanguageTag()})', (
        tester,
      ) async {
        final picked = <int>[];
        await pumpScreen(
          tester,
          _stressed(
            _page(
              WagerGrid(
                count: 20,
                used: const [3, 7, 9],
                outcomes: const {3: true, 7: false},
                chosen: 5,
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
        final first = tester.getCenter(find.text('1'));
        final fifth = tester.getCenter(find.text('5'));
        final sixth = tester.getCenter(find.text('6'));
        expect(fifth.dy, first.dy);
        expect(fifth.dx, greaterThan(first.dx));
        expect(sixth.dy, greaterThan(first.dy));
        expect(sixth.dx, first.dx);

        const c = LammaColors.light;
        // Spent values are pale, so only the chosen one is solid.
        expect(fillOf(tester, 3), c.correctSoft);
        expect(fillOf(tester, 7), c.wrongSoft);
        expect(fillOf(tester, 9), c.surfaceRaised);
        expect(fillOf(tester, 5), c.saffron);
        expect(fillOf(tester, 4), c.surface);

        await tester.tap(find.text('4'));
        for (final spent in ['3', '7', '9']) {
          await tester.tap(find.text(spent), warnIfMissed: false);
        }
        expect(picked, [4]);
      });
    }

    testWidgets('a count that does not fill its last row keeps the columns', (tester) async {
      await pumpScreen(
        tester,
        _stressed(
          _page(
            WagerGrid(
              count: 12,
              used: const [],
              outcomes: const {},
              chosen: null,
              enabled: true,
              onPick: (_) {},
            ),
          ),
        ),
      );
      expect(tester.takeException(), isNull);
      expect(find.text('13'), findsNothing);
      expect(tester.getCenter(find.text('11')).dx, tester.getCenter(find.text('1')).dx);
      expect(tester.getCenter(find.text('12')).dx, tester.getCenter(find.text('2')).dx);
    });

    testWidgets('twenty values fit in rows of five, every one tappable', (tester) async {
      final picked = <int>[];
      await pumpScreen(
        tester,
        _stressed(
          _page(
            WagerGrid(
              count: 20,
              used: const [1],
              outcomes: const {1: true},
              chosen: null,
              enabled: true,
              onPick: picked.add,
            ),
          ),
        ),
      );
      expect(tester.takeException(), isNull);
      expect(find.byType(ListView), findsNothing);
      await tester.tap(find.text('2'));
      await tester.tap(find.text('20'));
      expect(picked, [2, 20]);
    });

    testWidgets('while an answer is going out nothing can be picked', (tester) async {
      final picked = <int>[];
      await pumpScreen(
        tester,
        _stressed(
          _page(
            WagerGrid(
              count: 5,
              used: const [],
              outcomes: const {},
              chosen: 2,
              enabled: false,
              onPick: picked.add,
            ),
          ),
        ),
      );
      await tester.tap(find.text('3'), warnIfMissed: false);
      await tester.tap(find.text('2'), warnIfMissed: false);
      expect(picked, isEmpty);
    });

    testWidgets('the card names the grid and explains it', (tester) async {
      await pumpScreen(
        tester,
        _stressed(
          _page(
            WagerCard(
              hint: 'Pick a number you haven’t played yet',
              grid: WagerGrid(
                count: 5,
                used: const [],
                outcomes: const {},
                chosen: null,
                enabled: true,
                onPick: (_) {},
              ),
            ),
          ),
        ),
      );
      expect(find.text('Confidence points'), findsOneWidget);
      expect(find.text('Pick a number you haven’t played yet'), findsOneWidget);
      await tester.tap(find.byTooltip('Confidence points'));
      await settle(tester);
      expect(find.textContaining('Each number can be played once'), findsOneWidget);
    });
  });

  group('VerdictSwitch', () {
    for (final locale in [en, arEG]) {
      testWidgets('wrong sits left of right and any tap flips it (${locale.toLanguageTag()})', (
        tester,
      ) async {
        final calls = <bool>[];
        await pumpScreen(
          tester,
          _stressed(_page(Center(child: VerdictSwitch(correct: false, onChanged: calls.add)))),
          locale: locale,
        );
        final box = tester.getRect(find.byType(VerdictSwitch));
        final wrong = find.byIcon(LammaIcons.close).first;
        final right = find.byIcon(LammaIcons.check).first;
        expect(tester.getCenter(wrong).dx, lessThan(tester.getCenter(right).dx));
        expect(tester.getSize(find.byType(VerdictSwitch)).height, greaterThanOrEqualTo(44));
        expect(
          tester.getSemantics(find.byType(VerdictSwitch)),
          matchesSemantics(
            label: locale == en ? 'Mark correct' : 'احسبها صح',
            hasToggledState: true,
            hasTapAction: true,
          ),
        );

        await tester.tapAt(box.centerLeft + const Offset(12, 0));
        await settle(tester);
        expect(calls, [true], reason: 'a toggle flips wherever it is tapped');
      });
    }

    testWidgets('the thumb follows a drag and lands on the side it is let go on', (tester) async {
      var correct = true;
      final calls = <bool>[];
      await pumpScreen(
        tester,
        _page(
          Center(
            child: StatefulBuilder(
              builder: (context, setState) => VerdictSwitch(
                correct: correct,
                onChanged: (v) {
                  calls.add(v);
                  setState(() => correct = v);
                },
              ),
            ),
          ),
        ),
        motion: MotionScale.full,
      );
      final box = tester.getRect(find.byType(VerdictSwitch));
      final drag = await tester.startGesture(box.centerRight - const Offset(20, 0));
      for (var i = 0; i < 6; i++) {
        await drag.moveBy(const Offset(-10, 0));
        await tester.pump(const Duration(milliseconds: 16));
      }
      await tester.pump(const Duration(milliseconds: 300));
      await drag.up();
      await settle(tester);
      expect(calls, [false]);

      // A short drag that ends on its own side changes nothing.
      final nudge = await tester.startGesture(box.centerLeft + const Offset(20, 0));
      await nudge.moveBy(const Offset(10, 0));
      await nudge.moveBy(const Offset(12, 0));
      await tester.pump(const Duration(milliseconds: 300));
      await nudge.up();
      await settle(tester);
      expect(calls, [false]);
    });
  });

  group('small parts', () {
    testWidgets('dots stand still without decorative motion and breathe with it', (tester) async {
      await pumpScreen(tester, _page(const Center(child: ThinkingDots())));
      expect(tester.hasRunningAnimations, isFalse);
      expect(find.bySemanticsLabel('Still thinking'), findsOneWidget);

      await pumpScreen(
        tester,
        _page(const Center(child: ThinkingDots())),
        motion: MotionScale.full,
      );
      expect(tester.hasRunningAnimations, isTrue);
      await tester.pump(const Duration(milliseconds: 400));
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('a value badge shows the number, or a question mark until it is known', (
      tester,
    ) async {
      await pumpScreen(
        tester,
        _page(const Row(children: [ValueBadge(value: 12), ValueBadge(value: null)])),
      );
      expect(find.text('12'), findsOneWidget);
      expect(find.text('?'), findsOneWidget);
    });

    testWidgets('the first three places get a medal, the rest their number', (tester) async {
      await pumpScreen(
        tester,
        _page(
          const Row(children: [PlaceMedal(place: 1), PlaceMedal(place: 3), PlaceMedal(place: 4)]),
        ),
      );
      expect(find.text('4'), findsOneWidget);
      expect(find.text('1'), findsNothing);
      expectNoEmojiText(tester);
    });

    testWidgets('the host wears the crown', (tester) async {
      await pumpScreen(
        tester,
        _page(
          const Row(
            children: [
              PlayerFace(userId: null, name: 'Mona', host: true),
              PlayerFace(userId: null, name: 'Omar'),
            ],
          ),
        ),
      );
      expect(find.bySemanticsLabel('Host'), findsOneWidget);
      expectNoEmojiText(tester);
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
      expect(find.text('Up to 8 players'), findsOneWidget);
      expect(find.textContaining('plan'), findsNothing, reason: 'nothing can be bought');
      expect(find.text('No limit'), findsNothing);
    });

    testWidgets('no limit as a launch perk is offered to a free host and says it is free for now', (
      tester,
    ) async {
      await pumpScreen(
        tester,
        const CreateRoomScreen(),
        overrides: [
          roomsRepositoryProvider.overrideWithValue(rooms),
          entitlementsProvider.overrideWith(
            (ref) async => const Entitlements(maxPlayers: null, launchPerks: ['biggerRooms']),
          ),
        ],
      );
      expect(find.text('Launch gift: no player limit, free for now'), findsOneWidget);
      expect(find.textContaining('Up to'), findsNothing);
      expect(tester.widget<Slider>(find.byType(Slider)).max, 13);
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
      expect(find.textContaining('Up to'), findsNothing);
      expect(find.textContaining('Launch gift'), findsNothing, reason: 'a subscriber owns it');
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
