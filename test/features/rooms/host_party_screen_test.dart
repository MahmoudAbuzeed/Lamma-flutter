import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:lamma/core/flags/feature_flags.dart';
import 'package:lamma/core/network/api_exception.dart';
import 'package:lamma/core/network/error_envelope.dart';
import 'package:lamma/core/providers/core_providers.dart';
import 'package:lamma/core/router/routes.dart';
import 'package:lamma/core/theme/theme.dart';
import 'package:lamma/features/monetization/data/subscription_repository.dart';
import 'package:lamma/features/quiz/data/quiz_repository.dart';
import 'package:lamma/features/quiz/domain/quiz_card.dart';
import 'package:lamma/features/quiz/domain/quiz_detail.dart';
import 'package:lamma/features/quiz/domain/quiz_enums.dart';
import 'package:lamma/features/quiz/presentation/quiz_detail_screen.dart' show ModeChip;
import 'package:lamma/features/rooms/data/rooms_repository.dart';
import 'package:lamma/features/rooms/domain/room_models.dart';
import 'package:lamma/features/rooms/presentation/host_party_screen.dart';
import 'package:lamma/features/rooms/presentation/party_options.dart';
import 'package:lamma/shared/widgets/widgets.dart';
import 'package:mocktail/mocktail.dart';

import '../../helpers/fixtures.dart';
import '../../helpers/pump_screen.dart';

class _Rooms extends Mock implements RoomsRepository;

Widget _stressed(Widget child) => Builder(
  builder: (context) => MediaQuery(
    data: MediaQuery.of(context).copyWith(textScaler: const TextScaler.linear(1.3)),
    child: Align(
      alignment: Alignment.topCenter,
      child: SizedBox(width: 360, child: child),
    ),
  ),
);

QuizDetail _quiz(int items) => QuizDetail(
  card: QuizCard(
    id: 'q1',
    title: 'Egyptian films from a single frame',
    format: QuizFormat.classic,
    itemCount: items,
    plays: 420,
  ),
);

void main() {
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

  List<Object> stubs(int items, {bool publicRooms = true, QuizFormat? format}) => [
    roomsRepositoryProvider.overrideWithValue(rooms),
    entitlementsProvider.overrideWith((ref) async => const Entitlements()),
    modesProvider(format: 'CLASSIC').overrideWith(
      (ref) async => [officialMode('classic'), officialMode('party'), officialMode('speed-run')],
    ),
    modesProvider(format: 'MULTIPLE_CHOICE')
        .overrideWith((ref) async => [officialMode('classic'), officialMode('party')]),
    quizDetailProvider('q1').overrideWith(
      (ref) async => format == null
          ? _quiz(items)
          : QuizDetail(card: _quiz(items).card.copyWith(format: format)),
    ),
    if (!publicRooms) flagProvider(FlagKeys.publicRooms).overrideWithValue(false),
  ];

  Map<String, dynamic> created() =>
      verify(
            () => rooms.create(
              title: any(named: 'title'),
              lang: any(named: 'lang'),
              visibility: captureAny(named: 'visibility'),
              settings: captureAny(named: 'settings'),
            ),
          ).captured.last
          as Map<String, dynamic>;

  testWidgets(
    'a party is created around the table, with the count and the seconds the host chose',
    (tester) async {
      final nav = await pumpScreen(
        tester,
        const HostPartyScreen(quizId: 'q1'),
        overrides: stubs(20),
      );
      expect(find.text('Egyptian films from a single frame'), findsOneWidget);
      expect(find.text('Questions per game'), findsOneWidget);
      expect(find.text('Question timer'), findsOneWidget);
      expect(find.text('Who can join'), findsOneWidget);
      // The name is asked for up front; the room's other settings wait until asked for.
      expect(find.text('Room name'), findsOneWidget);
      expect(find.text('Allow joining mid-game'), findsNothing);

      await tester.tap(find.text('5'));
      await tester.tap(find.text('45s'));
      await tester.pump();
      await tester.tap(find.text('Create the party'));
      await settle(tester);
      final settings = created();
      expect(settings, {
        'maxPlayers': 8,
        'allowLateJoin': true,
        'videoEnabled': false,
        'nextQuizId': 'q1',
        'nextModeId': 'party',
        'nextPartyFlow': 'table',
        'nextHostPlays': true,
        'nextItemCount': 5,
        'nextItemSeconds': 45,
      });
      expect(nav, contains('/room/room1'));
    },
  );

  testWidgets('the host can have everyone type the answers', (tester) async {
    await pumpScreen(tester, const HostPartyScreen(quizId: 'q1'), overrides: stubs(20));
    expect(find.text('How to answer'), findsOneWidget);
    await tester.ensureVisible(find.text('Typing'));
    await tester.tap(find.text('Typing'));
    await tester.pump();
    await tester.tap(find.text('Create the party'));
    await settle(tester);
    expect(created()['nextAnswerWay'], 'typing');
  });

  group('the mode', () {
    ModeChip chip(WidgetTester tester, String name) =>
        tester.widget<ModeChip>(find.widgetWithText(ModeChip, name));

    testWidgets('is picked with the pack, with what it means, and the room opens on it', (
      tester,
    ) async {
      await pumpScreen(tester, const HostPartyScreen(quizId: 'q1'), overrides: stubs(20));
      expect(find.text('Game mode'), findsOneWidget);
      expect(chip(tester, 'party').selected, isTrue);
      // A party's level is nobody's: its timer is the host's own number.
      expect(find.byType(DifficultyPicker), findsNothing);

      await pick(tester, find.text('speed-run'));
      expect(chip(tester, 'speed-run').selected, isTrue);
      expect(find.textContaining('Speed wins'), findsOneWidget);
      // Speed plays at the host's seconds, never at a number of its own.
      expect(find.text('30 seconds for each question.'), findsOneWidget);
      await pick(tester, find.text('45s'));
      expect(find.text('45 seconds for each question.'), findsOneWidget);
      expect(find.byType(DifficultyPicker), findsOneWidget);

      await tester.tap(find.text('Create the party'));
      await settle(tester);
      final settings = created();
      expect(settings['nextModeId'], 'speed-run');
      expect(settings['nextItemSeconds'], 45);
      expect(settings['nextDifficulty'], 'MEDIUM');
    });

    testWidgets('classic has no seconds to set', (tester) async {
      await pumpScreen(tester, const HostPartyScreen(quizId: 'q1'), overrides: stubs(20));
      await pick(tester, find.text('classic'));
      expect(find.byType(ItemSecondsOption), findsNothing);
      expect(find.byType(ItemCountOption), findsOneWidget);
    });

    testWidgets('opens on the one the quiz page named', (tester) async {
      await pumpScreen(
        tester,
        const HostPartyScreen(quizId: 'q1', modeRef: 'speed-run'),
        overrides: stubs(20),
      );
      expect(chip(tester, 'speed-run').selected, isTrue);
    });

    Future<void> changePack(WidgetTester tester, QuizFormat format) async {
      final card = QuizCard(id: 'q2', title: 'Another pack', format: format, itemCount: 12);
      await pumpScreen(
        tester,
        const HostPartyScreen(quizId: 'q1', modeRef: 'speed-run'),
        overrides: [
          ...stubs(20),
          quizDetailProvider('q2').overrideWith((ref) async => QuizDetail(card: card)),
        ],
      );
      await tester.tap(find.text('Egyptian films from a single frame'));
      await settle(tester);
      GoRouter.of(tester.element(find.textContaining('stub:'))).pop(card);
      await settle(tester);
      expect(find.text('Another pack'), findsOneWidget);
    }

    testWidgets('stays when the pack changes to one that has it', (tester) async {
      await changePack(tester, QuizFormat.classic);
      expect(chip(tester, 'speed-run').selected, isTrue);
    });

    testWidgets('gives way to a party when the new pack does not have it', (tester) async {
      await changePack(tester, QuizFormat.multipleChoice);
      expect(chip(tester, 'party').selected, isTrue);
      await tester.tap(find.text('Create the party'));
      await settle(tester);
      expect(created()['nextModeId'], 'party');
    });

    testWidgets('Teams is offered only while the server has it on', (tester) async {
      final teams = officialMode('teams', formats: ['CLASSIC']);
      List<Object> withTeams({required bool on}) => [
        ...stubs(20),
        flagProvider(FlagKeys.teamPlay).overrideWithValue(on),
        modesRepositoryProvider.overrideWithValue(FakeModes([teams])),
      ];
      await pumpScreen(
        tester,
        const HostPartyScreen(quizId: 'q1'),
        overrides: withTeams(on: false),
      );
      expect(find.text('teams'), findsNothing);
      await tester.pumpWidget(const SizedBox());
      await pumpScreen(tester, const HostPartyScreen(quizId: 'q1'), overrides: withTeams(on: true));
      await pick(tester, find.text('teams'));
      expect(find.textContaining('the captain locks one answer'), findsOneWidget);
      await tester.tap(find.text('Create the party'));
      await settle(tester);
      expect(created()['nextModeId'], 'teams');
    });
  });

  group('playing the pack alone', () {
    testWidgets('needs no room, and a party gives way to a mode for one', (tester) async {
      final nav = await pumpScreen(
        tester,
        const HostPartyScreen(quizId: 'q1'),
        overrides: stubs(20),
      );
      await tester.tap(find.text('Play solo'));
      await settle(tester);
      expect(nav.single, startsWith('/quiz/q1/play?mode=classic'));
    });

    testWidgets('keeps a mode one can play', (tester) async {
      final nav = await pumpScreen(
        tester,
        const HostPartyScreen(quizId: 'q1', modeRef: 'speed-run'),
        overrides: stubs(20),
      );
      await tester.tap(find.text('Play solo'));
      await settle(tester);
      expect(nav.single, startsWith('/quiz/q1/play?mode=speed-run'));
    });

    testWidgets('is the way in for a pack no party plays', (tester) async {
      final nav = await pumpScreen(
        tester,
        const HostPartyScreen(quizId: 'q1'),
        overrides: stubs(20, format: QuizFormat.map),
      );
      await tester.tap(find.text('Play solo'));
      await settle(tester);
      expect(nav.single, startsWith('/quiz/q1/play'));
    });
  });

  testWidgets('a quiz a party cannot play is named and not hosted', (tester) async {
    await pumpScreen(
      tester,
      const HostPartyScreen(quizId: 'q1'),
      overrides: stubs(20, format: QuizFormat.map),
    );
    expect(
      find.text('This quiz is played solo only. Pick a question quiz for the party.'),
      findsOneWidget,
    );
    expect(
      tester.widget<LammaButton>(find.widgetWithText(LammaButton, 'Create the party')).onPressed,
      isNull,
    );
  });

  testWidgets('ten questions and thirty seconds unless the host says otherwise', (tester) async {
    await pumpScreen(tester, const HostPartyScreen(quizId: 'q1'), overrides: stubs(20));
    await tester.tap(find.text('Create the party'));
    await settle(tester);
    final settings = created();
    expect(settings['nextItemCount'], 10);
    expect(settings['nextItemSeconds'], 30);
  });

  testWidgets('a count the quiz cannot fill is greyed out, and a short quiz plays whole', (
    tester,
  ) async {
    await pumpScreen(tester, const HostPartyScreen(quizId: 'q1'), overrides: stubs(8));
    expect(find.text('This quiz has 8 questions'), findsOneWidget);
    final counts = tester.widget<PartySegments<int?>>(find.byType(PartySegments<int?>));
    expect(counts.disabled, {10, 15, 20});
    expect(counts.selected, isNull);
    await tester.tap(find.text('15'), warnIfMissed: false);
    await tester.pump();
    expect(tester.widget<PartySegments<int?>>(find.byType(PartySegments<int?>)).selected, isNull);
    await tester.tap(find.text('Create the party'));
    await settle(tester);
    expect(created(), isNot(contains('nextItemCount')));
  });

  testWidgets('a count equal to the quiz is the whole quiz', (tester) async {
    await pumpScreen(tester, const HostPartyScreen(quizId: 'q1'), overrides: stubs(10));
    expect(find.text('This quiz has 10 questions'), findsOneWidget);
    expect(tester.widget<PartySegments<int?>>(find.byType(PartySegments<int?>)).selected, isNull);
    await tester.tap(find.text('Create the party'));
    await settle(tester);
    expect(created(), isNot(contains('nextItemCount')));
  });

  testWidgets('a public party is audio-only and says who can join', (tester) async {
    await pumpScreen(tester, const HostPartyScreen(quizId: 'q1'), overrides: stubs(20));
    expect(find.text('Only people with the code or an invitation can join'), findsOneWidget);
    await tester.tap(find.text('Public'));
    await tester.pump();
    expect(find.text('Anyone can find the room and join'), findsOneWidget);
    await tester.tap(find.text('Create the party'));
    await settle(tester);
    final captured = verify(
      () => rooms.create(
        title: any(named: 'title'),
        lang: any(named: 'lang'),
        visibility: captureAny(named: 'visibility'),
        settings: captureAny(named: 'settings'),
      ),
    ).captured;
    expect(captured.first, 'PUBLIC');
    expect((captured.last as Map)['videoEnabled'], isFalse);
  });

  testWidgets('without public rooms there is nothing to choose about joining', (tester) async {
    await pumpScreen(
      tester,
      const HostPartyScreen(quizId: 'q1'),
      overrides: stubs(20, publicRooms: false),
    );
    expect(find.text('Who can join'), findsNothing);
  });

  testWidgets('a room can be made to stay, under its name or its owner’s', (tester) async {
    when(() => rooms.pin(any(), title: any(named: 'title')))
        .thenAnswer((_) async => const RoomState(room: Room(id: 'room1')));
    final nav = await pumpScreen(tester, const HostPartyScreen(quizId: 'q1'), overrides: stubs(20));
    await tester.tap(find.byKey(const ValueKey('pin-new-room')));
    await settle(tester);
    await tester.tap(find.text('Create the party'));
    await settle(tester);
    verify(() => rooms.pin('room1', title: 'Mona Adel’s room')).called(1);
    expect(nav, [Routes.room('room1')]);
  });

  testWidgets('a room that could not be pinned is opened all the same', (tester) async {
    when(() => rooms.pin(any(), title: any(named: 'title'))).thenThrow(
      const ApiHttpError(
        ErrorEnvelope(statusCode: 409, code: 'PINNED_ROOMS_LIMIT', message: 'Three at most.'),
      ),
    );
    final nav = await pumpScreen(tester, const HostPartyScreen(quizId: 'q1'), overrides: stubs(20));
    await tester.enterText(find.byType(TextField), 'Crew');
    await tester.tap(find.byKey(const ValueKey('pin-new-room')));
    await settle(tester);
    await tester.tap(find.text('Create the party'));
    await settle(tester);
    verify(() => rooms.pin('room1', title: 'Crew')).called(1);
    expect(nav, [Routes.room('room1')]);
  });

  testWidgets('the room has a name, and more options hold its size and late joining', (
    tester,
  ) async {
    await pumpScreen(tester, const HostPartyScreen(quizId: 'q1'), overrides: stubs(20));
    await scrollTo(tester, find.text('More options'));
    await tester.tap(find.text('More options'));
    await settle(tester);
    expect(find.text('Room name'), findsOneWidget);
    expect(tester.widget<Slider>(find.byType(Slider)).max, 8);
    await tester.enterText(find.byType(TextField), 'Friday night');
    await tester.tap(find.text('Create the party'));
    await settle(tester);
    final captured = verify(
      () => rooms.create(
        title: captureAny(named: 'title'),
        lang: any(named: 'lang'),
        visibility: any(named: 'visibility'),
        settings: any(named: 'settings'),
      ),
    ).captured;
    expect(captured.single, 'Friday night');
  });

  testWidgets('with no quiz yet, the first thing to do is pick one', (tester) async {
    final nav = await pumpScreen(tester, const HostPartyScreen(), overrides: stubs(20));
    final create = tester.widget<LammaButton>(find.widgetWithText(LammaButton, 'Create the party'));
    expect(create.onPressed, isNull);
    await tester.tap(find.text('Pick a quiz'));
    await settle(tester);
    expect(nav, ['/room/pick-quiz?party=1']);
  });

  for (final locale in [en, arEG]) {
    testWidgets('fits a narrow phone at a large text size (${locale.toLanguageTag()})', (
      tester,
    ) async {
      await pumpScreen(
        tester,
        _stressed(const HostPartyScreen(quizId: 'q1')),
        locale: locale,
        overrides: stubs(12),
      );
      expect(tester.takeException(), isNull);
      await scrollTo(tester, find.byIcon(LammaIcons.tune));
      await tester.tap(find.byIcon(LammaIcons.tune));
      await settle(tester);
      expect(tester.takeException(), isNull);
      expectNoEmojiText(tester);
    });
  }

  group('the counts a host is offered', () {
    test('a new party plays ten, or the whole quiz when it is shorter', () {
      expect(ItemCountOption.initial(20), 10);
      expect(ItemCountOption.initial(10), 10);
      expect(ItemCountOption.initial(9), isNull);
      expect(ItemCountOption.initial(0), isNull);
    });

    test('a count the quiz cannot exceed means the whole quiz', () {
      expect(ItemCountOption.within(5, 12), 5);
      expect(ItemCountOption.within(12, 12), isNull);
      expect(ItemCountOption.within(15, 12), isNull);
      expect(ItemCountOption.within(null, 12), isNull);
      // Until the quiz has loaded the choice stands.
      expect(ItemCountOption.within(15, 0), 15);
    });
  });
}
