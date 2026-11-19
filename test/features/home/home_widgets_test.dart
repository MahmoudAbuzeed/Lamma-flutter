import 'package:flutter_test/flutter_test.dart';
import 'package:lamma/features/home/presentation/widgets/home_widgets.dart';
import 'package:lamma/features/play/domain/play_models.dart';
import 'package:lamma/features/progress/domain/progress.dart';
import 'package:lamma/features/quiz/domain/quiz_card.dart';
import 'package:lamma/shared/widgets/widgets.dart';

import '../../helpers/pump_screen.dart';
import '../../helpers/ui_fixtures.dart';

void main() {
  testWidgets('the header shows the level ring only when the server sends a level', (tester) async {
    await pumpScreen(
      tester,
      const HomeHeader(
        name: 'Mona Adel',
        greeting: 'Hi Mona',
        progress: Progress(coins: 12340, streak: Streak(currentStreak: 4, freezesAvailable: 1)),
      ),
    );
    expect(find.byType(LevelRing), findsNothing);
    expect(find.text('Hi Mona'), findsOneWidget);
    expect(find.text('4'), findsOneWidget);
    expect(find.text('12.3K'), findsOneWidget);

    await pumpScreen(
      tester,
      const HomeHeader(
        name: 'Mona Adel',
        greeting: 'Hi Mona',
        progress: Progress(level: 9, xpIntoLevel: 240, xpForNextLevel: 450),
      ),
    );
    expect(find.byType(LevelRing), findsOneWidget);
    expect(find.text('Level 9'), findsOneWidget);
    expect(find.text('9'), findsOneWidget);
  });

  test('balances shorten past ten thousand', () {
    expect(compactCount(9999), '9999');
    expect(compactCount(70840), '70.8K');
    expect(compactCount(250000), '250K');
    expect(compactCount(1500000), '1.5M');
  });

  testWidgets('the dose offers a way in until it is played, then shows the result', (tester) async {
    final log = await pumpScreen(tester, DailyDoseHero(daily: dailyFixture));
    expect(find.text('Today in history'), findsOneWidget);
    await tester.tap(find.widgetWithText(LammaButton, "Let's play!"));
    await settle(tester);
    expect(log.single, startsWith('/quiz/'));

    await pumpScreen(
      tester,
      DailyDoseHero(
        daily: dailyFixture.copyWith(played: const {'score': 400, 'correct': 4, 'total': 6}),
      ),
    );
    expect(find.text('4 of 6 correct'), findsOneWidget);
    expect(find.byType(LammaButton), findsNothing);
  });

  testWidgets('missions list every mission with its count and reward', (tester) async {
    const missions = [
      Mission(
        id: 'a',
        slug: 'play-3',
        title: 'Play 3 quizzes',
        rule: {'target': 3},
        progress: 2,
        rewardXp: 50,
        rewardCoins: 10,
      ),
      Mission(id: 'b', slug: 'comment-1', title: 'Comment once', rewardXp: 30, rewardCoins: 5),
    ];
    await pumpScreen(tester, MissionsCard(missions: missions, onPlay: () {}));
    expect(find.byType(MissionRow), findsNWidgets(2));
    expect(find.text('0 of 2'), findsOneWidget);
    expect(find.text('2 / 3'), findsOneWidget);
    expect(find.text('+50'), findsOneWidget);
    expect(find.text('+10'), findsOneWidget);
  });

  testWidgets('a resume card shows the last result and opens the quiz', (tester) async {
    const play = PlayHistoryEntry(
      id: 'p1',
      correct: 4,
      total: 6,
      quiz: QuizCard(id: 'q1', title: 'Arab capitals', lang: 'en'),
    );
    final log = await pumpScreen(tester, const ResumeRail(title: 'Continue', plays: [play]));
    expect(find.text('Last time 4 of 6'), findsOneWidget);
    await tester.tap(find.text('Arab capitals'));
    await settle(tester);
    expect(log.single, '/quiz/q1');
  });
}
