import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:lamma/core/flags/feature_flags.dart';
import 'package:lamma/core/network/paged.dart';
import 'package:lamma/core/providers/core_providers.dart';
import 'package:lamma/core/router/routes.dart';
import 'package:lamma/features/discover/data/discover_repository.dart';
import 'package:lamma/features/monetization/data/subscription_repository.dart';
import 'package:lamma/features/nearby/data/nearby_radio.dart';
import 'package:lamma/features/nearby/presentation/nearby_rooms_sheet.dart';
import 'package:lamma/features/party_packs/data/party_packs.dart';
import 'package:lamma/features/progress/data/progress_repository.dart';
import 'package:lamma/features/quiz/domain/quiz_card.dart';
import 'package:lamma/features/rooms/data/pending_invites.dart';
import 'package:lamma/features/rooms/data/rooms_repository.dart';
import 'package:lamma/features/rooms/domain/room_models.dart';
import 'package:lamma/features/rooms/presentation/party_hero.dart';
import 'package:lamma/features/rooms/presentation/party_home.dart';
import 'package:lamma/features/rooms/presentation/room_code_input.dart';
import 'package:lamma/features/rooms/presentation/waiting_strip.dart';
import 'package:lamma/features/social/data/social_repository.dart';
import 'package:lamma/shared/widgets/widgets.dart';
import 'package:mocktail/mocktail.dart';

import '../../helpers/fake_nearby_radio.dart';
import '../../helpers/pump_screen.dart';
import '../../helpers/ui_fixtures.dart';

class _Rooms extends Mock implements RoomsRepository;

class _Invites extends PendingInvites {
  _Invites(this.seed);

  final List<PendingInvite> seed;

  @override
  List<PendingInvite> build() => seed;
}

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
    bool evening = false,
    List<QuizCard> premium = const [],
    bool open = true,
    List<RoomSummary> mine = const [],
    List<PendingInvite> invites = const [],
    double textScale = 1,
    FakeNearbyRadio? bluetooth,
  }) => pumpScreen(
    tester,
    MediaQuery.withClampedTextScaling(
      minScaleFactor: textScale,
      maxScaleFactor: textScale,
      child: const CustomScrollView(slivers: [PartyHome()]),
    ),
    overrides: [
      roomsRepositoryProvider.overrideWithValue(rooms),
      if (bluetooth != null) nearbyRadioProvider.overrideWithValue(bluetooth),
      premiumPicksProvider(formats: partyFormatsQuery).overrideWith((ref) async => premium),
      entitlementsProvider.overrideWith(
        (ref) async => Entitlements(capabilities: {Capability.premiumPacks: open}),
      ),
      myRoomsProvider.overrideWith((ref) async => mine),
      pendingInvitesProvider.overrideWith(() => _Invites(invites)),
      publicRoomsProvider.overrideWith((ref) async => const Paged(items: [])),
      dailyProvider.overrideWith((ref) async => dailyFixture),
      friendsProvider.overrideWith((ref) async => friendsFixture),
      friendRequestsProvider.overrideWith((ref) async => requestsFixture),
      flagProvider(FlagKeys.aflam).overrideWithValue(aflam),
      flagProvider(FlagKeys.voiceCalls).overrideWithValue(calls),
      flagProvider(FlagKeys.roomEvening).overrideWithValue(evening),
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

  group('what is waiting', () {
    final invite = PendingInvite(
      roomCode: '111222',
      kind: 'invite',
      fromName: 'Omar',
      receivedAt: DateTime.now(),
    );
    const live = RoomSummary(id: 'r1', code: '333444', title: 'Thursday', status: 'IN_MATCH');
    const idle = RoomSummary(id: 'r2', code: '555666', title: 'Family');

    testWidgets('an invitation and a room in a match come before everything else', (tester) async {
      final nav = await pumpHome(tester, invites: [invite], mine: const [live, idle]);
      final hero = tester.getTopLeft(find.text('Host a party')).dy;
      expect(find.text('Waiting for you'), findsOneWidget);
      expect(tester.getTopLeft(find.text('Omar invited you to play')).dy, lessThan(hero));
      expect(tester.getTopLeft(find.text('Thursday')).dy, lessThan(hero));
      // A room with no game running keeps its place under the player's rooms.
      expect(tester.getTopLeft(find.text('Family')).dy, greaterThan(hero));
      expect(
        tester.getTopLeft(find.text('Family')).dy,
        greaterThan(tester.getTopLeft(find.text('My rooms')).dy),
      );

      await tester.tap(find.text('Thursday'));
      await settle(tester);
      expect(nav.single, '/room/r1');
    });

    testWidgets('one that arrives while a code is being typed leaves the code alone', (
      tester,
    ) async {
      await pumpHome(tester);
      await tester.enterText(find.byType(TextField), '4829');
      await tester.pump();

      ProviderScope.containerOf(tester.element(find.byType(PartyHome)))
          .read(pendingInvitesProvider.notifier)
          .add(invite);
      await settle(tester);
      expect(find.text('Waiting for you'), findsOneWidget);
      expect(tester.widget<TextField>(find.byType(TextField)).controller!.text, '4829');
    });

    testWidgets('nothing waiting: the page opens with hosting a party', (tester) async {
      await pumpHome(tester, mine: const [idle]);
      expect(find.text('Waiting for you'), findsNothing);
      expect(find.byType(LiveDot), findsNothing);
      expect(find.text('Family'), findsOneWidget);
    });
  });

  group('hosting', () {
    testWidgets('the hero has a button that starts with picking the quiz', (tester) async {
      final nav = await pumpHome(tester);
      await tester.tap(find.widgetWithText(LammaButton, 'Pick a quiz'));
      await settle(tester);
      expect(nav.single, '/room/pick-quiz?party=1');
    });

    testWidgets('friends who are online show on it', (tester) async {
      await pumpHome(tester);
      expect(
        find.descendant(of: find.byType(PartyHero), matching: find.text('1 friend online')),
        findsOneWidget,
      );
    });

    testWidgets('a guest sees no friends on it', (tester) async {
      await pumpScreen(
        tester,
        const CustomScrollView(slivers: [PartyHome()]),
        auth: guestAuth(),
        overrides: [
          roomsRepositoryProvider.overrideWithValue(rooms),
          premiumPicksProvider(formats: partyFormatsQuery).overrideWith((ref) async => const []),
          myRoomsProvider.overrideWith((ref) async => const []),
          publicRoomsProvider.overrideWith((ref) async => const Paged(items: [])),
          dailyProvider.overrideWith((ref) async => dailyFixture),
        ],
      );
      expect(find.byType(PartyHero), findsOneWidget);
      expect(find.textContaining('online'), findsNothing);
    });
  });

  group('the code field', () {
    testWidgets('sits directly under the hero', (tester) async {
      await pumpHome(tester);
      final field = tester.getTopLeft(find.byType(TextField)).dy;
      expect(field, greaterThan(tester.getBottomLeft(find.byType(PartyHero)).dy));
      expect(field, lessThan(tester.getTopLeft(find.text('More games')).dy));
    });

    testWidgets('«Join» waits for six digits or an invite link', (tester) async {
      final nav = await pumpHome(tester);
      final field = find.byType(TextField);
      expect(joinButton(tester).onPressed, isNull);
      // Quiet while it waits: a lit button that does nothing reads as broken.
      expect(joinButton(tester).kind, LammaButtonKind.ghost);

      await tester.enterText(field, '48291');
      await tester.pump();
      expect(joinButton(tester).onPressed, isNull);

      await tester.enterText(field, '482913');
      await tester.pump();
      expect(joinButton(tester).onPressed, isNotNull);
      expect(joinButton(tester).kind, LammaButtonKind.primary);
      await tester.tap(find.byKey(const ValueKey('join-room')));
      await settle(tester);
      expect(nav.single, '/r/482913');
    });

    testWidgets('a code that was used is gone when the player comes back', (tester) async {
      await pumpHome(tester);
      await tester.tap(find.byType(TextField));
      await tester.enterText(find.byType(TextField), '482913');
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey('join-room')));
      await settle(tester);
      final field = tester.widget<TextField>(find.byType(TextField, skipOffstage: false));
      expect(field.controller!.text, isEmpty);
      // Nothing for the route to give the focus back to, so no keyboard on the way back.
      expect(field.focusNode!.hasFocus, isFalse);
      expect(
        tester
            .widget<LammaButton>(find.byKey(const ValueKey('join-room'), skipOffstage: false))
            .kind,
        LammaButtonKind.ghost,
      );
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
    testWidgets('a tile of its own beside Showdown, under the code field', (tester) async {
      await pumpHome(tester);
      final aflam = find.byKey(const ValueKey('aflam-entry'));
      expect(aflam, findsOneWidget);
      final tile = tester.getRect(aflam);
      final showdown = tester.getRect(
        find.ancestor(of: find.text('Showdown'), matching: find.byType(FeatureCard)),
      );
      expect(tile.top, greaterThan(tester.getTopLeft(find.byType(TextField)).dy));
      expect(tile.top, greaterThan(tester.getTopLeft(find.text('More games')).dy));
      // Side by side, the same height, Aflam first.
      expect(tile.top, showdown.top);
      expect(tile.height, showdown.height);
      expect(tile.right, lessThan(showdown.left));
    });

    testWidgets('at a large text size the two games stack as rows', (tester) async {
      await pumpHome(tester, textScale: 1.6);
      expect(tester.takeException(), isNull);
      final tile = tester.getRect(find.byKey(const ValueKey('aflam-entry')));
      final showdown = tester.getRect(
        find.ancestor(of: find.text('Showdown'), matching: find.byType(FeatureCard)),
      );
      expect(showdown.top, greaterThan(tile.bottom));
      expect(tile.width, showdown.width);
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

    testWidgets('a game night is one tap too, and picks nothing', (tester) async {
      final nav = await pumpHome(tester, evening: true);
      await tester.tap(find.byKey(const ValueKey('evening-entry')));
      await settle(tester);
      final settings = verify(
        () => rooms.create(
          title: any(named: 'title'),
          lang: any(named: 'lang'),
          visibility: any(named: 'visibility'),
          settings: captureAny(named: 'settings'),
        ),
      ).captured.single;
      expect(settings, {'nextModeId': 'evening'});
      expect(nav.single, '/room/room9');
    });

    testWidgets('no game night while its switch is off', (tester) async {
      await pumpHome(tester);
      expect(find.byKey(const ValueKey('evening-entry')), findsNothing);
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

  testWidgets('rooms nearby sit under the code field, on a phone that can look for them', (
    tester,
  ) async {
    await pumpHome(tester, bluetooth: FakeNearbyRadio(find: NearbyAccess.ask));
    expect(find.text('Rooms near you'), findsOneWidget);
    await tester.tap(find.text('Rooms near you'));
    await settle(tester);
    expect(find.byType(NearbyRoomsSheet), findsOneWidget);
  });

  testWidgets('a phone with no Bluetooth is not offered rooms nearby', (tester) async {
    await pumpHome(tester);
    expect(find.byType(NearbyRoomsEntry), findsNothing);
  });
}
