import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lamma/core/flags/feature_flags.dart';
import 'package:lamma/core/providers/core_providers.dart';
import 'package:lamma/core/theme/lamma_icons.dart';
import 'package:lamma/features/dares/data/dares_repository.dart';
import 'package:lamma/features/dares/domain/dare.dart';
import 'package:lamma/features/dares/presentation/dare_widgets.dart';
import 'package:lamma/features/play/domain/answer_payload.dart';
import 'package:lamma/features/play/domain/play_models.dart';
import 'package:lamma/features/play/engine/play_session.dart';
import 'package:lamma/features/play/engine/play_session_state.dart';
import 'package:lamma/features/play/presentation/results_screen.dart';
import 'package:lamma/features/progress/data/progress_repository.dart';
import 'package:lamma/features/progress/domain/progress.dart';
import 'package:lamma/features/quiz/domain/bank.dart';
import 'package:lamma/features/quiz/domain/quiz_detail.dart';
import 'package:lamma/features/share/presentation/share_result.dart';
import 'package:lamma/features/topics/presentation/topic_progress.dart';
import 'package:lamma/shared/audio/sfx_service.dart';
import 'package:lamma/shared/motion/motion.dart';
import 'package:lamma/shared/widgets/widgets.dart';
import 'package:lamma_contracts/lamma_contracts.dart';

import '../../helpers/fixtures.dart';
import '../../helpers/pump_screen.dart';
import '../../helpers/ui_fixtures.dart';

class _Session extends PlaySession {
  _Session(this.preset);

  final PlaySessionState preset;

  @override
  PlaySessionState build(PlayArgs args) => preset;
}

/// Answers the check call for a question left open.
class _RevealingSession extends _Session {
  _RevealingSession(super.preset);

  @override
  Future<Reveal?> revealOf(String itemId) async => Reveal(text: 'Answer of $itemId');
}

class _SoundOff extends SoundEnabled {
  @override
  bool build() => false;
}

class _Queue extends BadgeUnlockQueue {
  _Queue(this.badges);

  final List<Map<String, dynamic>> badges;

  @override
  List<Map<String, dynamic>> build() => badges;
}

const _badge = <String, dynamic>{
  'slug': 'first-play',
  'name': 'First play',
  'description': 'Finish your first quiz',
  'icon': '🏅',
  'level': 1,
  'maxLevel': 3,
  'xpReward': 50,
};

/// A scored play of the mcq fixture: one right, one wrong at a HARD penalty, three skipped.
PlaySessionState _played({ProgressDelta? progress, int? rank = 12}) {
  final detail = fixtureDetail('mcq-1');
  return PlaySessionState(
    status: PlayStatus.submitted,
    detail: detail,
    mode: detail.modes.first,
    items: detail.doc!.items,
    difficulty: DifficultyLevel.hard,
    answers: const {
      'm1': ItemAnswer(payload: OptionAnswer('a'), latencyMs: 900, correct: true, points: 500),
      'm2': ItemAnswer(payload: OptionAnswer('b'), latencyMs: 900, correct: false),
    },
    result: PlayResult(
      playId: 'p1',
      score: 750,
      maxScore: 2500,
      correct: 3,
      total: 5,
      bestStreak: 2,
      xpAwarded: 30,
      rank: rank,
      perItem: const [
        PerItemResult(itemId: 'm1', points: 500, isCorrect: true),
        PerItemResult(
          itemId: 'm2',
          points: -250,
          reveal: Reveal(text: '11'),
          explanation: 'Eleven a side.',
        ),
      ],
      progress: progress,
    ),
  );
}

Future<NavLog> _pump(
  WidgetTester tester,
  PlaySessionState state, {
  Locale locale = en,
  MotionScale motion = MotionScale.off,
  List<Map<String, dynamic>> badges = const [],
  bool revealing = false,
  Daily? daily,
  ValueListenable<Progress>? progress,
  Dare? dare,
}) async {
  final nav = await pumpScreen(
    tester,
    ResultsScreen(quizId: state.detail!.id, modeRef: 'classic', dare: dare?.code),
    locale: locale,
    motion: motion,
    overrides: [
      playSessionProvider(PlayArgs(quizId: state.detail!.id, modeRef: 'classic', dare: dare?.code))
          .overrideWith(() => revealing ? _RevealingSession(state) : _Session(state)),
      flagProvider(FlagKeys.scoreDares).overrideWithValue(true),
      if (dare != null) dareProvider(dare.code).overrideWith((ref) async => dare),
      soundEnabledProvider.overrideWith(_SoundOff.new),
      badgeUnlockQueueProvider.overrideWith(() => _Queue(badges)),
      dailyProvider.overrideWith((ref) async => daily ?? dailyFixture),
      progressProvider.overrideWith((ref) async {
        if (progress == null) return progressFixture;
        void again() => ref.invalidateSelf();
        progress.addListener(again);
        ref.onDispose(() => progress.removeListener(again));
        return progress.value;
      }),
    ],
  );
  // Past the beat the screen waits before it shows unlocked badges.
  await tester.pump(const Duration(milliseconds: 1600));
  await settle(tester);
  return nav;
}

/// The same play as a round of a topic, with where the server says the player now stands.
PlaySessionState _topicRound({required BankState after}) {
  final s = _played();
  return s.copyWith(
    detail: asTopic(s.detail!),
    result: s.result!.copyWith(bank: after),
  );
}

void main() {
  testWidgets('a round the server takes as a dare can be sent as one', (tester) async {
    final s = _played();
    await _pump(tester, s);
    expect(find.byType(SendDareCard), findsNothing);
    expect(find.byType(ShareResultButton), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    await _pump(tester, s.copyWith(result: s.result!.copyWith(canDare: true)));
    expect(find.byType(SendDareCard), findsOneWidget);
    expect(find.byType(ShareResultButton), findsNothing);
    expectNoEmojiText(tester);
  });

  testWidgets('the round of a dare ends on both scores, and is not played again', (tester) async {
    await _pump(
      tester,
      _played(),
      dare: Dare(
        code: 'ABCD2345',
        link: 'https://l/d/ABCD2345',
        from: const DarePlayer(id: 'u2', name: 'Omar'),
        expiresAt: DateTime.now().add(const Duration(hours: 1)),
        score: 940,
        myAnswer: const DareAnswer(score: 750),
      ),
    );
    expect(find.byType(DareSides), findsOneWidget);
    expect(find.text('Omar is still ahead'), findsOneWidget);
    expect(find.text('Play again'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('one pane holds the stars, the score and what the play earned', (tester) async {
    await _pump(tester, _played());
    expect(tester.takeException(), isNull);
    expect(find.byType(GlassPane), findsOneWidget);
    final pane = find.byType(GlassPane);
    Finder onPane(Finder f) => find.descendant(of: pane, matching: f);
    expect(tester.widget<CountUp>(onPane(find.byType(CountUp))).value, 750);
    expect(onPane(find.text('3 of 5 correct')), findsOneWidget);
    expect(onPane(find.byIcon(LammaIcons.starFilled)), findsOneWidget);
    expect(onPane(find.byIcon(LammaIcons.star)), findsNWidgets(2));
    expect(onPane(find.text('Hard')), findsOneWidget);
    expect(onPane(find.text('New best!')), findsOneWidget);
    expect(onPane(find.byType(StatChip)), findsNWidgets(3));
    expect(onPane(find.text('2')), findsOneWidget);
    expect(onPane(find.text('+30')), findsOneWidget);
    expect(onPane(find.text('#12')), findsOneWidget);
    expect(find.text('Level up!'), findsNothing);
    expectNoEmojiText(tester);
  });

  testWidgets('a game ends on its name with no topic to finish, and can be shared', (tester) async {
    final s = _topicRound(after: const BankState(total: 150, drawCount: 10));
    final game = s.copyWith(
      detail: QuizDetail(
        card: s.detail!.card.copyWith(tags: const ['game:hidden-picture']),
        doc: s.detail!.doc,
        modes: s.detail!.modes,
      ),
    );
    await _pump(tester, game);
    expect(find.byType(TopicProgressCard), findsNothing);
    expect(find.byType(ShareResultButton), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a wrong answer at a penalty reads -250 and shows the right one', (tester) async {
    await _pump(tester, _played());
    expect(find.text('+500'), findsOneWidget);
    expect(find.text('-250'), findsOneWidget);
    expect(find.textContaining('+-'), findsNothing);
    expect(find.text('11'), findsOneWidget);
    expect(find.text('Eleven a side.'), findsOneWidget);
    expect(find.byIcon(LammaIcons.checkCircle), findsOneWidget);
    expect(find.byIcon(LammaIcons.cancelCircle), findsOneWidget);
    expect(find.byIcon(LammaIcons.radioOff), findsNWidgets(3));
  });

  testWidgets('a level-up and the missions the play completed are listed', (tester) async {
    await _pump(
      tester,
      _played(
        progress: const ProgressDelta(
          level: {'level': 4, 'previousLevel': 3},
          missions: [
            {'slug': 'play-3', 'rewardXp': 20, 'rewardCoins': 10},
          ],
        ),
      ),
    );
    expect(tester.takeException(), isNull);
    final pane = find.byType(GlassPane);
    expect(find.descendant(of: pane, matching: find.text('Level up!')), findsOneWidget);
    expect(find.descendant(of: pane, matching: find.text('Level 4')), findsOneWidget);
    // By its title, as on Home, never by the slug the play names it with.
    expect(find.text('Play 3 quizzes'), findsOneWidget);
    expect(find.text('play-3'), findsNothing);
    expect(find.text('+20'), findsOneWidget);
    expect(find.text('+10'), findsOneWidget);
    expectNoEmojiText(tester);
  });

  testWidgets('a mission the day does not list is still not shown by its slug', (tester) async {
    await _pump(
      tester,
      _played(
        progress: const ProgressDelta(
          missions: [
            {'slug': 'perfect-1', 'rewardXp': 80, 'rewardCoins': 15},
          ],
        ),
      ),
    );
    expect(find.text('Mission complete'), findsOneWidget);
    expect(find.text('perfect-1'), findsNothing);
    expect(find.text('+80'), findsOneWidget);
  });

  testWidgets('badge rewards that land after the play carry the level further', (tester) async {
    // 280 XP from the play and its mission is level 3; the badges it unlocked make it 5.
    final progress = ValueNotifier(progressFixture.copyWith(level: 3));
    addTearDown(progress.dispose);
    await _pump(
      tester,
      _played(progress: const ProgressDelta(level: {'level': 3, 'previousLevel': 1})),
      progress: progress,
    );
    expect(find.text('Level 3'), findsOneWidget);

    progress.value = progressFixture.copyWith(level: 5);
    await settle(tester);
    expect(find.text('Level 5'), findsOneWidget);
    expect(find.text('Level 3'), findsNothing);
  });

  testWidgets('a level reached by the badges alone is a level-up too', (tester) async {
    final progress = ValueNotifier(progressFixture.copyWith(level: 4));
    addTearDown(progress.dispose);
    await _pump(
      tester,
      _played(progress: const ProgressDelta(level: {'level': 3, 'previousLevel': 3})),
      progress: progress,
    );
    expect(find.text('Level up!'), findsOneWidget);
    expect(find.text('Level 4'), findsOneWidget);
  });

  testWidgets('a level read before the play was counted does not take one away', (tester) async {
    final progress = ValueNotifier(progressFixture.copyWith(level: 3));
    addTearDown(progress.dispose);
    await _pump(
      tester,
      _played(progress: const ProgressDelta(level: {'level': 4, 'previousLevel': 3})),
      progress: progress,
    );
    expect(find.text('Level 4'), findsOneWidget);
  });

  testWidgets('a play that does not rank shows a dash; Arabic at full motion lays out', (
    tester,
  ) async {
    await _pump(
      tester,
      _played(rank: null, progress: const ProgressDelta(level: {'level': 2, 'previousLevel': 1})),
      locale: arEG,
      motion: MotionScale.full,
    );
    expect(tester.takeException(), isNull);
    expect(find.text('—'), findsOneWidget);
    expectNoEmojiText(tester);
  });

  testWidgets('a play the app was left during says why it does not rank', (tester) async {
    await _pump(tester, _played(rank: null).copyWith(leftApp: true));
    expect(
      find.text("You left the app during the quiz, so this play won't go on the leaderboard."),
      findsOneWidget,
    );
    // A scope keeps the overrides it was built with: start a new tree.
    await tester.pumpWidget(const SizedBox());
    await _pump(tester, _played(rank: null));
    expect(find.textContaining('You left the app'), findsNothing);
  });

  testWidgets('a question left open reads as not answered, never as a miss', (tester) async {
    await _pump(tester, _played());
    // m1 right, m2 wrong, three left open.
    expect(find.text('Not answered'), findsNWidgets(3));
    expect(find.byIcon(LammaIcons.cancelCircle), findsOneWidget);
  });

  testWidgets('a question left open can show its answer on a tap', (tester) async {
    await _pump(tester, _played(), revealing: true);
    expect(find.text('Show the answer'), findsNWidgets(3));
    await tester.tap(find.text('Show the answer').first);
    await settle(tester);
    expect(find.textContaining('Answer of '), findsOneWidget);
    expect(find.text('Show the answer'), findsNWidgets(2));
  });

  testWidgets('an order quiz is reviewed in the right order', (tester) async {
    final detail = fixtureDetail('orderup-1');
    final played = detail.doc!.items.reversed.toList();
    final payload = OrderAnswer([for (final i in played) i.id]);
    await _pump(
      tester,
      PlaySessionState(
        status: PlayStatus.submitted,
        detail: detail,
        mode: detail.modes.first,
        items: played,
        answers: {
          for (final i in played)
            i.id: ItemAnswer(payload: payload, latencyMs: 900, correct: false),
        },
        result: PlayResult(
          playId: 'p1',
          score: 0,
          maxScore: 600,
          correct: 0,
          total: 6,
          perItem: [
            for (final (n, i) in detail.doc!.items.indexed)
              PerItemResult(
                itemId: i.id,
                points: 0,
                reveal: Reveal(orderIndex: n),
              ),
          ],
        ),
      ),
    );
    final first = tester.getTopLeft(find.text('محمد نجيب')).dy;
    final last = tester.getTopLeft(find.text('عبد الفتاح السيسي')).dy;
    expect(first, lessThan(last));
  });

  testWidgets('a play that does not rank is never a new record', (tester) async {
    await _pump(tester, _played());
    expect(find.text('New best!'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    await _pump(tester, _played(rank: null).copyWith(leftApp: true));
    expect(find.text('New best!'), findsNothing);
  });

  testWidgets('an unlocked badge turns over in a dialog, then stays as a row', (tester) async {
    await _pump(tester, _played(), badges: const [_badge]);
    expect(tester.takeException(), isNull);
    expect(find.byType(Dialog), findsOneWidget);
    expect(find.text('First play'), findsNWidgets(2));
    expect(find.text('+50'), findsNWidgets(2));
    expectNoEmojiText(tester);
    await tester.tap(find.text('OK'));
    await settle(tester);
    expect(find.byType(Dialog), findsNothing);
    expect(find.text('First play'), findsOneWidget);
    expect(find.text('Finish your first quiz'), findsOneWidget);
  });

  group('a round of a topic', () {
    for (final locale in [en, arEG]) {
      testWidgets('goes on to the next round and shows how far the player is '
          '(${locale.languageCode})', (tester) async {
        final state = _topicRound(
          after: const BankState(drawCount: 5, total: 320, seen: 30, roundsLeft: 186),
        );
        final nav = await _pump(tester, state, locale: locale);
        expect(tester.takeException(), isNull);
        expect(find.text('30 / 320'), findsOneWidget);
        expect(find.byType(LammaProgressBar), findsOneWidget);
        expectNoEmojiText(tester);
        if (locale != en) return;
        expect(find.text('Your progress in this topic'), findsOneWidget);
        expect(find.text('Play again'), findsNothing);
        await tester.tap(find.text('Next round'));
        await settle(tester);
        expect(nav.single, startsWith('/quiz/${state.detail!.id}/play?mode=classic'));
      });
    }

    testWidgets('the last round says the topic is finished and offers no other', (tester) async {
      final nav = await _pump(
        tester,
        _topicRound(after: const BankState(drawCount: 5, total: 320, seen: 320, finished: true)),
      );
      expect(tester.takeException(), isNull);
      expect(find.text('You finished this topic'), findsOneWidget);
      expect(find.text('Next round'), findsNothing);
      expect(find.text('Play again'), findsNothing);
      expect(find.widgetWithText(LammaButton, 'Done'), findsOneWidget);
      await tester.tap(find.text('Other topics'));
      await settle(tester);
      expect(nav.single, '/topics');
    });

    testWidgets('until the play has landed, the next round is still on offer', (tester) async {
      final s = _played();
      await _pump(
        tester,
        s.copyWith(detail: asTopic(s.detail!), status: PlayStatus.finished, result: null),
      );
      expect(find.text('Next round'), findsOneWidget);
      expect(find.text('Your progress in this topic'), findsNothing);
    });

    testWidgets('an ordinary quiz still says Play again', (tester) async {
      await _pump(tester, _played());
      expect(find.text('Play again'), findsOneWidget);
      expect(find.text('Next round'), findsNothing);
      expect(find.byType(LammaProgressBar), findsNothing);
    });
  });
}
