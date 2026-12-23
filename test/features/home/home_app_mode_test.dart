import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:lamma/core/flags/feature_flags.dart';
import 'package:lamma/core/network/paged.dart';
import 'package:lamma/core/providers/core_providers.dart';
import 'package:lamma/features/discover/data/discover_repository.dart';
import 'package:lamma/features/home/presentation/home_tab.dart';
import 'package:lamma/features/home/presentation/solo_home.dart';
import 'package:lamma/features/home/presentation/widgets/app_mode_switch.dart';
import 'package:lamma/features/home/presentation/widgets/home_entrance.dart';
import 'package:lamma/features/progress/data/progress_repository.dart';
import 'package:lamma/features/progress/domain/progress.dart';
import 'package:lamma/features/quiz/data/quiz_repository.dart';
import 'package:lamma/features/quiz/domain/quiz_card.dart';
import 'package:lamma/features/rooms/data/pending_invites.dart';
import 'package:lamma/features/rooms/data/rooms_repository.dart';
import 'package:lamma/features/rooms/presentation/party_hero.dart';
import 'package:lamma/features/rooms/presentation/party_home.dart';
import 'package:lamma/features/social/data/social_repository.dart';
import 'package:lamma/shared/motion/motion.dart';
import 'package:lamma/shared/widgets/widgets.dart';
import 'package:mocktail/mocktail.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../helpers/pump_screen.dart';
import '../../helpers/ui_fixtures.dart';

/// Both sides of Home, so a flip never reaches the network. [onFeed] and [onRooms] count the
/// loads of each side.
List<Object> _data({
  Progress progress = progressFixture,
  VoidCallback? onFeed,
  VoidCallback? onRooms,
  List<QuizCard> topics = const [],
}) => [
  discoverFeedProvider.overrideWith((ref) async {
    onFeed?.call();
    return feedFixture;
  }),
  topicsPreviewProvider.overrideWith((ref) async => topics),
  dailyProvider.overrideWith((ref) async => dailyFixture),
  progressProvider.overrideWith((ref) async => progress),
  playHistoryProvider.overrideWith((ref) async => historyFixture()),
  modesProvider().overrideWith((ref) async => officialModesFixture),
  myRoomsProvider.overrideWith((ref) async {
    onRooms?.call();
    return roomsFixture;
  }),
  publicRoomsProvider.overrideWith((ref) async => const Paged(items: [])),
  friendsProvider.overrideWith((ref) async => friendsFixture),
  friendRequestsProvider.overrideWith((ref) async => requestsFixture),
];

class _SeededInvites extends PendingInvites {
  @override
  List<PendingInvite> build() => [
    PendingInvite(roomCode: 'ROOM1', kind: 'invite', fromName: 'Omar', receivedAt: DateTime.now()),
  ];
}

final _oneInvite = pendingInvitesProvider.overrideWith(_SeededInvites.new);

String _flagsOff(List<String> keys) => FeatureFlags({for (final k in keys) k: false}).toCache();

Finder get _solo => find.byKey(AppModeSwitch.soloKey);
Finder get _party => find.byKey(AppModeSwitch.partyKey);

/// The indicator arms after a quarter of the viewport, and the test page is 2800 pt tall.
const _pull = Offset(0, 1000);

Future<String?> _stored() async => (await SharedPreferences.getInstance()).getString('app_mode');

void main() {
  testWidgets('a flip deals the new side in, and its first section is on its way at once', (
    tester,
  ) async {
    await pumpScreen(tester, const HomeTab(), overrides: _data(), motion: MotionScale.full);
    await tester.tap(_party);
    final hero = find.byType(PartyHero);
    // The side is built a frame after the tap; the entrance is timed from there.
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 16));
    expect(hero, findsOneWidget);
    await tester.pump(const Duration(milliseconds: 120));
    expect(
      find.descendant(of: find.byType(PartyHome), matching: find.byType(HomeEntry)),
      findsWidgets,
    );
    // No fade over the whole side on top of the sections' own: the page never blinks to empty.
    final fades = tester.widgetList<FadeTransition>(
      find.descendant(
        of: find.byType(PartyHome),
        matching: find.ancestor(of: hero, matching: find.byType(FadeTransition)),
      ),
    );
    expect(fades.map((f) => f.opacity.value).reduce((a, b) => a * b), greaterThan(0.2));
    await settle(tester);
    expect(tester.getSize(hero).height, greaterThan(150));
  });

  testWidgets('with motion off a flip puts the new side there, nothing animated', (tester) async {
    await pumpScreen(tester, const HomeTab(), overrides: _data());
    await tester.tap(_party);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 20));
    expect(find.byType(PartyHero), findsOneWidget);
    expect(find.byType(Animate), findsNothing);
    expect(tester.hasRunningAnimations, isFalse);
  });

  testWidgets('the switch swaps the side under one header and remembers it', (tester) async {
    await pumpScreen(tester, const HomeTab(), overrides: _data());
    final container = ProviderScope.containerOf(tester.element(find.byType(HomeTab)));
    final analytics = container.read(analyticsProvider);
    expect(find.byType(SoloHome), findsOneWidget);
    expect(find.byType(PartyHome), findsNothing);
    expect(find.text('Today in history'), findsOneWidget);

    await tester.tap(_party);
    await settle(tester);
    expect(find.text('Hi Mona'), findsOneWidget);
    expect(find.byType(PartyHome), findsOneWidget);
    expect(find.byType(SoloHome), findsNothing);
    expect(find.text('Host a party'), findsOneWidget);
    expect(find.text('Today in history'), findsNothing);
    expect(await _stored(), 'party');
    verify(() => analytics.track('app_mode_switched', props: {'app_mode': 'party'})).called(1);

    await tester.tap(_solo);
    await settle(tester);
    expect(find.byType(SoloHome), findsOneWidget);
    expect(find.text('Host a party'), findsNothing);
    expect(await _stored(), 'solo');
    expect(tester.takeException(), isNull);
  });

  testWidgets('with motion on, the new side fades in and the page comes to rest', (tester) async {
    await pumpScreen(tester, const HomeTab(), motion: MotionScale.full, overrides: _data());
    await tester.tap(_party);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 60));
    expect(find.byType(PartyHome), findsOneWidget);
    expect(tester.takeException(), isNull);
    await settle(tester);
    expect(find.text('Host a party'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a returning player opens on the side they left', (tester) async {
    await pumpScreen(tester, const HomeTab(), prefs: {'app_mode': 'party'}, overrides: _data());
    expect(find.byType(PartyHome), findsOneWidget);
    expect(find.text('Host a party'), findsOneWidget);
  });

  testWidgets('with rooms and Showdown off there is no switch and Home is solo', (tester) async {
    await pumpScreen(
      tester,
      const HomeTab(),
      prefs: {
        'app_mode': 'party',
        'flags_cache': _flagsOff([FlagKeys.rooms, FlagKeys.showdown]),
      },
      overrides: _data(),
    );
    expect(find.byType(AppModeSwitch), findsNothing);
    expect(find.byType(SoloHome), findsOneWidget);
    expect(find.text('Today in history'), findsOneWidget);
    expect(find.text('Host a party'), findsNothing);
  });

  testWidgets('Showdown alone is a party side, without rooms or hosting', (tester) async {
    await pumpScreen(
      tester,
      const HomeTab(),
      prefs: {
        'app_mode': 'party',
        'flags_cache': _flagsOff([FlagKeys.rooms]),
      },
      overrides: _data(),
    );
    expect(find.byType(AppModeSwitch), findsOneWidget);
    expect(find.text('Showdown'), findsOneWidget);
    expect(find.text('Host a party'), findsNothing);
    expect(find.byType(TextField), findsNothing);
    expect(find.text('My rooms'), findsNothing);
  });

  testWidgets('an invitation calls from the Party side while the player is on Solo', (
    tester,
  ) async {
    await pumpScreen(tester, const HomeTab(), overrides: [..._data(), _oneInvite]);
    final badge = find.descendant(of: _party, matching: find.byType(CountBadge));
    expect(badge, findsOneWidget);

    await tester.tap(_party);
    await settle(tester);
    expect(badge, findsNothing);
    expect(find.text('Omar invited you to play'), findsOneWidget);
  });

  testWidgets('a streak at risk calls from the Solo side while the player is on Party', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    await pumpScreen(
      tester,
      const HomeTab(),
      prefs: {'app_mode': 'party'},
      overrides: _data(
        progress: progressFixture.copyWith(streak: const Streak(currentStreak: 4, atRisk: true)),
      ),
    );
    expect(
      tester.getSemantics(_solo),
      isSemantics(label: 'Solo, Your streak is at risk today, play one quiz'),
    );
    handle.dispose();
  });

  testWidgets('with no topics in the catalogue, Home has no entry for them', (tester) async {
    await pumpScreen(tester, const HomeTab(), overrides: _data());
    expect(find.text('Topics'), findsNothing);
  });

  testWidgets('Topics has an entry on the solo side once the catalogue has some', (tester) async {
    final nav = await pumpScreen(
      tester,
      const HomeTab(),
      overrides: _data(topics: [quiz('t1', title: 'World capitals')]),
    );
    expect(tester.takeException(), isNull);
    expect(find.text('Big topics, new questions every round'), findsOneWidget);
    await tester.tap(find.text('Topics'));
    await settle(tester);
    expect(nav.single, '/topics');
  });

  testWidgets('pull to refresh reloads the side that is showing', (tester) async {
    var rooms = 0;
    var feeds = 0;
    await pumpScreen(
      tester,
      const HomeTab(),
      prefs: {'app_mode': 'party'},
      overrides: _data(onFeed: () => feeds++, onRooms: () => rooms++),
    );
    // The solo side was never built, so its feed was never asked for.
    expect((rooms, feeds), (1, 0));
    await tester.fling(find.text('Host a party'), _pull, 1200);
    await settle(tester);
    await settle(tester);
    expect((rooms, feeds), (2, 0));

    await tester.tap(_solo);
    await settle(tester);
    expect((rooms, feeds), (2, 1));
    await tester.fling(find.text('Today in history'), _pull, 1200);
    await settle(tester);
    await settle(tester);
    expect((rooms, feeds), (2, 2));
    expect(tester.takeException(), isNull);
  });
}
