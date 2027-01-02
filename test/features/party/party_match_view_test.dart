import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lamma/core/socket/ack.dart';
import 'package:lamma/core/theme/theme.dart';
import 'package:lamma/features/call/data/call_controller.dart';
import 'package:lamma/features/match/data/match_controller.dart';
import 'package:lamma/features/match/domain/match_models.dart';
import 'package:lamma/features/match/presentation/live_match_screen.dart';
import 'package:lamma/features/match/presentation/party/party_judge_view.dart';
import 'package:lamma/features/match/presentation/party/party_parts.dart';
import 'package:lamma/features/match/presentation/party/party_players_card.dart';
import 'package:lamma/features/match/presentation/party/wager_grid.dart';
import 'package:lamma/features/play/domain/answer_payload.dart';
import 'package:lamma/features/play/domain/play_models.dart';
import 'package:lamma/features/quiz/domain/quiz_document.dart';
import 'package:lamma/features/quiz/domain/quiz_enums.dart';
import 'package:lamma/shared/motion/motion.dart';
import 'package:lamma/shared/widgets/widgets.dart';
import 'package:lamma_contracts/lamma_contracts.dart' show Difficulty;

import '../../helpers/call_count.dart';
import '../../helpers/pump_screen.dart';

/// What the fake server holds back, set by a test.
class _Held {
  /// Holds the server's answer to a verdict while it is not completed.
  Completer<void>? verdict;
}

/// A match whose state the test sets, and which records what the screen asks of it.
class _Match extends MatchController {
  _Match(this.initial);

  final LiveMatchState initial;
  final answers = <(AnswerPayload, int?)>[];
  final verdicts = <(String, bool)>[];
  final held = _Held();
  final votes = <String>[];
  final bets = <int>[];
  final changedTo = <int>[];
  final nexts = CallCount();

  @override
  LiveMatchState build(String matchId) => initial;

  @override
  Future<String?> answer(AnswerPayload payload, {int? wager}) async {
    answers.add((payload, wager));
    state = state.copyWith(myAnswer: payload, answerStatus: 'accepted', pick: wager);
    return 'accepted';
  }

  @override
  Future<bool> changePick(int value) async {
    changedTo.add(value);
    state = state.copyWith(pick: value);
    return true;
  }

  @override
  Future<AckErr<Map<String, dynamic>>?> overrideVerdict(String userId, bool isCorrect) async {
    verdicts.add((userId, isCorrect));
    await held.verdict?.future;
    return null;
  }

  @override
  Future<AckErr<Map<String, dynamic>>?> next() async {
    nexts.add();
    return null;
  }

  @override
  Future<bool> vote(String difficulty) async {
    votes.add(difficulty);
    state = state.copyWith(myVote: difficulty);
    return true;
  }

  @override
  Future<bool> finaleWager(int points) async {
    bets.add(points);
    state = state.copyWith(finaleBet: points);
    return true;
  }

  @override
  Future<void> resync() async {}
}

class _Call extends CallController {
  @override
  CallState build(String roomId) => const CallState();
}

Widget _stressed(Widget screen) => Builder(
  builder: (context) => MediaQuery(
    data: MediaQuery.of(context).copyWith(textScaler: const TextScaler.linear(1.3)),
    child: Align(
      alignment: Alignment.topCenter,
      child: SizedBox(width: 360, child: screen),
    ),
  ),
);

const _table = <String, dynamic>{
  'timer': {'kind': 'perItem', 'seconds': 30},
  'party': {'enabled': true, 'hostPlays': true, 'flow': 'table'},
};
const _referee = <String, dynamic>{
  'timer': {'kind': 'perItem', 'seconds': 30},
  'party': {'enabled': true},
};

const _mona = Standing(userId: 'u1', name: 'Mona Adel', score: 12);
const _omar = Standing(userId: 'u2', name: 'Omar', score: 7);
const _salma = Standing(userId: 'u3', name: 'Salma the very long named', score: -3);

/// Who is looking at the screen, and in which kind of party.
enum _Seat {
  tableHost(_table, 'u1', [_mona, _omar, _salma]),
  tablePlayer(_table, 'u2', [_mona, _omar, _salma]),
  referee(_referee, 'u1', [_omar, _salma]),
  refereePlayer(_referee, 'h1', [_mona, _omar, _salma]);

  const _Seat(this.rules, this.host, this.standings);

  final Map<String, dynamic> rules;
  final String host;
  final List<Standing> standings;

  bool get isHost => host == 'u1';
  bool get table => rules == _table;
  bool get plays => this != referee;
}

MatchItem _item(int idx, {bool finale = false, InputKind kind = InputKind.typed}) => MatchItem(
  itemIdx: idx,
  timeLimitMs: 30000,
  finale: finale,
  difficulty: finale ? 'HARD' : null,
  item: QuizItem(
    id: 'i$idx',
    difficulty: Difficulty.medium,
    prompt: const ItemPrompt(
      kind: PromptKind.text,
      text: 'Which film is this scene from, and who directed it?',
    ),
    input: ItemInput(
      kind: kind,
      options: kind == InputKind.mcq
          ? const [
              Option(id: 'o1', text: 'El Limby'),
              Option(id: 'o2', text: 'Ahlam Omrena'),
              Option(id: 'o3', text: 'Sahar El Layaly'),
            ]
          : null,
    ),
  ),
);

const _reveal = MatchReveal(
  itemIdx: 1,
  correct: Reveal(text: 'Ahlam Omrena'),
  explanation: 'Released in 2005.',
  perPlayer: [
    PlayerReveal(
      userId: 'u1',
      payload: {'text': 'Ahlam Omrena'},
      isCorrect: true,
      points: 4,
      wager: 4,
    ),
    PlayerReveal(userId: 'u2', payload: {'text': 'El Limby'}, points: -2, wager: 2),
    PlayerReveal(userId: 'u3', wager: 1),
  ],
);

const _peers = {
  'u2': PeerAnswer(userId: 'u2', payload: {'text': 'El Limby'}, wager: 2),
};

LiveMatchState _state(
  _Seat seat,
  String phase, {
  int itemIdx = 1,
  bool answered = false,
  bool closed = false,
  MatchReveal? reveal,
  FinaleState? finale,
  MatchPodium? podium,
  InputKind kind = InputKind.typed,
}) {
  final finaleItem = itemIdx >= 5;
  final inItem = const {'ROUND_INTRO', 'QUESTION', 'LOCKED', 'REVEAL'}.contains(phase);
  return LiveMatchState(
    me: 'u1',
    hostUserId: seat.host,
    rules: seat.rules,
    standings: seat.standings,
    total: seat.standings.length,
    started: MatchStarted(
      matchId: 'm1',
      quiz: const {'title': 'Egyptian films from a single frame', 'itemCount': 5, 'lang': 'en'},
      mode: const {'slug': 'party'},
      rules: seat.rules,
      players: seat.standings,
      hostUserId: seat.host,
      finale: true,
    ),
    phase: PhaseInfo(
      phase: phase,
      phaseSeq: 9,
      itemIdx: itemIdx,
      itemCount: 5,
      endsAt: DateTime.now().add(const Duration(seconds: 25)).millisecondsSinceEpoch,
    ),
    item: inItem ? _item(itemIdx, finale: finaleItem, kind: kind) : null,
    picksUsed: const [5, 1],
    pickOutcomes: const {5: true, 1: false},
    myAnswer: answered && seat.plays ? const TextAnswer('Ahlam Omrena') : null,
    answerStatus: answered && seat.plays ? 'accepted' : null,
    pick: answered && seat.plays && !finaleItem ? 4 : null,
    finaleBet: finaleItem ? 3 : null,
    answered: answered ? 2 : 1,
    answeredIds: seat.table ? {if (answered) 'u1', 'u2'} : const {},
    peerAnswers: seat.table && (answered || closed)
        ? {
            ..._peers,
            if (closed) 'u3': const PeerAnswer(userId: 'u3'),
            if (closed)
              'u1': const PeerAnswer(userId: 'u1', payload: {'text': 'Ahlam Omrena'}, wager: 4),
          }
        : const {},
    reveal: reveal,
    finale: finale,
    podium: podium,
  );
}

Future<_Match> _pump(
  WidgetTester tester,
  LiveMatchState state, {
  Locale locale = en,
  bool stressed = true,
  String? roomId,
}) async {
  final match = _Match(state);
  final screen = LiveMatchScreen(matchId: 'm1', party: true, roomId: roomId);
  // A scope keeps the overrides it was built with, so each state gets a new tree.
  await tester.pumpWidget(const SizedBox());
  await pumpScreen(
    tester,
    stressed ? _stressed(screen) : screen,
    locale: locale,
    overrides: [
      matchControllerProvider('m1').overrideWith(() => match),
      if (roomId != null) callControllerProvider(roomId).overrideWith(_Call.new),
    ],
  );
  return match;
}

LammaButton _button(WidgetTester tester, String label) =>
    tester.widget<LammaButton>(find.widgetWithText(LammaButton, label));

void main() {
  const voting = FinaleState(
    tally: {'EASY': 0, 'MEDIUM': 1, 'HARD': 1},
    voted: 2,
    total: 3,
    votes: {'u2': 'HARD', 'u3': 'MEDIUM'},
  );
  const betting = FinaleState(difficulty: 'HARD', total: 3, wagered: 1);
  const onTable = FinaleState(
    difficulty: 'HARD',
    total: 3,
    wagered: 3,
    wagers: [
      FinaleWager(userId: 'u1', wager: 3, score: 12),
      FinaleWager(userId: 'u2', wager: 5, score: 7),
      FinaleWager(userId: 'u3', score: -3),
    ],
  );
  const podium = MatchPodium(
    standings: [_mona, _omar, _salma],
    awards: [MatchAward(key: 'sharpshooter', name: 'Mona Adel', value: 80)],
    xp: {'u1': 5},
  );

  /// Every screen of the game, by the state that shows it.
  final screens = <String, LiveMatchState Function(_Seat)>{
    'loading': (s) => LiveMatchState(me: 'u1', hostUserId: s.host),
    'countdown': (s) => _state(s, 'STARTING', itemIdx: -1),
    'intro': (s) => _state(s, 'ROUND_INTRO'),
    'question': (s) => _state(s, 'QUESTION'),
    'question with options': (s) => _state(s, 'QUESTION', kind: InputKind.mcq),
    'waiting': (s) => _state(s, 'QUESTION', answered: true),
    'answers closed': (s) => _state(s, 'LOCKED', answered: true, closed: true),
    'judging': (s) => _state(s, 'REVEAL', answered: true, closed: true, reveal: _reveal),
    'scores': (s) => _state(s, 'LEADERBOARD', reveal: _reveal),
    'vote': (s) => _state(s, 'FINALE_VOTE', itemIdx: 4, finale: voting),
    'stake': (s) => _state(s, 'FINALE_WAGER', itemIdx: 4, finale: betting),
    'stakes on the table': (s) => _state(s, 'FINALE_WAGER', itemIdx: 4, finale: onTable),
    'final question': (s) => _state(s, 'QUESTION', itemIdx: 5, finale: betting),
    'winner': (s) => _state(s, 'PODIUM', itemIdx: 5, reveal: _reveal, podium: podium),
    'ended': (s) => _state(s, 'ENDED', itemIdx: 5, podium: podium),
    'paused': (s) => _state(s, 'PAUSED'),
    'aborted': (s) => _state(s, 'ABORTED'),
  };

  group('every screen lays out', () {
    for (final locale in [en, arEG]) {
      for (final seat in _Seat.values) {
        for (final MapEntry(key: name, value: build) in screens.entries) {
          testWidgets('$name, ${seat.name} (${locale.toLanguageTag()})', (tester) async {
            await _pump(tester, build(seat), locale: locale);
            expect(tester.takeException(), isNull);
            expect(find.byType(GlassPane).evaluate().length, lessThanOrEqualTo(1));
            expectNoEmojiText(tester);
          });
        }
      }
    }
  });

  group('the host’s one step', () {
    Future<void> expectStep(WidgetTester tester, _Seat seat, String screen, String? label) async {
      final match = await _pump(tester, screens[screen]!(seat));
      const steps = [
        'Close answers',
        'See answer',
        'Submit answers',
        'Next question',
        'Continue',
        'Close the vote',
        'Final question',
      ];
      for (final s in steps) {
        expect(
          find.widgetWithText(LammaButton, s),
          s == label ? findsOneWidget : findsNothing,
          reason: '$screen, ${seat.name}: $s',
        );
      }
      if (label != null) {
        await tester.tap(find.widgetWithText(LammaButton, label));
        await settle(tester);
        expect(match.nexts.value, 1);
      }
    }

    const hostSteps = <_Seat, Map<String, String?>>{
      _Seat.tableHost: {
        'question': null,
        'waiting': null,
        'answers closed': 'See answer',
        'judging': 'Submit answers',
        'scores': 'Next question',
        'vote': 'Close the vote',
        'stake': null,
        'stakes on the table': 'Final question',
        'final question': null,
      },
      _Seat.referee: {
        'question': 'Close answers',
        'judging': 'Next question',
        'scores': 'Next question',
        'vote': 'Close the vote',
        'stake': 'Continue',
      },
      _Seat.tablePlayer: {
        'answers closed': null,
        'judging': null,
        'scores': null,
        'vote': null,
        'stakes on the table': null,
      },
      _Seat.refereePlayer: {'judging': null, 'scores': null, 'vote': null},
    };
    for (final MapEntry(key: seat, value: steps) in hostSteps.entries) {
      for (final MapEntry(key: screen, value: label) in steps.entries) {
        testWidgets('${seat.name} on $screen: ${label ?? 'none'}', (tester) async {
          await expectStep(tester, seat, screen, label);
        });
      }
    }

    testWidgets('a player who left the app is marked where the host judges', (tester) async {
      await _pump(tester, screens['judging']!(_Seat.tableHost).copyWith(leftApp: {'u2'}));
      expect(find.text('Left the app'), findsOneWidget);
      await _pump(tester, screens['judging']!(_Seat.tableHost));
      expect(find.text('Left the app'), findsNothing);
    });

    testWidgets('everyone else is told who the game waits for', (tester) async {
      await _pump(tester, screens['answers closed']!(_Seat.tablePlayer));
      expect(find.text('Waiting for Omar…'), findsOneWidget);
      await _pump(tester, screens['waiting']!(_Seat.tableHost));
      expect(find.text('Waiting for the others…'), findsOneWidget);
      // A referee is in no standings, so there is no name to show.
      await _pump(tester, screens['judging']!(_Seat.refereePlayer));
      expect(find.text('The host is reviewing the answers…'), findsOneWidget);
    });
  });

  group('answering', () {
    testWidgets('Send lights up once there is an answer and a value, and sends both', (
      tester,
    ) async {
      final match = await _pump(tester, _state(_Seat.tableHost, 'QUESTION'));
      expect(find.text('2 of 5'), findsOneWidget);
      expect(find.text('Confidence points'), findsOneWidget);
      expect(_button(tester, 'Send').onPressed, isNull);

      await tester.enterText(find.byType(TextField), '  Ahlam Omrena ');
      await tester.pump();
      expect(_button(tester, 'Send').onPressed, isNull);

      // 5 and 1 are spent; they keep the colour of how they went and take no tap.
      await tester.tap(find.byKey(const ValueKey('wager-5')), warnIfMissed: false);
      await tester.pump();
      expect(_button(tester, 'Send').onPressed, isNull);
      await tester.tap(find.byKey(const ValueKey('wager-3')));
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey('wager-4')));
      await tester.pump();
      expect(_button(tester, 'Send').onPressed, isNotNull);

      await tester.tap(find.widgetWithText(LammaButton, 'Send'));
      await settle(tester);
      expect(match.answers, hasLength(1));
      expect((match.answers.single.$1 as TextAnswer).text, 'Ahlam Omrena');
      expect(match.answers.single.$2, 4);
      // The players card takes over once the answer is in.
      expect(find.text('Players'), findsOneWidget);
      expect(find.widgetWithText(LammaButton, 'Send'), findsNothing);
    });

    testWidgets("Send stays above Android's navigation bar", (tester) async {
      // 48 logical pixels of system bar at the bottom, as on a phone with three buttons.
      tester.view.padding = const FakeViewPadding(bottom: 48 * 3);
      await _pump(tester, _state(_Seat.tablePlayer, 'QUESTION', kind: InputKind.mcq));
      final screen = tester.view.physicalSize.height / tester.view.devicePixelRatio;
      final send = tester.getRect(find.widgetWithText(LammaButton, 'Send'));
      expect(send.bottom, lessThanOrEqualTo(screen - 48));
    });

    testWidgets('an option is chosen, not sent, until Send', (tester) async {
      final match = await _pump(tester, _state(_Seat.tablePlayer, 'QUESTION', kind: InputKind.mcq));
      await tester.tap(find.text('Ahlam Omrena'));
      await tester.pump();
      expect(match.answers, isEmpty);
      await tester.tap(find.byKey(const ValueKey('wager-2')));
      await tester.pump();
      await tester.tap(find.widgetWithText(LammaButton, 'Send'));
      await settle(tester);
      expect((match.answers.single.$1 as OptionAnswer).optionId, 'o2');
      expect(match.answers.single.$2, 2);
    });

    testWidgets('while typing, the same grid moves above Send', (tester) async {
      final match = await _pump(tester, _state(_Seat.tablePlayer, 'QUESTION'));
      final before = tester.getSize(find.byKey(const ValueKey('wager-1')));
      await tester.tap(find.byType(TextField));
      await settle(tester);
      expect(tester.takeException(), isNull);
      expect(find.text('Confidence points'), findsNothing);
      expect(find.byType(WagerGrid), findsOneWidget);
      // Same cells, every value on screen in one row of five: nothing scrolls sideways.
      expect(tester.getSize(find.byKey(const ValueKey('wager-1'))), before);
      expect(
        tester.getCenter(find.byKey(const ValueKey('wager-1'))).dy,
        tester.getCenter(find.byKey(const ValueKey('wager-5'))).dy,
      );
      expect(
        tester.getRect(find.byKey(const ValueKey('wager-5'))).right,
        lessThanOrEqualTo(tester.getSize(find.byType(MaterialApp)).width),
      );
      expect(
        tester.getBottomLeft(find.byType(WagerGrid)).dy,
        lessThan(tester.getTopLeft(find.widgetWithText(LammaButton, 'Send')).dy),
      );
      // A value picked from the grid and the keyboard's send key send the answer.
      await tester.enterText(find.byType(TextField), 'El Limby');
      await tester.tap(find.byKey(const ValueKey('wager-2')));
      await tester.pump();
      await tester.testTextInput.receiveAction(TextInputAction.send);
      await settle(tester);
      expect(match.answers.single.$2, 2);
    });

    testWidgets('the final question has no values: the bet is already riding on it', (
      tester,
    ) async {
      final match = await _pump(
        tester,
        _state(
          _Seat.tablePlayer,
          'QUESTION',
          itemIdx: 5,
          finale: const FinaleState(difficulty: 'HARD'),
        ),
      );
      expect(find.byType(WagerGrid), findsNothing);
      expect(find.text('The finale · Hard'), findsWidgets);
      expect(find.text('±3'), findsOneWidget);
      await tester.enterText(find.byType(TextField), 'x');
      await tester.pump();
      await tester.tap(find.widgetWithText(LammaButton, 'Send'));
      await settle(tester);
      expect(match.answers.single.$2, isNull);
    });

    testWidgets('a referee never gets an input', (tester) async {
      await _pump(tester, _state(_Seat.referee, 'QUESTION'));
      expect(find.byType(TextField), findsNothing);
      expect(find.byType(WagerGrid), findsNothing);
      expect(find.text('Players'), findsOneWidget);
    });
  });

  group('waiting for answers', () {
    testWidgets('a player who has sent sees what the others sent; dots for who has not', (
      tester,
    ) async {
      await _pump(tester, _state(_Seat.tableHost, 'QUESTION', answered: true));
      expect(find.text('2/3'), findsOneWidget);
      expect(find.text('Ahlam Omrena'), findsOneWidget);
      expect(find.text('El Limby'), findsOneWidget);
      expect(find.bySemanticsLabel('Still thinking'), findsOneWidget);
      // My value, Omar's value, and a question mark for Salma.
      final rows = find.byType(PartyPlayersCard);
      expect(find.descendant(of: rows, matching: find.text('4')), findsOneWidget);
      expect(find.descendant(of: rows, matching: find.text('2')), findsOneWidget);
      expect(find.text('?'), findsOneWidget);
    });

    testWidgets('until the question closes, the value sent can be swapped for another', (
      tester,
    ) async {
      final match = await _pump(tester, _state(_Seat.tableHost, 'QUESTION', answered: true));
      expect(find.text('You can change the points until the question closes'), findsOneWidget);
      final grid = tester.widget<WagerGrid>(find.byType(WagerGrid));
      expect(grid.chosen, 4);
      // 5 and 1 are spent: a tap there does nothing.
      await tester.tap(find.byKey(const ValueKey('wager-5')));
      await tester.tap(find.byKey(const ValueKey('wager-3')));
      await settle(tester);
      expect(match.changedTo, [3]);
      expect(tester.widget<WagerGrid>(find.byType(WagerGrid)).chosen, 3);
    });

    testWidgets('once answers close, the value is final', (tester) async {
      await _pump(tester, _state(_Seat.tableHost, 'LOCKED', answered: true));
      expect(find.byType(WagerGrid), findsNothing);
    });

    testWidgets('a player who dropped is offline, not thinking', (tester) async {
      final waiting = _state(_Seat.tableHost, 'QUESTION', answered: true);
      await _pump(tester, waiting.copyWith(away: {'u3'}));
      expect(find.text('Offline'), findsOneWidget);
      expect(find.bySemanticsLabel('Still thinking'), findsNothing);
    });

    testWidgets('a player who left the app is marked, and can still answer', (tester) async {
      final waiting = _state(_Seat.tableHost, 'QUESTION', answered: true);
      await _pump(tester, waiting.copyWith(leftApp: {'u3'}));
      expect(find.text('Left the app'), findsOneWidget);
      // Nothing is taken in a party: the host decides what it means.
      final mine = _state(_Seat.tablePlayer, 'QUESTION').copyWith(leftApp: {'u2'});
      expect(mine.canAnswer, isTrue);
    });

    testWidgets('once answers close, silence is named', (tester) async {
      await _pump(tester, _state(_Seat.tablePlayer, 'LOCKED', answered: true, closed: true));
      expect(find.text('No answer'), findsOneWidget);
      expect(find.bySemanticsLabel('Still thinking'), findsNothing);
    });

    testWidgets('on the final question every row carries the stake the table saw', (tester) async {
      await _pump(
        tester,
        _state(_Seat.tablePlayer, 'QUESTION', itemIdx: 5, answered: true, finale: onTable),
      );
      // Salma has not sent, and her stake of nothing is known all the same.
      expect(find.bySemanticsLabel('Still thinking'), findsOneWidget);
      expect(find.widgetWithText(ValueBadge, '3'), findsOneWidget);
      expect(find.widgetWithText(ValueBadge, '5'), findsOneWidget);
      expect(find.widgetWithText(ValueBadge, '0'), findsOneWidget);
      expect(find.widgetWithText(ValueBadge, '?'), findsNothing);
    });

    testWidgets('without the feed a player only learns who answered', (tester) async {
      await _pump(tester, _state(_Seat.refereePlayer, 'QUESTION', answered: true));
      expect(find.text('2/3'), findsOneWidget);
      expect(find.text('Ahlam Omrena'), findsOneWidget);
      expect(find.text('El Limby'), findsNothing);
    });
  });

  group('judging', () {
    testWidgets('the host can change any row with an answer, their own included', (tester) async {
      final match = await _pump(tester, screens['judging']!(_Seat.tableHost));
      expect(find.text('Ahlam Omrena'), findsNWidgets(2));
      expect(find.text('Difficulty: Medium'), findsOneWidget);
      expect(find.text('Released in 2005.'), findsOneWidget);
      expect(find.byType(VerdictSwitch), findsNWidgets(2));
      expect(find.text('No answer'), findsOneWidget);

      final switches = find.byType(VerdictSwitch);
      bool on(Finder f) => tester.widget<VerdictSwitch>(f).correct;
      expect((on(switches.first), on(switches.last)), (true, false));
      match.held.verdict = Completer<void>();
      await tester.tap(switches.first);
      await tester.tap(switches.last);
      await tester.pump();
      expect(match.verdicts, [('u1', false), ('u2', true)]);
      expect((on(switches.first), on(switches.last)), (false, true), reason: 'shown at once');

      // This server kept the verdicts as they were: the rows go back to them.
      match.held.verdict!.complete();
      await settle(tester);
      expect((on(switches.first), on(switches.last)), (true, false));

      await tester.tap(find.byTooltip('Players'));
      await settle(tester);
      expect(find.text('You host and you judge'), findsOneWidget);
    });

    testWidgets('a live reveal holds a beat of suspense; a rebuilt screen shows the answer', (
      tester,
    ) async {
      // The phase opens the screen a moment before the answer arrives.
      final match = _Match(_state(_Seat.tablePlayer, 'REVEAL', answered: true, closed: true));
      await tester.pumpWidget(const SizedBox());
      await pumpScreen(
        tester,
        const LiveMatchScreen(matchId: 'm1', party: true),
        motion: MotionScale.full,
        overrides: [matchControllerProvider('m1').overrideWith(() => match)],
      );
      expect(find.text('And the answer is…'), findsOneWidget);
      match.state = match.state.copyWith(reveal: _reveal, revealFresh: true);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 600));
      expect(find.text('And the answer is…'), findsOneWidget);
      expect(find.byIcon(LammaIcons.checkCircle), findsNothing, reason: 'no verdict yet');
      await tester.pump(PartyJudgeView.suspense);
      await tester.pump(const Duration(milliseconds: 600));
      expect(find.text('And the answer is…'), findsNothing);
      expect(find.text('Released in 2005.'), findsOneWidget);
      expect(find.byIcon(LammaIcons.checkCircle), findsOneWidget);
      await tester.pumpWidget(const SizedBox());

      // The same reveal read back from a snapshot is shown as it is.
      await tester.pumpWidget(const SizedBox());
      await pumpScreen(
        tester,
        const LiveMatchScreen(matchId: 'm1', party: true),
        motion: MotionScale.full,
        overrides: [
          matchControllerProvider('m1')
              .overrideWith(() => _Match(screens['judging']!(_Seat.tablePlayer))),
        ],
      );
      expect(find.text('And the answer is…'), findsNothing);
      expect(find.text('Released in 2005.'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('a player sees the verdicts and no switch', (tester) async {
      await _pump(tester, screens['judging']!(_Seat.tablePlayer));
      expect(find.byType(VerdictSwitch), findsNothing);
      expect(find.byIcon(LammaIcons.checkCircle), findsOneWidget);
      expect(find.byIcon(LammaIcons.cancelCircle), findsOneWidget);
      expect(find.byTooltip('Players'), findsNothing);
    });

    testWidgets('outside the table flow a playing host cannot judge their own row', (tester) async {
      const playingHost = <String, dynamic>{
        'timer': {'kind': 'perItem', 'seconds': 30},
        'party': {'enabled': true, 'hostPlays': true},
      };
      final base = screens['judging']!(_Seat.tableHost);
      await _pump(tester, base.copyWith(rules: playingHost));
      expect(find.byType(VerdictSwitch), findsOneWidget);
    });
  });

  group('scores', () {
    testWidgets('rank, what the question moved and the total, best first', (tester) async {
      await _pump(tester, screens['scores']!(_Seat.tablePlayer));
      expect(find.text('Scores'), findsOneWidget);
      expect(find.text('+4'), findsOneWidget);
      expect(find.text('−2'), findsOneWidget);
      expect(find.text('0'), findsOneWidget);
      final order = [
        for (final name in ['Mona Adel', 'Omar', 'Salma the very long named'])
          tester.getTopLeft(find.text(name)).dy,
      ];
      expect(order, orderedEquals([...order]..sort()));
      expect(tester.widgetList<CountUp>(find.byType(CountUp)).map((n) => n.value), [12, 7, -3]);
    });

    testWidgets('players level on points share a place', (tester) async {
      final base = screens['scores']!(_Seat.tablePlayer);
      await _pump(
        tester,
        base.copyWith(
          standings: const [
            Standing(userId: 'u1', name: 'Mona', score: 9),
            Standing(userId: 'u2', name: 'Omar', score: 9),
            Standing(userId: 'u3', name: 'Salma', score: 2),
            Standing(userId: 'u4', name: 'Hana', score: 1),
          ],
        ),
      );
      // Two firsts, then third; the fourth player's place is a number.
      expect(find.bySemanticsLabel('1'), findsNWidgets(2));
      expect(find.bySemanticsLabel('2'), findsNothing);
      expect(find.bySemanticsLabel('3'), findsOneWidget);
      expect(
        find.descendant(of: find.byType(PlaceMedal), matching: find.text('4')),
        findsOneWidget,
      );
    });
  });

  group('finale', () {
    testWidgets('a vote goes out and each option shows who is on it', (tester) async {
      final match = await _pump(tester, screens['vote']!(_Seat.tableHost));
      expect(find.text('How hard should the final question be?'), findsOneWidget);
      expect(find.text('2 of 3 voted'), findsOneWidget);
      expect(find.byType(UserAvatar), findsNWidgets(2));
      await tester.tap(find.text('Hard'));
      await settle(tester);
      expect(match.votes, ['HARD']);
    });

    testWidgets('a match that only sends a tally shows the counts', (tester) async {
      await _pump(
        tester,
        _state(
          _Seat.refereePlayer,
          'FINALE_VOTE',
          itemIdx: 4,
          finale: const FinaleState(tally: {'EASY': 0, 'MEDIUM': 2, 'HARD': 1}, voted: 3, total: 3),
        ),
      );
      expect(find.byType(UserAvatar), findsNothing);
      expect(find.text('2'), findsOneWidget);
      expect(find.text('1'), findsOneWidget);
    });

    testWidgets('three stakes: 0, 10 and 20; one is locked in', (tester) async {
      final match = await _pump(tester, screens['stake']!(_Seat.tablePlayer));
      expect(find.text('Hard question'), findsOneWidget);
      expect(find.text('Current score: 12'), findsOneWidget);
      expect(find.text('1 of 3 bet'), findsOneWidget);
      // The stakes are the rules' own, whatever the score (contracts 0.37.0).
      expect(find.text('Bet up to 20 points on the final question'), findsOneWidget);
      expect(find.text('No answer loses the bet too.'), findsOneWidget);
      for (final stake in ['0', '10', '20']) {
        expect(find.byKey(ValueKey('stake-$stake')), findsOneWidget);
      }
      expect(_button(tester, 'Lock it in').onPressed, isNull);
      await tester.tap(find.byKey(const ValueKey('stake-10')));
      await tester.pump();
      await tester.tap(find.widgetWithText(LammaButton, 'Lock it in'));
      await settle(tester);
      expect(match.bets, [10]);
      expect(find.text('Bet locked: 10'), findsOneWidget);
      expect(find.widgetWithText(LammaButton, 'Lock it in'), findsNothing);
    });

    testWidgets('a score below zero keeps its sign in front of the digits in Arabic', (
      tester,
    ) async {
      final s = screens['stake']!(_Seat.tablePlayer);
      await _pump(
        tester,
        s.copyWith(
          standings: [for (final p in s.standings) p.userId == 'u1' ? p.copyWith(score: -3) : p],
        ),
        locale: arEG,
      );
      expect(find.text('نتيجتك دلوقتي: \u2066−3\u2069'), findsOneWidget);
    });

    testWidgets('a referee watches the bets come in', (tester) async {
      await _pump(tester, screens['stake']!(_Seat.referee));
      expect(find.text('Players are placing their bets…'), findsOneWidget);
      expect(find.byKey(const ValueKey('stake-0')), findsNothing);
    });

    testWidgets('the bets on the table, beside each score', (tester) async {
      await _pump(tester, screens['stakes on the table']!(_Seat.tablePlayer));
      // The header names the step and the card titles the table.
      expect(find.text('Final bets'), findsNWidgets(2));
      expect(find.text('3/3'), findsOneWidget);
      expect(find.text('Bet'), findsOneWidget);
      expect(find.text('Score'), findsOneWidget);
      expect(find.text('5'), findsOneWidget);
      expect(find.text('−3'), findsOneWidget);
    });
  });

  group('winner', () {
    testWidgets('the player on top is told they won', (tester) async {
      await _pump(tester, screens['winner']!(_Seat.tablePlayer));
      expect(find.text('You won!'), findsOneWidget);
      expect(find.text('Congrats!'), findsOneWidget);
      expect(find.text('+5'), findsOneWidget);
      expect(find.widgetWithText(LammaButton, 'Play again'), findsOneWidget);
      expect(find.widgetWithText(LammaButton, 'Quit'), findsOneWidget);
      expect(find.byType(GlassPane), findsOneWidget);
    });

    for (final locale in [en, arEG]) {
      testWidgets('the host can go on with another pack (${locale.toLanguageTag()})', (
        tester,
      ) async {
        await _pump(tester, screens['winner']!(_Seat.tableHost), locale: locale, roomId: 'r1');
        expect(tester.takeException(), isNull);
        expect(find.byIcon(LammaIcons.swap), findsOneWidget);
        expect(find.byIcon(LammaIcons.replay), findsOneWidget);
        if (locale == en) {
          expect(_button(tester, 'Another pack').onPressed, isNotNull);
          expect(_button(tester, 'Play again').onPressed, isNotNull);
          expect(_button(tester, 'Quit').onPressed, isNotNull);
        }
      });
    }

    testWidgets('only the host picks the next pack', (tester) async {
      await _pump(tester, screens['winner']!(_Seat.tablePlayer), roomId: 'r1');
      expect(find.widgetWithText(LammaButton, 'Another pack'), findsNothing);
      expect(find.widgetWithText(LammaButton, 'Play again'), findsOneWidget);
    });

    testWidgets('with no room under the match there is no other pack', (tester) async {
      await _pump(tester, screens['winner']!(_Seat.tableHost));
      expect(find.widgetWithText(LammaButton, 'Another pack'), findsNothing);
    });

    testWidgets('everyone else is told who did', (tester) async {
      final base = screens['winner']!(_Seat.tablePlayer);
      const standings = [
        Standing(userId: 'u1', name: 'Mona Adel', score: 3),
        Standing(userId: 'u2', name: 'Omar', score: 9),
      ];
      await _pump(
        tester,
        base.copyWith(
          standings: standings,
          podium: const MatchPodium(standings: standings),
        ),
      );
      expect(find.text('Omar won!'), findsOneWidget);
      expect(find.text('Congrats!'), findsNothing);
    });

    testWidgets('a tie at the top is a win for both', (tester) async {
      final base = screens['winner']!(_Seat.tablePlayer);
      const standings = [
        Standing(userId: 'u2', name: 'Omar', score: 9),
        Standing(userId: 'u1', name: 'Mona Adel', score: 9),
      ];
      await _pump(
        tester,
        base.copyWith(
          standings: standings,
          podium: const MatchPodium(standings: standings),
        ),
      );
      expect(find.text('You won!'), findsOneWidget);
    });
  });

  testWidgets('a host line leaves with the moment it was said in', (tester) async {
    const line = HostLine(text: 'Look at the board, Mona leads.', mood: 'leaderboard');
    final scores = _state(_Seat.tableHost, 'LEADERBOARD', reveal: _reveal);
    await _pump(tester, scores.copyWith(hostLine: line, hostLineSeq: 1, hostLinePhaseSeq: 9));
    expect(find.byType(HostBubble), findsOneWidget);
    await _pump(tester, scores.copyWith(hostLine: line, hostLineSeq: 1, hostLinePhaseSeq: 8));
    expect(find.byType(HostBubble), findsNothing);
  });

  testWidgets('the header counts down only while a phase ends on its own', (tester) async {
    await _pump(tester, _state(_Seat.tablePlayer, 'QUESTION'));
    expect(find.text('Egyptian films from a single frame'), findsOneWidget);
    expect(find.byIcon(LammaIcons.live), findsNothing);
    await _pump(tester, screens['answers closed']!(_Seat.tablePlayer));
    expect(find.byIcon(LammaIcons.live), findsOneWidget);
    await _pump(tester, screens['stakes on the table']!(_Seat.tablePlayer));
    expect(find.byIcon(LammaIcons.live), findsOneWidget);
    expect(find.text('Final bets'), findsNWidgets(2));
  });

  testWidgets('a match that is not a party keeps the shared screens', (tester) async {
    final match = _Match(
      const LiveMatchState(
        me: 'u1',
        phase: PhaseInfo(phase: 'LEADERBOARD', itemCount: 5, itemIdx: 1),
        standings: [_mona, _omar],
        rules: {
          'timer': {'kind': 'perItem', 'seconds': 10},
        },
      ),
    );
    await pumpScreen(
      tester,
      _stressed(const LiveMatchScreen(matchId: 'm1')),
      overrides: [matchControllerProvider('m1').overrideWith(() => match)],
    );
    expect(tester.takeException(), isNull);
    expect(find.text('Scores'), findsNothing);
    expect(find.byIcon(LammaIcons.sync), findsOneWidget);
  });
}
