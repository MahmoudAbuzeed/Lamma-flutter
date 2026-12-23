import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:lamma/core/config/env.dart';
import 'package:lamma/core/network/paged.dart';
import 'package:lamma/core/providers/core_providers.dart';
import 'package:lamma/core/theme/lamma_look.dart';
import 'package:lamma/features/discover/data/discover_repository.dart';
import 'package:lamma/features/discover/presentation/discover_screens.dart';
import 'package:lamma/features/home/presentation/home_tab.dart';
import 'package:lamma/features/home/presentation/widgets/app_mode_switch.dart';
import 'package:lamma/features/profile/presentation/me_tab.dart';
import 'package:lamma/features/profile/presentation/settings_screen.dart';
import 'package:lamma/features/progress/data/progress_repository.dart';
import 'package:lamma/features/quiz/data/quiz_repository.dart';
import 'package:lamma/features/quiz/domain/quiz_card.dart';
import 'package:lamma/features/rooms/data/pending_invites.dart';
import 'package:lamma/features/rooms/data/rooms_repository.dart';
import 'package:lamma/features/social/data/social_repository.dart';
import 'package:lamma/features/studio/data/studio_repository.dart';
import 'package:lamma/features/studio/presentation/studio_tab.dart';
import 'package:lamma/shared/widgets/widgets.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../helpers/pump_screen.dart';
import '../helpers/recording_auth.dart';
import '../helpers/ui_fixtures.dart';

final _homeData = [
  discoverFeedProvider.overrideWith((ref) async => feedFixture),
  topicsPreviewProvider.overrideWith((ref) async => const <QuizCard>[]),
  dailyProvider.overrideWith((ref) async => dailyFixture),
  progressProvider.overrideWith((ref) async => progressFixture),
  playHistoryProvider.overrideWith((ref) async => historyFixture()),
  modesProvider().overrideWith((ref) async => officialModesFixture),
];

final _discoverData = [
  discoverFeedProvider.overrideWith((ref) async => feedFixture),
  categoriesProvider.overrideWith((ref) async => categoriesFixture),
];

/// Home's party side. The header still loads progress.
const _party = {'app_mode': 'party'};

final _partyData = [
  progressProvider.overrideWith((ref) async => progressFixture),
  myRoomsProvider.overrideWith((ref) async => roomsFixture),
  publicRoomsProvider.overrideWith((ref) async => const Paged(items: [])),
  friendsProvider.overrideWith((ref) async => friendsFixture),
  friendRequestsProvider.overrideWith((ref) async => requestsFixture),
];

class _SeededInvites extends PendingInvites {
  _SeededInvites(this.seed);

  final List<PendingInvite> seed;

  @override
  List<PendingInvite> build() => seed;
}

final _studioData = [
  myDraftsProvider.overrideWith(
    (ref) async => [
      quiz('s1', title: 'My draft', status: 'DRAFT'),
      quiz('s2', title: 'My hit', status: 'FEATURED'),
    ],
  ),
];

final _meData = [
  progressProvider.overrideWith((ref) async => progressFixture),
  friendRequestsProvider.overrideWith((ref) async => requestsFixture),
];

final _settingsData = [
  packageInfoProvider.overrideWith(
    (ref) async =>
        PackageInfo(appName: 'Lamma', packageName: 'app.lamma', version: '1.2.3', buildNumber: '7'),
  ),
];

Finder _seeAllIn(String section) => find.descendant(
  of: find.widgetWithText(SectionHeader, section),
  matching: find.text('See all'),
);

void main() {
  group('Home', () {
    testWidgets('shows today, what you were playing and a short pick', (tester) async {
      final nav = await pumpScreen(tester, const HomeTab(), overrides: _homeData);
      expect(find.text('Hi Mona'), findsOneWidget);
      expect(find.text('Today in history'), findsOneWidget);
      expect(find.text('Play 3 quizzes'), findsOneWidget);
      // Two plays of one quiz show once.
      expect(find.text('Continue'), findsOneWidget);
      expect(find.text('Recently played'), findsOneWidget);
      // Playing with people is the other side of the switch.
      expect(find.byType(AppModeSwitch), findsOneWidget);
      expect(find.text('Host a party'), findsNothing);
      // Browsing lives in Discover.
      expect(find.text('Categories'), findsNothing);
      expect(find.text('Most played'), findsNothing);
      expect(find.byType(SignInBanner), findsNothing);
      expect(find.text('Save your progress'), findsNothing);

      await scrollTo(tester, _seeAllIn('Featured'));
      await tester.tap(_seeAllIn('Featured'));
      await settle(tester);
      expect(nav, contains('/discover/list?feed=featured'));
    });

    testWidgets('a guest gets a real sign-in button', (tester) async {
      final nav = await pumpScreen(
        tester,
        const HomeTab(),
        auth: guestAuth(),
        overrides: _homeData,
      );
      expect(find.text('Hi Guest'), findsOneWidget);
      expect(find.text('Save your progress'), findsOneWidget);
      await tester.tap(find.text('Sign in'));
      await settle(tester);
      expect(nav, contains('/auth?upgrade=1'));
    });

    testWidgets('a mission explains itself', (tester) async {
      await pumpScreen(tester, const HomeTab(), overrides: _homeData);
      await tester.tap(find.text('Play 3 quizzes'));
      await settle(tester);
      // The count shows on the row and again in the sheet that explains the mission.
      expect(
        find.descendant(of: find.byType(BottomSheet), matching: find.text('1 / 3')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: find.byType(BottomSheet), matching: find.text("Let's play!")),
        findsOneWidget,
      );
    });

    testWidgets('renders in Egyptian Arabic', (tester) async {
      await pumpScreen(tester, const HomeTab(), locale: arEG, overrides: _homeData);
      expect(tester.takeException(), isNull);
      expect(find.text('كمّل'), findsOneWidget);
      expect(Directionality.of(tester.element(find.byType(HomeTab))), TextDirection.rtl);
    });
  });

  group('Discover', () {
    testWidgets('search, categories and the full feeds', (tester) async {
      final nav = await pumpScreen(tester, const DiscoverTab(), overrides: _discoverData);
      expect(find.text('Search for a quiz…'), findsOneWidget);
      expect(find.text('Categories'), findsOneWidget);
      expect(find.text('Geography'), findsOneWidget);

      await tester.tap(find.text('Search for a quiz…'));
      await settle(tester);
      expect(nav, contains('/discover/search'));
    });

    testWidgets('each feed rail opens its full list', (tester) async {
      final nav = await pumpScreen(tester, const DiscoverTab(), overrides: _discoverData);
      await scrollTo(tester, _seeAllIn('Most played'));
      await tester.tap(_seeAllIn('Most played'));
      await settle(tester);
      expect(nav, contains('/discover/list?feed=popular'));
    });
  });

  group('Home, party side', () {
    testWidgets('Showdown, rooms and friends in one place', (tester) async {
      final nav = await pumpScreen(tester, const HomeTab(), prefs: _party, overrides: _partyData);
      expect(find.text('Hi Mona'), findsOneWidget);
      expect(find.byType(AppModeSwitch), findsOneWidget);
      // The solo side is not built underneath.
      expect(find.text('Today in history'), findsNothing);
      expect(find.text('Showdown'), findsOneWidget);
      expect(find.text('Host a party'), findsOneWidget);
      expect(find.text('Join'), findsOneWidget);
      expect(find.text('Friends'), findsOneWidget);
      expect(find.text('Omar'), findsOneWidget);
      // One pending request on the Friends header.
      expect(
        find.descendant(
          of: find.widgetWithText(SectionHeader, 'Friends'),
          matching: find.text('1'),
        ),
        findsOneWidget,
      );
      await scrollTo(tester, find.text('Friday night'));
      expect(find.text('My rooms'), findsOneWidget);

      await tester.enterText(find.byType(TextField), '482913');
      await tester.pump();
      await tester.tap(find.text('Join'));
      await settle(tester);
      expect(nav, contains('/r/482913'));
    });

    testWidgets('hosting a party starts with picking the quiz', (tester) async {
      final nav = await pumpScreen(tester, const HomeTab(), prefs: _party, overrides: _partyData);
      expect(find.text('Pick a quiz, invite friends and play together'), findsOneWidget);
      await tester.tap(find.text('Host a party'));
      await settle(tester);
      expect(nav, ['/room/pick-quiz?party=1']);
    });

    testWidgets('a pasted invite link keeps its invite code', (tester) async {
      final nav = await pumpScreen(tester, const HomeTab(), prefs: _party, overrides: _partyData);
      await tester.enterText(find.byType(TextField), 'https://app.example.com/r/ABCD?i=INV');
      await tester.pump();
      await tester.tap(find.text('Join'));
      await settle(tester);
      expect(nav, contains('/r/ABCD?i=INV'));
    });

    final seeded = pendingInvitesProvider.overrideWith(
      () => _SeededInvites([
        PendingInvite(
          roomCode: 'ROOM1',
          inviteCode: 'INV',
          kind: 'invite',
          fromName: 'Omar',
          body: 'Friday night',
          receivedAt: DateTime.now(),
        ),
      ]),
    );

    testWidgets('an invitation joins its room with the invite code', (tester) async {
      final nav = await pumpScreen(
        tester,
        const HomeTab(),
        prefs: _party,
        overrides: [..._partyData, seeded],
      );
      await scrollTo(tester, find.text('Omar invited you to play'));
      expect(find.text('Waiting for you'), findsOneWidget);
      final tile = find.ancestor(
        of: find.text('Omar invited you to play'),
        matching: find.byType(GlowCard),
      );
      await tester.tap(find.descendant(of: tile, matching: find.text('Join')));
      await settle(tester);
      expect(nav, contains('/r/ROOM1?i=INV'));
    });

    testWidgets('a dismissed invitation leaves the list', (tester) async {
      await pumpScreen(tester, const HomeTab(), prefs: _party, overrides: [..._partyData, seeded]);
      await scrollTo(tester, find.byTooltip('Dismiss'));
      await tester.tap(find.byTooltip('Dismiss'));
      await settle(tester);
      expect(find.text('Waiting for you'), findsNothing);
      expect(find.text('Omar invited you to play'), findsNothing);
    });

    testWidgets('a guest is asked to sign in instead of seeing friends', (tester) async {
      await pumpScreen(
        tester,
        const HomeTab(),
        auth: guestAuth(),
        prefs: _party,
        overrides: _partyData,
      );
      expect(find.text('Omar'), findsNothing);
      expect(find.text('Save your progress'), findsOneWidget);
    });

    testWidgets('renders in Egyptian Arabic', (tester) async {
      await pumpScreen(tester, const HomeTab(), locale: arEG, prefs: _party, overrides: _partyData);
      expect(tester.takeException(), isNull);
      expect(find.text('لمّة'), findsOneWidget);
    });
  });

  group('Studio', () {
    testWidgets('new quiz, modes and a status filter', (tester) async {
      await pumpScreen(tester, const StudioTab(), overrides: _studioData);
      expect(find.text('New quiz'), findsOneWidget);
      expect(find.text('Modes'), findsOneWidget);
      expect(find.text('My draft'), findsOneWidget);
      expect(find.text('My hit'), findsOneWidget);
      // Status chips are words, not wire values.
      expect(find.text('Draft'), findsOneWidget);
      expect(find.text('featured'), findsNothing);

      await tester.tap(find.text('Published'));
      await settle(tester);
      expect(find.text('My draft'), findsNothing);
      expect(find.text('My hit'), findsOneWidget);
    });

    testWidgets('the new-quiz button enables as soon as there is a title', (tester) async {
      await pumpScreen(tester, const StudioTab(), overrides: _studioData);
      await tester.tap(find.text('New quiz'));
      await settle(tester);
      LammaButton go() => tester.widget(find.widgetWithText(LammaButton, "Let's go"));
      expect(go().onPressed, isNull);
      await tester.enterText(find.byType(TextFormField), 'Nile cities');
      await tester.pump();
      expect(go().onPressed, isNotNull);
      // Formats are named, not shown as wire values.
      expect(find.text('Multiple choice'), findsOneWidget);
    });
  });

  group('Me', () {
    testWidgets('progress, library and community as labelled rows', (tester) async {
      final nav = await pumpScreen(tester, const MeTab(), overrides: _meData);
      expect(find.text('Mona Adel'), findsOneWidget);
      expect(find.text('@mona'), findsOneWidget);
      await scrollTo(tester, find.text('Curation'));
      for (final label in ['Library', 'History', 'Favorites', 'Playlists', 'Community']) {
        expect(find.text(label), findsOneWidget, reason: label);
      }
      await tester.tap(find.text('History'));
      await settle(tester);
      expect(nav, contains('/me/history'));
    });

    testWidgets('a guest sees the sign-in pitch and no community rows', (tester) async {
      await pumpScreen(tester, const MeTab(), auth: guestAuth(), overrides: _meData);
      expect(find.text('Guest'), findsOneWidget);
      expect(find.text('Save your progress'), findsOneWidget);
      await scrollTo(tester, find.text('Playlists'));
      expect(find.text('Community'), findsNothing);
      expect(find.text('Curation'), findsNothing);
    });
  });

  group('Settings', () {
    testWidgets('grouped, with the version', (tester) async {
      await pumpScreen(tester, const SettingsScreen(), overrides: _settingsData);
      for (final label in ['Account', 'Preferences', 'Edit profile', 'Language']) {
        expect(find.text(label), findsOneWidget, reason: label);
      }
      await scrollTo(tester, find.text('Delete account'));
      expect(find.text('Version 1.2.3 (7)'), findsOneWidget);
    });

    testWidgets('the style row switches the look and keeps it', (tester) async {
      await pumpScreen(tester, const SettingsScreen(), overrides: _settingsData);
      expect(find.text('Style'), findsOneWidget);
      await tester.tap(find.text('Blossom'));
      await settle(tester);
      final container = ProviderScope.containerOf(tester.element(find.byType(SettingsScreen)));
      expect(container.read(themeLookControllerProvider), LammaLook.blossom);
      expect((await SharedPreferences.getInstance()).getString('theme_look'), 'blossom');
    });

    testWidgets('links to the legal pages that are configured', (tester) async {
      await pumpScreen(tester, const SettingsScreen(), overrides: _settingsData);
      await scrollTo(tester, find.text('Delete account'));
      expect(find.text('Privacy policy'), Env.privacyUrl.isEmpty ? findsNothing : findsOneWidget);
      expect(find.text('Terms of use'), Env.termsUrl.isEmpty ? findsNothing : findsOneWidget);
    });

    testWidgets('a guest can sign in and cannot delete an account', (tester) async {
      await pumpScreen(tester, const SettingsScreen(), auth: guestAuth(), overrides: _settingsData);
      expect(find.text('Save your progress'), findsOneWidget);
      expect(find.text('Account'), findsNothing);
      await scrollTo(tester, find.text('Log out'));
      expect(find.text('Delete account'), findsNothing);
    });

    group('logging out', () {
      Future<(RecordingAuth, NavLog)> open(WidgetTester tester, {required bool guest}) async {
        final auth = RecordingAuth(guest ? guestAuth() : memberAuth());
        final nav = await pumpScreen(
          tester,
          const SettingsScreen(),
          authController: () => auth,
          overrides: _settingsData,
        );
        await scrollTo(tester, find.text('Log out'));
        await tester.tap(find.text('Log out'));
        await settle(tester);
        return (auth, nav);
      }

      testWidgets('a member is logged out at once', (tester) async {
        final (auth, _) = await open(tester, guest: false);
        expect(find.byType(AlertDialog), findsNothing);
        expect(auth.calls, ['signOut']);
      });

      testWidgets('a guest is told it cannot be undone, and can stay', (tester) async {
        final (auth, nav) = await open(tester, guest: true);
        expect(find.text('Leave without an account?'), findsOneWidget);
        expect(find.textContaining('loses your progress on this device for good'), findsOneWidget);
        await tester.tap(find.widgetWithText(TextButton, 'Cancel'));
        await settle(tester);
        expect(auth.calls, isEmpty);
        expect(nav, isEmpty);
      });

      testWidgets('a guest can make an account instead', (tester) async {
        final (auth, nav) = await open(tester, guest: true);
        await tester.tap(find.widgetWithText(FilledButton, 'Create account'));
        await settle(tester);
        expect(auth.calls, isEmpty);
        expect(nav, ['/auth?upgrade=1']);
      });

      testWidgets('a guest who means it is logged out', (tester) async {
        final (auth, _) = await open(tester, guest: true);
        await tester.tap(find.widgetWithText(TextButton, 'Log out anyway'));
        await settle(tester);
        expect(auth.calls, ['signOut']);
      });
    });
  });
}
