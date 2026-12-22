import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lamma/core/flags/feature_flags.dart';
import 'package:lamma/core/network/paged.dart';
import 'package:lamma/core/providers/core_providers.dart';
import 'package:lamma/core/router/routes.dart';
import 'package:lamma/features/discover/data/discover_repository.dart';
import 'package:lamma/features/monetization/data/subscription_repository.dart';
import 'package:lamma/features/party_packs/data/party_packs.dart';
import 'package:lamma/features/progress/data/progress_repository.dart';
import 'package:lamma/features/quiz/domain/quiz_card.dart';
import 'package:lamma/features/rooms/data/rooms_repository.dart';
import 'package:lamma/features/rooms/domain/room_models.dart';
import 'package:lamma/features/rooms/presentation/party_home.dart';
import 'package:lamma/features/rooms/presentation/room_code_input.dart';
import 'package:lamma/features/social/data/social_repository.dart';
import 'package:lamma/shared/widgets/widgets.dart';
import 'package:mocktail/mocktail.dart';

import '../../helpers/pump_screen.dart';
import '../../helpers/ui_fixtures.dart';

class _Rooms extends Mock implements RoomsRepository;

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
        room: Room(id: 'room9', code: '482913'),
      ),
    );
    when(() => rooms.mine()).thenAnswer((_) async => const []);
  });

  Future<NavLog> pumpHome(
    WidgetTester tester, {
    bool aflam = true,
    bool calls = true,
    List<QuizCard> premium = const [],
    bool open = true,
  }) => pumpScreen(
    tester,
    const CustomScrollView(slivers: [PartyHome()]),
    overrides: [
      roomsRepositoryProvider.overrideWithValue(rooms),
      premiumPicksProvider(formats: partyFormatsQuery).overrideWith((ref) async => premium),
      entitlementsProvider.overrideWith(
        (ref) async => Entitlements(capabilities: {Capability.premiumPacks: open}),
      ),
      myRoomsProvider.overrideWith((ref) async => const []),
      publicRoomsProvider.overrideWith((ref) async => const Paged(items: [])),
      dailyProvider.overrideWith((ref) async => dailyFixture),
      friendsProvider.overrideWith((ref) async => friendsFixture),
      friendRequestsProvider.overrideWith((ref) async => requestsFixture),
      flagProvider(FlagKeys.aflam).overrideWithValue(aflam),
      flagProvider(FlagKeys.voiceCalls).overrideWithValue(calls),
      flagProvider(FlagKeys.videoRooms).overrideWithValue(true),
    ],
  );

  LammaButton joinButton(WidgetTester tester) =>
      tester.widget<LammaButton>(find.byKey(const ValueKey('join-room')));

  group('premium packs', () {
    const pack = QuizCard(id: 'gold-1', title: 'Film quotes', isPremium: true, plays: 3);

    testWidgets('are on the party side, and a tap sets a party up with the pack', (tester) async {
      final nav = await pumpHome(tester, premium: const [pack]);
      expect(find.text('3 plays'), findsOneWidget);
      await tester.tap(find.text('Film quotes'));
      await settle(tester);
      expect(nav, [Routes.hostParty(quizId: 'gold-1')]);
    });

    testWidgets('stay closed to a plan that does not open them', (tester) async {
      final nav = await pumpHome(tester, premium: const [pack], open: false);
      await tester.tap(find.text('Film quotes'));
      await settle(tester);
      expect(nav, isEmpty);
    });

    testWidgets('no section while there are none', (tester) async {
      await pumpHome(tester);
      expect(find.text('Premium'), findsNothing);
    });
  });

  group('the code field', () {
    testWidgets('«Join» waits for six digits or an invite link', (tester) async {
      final nav = await pumpHome(tester);
      final field = find.byType(TextField);
      expect(joinButton(tester).onPressed, isNull);

      await tester.enterText(field, '48291');
      await tester.pump();
      expect(joinButton(tester).onPressed, isNull);

      await tester.enterText(field, '482913');
      await tester.pump();
      expect(joinButton(tester).onPressed, isNotNull);
      await tester.tap(find.byKey(const ValueKey('join-room')));
      await settle(tester);
      expect(nav.single, '/r/482913');
    });

    testWidgets('takes a number pad, folds Arabic digits and stops at six', (tester) async {
      await pumpHome(tester);
      final text = tester.widget<TextField>(find.byType(TextField));
      expect(text.keyboardType, TextInputType.number);
      await tester.enterText(find.byType(TextField), '٤٨٢9١٣77');
      await tester.pump();
      expect(text.controller!.text, '482913');
    });
  });

  group('roomJoinPath', () {
    test('a code of six digits, or a pasted room link with its invite', () {
      expect(roomJoinPath(' 482913 '), '/r/482913');
      expect(roomJoinPath('48291'), isNull);
      expect(roomJoinPath(''), isNull);
      expect(roomJoinPath('lamma://r/482913?i=INV1'), '/r/482913?i=INV1');
      expect(roomJoinPath('lamma://f/FRIEND1'), isNull);
      expect(roomJoinPath('https://elsewhere.example/r/482913'), isNull);
    });

    test('an old letter code still joins', () {
      expect(roomJoinPath('xq9bu4'), '/r/XQ9BU4');
    });
  });

  group('RoomCodeFormatter', () {
    const f = RoomCodeFormatter();
    TextEditingValue v(String t) => TextEditingValue(text: t);

    test('keeps digits only, six at most', () {
      expect(f.formatEditUpdate(v('12'), v('12a')).text, '12');
      expect(f.formatEditUpdate(v('123456'), v('1234567')).text, '123456');
    });

    test('lets a pasted link and a pasted old code through', () {
      const link = 'https://lamma.archeticto.com/r/482913?i=INV1';
      expect(f.formatEditUpdate(v(''), v(link)).text, link);
      expect(f.formatEditUpdate(v(''), v('xq9bu4')).text, 'XQ9BU4');
    });

    test('a letter typed one at a time is dropped', () {
      expect(f.formatEditUpdate(v('XQ9BU'), v('XQ9BU4')).text, '94');
    });
  });

  group('Aflam', () {
    testWidgets('a card of its own right after hosting a party', (tester) async {
      await pumpHome(tester);
      final aflam = find.byKey(const ValueKey('aflam-entry'));
      expect(aflam, findsOneWidget);
      expect(
        tester.getTopLeft(aflam).dy,
        greaterThan(tester.getTopLeft(find.text('Host a party')).dy),
      );
      expect(tester.getTopLeft(aflam).dy, lessThan(tester.getTopLeft(find.byType(TextField)).dy));
    });

    testWidgets('a tap makes a room that plays Aflam, with no quiz to pick', (tester) async {
      final nav = await pumpHome(tester);
      await tester.tap(find.byKey(const ValueKey('aflam-entry')));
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
              as Map<String, dynamic>;
      expect(settings, {'nextModeId': 'aflam', 'videoEnabled': true});
      expect(nav.single, '/room/room9');
    });

    testWidgets('no card while Aflam or calls are off', (tester) async {
      await pumpHome(tester, aflam: false);
      expect(find.byKey(const ValueKey('aflam-entry')), findsNothing);
    });

    testWidgets('no card while the server has no calls', (tester) async {
      await pumpHome(tester, calls: false);
      expect(find.byKey(const ValueKey('aflam-entry')), findsNothing);
    });
  });
}
