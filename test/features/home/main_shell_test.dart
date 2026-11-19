import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:lamma/core/flags/feature_flags.dart';
import 'package:lamma/core/l10n/l10n.dart';
import 'package:lamma/core/providers/core_providers.dart';
import 'package:lamma/core/router/routes.dart';
import 'package:lamma/core/storage/prefs.dart';
import 'package:lamma/core/theme/theme.dart';
import 'package:lamma/features/home/presentation/main_shell.dart';
import 'package:lamma/features/rooms/data/pending_invites.dart';
import 'package:lamma/features/social/data/social_repository.dart';
import 'package:lamma/shared/motion/motion.dart';
import 'package:lamma/shared/widgets/widgets.dart';
import 'package:mocktail/mocktail.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../helpers/pump_screen.dart';
import '../../helpers/ui_fixtures.dart';

class _SeededInvites extends PendingInvites {
  @override
  List<PendingInvite> build() => [
    PendingInvite(roomCode: 'ROOM1', kind: 'invite', fromName: 'Omar', receivedAt: DateTime.now()),
    PendingInvite(roomCode: 'ROOM2', kind: 'invite', fromName: 'Salma', receivedAt: DateTime.now()),
  ];
}

/// The shell over the app's own branch order, each tab a labelled stub.
Future<SilentAnalytics> _pumpShell(
  WidgetTester tester, {
  Map<String, bool> flags = const {},
  bool invites = false,
}) async {
  tester.view
    ..physicalSize = const Size(390 * 3, 844 * 3)
    ..devicePixelRatio = 3;
  addTearDown(tester.view.reset);
  SharedPreferences.setMockInitialValues({'flags_cache': FeatureFlags(flags).toCache()});
  final store = await Prefs.load();
  final analytics = SilentAnalytics();
  final router = GoRouter(
    initialLocation: Routes.home,
    routes: [
      StatefulShellRoute.indexedStack(
        builder: (context, state, shell) => MainShell(shell: shell),
        branches: [
          for (final path in [Routes.home, Routes.discover, Routes.studio, Routes.me])
            StatefulShellBranch(
              routes: [
                GoRoute(
                  path: path,
                  builder: (_, _) => Center(child: Text('page $path')),
                ),
              ],
            ),
        ],
      ),
    ],
  );
  addTearDown(router.dispose);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        prefsProvider.overrideWithValue(store),
        authControllerProvider.overrideWith(() => FixedAuth(memberAuth())),
        gameSocketProvider.overrideWithValue(null),
        analyticsProvider.overrideWithValue(analytics),
        friendRequestsProvider.overrideWith((ref) async => requestsFixture),
        if (invites) pendingInvitesProvider.overrideWith(_SeededInvites.new),
      ],
      child: MaterialApp.router(
        routerConfig: router,
        theme: buildLammaTheme(Brightness.light),
        locale: en,
        supportedLocales: L10n.supportedLocales,
        localizationsDelegates: L10n.localizationsDelegates,
        builder: (context, child) => MotionScope(scale: MotionScale.off, child: child!),
      ),
    ),
  );
  await settle(tester);
  return analytics;
}

LammaNavBar _bar(WidgetTester tester) => tester.widget(find.byType(LammaNavBar));

List<String> _labels(WidgetTester tester) => [for (final i in _bar(tester).items) i.label];

Future<void> _select(WidgetTester tester, String label) async {
  _bar(tester).onSelect(_labels(tester).indexOf(label));
  await settle(tester);
}

void main() {
  testWidgets('four tabs: playing with people lives on Home, not in a tab', (tester) async {
    await _pumpShell(tester);
    expect(_labels(tester), ['Home', 'Discover', 'Studio', 'Me']);
    expect(find.text('page /home'), findsOneWidget);
  });

  testWidgets('every tab opens its own page and reports it', (tester) async {
    final analytics = await _pumpShell(tester);
    verify(() => analytics.screenView(Routes.home)).called(1);
    for (final (label, path) in [
      ('Discover', Routes.discover),
      ('Studio', Routes.studio),
      ('Me', Routes.me),
      ('Home', Routes.home),
    ]) {
      await _select(tester, label);
      expect(find.text('page $path'), findsOneWidget, reason: label);
      expect(_bar(tester).selectedIndex, _labels(tester).indexOf(label), reason: label);
      verify(() => analytics.screenView(path)).called(1);
    }
  });

  testWidgets('with Studio off, Me still opens Me', (tester) async {
    await _pumpShell(tester, flags: {FlagKeys.studio: false});
    expect(_labels(tester), ['Home', 'Discover', 'Me']);
    await _select(tester, 'Me');
    expect(find.text('page /me'), findsOneWidget);
    expect(_bar(tester).selectedIndex, 2);
  });

  testWidgets('Home wears the fresh invitations, Me the friend requests', (tester) async {
    await _pumpShell(tester, invites: true);
    final items = _bar(tester).items;
    expect(items.first.badge, 2);
    expect(items.last.badge, requestsFixture.incoming.length);
  });

  testWidgets('with no party features, invitations do not badge Home', (tester) async {
    await _pumpShell(
      tester,
      flags: {FlagKeys.rooms: false, FlagKeys.showdown: false},
      invites: true,
    );
    expect(_bar(tester).items.first.badge, 0);
  });
}
