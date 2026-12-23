import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lamma/features/home/presentation/widgets/home_widgets.dart';
import 'package:lamma/features/play/domain/play_models.dart';
import 'package:lamma/features/progress/domain/progress.dart';
import 'package:lamma/features/quiz/domain/quiz_card.dart';
import 'package:lamma/shared/audio/haptics_service.dart';
import 'package:lamma/shared/motion/motion.dart';
import 'package:lamma/shared/widgets/widgets.dart';

import '../../helpers/pump_screen.dart';
import '../../helpers/ui_fixtures.dart';

class _Haptics extends HapticsService {
  _Haptics() : super(enabled: () => true, heartbeatEnabled: () => false);

  int corrects = 0;

  @override
  void correct() => corrects++;
}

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
    // The ring holds the level; the line under the greeting is the way to the next one.
    expect(find.text('Level 9'), findsNothing);
    expect(find.text('210 XP to go'), findsOneWidget);
    expect(find.bySemanticsLabel('210 XP to the next level'), findsOneWidget);
    expect(find.text('9'), findsOneWidget);
  });

  group('a balance that rises', () {
    Future<ValueNotifier<int>> pumpHeader(WidgetTester tester, MotionScale motion) async {
      final coins = ValueNotifier(120);
      addTearDown(coins.dispose);
      await pumpScreen(
        tester,
        ValueListenableBuilder(
          valueListenable: coins,
          builder: (context, value, _) => HomeHeader(
            name: 'Mona Adel',
            greeting: 'Hi Mona',
            progress: Progress(coins: value, streak: const Streak(currentStreak: 4)),
          ),
        ),
        motion: motion,
      );
      return coins;
    }

    int shown(WidgetTester tester) => int.parse(
      tester
          .widget<Text>(
            find.descendant(of: find.byType(RollingStatChip).last, matching: find.byType(Text)),
          )
          .data!,
    );

    testWidgets('rolls to its new value', (tester) async {
      final coins = await pumpHeader(tester, MotionScale.full);
      // Nothing moves when Home opens.
      expect(shown(tester), 120);
      expect(tester.hasRunningAnimations, isFalse);

      coins.value = 180;
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 150));
      expect(shown(tester), inExclusiveRange(120, 180));
      await settle(tester);
      expect(shown(tester), 180);
      expect(tester.hasRunningAnimations, isFalse);
    });

    testWidgets('lands at once with motion off', (tester) async {
      final coins = await pumpHeader(tester, MotionScale.off);
      coins.value = 180;
      await tester.pump();
      expect(shown(tester), 180);
      expect(tester.hasRunningAnimations, isFalse);
    });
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

  testWidgets('the clock is the time left until the dose is played, then the wait for the next', (
    tester,
  ) async {
    await pumpScreen(tester, DailyDoseHero(daily: dailyFixture));
    expect(find.byType(HeroPane), findsOneWidget);
    expect(find.text('Time left'), findsOneWidget);
    expect(find.text('Next dose in'), findsNothing);

    await pumpScreen(
      tester,
      DailyDoseHero(
        daily: dailyFixture.copyWith(played: const {'score': 400, 'correct': 4, 'total': 6}),
      ),
    );
    // Played, it gives the top of the page back: a row on paper, not the lit pane.
    expect(find.byType(HeroPane), findsNothing);
    expect(find.text('Done for today'), findsOneWidget);
    expect(find.text('Next dose in'), findsOneWidget);
    expect(find.text('Time left'), findsNothing);
    expect(tester.getSize(find.byType(DailyDoseHero)).height, lessThan(96));
  });

  testWidgets('played while Home is open, the dose folds down to its row', (tester) async {
    const result = {'score': 400, 'correct': 4, 'total': 6};
    final daily = ValueNotifier(dailyFixture);
    addTearDown(daily.dispose);
    final log = await pumpScreen(
      tester,
      Align(
        alignment: Alignment.topCenter,
        child: ValueListenableBuilder(
          valueListenable: daily,
          builder: (context, value, _) => DailyDoseHero(daily: value),
        ),
      ),
      motion: MotionScale.full,
    );
    final dose = find.byType(DailyDoseHero);
    final tall = tester.getSize(dose).height;

    daily.value = dailyFixture.copyWith(played: result);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 120));
    // The row is there at once, the pane fades over it, and the room the pane held is given
    // back over a moment.
    expect(find.text('4 of 6 correct'), findsOneWidget);
    expect(find.byType(HeroPane), findsOneWidget);
    expect(tester.getSize(dose).height, allOf(lessThan(tall), greaterThan(96)));
    await settle(tester);
    expect(find.byType(HeroPane), findsNothing);
    expect(tester.getSize(dose).height, lessThan(96));

    // The way in went with the pane: a tap on the row opens the quiz page, not a play.
    await tester.tap(dose);
    await settle(tester);
    expect(log.single, startsWith('/quiz/'));
  });

  group('a mission that completes', () {
    const open = Mission(id: 'a', slug: 'play-3', title: 'Play 3 quizzes', rule: {'target': 3});
    final done = open.copyWith(progress: 3, completedAt: DateTime(2026, 12, 22));

    Future<(ValueNotifier<Mission>, ValueNotifier<bool>, _Haptics)> pumpCard(
      WidgetTester tester, {
      MotionScale motion = MotionScale.full,
      Mission first = open,
    }) async {
      final mission = ValueNotifier(first);
      final visible = ValueNotifier(true);
      final haptics = _Haptics();
      addTearDown(mission.dispose);
      addTearDown(visible.dispose);
      await pumpScreen(
        tester,
        ListenableBuilder(
          listenable: Listenable.merge([mission, visible]),
          builder: (context, _) => TickerMode(
            enabled: visible.value,
            child: MissionsCard(missions: [mission.value], onPlay: () {}),
          ),
        ),
        motion: motion,
        overrides: [hapticsProvider.overrideWithValue(haptics)],
      );
      return (mission, visible, haptics);
    }

    testWidgets('is marked once, with a pop', (tester) async {
      final (mission, _, haptics) = await pumpCard(tester);
      mission.value = done;
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
      expect(haptics.corrects, 1);
      expect(tester.hasRunningAnimations, isTrue);
      await tester.pump(const Duration(seconds: 3));
      await settle(tester);
      expect(tester.hasRunningAnimations, isFalse);

      // The same finished mission again (a refresh) is not news.
      mission.value = done.copyWith(progress: 4);
      await tester.pump();
      await settle(tester);
      expect(haptics.corrects, 1);
    });

    testWidgets('behind the play screen it waits until Home is seen again', (tester) async {
      final (mission, visible, haptics) = await pumpCard(tester);
      visible.value = false;
      await tester.pump();
      mission.value = done;
      await tester.pump();
      await settle(tester);
      expect(haptics.corrects, 0);

      visible.value = true;
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
      expect(haptics.corrects, 1);
      await tester.pump(const Duration(seconds: 3));
      await settle(tester);
    });

    testWidgets('out of sight it waits until the row is scrolled to', (tester) async {
      final mission = ValueNotifier(open);
      final haptics = _Haptics();
      addTearDown(mission.dispose);
      // The tab bar floats over the bottom of the page: under it is out of sight too.
      const bar = 120.0;
      await pumpScreen(
        tester,
        Builder(
          builder: (context) => MediaQuery(
            data: MediaQuery.of(context).copyWith(padding: const EdgeInsets.only(bottom: bar)),
            child: SingleChildScrollView(
              child: Column(
                children: [
                  const SizedBox(height: 2800 - bar),
                  ValueListenableBuilder(
                    valueListenable: mission,
                    builder: (context, value, _) => MissionsCard(missions: [value], onPlay: () {}),
                  ),
                  const SizedBox(height: 1200),
                ],
              ),
            ),
          ),
        ),
        motion: MotionScale.full,
        overrides: [hapticsProvider.overrideWithValue(haptics)],
      );
      mission.value = done;
      await tester.pump();
      await settle(tester);
      expect(haptics.corrects, 0);

      // Passing by is not looking: it waits for the page to come to rest on the row.
      final drag = await tester.startGesture(tester.getCenter(find.byType(SingleChildScrollView)));
      await drag.moveBy(const Offset(0, -300));
      await drag.moveBy(const Offset(0, -300));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
      expect(haptics.corrects, 0);
      await drag.up();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
      expect(haptics.corrects, 1);
      await tester.pump(const Duration(seconds: 3));
      await settle(tester);

      // Scrolling on is not news.
      await tester.drag(find.byType(SingleChildScrollView), const Offset(0, -200));
      await settle(tester);
      expect(haptics.corrects, 1);
    });

    testWidgets('one that was done when Home opened says nothing', (tester) async {
      final (_, _, haptics) = await pumpCard(tester, first: done);
      await settle(tester);
      expect(haptics.corrects, 0);
      expect(tester.hasRunningAnimations, isFalse);
    });

    testWidgets('with motion off nothing moves', (tester) async {
      final (mission, _, _) = await pumpCard(tester, motion: MotionScale.off);
      mission.value = done;
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
      expect(tester.hasRunningAnimations, isFalse);
    });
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
