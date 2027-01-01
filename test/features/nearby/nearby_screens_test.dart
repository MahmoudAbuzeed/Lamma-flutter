import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:lamma/core/l10n/l10n.dart';
import 'package:lamma/core/network/api_exception.dart';
import 'package:lamma/core/network/error_envelope.dart';
import 'package:lamma/core/providers/core_providers.dart';
import 'package:lamma/core/router/routes.dart';
import 'package:lamma/core/storage/prefs.dart';
import 'package:lamma/core/theme/theme.dart';
import 'package:lamma/features/call/data/call_controller.dart';
import 'package:lamma/features/home/presentation/main_shell.dart';
import 'package:lamma/features/monetization/data/subscription_repository.dart';
import 'package:lamma/features/nearby/data/nearby_memory.dart';
import 'package:lamma/features/nearby/data/nearby_radio.dart';
import 'package:lamma/features/nearby/data/nearby_rooms.dart';
import 'package:lamma/features/nearby/presentation/nearby_rooms_sheet.dart';
import 'package:lamma/features/nearby/presentation/nearby_share_card.dart';
import 'package:lamma/features/rooms/data/room_controller.dart';
import 'package:lamma/features/rooms/data/rooms_repository.dart';
import 'package:lamma/features/rooms/domain/room_models.dart';
import 'package:lamma/features/rooms/presentation/room_lobby_screen.dart';
import 'package:lamma/features/social/data/social_repository.dart';
import 'package:lamma/shared/motion/motion.dart';
import 'package:lamma/shared/widgets/widgets.dart';
import 'package:mocktail/mocktail.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../helpers/fake_nearby_radio.dart';
import '../../helpers/pump_screen.dart';
import '../../helpers/ui_fixtures.dart';

class _Rooms extends Mock implements RoomsRepository;

class _Call extends CallController {
  @override
  CallState build(String roomId) => const CallState();
}

class _Lobby extends RoomController {
  @override
  RoomSession build(String roomId) => const RoomSession();

  @override
  Future<bool> join({String? code, String? inviteCode}) async {
    state = const RoomSession(
      status: RoomStatus.joined,
      state: RoomState(
        room: Room(id: 'r1', code: '482913', hostUserId: 'u1'),
        players: [RoomPlayer(userId: 'u1', name: 'Mona Adel', role: 'HOST')],
        me: {'role': 'HOST'},
      ),
    );
    return true;
  }

  void end() => state = state.copyWith(status: RoomStatus.closed);
}

RoomState _room(String code, String host) => RoomState(
  room: Room(id: 'room-$code', code: code, hostUserId: 'h-$code'),
  players: [RoomPlayer(userId: 'h-$code', name: host, role: 'HOST')],
);

void main() {
  late _Rooms rooms;
  late FakeNearbyRadio radio;

  setUp(() {
    rooms = _Rooms();
    radio = FakeNearbyRadio();
    when(() => rooms.byCode(any())).thenThrow(
      const ApiHttpError(ErrorEnvelope(statusCode: 404, code: 'ROOM_NOT_FOUND', message: '')),
    );
    when(() => rooms.byCode('482913')).thenAnswer((_) async => _room('482913', 'Omar'));
    when(() => rooms.byCode('111111')).thenAnswer((_) async => _room('111111', 'Salma'));
  });

  List<dynamic> overrides() => [
    nearbyRadioProvider.overrideWithValue(radio),
    roomsRepositoryProvider.overrideWithValue(rooms),
  ];

  Future<void> hear(WidgetTester tester, String code) async {
    radio.hear(code);
    await settle(tester);
  }

  group('the card over the tabs', () {
    late GoRouter router;

    Future<void> shell(WidgetTester tester, {Locale locale = en}) async {
      tester.view
        ..physicalSize = const Size(390 * 3, 844 * 3)
        ..devicePixelRatio = 3;
      addTearDown(tester.view.reset);
      SharedPreferences.setMockInitialValues({});
      final store = await Prefs.load();
      router = GoRouter(
        initialLocation: Routes.home,
        routes: [
          StatefulShellRoute.indexedStack(
            builder: (_, _, shell) => MainShell(shell: shell),
            branches: [
              for (final path in [Routes.home, Routes.discover, Routes.studio, Routes.me])
                StatefulShellBranch(
                  routes: [
                    GoRoute(
                      path: path,
                      builder: (_, _) => Center(child: Text(path)),
                    ),
                  ],
                ),
            ],
          ),
          GoRoute(
            path: '/game',
            builder: (_, _) => const Scaffold(body: Text('a game')),
          ),
        ],
        errorBuilder: (_, state) => Scaffold(body: Text('stub:${state.uri}')),
      );
      addTearDown(router.dispose);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            prefsProvider.overrideWithValue(store),
            authControllerProvider.overrideWith(() => FixedAuth(memberAuth())),
            gameSocketProvider.overrideWithValue(null),
            analyticsProvider.overrideWithValue(SilentAnalytics()),
            friendRequestsProvider.overrideWith((ref) async => requestsFixture),
            ...overrides().cast(),
          ],
          child: MaterialApp.router(
            routerConfig: router,
            theme: buildLammaTheme(Brightness.light),
            locale: locale,
            supportedLocales: L10n.supportedLocales,
            localizationsDelegates: L10n.localizationsDelegates,
            builder: (context, child) => MotionScope(scale: MotionScale.off, child: child!),
          ),
        ),
      );
      await settle(tester);
    }

    const one = 'There is a room near you. Join it?';

    testWidgets('a room nearby is offered, and Join goes in by its code', (tester) async {
      await shell(tester);
      expect(find.text(one), findsNothing);
      await hear(tester, '482913');
      expect(find.text(one), findsOneWidget);
      expect(find.textContaining('Omar'), findsOneWidget);
      // Over the tabs, clear of the bar.
      expect(
        tester.getBottomLeft(find.byType(GlowCard).last).dy,
        lessThan(tester.getTopLeft(find.byType(LammaNavBar)).dy),
      );
      await tester.tap(find.text('Join'));
      await settle(tester);
      expect(find.text('stub:${Routes.roomByCode('482913')}'), findsOneWidget);
    });

    testWidgets('in Egyptian Arabic it asks the way the player would', (tester) async {
      await shell(tester, locale: arEG);
      await hear(tester, '482913');
      expect(find.text('فيه روم جنبك، تدخل؟'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('a closed room or a made-up code brings nothing up', (tester) async {
      await shell(tester);
      await hear(tester, '999999');
      expect(find.text(one), findsNothing);
    });

    testWidgets('dismissed, it stays away while the room is still heard', (tester) async {
      await shell(tester);
      await hear(tester, '482913');
      await tester.tap(find.byTooltip('Dismiss'));
      await settle(tester);
      for (var i = 0; i < 10; i++) {
        await hear(tester, '482913');
        await tester.pump(NearbyRooms.tick);
      }
      expect(find.text(one), findsNothing);
    });

    testWidgets('two rooms are one card, and the list picks between them', (tester) async {
      await shell(tester);
      await hear(tester, '482913');
      await hear(tester, '111111');
      expect(find.text('There are 2 rooms near you. Join one?'), findsOneWidget);
      await tester.tap(find.text('See them'));
      await settle(tester);
      expect(find.byType(NearbyRoomsSheet), findsOneWidget);
      await tester.tap(
        find.descendant(
          of: find.byKey(const ValueKey('nearby-room-111111')),
          matching: find.text('Join'),
        ),
      );
      await settle(tester);
      expect(find.text('stub:${Routes.roomByCode('111111')}'), findsOneWidget);
    });

    testWidgets('a game over the tabs is not interrupted, and the phone stops looking', (
      tester,
    ) async {
      await shell(tester);
      expect(radio.scanning, isTrue);
      router.push('/game').ignore();
      await settle(tester);
      await tester.pump(NearbyRooms.linger);
      await tester.pump();
      expect(radio.scanning, isFalse);
      await hear(tester, '482913');
      expect(find.text(one), findsNothing);
      verifyNever(() => rooms.byCode(any()));
      router.pop();
      await settle(tester);
      expect(radio.scanning, isTrue);
      await hear(tester, '482913');
      expect(find.text(one), findsOneWidget);
    });
  });

  group('the list', () {
    Future<NavLog> sheet(WidgetTester tester, {Locale locale = en}) async {
      final log = await pumpScreen(
        tester,
        Builder(
          builder: (context) =>
              TextButton(onPressed: () => showNearbyRooms(context), child: const Text('open')),
        ),
        locale: locale,
        overrides: overrides(),
      );
      await tester.tap(find.text('open'));
      await settle(tester);
      return log;
    }

    testWidgets('says why before the phone asks, then looks', (tester) async {
      radio = FakeNearbyRadio(find: NearbyAccess.ask);
      await sheet(tester);
      expect(find.textContaining('a room made by someone beside you'), findsOneWidget);
      expect(radio.requests, isEmpty);
      await tester.tap(find.text('Look near me'));
      await settle(tester);
      expect(radio.requests, [NearbyUse.find]);
      expect(find.text('Looking for rooms near you…'), findsOneWidget);
    });

    testWidgets('an older Android is told why the question is about location', (tester) async {
      radio = FakeNearbyRadio(find: NearbyAccess.askLocation);
      await sheet(tester);
      expect(find.textContaining('counts that as “Location”'), findsOneWidget);
    });

    testWidgets('refused: the code still works, and the settings are one tap away', (tester) async {
      radio = FakeNearbyRadio(find: NearbyAccess.ask)..answer = NearbyAccess.blocked;
      await sheet(tester);
      await tester.tap(find.text('Look near me'));
      await settle(tester);
      expect(find.textContaining('join with the code as usual'), findsOneWidget);
      await tester.tap(find.text('Open Settings'));
      await settle(tester);
      expect(radio.opened, [NearbyAccess.blocked]);
      expect(radio.scans, 0);
    });

    testWidgets('Bluetooth off is said, and turning it on starts the search', (tester) async {
      radio = FakeNearbyRadio(find: NearbyAccess.off);
      await sheet(tester);
      expect(find.textContaining('Bluetooth is off'), findsOneWidget);
      radio.set(NearbyUse.find, NearbyAccess.ready);
      await settle(tester);
      expect(find.text('Looking for rooms near you…'), findsOneWidget);
    });

    testWidgets('a room the player closed the card on is still here to join', (tester) async {
      final log = await sheet(tester);
      final ref = ProviderScope.containerOf(tester.element(find.byType(NearbyRoomsSheet)));
      ref.read(settledRoomsProvider.notifier).add(['room-482913']);
      await hear(tester, '482913');
      await tester.tap(find.text('Join'));
      await settle(tester);
      expect(log.last, Routes.roomByCode('482913'));
    });

    testWidgets('the switch stops the search', (tester) async {
      await sheet(tester, locale: arEG);
      expect(tester.takeException(), isNull);
      await tester.tap(find.byType(Switch));
      await settle(tester);
      expect(radio.scanning, isFalse);
    });
  });

  group("the maker's switch in the lobby", () {
    Future<_Lobby> lobby(WidgetTester tester, {bool made = true, Locale locale = en}) async {
      final room = _Lobby();
      await pumpScreen(
        tester,
        const RoomLobbyScreen(roomId: 'r1'),
        locale: locale,
        prefs: {
          'push_asked': true,
          if (made) 'created_rooms': ['r1'],
        },
        overrides: [
          ...overrides(),
          roomControllerProvider('r1').overrideWith(() => room),
          callControllerProvider('r1').overrideWith(_Call.new),
          entitlementsProvider.overrideWith((ref) async => const Entitlements()),
        ],
      );
      return room;
    }

    Finder row() =>
        find.descendant(of: find.byType(NearbyShareCard), matching: find.byType(Switch));

    testWidgets('is on, says what it needs, and turns the broadcast off', (tester) async {
      await lobby(tester);
      expect(radio.onAir, '482913');
      expect(tester.widget<Switch>(row()).value, isTrue);
      expect(find.textContaining('Keep Lamma open'), findsOneWidget);
      await tester.tap(row());
      await settle(tester);
      expect(radio.onAir, isNull);
      expect(tester.widget<Switch>(row()).value, isFalse);
    });

    testWidgets('asks the phone only when it is turned on', (tester) async {
      radio = FakeNearbyRadio(share: NearbyAccess.ask);
      await lobby(tester, locale: arEG);
      expect(tester.takeException(), isNull);
      expect((radio.requests.length, tester.widget<Switch>(row()).value), (0, false));
      await tester.tap(row());
      await settle(tester);
      expect(radio.requests, [NearbyUse.share]);
      expect(radio.onAir, '482913');
    });

    testWidgets('refused before, it opens the settings', (tester) async {
      radio = FakeNearbyRadio(share: NearbyAccess.blocked);
      await lobby(tester);
      await tester.tap(row());
      await settle(tester);
      expect(radio.opened, [NearbyAccess.blocked]);
      expect(radio.onAir, isNull);
    });

    testWidgets('is not there for a room made on another phone', (tester) async {
      await lobby(tester, made: false);
      expect(row(), findsNothing);
      expect(radio.shared, isEmpty);
    });

    testWidgets('a room that closes goes off the air with a page over the lobby', (tester) async {
      final room = await lobby(tester);
      final context = tester.element(find.byType(RoomLobbyScreen));
      Navigator.of(context)
          .push(MaterialPageRoute<void>(builder: (_) => const Scaffold(body: Text('a match'))))
          .ignore();
      await settle(tester);
      expect(radio.onAir, '482913');
      room.end();
      await tester.pump();
      await tester.pump();
      expect(radio.onAir, isNull);
    });

    testWidgets('a room the player has been in is settled', (tester) async {
      await lobby(tester);
      final ref = ProviderScope.containerOf(tester.element(find.byType(RoomLobbyScreen)));
      expect(ref.read(settledRoomsProvider), contains('r1'));
    });
  });
}
