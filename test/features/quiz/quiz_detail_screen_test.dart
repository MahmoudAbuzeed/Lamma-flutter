import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:lamma/core/app_mode/app_mode.dart';
import 'package:lamma/core/flags/feature_flags.dart';
import 'package:lamma/core/l10n/gen/l10n.dart';
import 'package:lamma/core/network/paged.dart';
import 'package:lamma/core/providers/core_providers.dart';
import 'package:lamma/core/theme/lamma_icons.dart';
import 'package:lamma/features/community/data/community_repository.dart';
import 'package:lamma/features/play/data/answer_way_controller.dart';
import 'package:lamma/features/quiz/data/quiz_repository.dart';
import 'package:lamma/features/quiz/domain/bank.dart';
import 'package:lamma/features/quiz/domain/leaderboard.dart';
import 'package:lamma/features/quiz/domain/mode.dart';
import 'package:lamma/features/quiz/domain/quiz_card.dart';
import 'package:lamma/features/quiz/domain/quiz_detail.dart';
import 'package:lamma/features/quiz/domain/quiz_enums.dart';
import 'package:lamma/features/quiz/presentation/format_label.dart';
import 'package:lamma/features/quiz/presentation/leaderboard_view.dart';
import 'package:lamma/features/quiz/presentation/quiz_detail_screen.dart';
import 'package:lamma/features/rooms/presentation/party_options.dart';
import 'package:lamma/shared/motion/motion.dart';
import 'package:lamma/shared/widgets/quiz_card_tile.dart';
import 'package:lamma/shared/widgets/widgets.dart';
import 'package:lamma_contracts/lamma_contracts.dart';
import 'package:mocktail/mocktail.dart';

import '../../helpers/fixtures.dart';
import '../../helpers/pump_screen.dart';

class _Community extends Mock implements CommunityRepository;

class _NoFavorites extends FavoriteIds {
  @override
  Future<Set<String>> build() async => const {};
}

final _detail = QuizDetail(
  card: const QuizCard(
    id: 'q1',
    title: 'Capitals of Africa',
    description: 'Fifty-four countries, one capital each.',
    lang: 'en',
    format: QuizFormat.classic,
    difficulty: Difficulty.expert,
    itemCount: 12,
    estimatedSeconds: 120,
    plays: 42,
    ratingSum: 9,
    ratingCount: 2,
    tags: ['africa', 'fixture:x'],
    author: Author(id: 'u2', name: 'Mona', username: 'mona'),
    category: TaxonomyRef(id: 'c1', slug: 'geography', nameEn: 'Geography', icon: '🌍'),
  ),
  modes: [officialMode('classic'), officialMode('speed-run')],
  myBest: const [MyBest(modeId: 'mode-classic', bestScore: 900)],
);

const _board = Leaderboard(
  entries: [
    LeaderboardEntry(rank: 1, userId: 'a', name: 'Omar', bestScore: 1200, country: 'EG'),
    LeaderboardEntry(rank: 2, userId: 'b', name: 'Salma', bestScore: 1100),
    LeaderboardEntry(rank: 3, userId: 'c', name: 'Hana', bestScore: 1000),
    LeaderboardEntry(rank: 4, userId: 'd', name: 'Youssef', bestScore: 900),
  ],
  me: LeaderboardMe(rank: 37, bestScore: 300),
);

List<Object> _overrides() => [
  quizDetailProvider('q1').overrideWith((ref) async => _detail),
  favoriteIdsProvider.overrideWith(_NoFavorites.new),
  // Play alone is the only button in the bottom bar; `which button leads` turns parties on.
  flagProvider(FlagKeys.party).overrideWithValue(false),
  leaderboardProvider(quizId: 'q1', modeId: 'mode-classic').overrideWith((ref) async => _board),
];

void main() {
  for (final locale in [en, arEG]) {
    testWidgets('the quiz page lays out with art, never emoji text (${locale.languageCode})', (
      tester,
    ) async {
      await pumpScreen(
        tester,
        const QuizDetailScreen(quizId: 'q1'),
        locale: locale,
        overrides: _overrides(),
      );
      expect(tester.takeException(), isNull);
      expect(find.text('Capitals of Africa'), findsOneWidget);
      expect(find.byType(QuizCover), findsOneWidget);
      expectNoEmojiText(tester);
    });
  }

  testWidgets('facts are chips with a picture or an icon and plain words', (tester) async {
    await pumpScreen(tester, const QuizDetailScreen(quizId: 'q1'), overrides: _overrides());
    for (final label in ['Type it', 'Geography', 'Expert quiz', '12 questions', '2 min', '4.5']) {
      expect(find.text(label), findsOneWidget, reason: label);
    }
    expect(find.text('42 plays'), findsOneWidget);
    expect(find.byIcon(LammaIcons.question), findsOneWidget);
    // The length of the quiz, and the time the picked mode gives.
    expect(find.byIcon(LammaIcons.timer), findsNWidgets(2));
    expect(find.text('Mona'), findsOneWidget);
    expect(find.text('Your best'), findsOneWidget);
    expect(find.text('900'), findsOneWidget);
    expect(find.text('africa'), findsOneWidget);
    expect(find.textContaining('fixture'), findsNothing);
  });

  group('choices or typing', () {
    Finder way(String label) =>
        find.descendant(of: find.byType(AnswerWaySegments), matching: find.text(label));

    Future<ProviderContainer> open(WidgetTester tester, QuizDetail detail) async {
      await pumpScreen(
        tester,
        const QuizDetailScreen(quizId: 'q1'),
        overrides: [
          quizDetailProvider('q1').overrideWith((ref) async => detail),
          ..._overrides().skip(1),
        ],
      );
      return ProviderScope.containerOf(tester.element(find.byType(QuizDetailScreen)));
    }

    QuizDetail withDoc(String fixture, {List<Mode>? modes}) => QuizDetail(
      card: _detail.card,
      doc: fixtureDetail(fixture).doc,
      modes: modes ?? _detail.modes,
    );

    testWidgets('is picked beside the play button and remembered', (tester) async {
      final c = await open(tester, withDoc('mcq-1'));
      expect(way('Choices'), findsOneWidget);
      expect(way('Typing'), findsOneWidget);
      expect(c.read(answerWayControllerProvider), AnswerWay.choices);
      expect(find.text('True or false and picture questions stay choices.'), findsNothing);

      await tester.tap(way('Typing'));
      await settle(tester);
      expect(c.read(answerWayControllerProvider), AnswerWay.typing);
      expect(c.read(prefsProvider).typeChoices, isTrue);
      // This quiz has true or false questions too, which nobody types.
      expect(find.text('True or false and picture questions stay choices.'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('is not offered where no question has choices of words', (tester) async {
      await open(tester, withDoc('classic-1'));
      expect(find.byType(AnswerWaySegments), findsNothing);
    });
  });

  testWidgets('scrolled up, a tab starts below the pinned bar and tabs, not under them', (
    tester,
  ) async {
    await pumpScreen(tester, const QuizDetailScreen(quizId: 'q1'), overrides: _overrides());
    // A short phone, so the page has to scroll for the header to collapse.
    tester.view.physicalSize = const Size(390 * 3, 760 * 3);
    await settle(tester);
    for (var i = 0; i < 8; i++) {
      await tester.drag(find.byType(NestedScrollView), const Offset(0, -250));
      await settle(tester);
    }
    final tabsBottom = tester.getBottomLeft(find.byType(TabBar)).dy;
    expect(tester.getTopLeft(find.text('How to play')).dy, greaterThanOrEqualTo(tabsBottom));
    expect(tester.takeException(), isNull);
  });

  testWidgets('the menu lists its actions with icons; Play opens the picked mode', (tester) async {
    final nav = await pumpScreen(
      tester,
      const QuizDetailScreen(quizId: 'q1'),
      overrides: _overrides(),
    );
    await tester.tap(find.byIcon(LammaIcons.more));
    await settle(tester);
    for (final label in ['Rate this quiz', 'Add to playlist', 'Share quiz', 'Report']) {
      expect(find.text(label), findsOneWidget, reason: label);
    }
    expectNoEmojiText(tester);
    await tester.tapAt(const Offset(10, 400));
    await settle(tester);
    await tester.tap(find.text("Let's play!"));
    await settle(tester);
    expect(nav.single, startsWith('/quiz/q1/play?mode=classic'));
  });

  testWidgets('About gives the description and how the format is played', (tester) async {
    await pumpScreen(tester, const QuizDetailScreen(quizId: 'q1'), overrides: _overrides());
    expect(find.text('Fifty-four countries, one capital each.'), findsOneWidget);
    expect(find.text('How to play'), findsOneWidget);
    expect(find.textContaining('A right answer fills its row'), findsOneWidget);
    expectNoEmojiText(tester);
  });

  test('a description that only repeats the title is not an about text', () {
    const card = QuizCard(id: 'q', title: 'Arab cities bingo', description: ' Arab cities bingo');
    expect(card.about, isNull);
    expect(const QuizCard(id: 'q', title: 't', description: '').about, isNull);
    expect(const QuizCard(id: 'q', title: 't', description: 'Real words').about, 'Real words');
  });

  test('every known format says how it is played', () async {
    final l10n = await L10n.delegate.load(const Locale('ar'));
    for (final f in QuizFormat.values) {
      expect(f.howTo(l10n), f == QuizFormat.unknown ? isNull : isNotEmpty, reason: f.name);
    }
  });

  testWidgets('the author opens the creator page', (tester) async {
    final nav = await pumpScreen(
      tester,
      const QuizDetailScreen(quizId: 'q1'),
      overrides: _overrides(),
    );
    await tester.tap(find.text('Mona'));
    await settle(tester);
    expect(nav, ['/creator/mona']);
  });

  for (final locale in [en, arEG]) {
    testWidgets('the leaderboard: a podium, medals on paper rows, my place below '
        '(${locale.languageCode})', (tester) async {
      await pumpScreen(
        tester,
        const LeaderboardView(quizId: 'q1', modeId: 'mode-classic'),
        locale: locale,
        motion: MotionScale.full,
        overrides: _overrides(),
      );
      expect(tester.takeException(), isNull);
      expect(find.byType(MiniPodium), findsOneWidget);
      // On the podium and in its row.
      expect(find.text('Omar'), findsNWidgets(2));
      expect(find.text('Youssef'), findsOneWidget);
      expect(find.text('4'), findsOneWidget);
      expect(find.text('37'), findsOneWidget);
      expect(find.text('300'), findsOneWidget);
      // Silver and bronze on the podium (gold wears the crown), then the three medal rows.
      expect(
        find.byWidgetPredicate(
          (w) => w is LammaEmoji && const ['🥇', '🥈', '🥉'].contains(w.emoji),
        ),
        findsNWidgets(5),
      );
      expectNoEmojiText(tester);
    });
  }

  testWidgets('the podium keeps its columns at a large text size', (tester) async {
    await pumpScreen(
      tester,
      Builder(
        builder: (context) => MediaQuery(
          data: MediaQuery.of(context).copyWith(textScaler: const TextScaler.linear(1.6)),
          child: Center(child: MiniPodium(top: _board.entries.take(3).toList())),
        ),
      ),
    );
    expect(tester.takeException(), isNull);
  });

  group('which button leads', () {
    // The real faces, so a cut label here is cut on a phone; the default test font draws every
    // glyph a full em wide.
    setUpAll(() async {
      for (final (family, file) in [
        ('Baloo', 'BalooBhaijaan2-Variable.ttf'),
        ('Readex', 'ReadexPro-Variable.ttf'),
        ('Cairo', 'Cairo-Variable.ttf'),
      ]) {
        final bytes = File('assets/fonts/$file').readAsBytesSync();
        await (FontLoader(family)..addFont(Future.value(ByteData.sublistView(bytes)))).load();
      }
    });

    bool leads({
      AppMode appMode = AppMode.party,
      bool hostPartyOn = true,
      String playContext = 'SOLO',
    }) => friendsLead(appMode: appMode, hostPartyOn: hostPartyOn, playContext: playContext);

    test('friends lead only on the party side, for a quiz opened on its own', () {
      expect(leads(), isTrue);
      expect(leads(appMode: AppMode.solo), isFalse);
      // No hosted party to offer.
      expect(leads(hostPartyOn: false), isFalse);
      // The Daily Dose and packs are solo by nature.
      expect(leads(playContext: 'DAILY'), isFalse);
      expect(leads(playContext: 'PACK'), isFalse);
    });

    // The party side with hosted parties on, which the other tests turn off.
    List<Object> partySide({QuizDetail? detail}) => [
      quizDetailProvider('q1').overrideWith((ref) async => detail ?? _detail),
      favoriteIdsProvider.overrideWith(_NoFavorites.new),
      leaderboardProvider(quizId: 'q1', modeId: 'mode-classic').overrideWith((ref) async => _board),
    ];
    const party = {'app_mode': 'party'};

    LammaButton button(WidgetTester tester, String label) =>
        tester.widget(find.widgetWithText(LammaButton, label));

    testWidgets('on the party side, friends lead and solo is the second button', (tester) async {
      final nav = await pumpScreen(
        tester,
        const QuizDetailScreen(quizId: 'q1'),
        prefs: party,
        overrides: partySide(),
      );
      expect(tester.takeException(), isNull);
      expect(button(tester, 'Play with friends').kind, LammaButtonKind.primary);
      expect(button(tester, 'Solo').kind, LammaButtonKind.secondary);
      expect(find.text("Let's play!"), findsNothing);
      // Friends first in reading order.
      expect(
        tester.getCenter(find.text('Play with friends')).dx,
        lessThan(tester.getCenter(find.text('Solo')).dx),
      );

      await tester.tap(find.text('Play with friends'));
      await settle(tester);
      // Straight to the party setup, with this quiz already picked.
      expect(nav.single, '/room/host?quiz=q1');
    });

    testWidgets('a mode picked on the page is the one the party opens on', (tester) async {
      final nav = await pumpScreen(
        tester,
        const QuizDetailScreen(quizId: 'q1'),
        prefs: party,
        overrides: partySide(),
      );
      await pick(tester, find.text('speed-run').first);
      await tester.tap(find.text('Play with friends'));
      await settle(tester);
      expect(nav.single, '/room/host?quiz=q1&mode=speed-run');
    });

    for (final slug in ['party', 'teams']) {
      testWidgets('with $slug picked the pack can still be played alone', (tester) async {
        final others = officialMode(slug, formats: ['CLASSIC']);
        final nav = await pumpScreen(
          tester,
          const QuizDetailScreen(quizId: 'q1'),
          overrides: [
            ...partySide(
              detail: slug == 'party'
                  ? QuizDetail(card: _detail.card, modes: [..._detail.modes, others])
                  : null,
            ),
            // Teams is not in the quiz's list; the page asks for it.
            flagProvider(FlagKeys.teamPlay).overrideWithValue(true),
            modesRepositoryProvider.overrideWithValue(
              FakeModes([
                officialMode('teams', formats: ['CLASSIC']),
              ]),
            ),
          ],
        );
        await pick(tester, find.text(slug).first);
        expect(button(tester, 'Play with friends').kind, LammaButtonKind.primary);
        expect(find.byType(DifficultyPicker), findsNothing);
        await tester.tap(find.text('Solo'));
        await settle(tester);
        expect(nav.single, startsWith('/quiz/q1/play?mode=classic'));
      });
    }

    testWidgets('a quiz a party cannot play offers no party', (tester) async {
      final map = QuizDetail(
        card: _detail.card.copyWith(format: QuizFormat.map),
        modes: _detail.modes,
      );
      await pumpScreen(
        tester,
        const QuizDetailScreen(quizId: 'q1'),
        prefs: party,
        overrides: partySide(detail: map),
      );
      expect(find.text('Play with friends'), findsNothing);
    });

    testWidgets('the second button still plays the picked mode alone', (tester) async {
      final handle = tester.ensureSemantics();
      final nav = await pumpScreen(
        tester,
        const QuizDetailScreen(quizId: 'q1'),
        prefs: party,
        overrides: partySide(),
      );
      // Short on screen, whole when read out.
      expect(find.bySemanticsLabel('Play solo'), findsOneWidget);
      await tester.tap(find.text('Solo'));
      await settle(tester);
      expect(nav.single, startsWith('/quiz/q1/play?mode=classic'));
      handle.dispose();
    });

    testWidgets('on the party side without hosted parties, Play leads as before', (tester) async {
      await pumpScreen(
        tester,
        const QuizDetailScreen(quizId: 'q1'),
        prefs: party,
        overrides: _overrides(),
      );
      expect(button(tester, "Let's play!").kind, LammaButtonKind.primary);
      expect(find.text('Play with friends'), findsNothing);
      expect(find.text('Solo'), findsNothing);
    });

    bool clipped(WidgetTester tester, String label) =>
        tester.renderObject<RenderParagraph>(find.text(label)).didExceedMaxLines;

    testWidgets('on the solo side, Play leads whole and friends is the short second button', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      final nav = await pumpScreen(
        tester,
        const QuizDetailScreen(quizId: 'q1'),
        overrides: partySide(),
      );
      expect(tester.takeException(), isNull);
      expect(button(tester, "Let's play!").kind, LammaButtonKind.primary);
      expect(button(tester, 'With friends').kind, LammaButtonKind.secondary);
      expect(clipped(tester, "Let's play!"), isFalse);
      expect(clipped(tester, 'With friends'), isFalse);
      // One row, the lead the wider button.
      expect(
        tester.getCenter(find.text("Let's play!")).dy,
        tester.getCenter(find.text('With friends')).dy,
      );
      expect(
        tester.getSize(find.widgetWithText(LammaButton, "Let's play!")).width,
        greaterThan(tester.getSize(find.widgetWithText(LammaButton, 'With friends')).width),
      );
      expect(find.bySemanticsLabel('Play with friends'), findsOneWidget);
      await tester.tap(find.text('With friends'));
      await settle(tester);
      expect(nav.single, '/room/host?quiz=q1');
      handle.dispose();
    });

    for (final locale in [en, arEG]) {
      testWidgets('neither label is cut on a narrow phone at a large text size '
          '(${locale.languageCode}, solo side)', (tester) async {
        await pumpScreen(
          tester,
          Builder(
            builder: (context) => MediaQuery(
              data: MediaQuery.of(context)
                  .copyWith(size: const Size(360, 780), textScaler: const TextScaler.linear(1.3)),
              child: const Align(
                alignment: Alignment.topCenter,
                child: SizedBox(width: 360, height: 780, child: QuizDetailScreen(quizId: 'q1')),
              ),
            ),
          ),
          locale: locale,
          overrides: partySide(),
        );
        expect(tester.takeException(), isNull);
        final labels = tester
            .widgetList<LammaButton>(find.byType(LammaButton))
            .map((b) => b.label)
            .toList();
        expect(labels, hasLength(2));
        for (final label in labels) {
          expect(clipped(tester, label), isFalse, reason: label);
        }
      });
    }

    for (final locale in [en, arEG]) {
      testWidgets('both buttons fit a narrow phone at a large text size '
          '(${locale.languageCode})', (tester) async {
        await pumpScreen(
          tester,
          Builder(
            builder: (context) => MediaQuery(
              data: MediaQuery.of(context)
                  .copyWith(size: const Size(360, 780), textScaler: const TextScaler.linear(1.3)),
              child: const Align(
                alignment: Alignment.topCenter,
                child: SizedBox(width: 360, height: 780, child: QuizDetailScreen(quizId: 'q1')),
              ),
            ),
          ),
          locale: locale,
          prefs: party,
          overrides: partySide(),
        );
        expect(tester.takeException(), isNull);
        expect(find.byType(LammaButton), findsNWidgets(2));
        for (final b in tester.widgetList<LammaButton>(find.byType(LammaButton))) {
          expect(clipped(tester, b.label), isFalse, reason: b.label);
        }
      });
    }
  });

  group('a topic', () {
    QuizDetail topic({BankState? bank, bool party = false}) => QuizDetail(
      card: _detail.card.copyWith(
        format: party ? QuizFormat.multipleChoice : QuizFormat.map,
        itemCount: 320,
        drawCount: 10,
      ),
      modes: _detail.modes,
      bank:
          bank ??
          const BankState(drawId: 'd1', drawCount: 10, total: 320, seen: 30, roundsLeft: 93),
    );

    List<Object> shows(QuizDetail detail) => [
      quizDetailProvider('q1').overrideWith((ref) async => detail),
      favoriteIdsProvider.overrideWith(_NoFavorites.new),
      leaderboardProvider(quizId: 'q1', modeId: 'mode-classic').overrideWith((ref) async => _board),
    ];

    for (final locale in [en, arEG]) {
      testWidgets('says how long a round is, how big the pool is and how far the player is '
          '(${locale.languageCode})', (tester) async {
        await pumpScreen(
          tester,
          const QuizDetailScreen(quizId: 'q1'),
          locale: locale,
          overrides: shows(topic()),
        );
        expect(tester.takeException(), isNull);
        expect(find.text('30 / 320'), findsOneWidget);
        expect(find.byType(LammaProgressBar), findsOneWidget);
        expectNoEmojiText(tester);
        if (locale != en) return;
        expect(find.text('10 questions a round'), findsOneWidget);
        expect(find.text('320 questions in the topic'), findsOneWidget);
        // The pool is never passed off as the length of a play.
        expect(find.text('320 questions'), findsNothing);
        expect(find.text('Your progress in this topic'), findsOneWidget);
      });
    }

    testWidgets('an ordinary quiz has no progress and counts all its questions', (tester) async {
      await pumpScreen(tester, const QuizDetailScreen(quizId: 'q1'), overrides: _overrides());
      expect(find.text('12 questions'), findsOneWidget);
      expect(find.byType(LammaProgressBar), findsNothing);
      expect(find.textContaining('a round'), findsNothing);
    });

    testWidgets('finished: it says so, and there is nothing to play alone', (tester) async {
      final nav = await pumpScreen(
        tester,
        const QuizDetailScreen(quizId: 'q1'),
        overrides: shows(
          topic(bank: const BankState(drawCount: 10, total: 320, seen: 320, finished: true)),
        ),
      );
      expect(tester.takeException(), isNull);
      expect(find.text('You finished this topic'), findsOneWidget);
      final play = tester.widget<LammaButton>(find.widgetWithText(LammaButton, "Let's play!"));
      expect(play.onPressed, isNull);
      // The level picker belongs to a play there is none of.
      expect(find.byType(DifficultyPicker), findsNothing);
      await tester.tap(find.text('Other topics'));
      await settle(tester);
      expect(nav.single, '/topics');
    });

    testWidgets('finished, a party can still play it', (tester) async {
      final nav = await pumpScreen(
        tester,
        const QuizDetailScreen(quizId: 'q1'),
        overrides: shows(
          topic(
            party: true,
            bank: const BankState(drawCount: 10, total: 320, seen: 320, finished: true),
          ),
        ),
      );
      expect(tester.takeException(), isNull);
      expect(find.text("Let's play!"), findsNothing);
      await tester.tap(find.widgetWithText(LammaButton, 'Play with friends'));
      await settle(tester);
      expect(nav.single, '/room/host?quiz=q1');
    });
  });

  group('commenting', () {
    Future<_Community> open(WidgetTester tester, {required bool guest}) async {
      final repo = _Community();
      when(() => repo.addComment(any(), any()))
          .thenAnswer((_) async => const Comment(id: 'c1', body: 'Nice one'));
      await pumpScreen(
        tester,
        const QuizDetailScreen(quizId: 'q1'),
        auth: guest ? guestAuth() : memberAuth(),
        overrides: [
          ..._overrides(),
          communityRepositoryProvider.overrideWithValue(repo),
          quizCommentsProvider('q1').overrideWith((ref) async => const Paged<Comment>(items: [])),
        ],
      );
      await tester.tap(find.text('Comments'));
      await settle(tester);
      await tester.enterText(find.byType(TextField), 'Nice one');
      await tester.tap(find.byIcon(LammaIcons.send));
      await settle(tester);
      return repo;
    }

    testWidgets('a guest is asked to sign in, and nothing is sent', (tester) async {
      final repo = await open(tester, guest: true);
      expect(find.byType(AccountGateSheet), findsOneWidget);
      expect(find.text('Create an account to join the conversation.'), findsOneWidget);
      verifyNever(() => repo.addComment(any(), any()));
      // What they wrote is still there for after they sign in.
      await tester.tap(find.widgetWithText(LammaButton, 'Not now'));
      await settle(tester);
      expect(find.text('Nice one'), findsOneWidget);
      verifyNever(() => repo.addComment(any(), any()));
    });

    testWidgets('a member just comments', (tester) async {
      final repo = await open(tester, guest: false);
      expect(find.byType(AccountGateSheet), findsNothing);
      verify(() => repo.addComment('q1', 'Nice one')).called(1);
    });
  });
}
