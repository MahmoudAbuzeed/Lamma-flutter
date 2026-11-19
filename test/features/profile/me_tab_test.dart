import 'package:flutter_test/flutter_test.dart';
import 'package:lamma/features/profile/presentation/me_tab.dart';
import 'package:lamma/features/progress/data/progress_repository.dart';
import 'package:lamma/features/progress/domain/progress.dart';
import 'package:lamma/features/social/data/social_repository.dart';
import 'package:lamma/shared/widgets/widgets.dart';

import '../../helpers/pump_screen.dart';
import '../../helpers/ui_fixtures.dart';

const _levelled = Progress(
  xp: 70840,
  coins: 45,
  level: 4,
  xpIntoLevel: 380,
  xpForNextLevel: 500,
  streak: Streak(currentStreak: 4, playedToday: true),
);

List<dynamic> _data(Progress progress) => [
  progressProvider.overrideWith((ref) async => progress),
  friendRequestsProvider.overrideWith((ref) async => requestsFixture),
];

Finder _onPane(Finder finder) => find.descendant(of: find.byType(GlassPane), matching: finder);

void main() {
  group('Me identity pane', () {
    testWidgets('shows the level ring and the way to the next level', (tester) async {
      await pumpScreen(tester, const MeTab(), overrides: _data(_levelled));
      expect(find.byType(GlassPane), findsOneWidget);
      expect(_onPane(find.byType(LevelRing)), findsOneWidget);
      expect(_onPane(find.text('Level 4')), findsOneWidget);
      expect(_onPane(find.text('120 XP to the next level')), findsOneWidget);
      final bar = tester.widget<LammaProgressBar>(_onPane(find.byType(LammaProgressBar)));
      expect(bar.value, closeTo(0.76, 0.001));
    });

    testWidgets('hides everything about levels when the server sends none', (tester) async {
      await pumpScreen(tester, const MeTab(), overrides: _data(progressFixture));
      expect(_onPane(find.text('Mona Adel')), findsOneWidget);
      expect(find.byType(LevelRing), findsNothing);
      expect(_onPane(find.byType(LammaProgressBar)), findsNothing);
      expect(find.textContaining('Level'), findsNothing);
      expect(find.textContaining('next level'), findsNothing);
    });

    testWidgets('opens the profile editor for a member', (tester) async {
      final nav = await pumpScreen(tester, const MeTab(), overrides: _data(_levelled));
      await tester.tap(_onPane(find.text('Edit profile')));
      await settle(tester);
      expect(nav, contains('/me/edit'));
    });

    testWidgets('a guest has no way to edit', (tester) async {
      final nav = await pumpScreen(
        tester,
        const MeTab(),
        auth: guestAuth(),
        overrides: _data(progressFixture),
      );
      expect(_onPane(find.text('Guest')), findsOneWidget);
      expect(find.text('Edit profile'), findsNothing);
      await tester.tap(_onPane(find.text('Guest')));
      await settle(tester);
      expect(nav, isEmpty);
    });
  });
}
