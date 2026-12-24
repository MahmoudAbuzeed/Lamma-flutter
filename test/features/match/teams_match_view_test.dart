import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lamma/features/call/data/call_controller.dart';
import 'package:lamma/features/match/data/match_controller.dart';
import 'package:lamma/features/match/domain/match_models.dart';
import 'package:lamma/features/match/domain/team_play.dart';
import 'package:lamma/features/match/presentation/live_match_screen.dart';
import 'package:lamma/features/match/presentation/teams/teams_match_view.dart';
import 'package:lamma/features/play/domain/answer_payload.dart';
import 'package:lamma/features/play/domain/play_models.dart';
import 'package:lamma/features/rooms/data/room_controller.dart';
import 'package:lamma/features/rooms/presentation/team_look.dart';
import 'package:lamma/shared/audio/sfx_service.dart';
import 'package:lamma/shared/widgets/widgets.dart';

import '../../helpers/pump_screen.dart';

const _rules = <String, dynamic>{
  'timer': {'kind': 'perItem', 'seconds': 30},
  'team': {'enabled': true, 'size': 2, 'answer': 'captain'},
};

const _players = [
  Standing(userId: 'u1', name: 'Mona', team: 0),
  Standing(userId: 'u2', name: 'Omar', team: 0),
  Standing(userId: 'u3', name: 'Sara', team: 1),
  Standing(userId: 'u4', name: 'Ali', team: 1),
];

List<TeamRow> _rows({
  String redCaptain = 'u1',
  int red = 0,
  int blue = 0,
  int redRank = 1,
  int blueRank = 1,
}) => [
  TeamRow(
    team: 0,
    name: 'Eagles',
    captainId: redCaptain,
    members: const ['u1', 'u2'],
    score: red,
    rank: redRank,
  ),
  TeamRow(team: 1, captainId: 'u3', members: const ['u3', 'u4'], score: blue, rank: blueRank),
];

final _choice = MatchItem.fromJson(const {
  'itemIdx': 0,
  'timeLimitMs': 30000,
  'item': {
    'id': 'q0',
    'prompt': {'kind': 'text', 'text': 'Capital of Egypt?'},
    'input': {
      'kind': 'mcq',
      'options': [
        {'id': 'a', 'text': 'Cairo'},
        {'id': 'b', 'text': 'Aswan'},
      ],
    },
  },
});

final _typed = MatchItem.fromJson(const {
  'itemIdx': 0,
  'timeLimitMs': 30000,
  'item': {
    'id': 'q0',
    'prompt': {'kind': 'text', 'text': 'Capital of Egypt?'},
    'input': {'kind': 'typed'},
  },
});

LiveMatchState _state(
  String phase,
  TeamPlay play, {
  MatchItem? item,
  MatchReveal? reveal,
  MatchPodium? podium,
  bool spectating = false,
  String host = 'u3',
}) {
  final now = DateTime.now().millisecondsSinceEpoch;
  return LiveMatchState(
    me: 'u1',
    hostUserId: host,
    rules: _rules,
    standings: _players,
    spectating: spectating,
    teamPlay: play,
    item: item ?? _choice,
    reveal: reveal,
    podium: podium,
    started: MatchStarted(
      matchId: 'm1',
      mode: const {'slug': 'teams'},
      quiz: const {'id': 'q1', 'title': 'Capitals', 'itemCount': 3, 'lang': 'en'},
      rules: _rules,
      players: _players,
      hostUserId: host,
      itemTimeMs: 30000,
    ),
    phase: PhaseInfo(
      phase: phase,
      phaseSeq: 5,
      itemIdx: 0,
      itemCount: 3,
      startedAt: now,
      endsAt: now + 25000,
    ),
  );
}

/// A match the test owns, which records what the player sends.
class _Match extends MatchController {
  _Match(this.initial);

  final LiveMatchState initial;
  final suggested = <AnswerPayload>[];
  final locks = <AnswerPayload>[];

  @override
  LiveMatchState build(String matchId) => initial;

  void set(LiveMatchState next) => state = next;

  @override
  Future<void> resync() async {}

  @override
  Future<String?> suggest(AnswerPayload payload) async {
    suggested.add(payload);
    state = state.copyWith(teamPlay: state.teamPlay?.onSuggestion('u1', payload.toJson()));
    return 'accepted';
  }

  @override
  Future<String?> lockTeam(AnswerPayload payload) async {
    locks.add(payload);
    state = state.copyWith(
      teamPlay: state.teamPlay?.onAnswer(
        team: 0,
        answer: TeamAnswer(byUserId: 'u1', payload: payload.toJson()),
      ),
    );
    return 'accepted';
  }
}

/// The call, recording whom my voice goes to.
class _Call extends CallController {
  _Call(this.initial);

  final CallState initial;
  final heardBy = <Set<String>?>[];

  @override
  CallState build(String roomId) => initial;

  @override
  void confide(Set<String>? userIds) => heardBy.add(userIds);
}

class _Room extends RoomController {
  @override
  RoomSession build(String roomId) => const RoomSession();
}

class _Sfx extends Fake implements SfxService {
  final played = <Sfx>[];

  @override
  Future<void> play(Sfx sfx, {double volume = 1, double rate = 1}) async => played.add(sfx);
}

const _inCall = CallState(status: CallStatus.connected, micOn: true, canPublish: true);

void main() {
  Future<(_Match, _Call, _Sfx)> open(
    WidgetTester tester,
    LiveMatchState state, {
    CallState call = _inCall,
    Locale locale = en,
    Widget? screen,
  }) async {
    final match = _Match(state);
    final theCall = _Call(call);
    final sfx = _Sfx();
    await pumpScreen(
      tester,
      screen ?? const TeamsMatchView(matchId: 'm1', roomId: 'r1'),
      locale: locale,
      overrides: [
        matchControllerProvider('m1').overrideWith(() => match),
        callControllerProvider('r1').overrideWith(() => theCall),
        roomControllerProvider('r1').overrideWith(_Room.new),
        sfxServiceProvider.overrideWithValue(sfx),
      ],
    );
    return (match, theCall, sfx);
  }

  LammaButton button(WidgetTester tester, String label) =>
      tester.widget<LammaButton>(find.widgetWithText(LammaButton, label));

  testWidgets('a Teams match opens on its own screens', (tester) async {
    await open(
      tester,
      _state('QUESTION', TeamPlay(rows: _rows())),
      screen: const LiveMatchScreen(matchId: 'm1', roomId: 'r1'),
    );
    expect(find.byType(TeamsMatchView), findsOneWidget);
  });

  group('the captain', () {
    testWidgets('chooses, which the team sees, then locks', (tester) async {
      final (match, _, _) = await open(tester, _state('QUESTION', TeamPlay(rows: _rows())));
      expect(find.textContaining('You are the captain'), findsOneWidget);
      expect(find.text('No suggestions yet'), findsOneWidget);
      expect(button(tester, "Lock the team's answer").onPressed, isNull);

      await tester.tap(find.text('Aswan'));
      await settle(tester);
      expect(match.suggested.single.toJson(), {'optionId': 'b'});
      // The answer is not final: another choice replaces it.
      await tester.tap(find.text('Cairo').first);
      await settle(tester);
      expect(match.suggested, hasLength(2));
      expect(match.locks, isEmpty);

      await tester.tap(find.text("Lock the team's answer"));
      await settle(tester);
      expect(match.locks.single.toJson(), {'optionId': 'a'});
      expect(find.text("Your team's answer is locked"), findsOneWidget);
      expect(find.text('Waiting for the other team…'), findsOneWidget);
      expect(find.text("Lock the team's answer"), findsNothing);
    });

    testWidgets("takes up a teammate's answer with a tap", (tester) async {
      final (match, _, _) = await open(
        tester,
        _state(
          'QUESTION',
          TeamPlay(
            rows: _rows(),
            suggestions: const {
              'u2': {'optionId': 'b'},
            },
          ),
        ),
      );
      // Once as a choice, once as what Omar suggests.
      expect(find.text('Aswan'), findsNWidgets(2));
      await tester.tap(find.text('Aswan').last);
      await settle(tester);
      expect(match.suggested.single.toJson(), {'optionId': 'b'});
      await tester.tap(find.text("Lock the team's answer"));
      await settle(tester);
      expect(match.locks.single.toJson(), {'optionId': 'b'});
    });
  });

  group('a member', () {
    testWidgets('suggests with a tap and has no lock', (tester) async {
      final (match, _, _) = await open(
        tester,
        _state('QUESTION', TeamPlay(rows: _rows(redCaptain: 'u2'))),
      );
      expect(find.textContaining('Omar locks the answer'), findsOneWidget);
      expect(find.byType(LammaButton), findsNothing);
      await tester.tap(find.text('Cairo'));
      await settle(tester);
      expect(match.suggested.single.toJson(), {'optionId': 'a'});
      // What the others suggest is for the captain to take up.
      expect(match.locks, isEmpty);
    });

    testWidgets('types, and sends it to the team with the button', (tester) async {
      final (match, _, _) = await open(
        tester,
        _state(
          'QUESTION',
          TeamPlay(rows: _rows(redCaptain: 'u2')),
          item: _typed,
        ),
      );
      expect(button(tester, 'Suggest to your team').onPressed, isNull);
      await tester.enterText(find.byType(TextField), 'cairo');
      await settle(tester);
      expect(match.suggested, isEmpty, reason: 'a word half typed is no suggestion');
      await tester.tap(find.text('Suggest to your team'));
      await settle(tester);
      expect(match.suggested.single.toJson(), {'text': 'cairo'});
      expect(button(tester, 'Suggest to your team').onPressed, isNull);
    });
  });

  testWidgets('the header says who is ahead and which side has locked', (tester) async {
    await open(
      tester,
      _state('QUESTION', TeamPlay(rows: _rows(red: 900, blue: 400), locked: const {1})),
    );
    final pills = tester.widgetList<TeamScorePill>(find.byType(TeamScorePill)).toList();
    expect([for (final p in pills) p.score], [900, 400]);
    expect([for (final p in pills) p.name], ['Eagles', 'Blue team']);
    expect(pills[0].mark, isNull);
    expect(pills[1].mark?.label, 'Locked');
    expect(pills[0].mine, isTrue);
  });

  testWidgets('a spectator watches the question and has nothing to press', (tester) async {
    final (match, call, _) = await open(
      tester,
      _state('QUESTION', TeamPlay(rows: _rows()), spectating: true),
    );
    expect(find.text("You're watching"), findsOneWidget);
    expect(find.text('Team suggestions'), findsNothing);
    await tester.tap(find.text('Cairo'), warnIfMissed: false);
    await settle(tester);
    expect(match.suggested, isEmpty);
    expect(call.heardBy.last, isNull);
  });

  testWidgets('my voice is for my side while the question is open, then for everyone', (
    tester,
  ) async {
    final (match, call, _) = await open(tester, _state('QUESTION', TeamPlay(rows: _rows())));
    expect(call.heardBy.last, {'u2'});
    expect(find.text('Only your team can hear you'), findsOneWidget);
    match.set(_state('LOCKED', TeamPlay(rows: _rows(), locked: const {0, 1})));
    await settle(tester);
    expect(call.heardBy.last, isNull);
    expect(find.text('Only your team can hear you'), findsNothing);
  });

  testWidgets('leaving the screen gives my voice back to the room', (tester) async {
    final (_, call, _) = await open(tester, _state('QUESTION', TeamPlay(rows: _rows())));
    expect(call.heardBy.last, isNotNull);
    await tester.pumpWidget(const SizedBox());
    expect(call.heardBy.last, isNull);
  });

  testWidgets('the armband coming to me is said', (tester) async {
    final (match, _, _) = await open(
      tester,
      _state('QUESTION', TeamPlay(rows: _rows(redCaptain: 'u2'))),
    );
    match.set(_state('QUESTION', TeamPlay(rows: _rows())));
    await settle(tester);
    expect(find.text('You are the captain now'), findsOneWidget);
  });

  testWidgets('the reveal shows both answers and who had it on each side', (tester) async {
    const reveal = MatchReveal(
      correct: Reveal(optionId: 'a'),
      explanation: 'On the Nile.',
      perTeam: [
        TeamReveal(team: 0, byUserId: 'u1', payload: {'optionId': 'b'}),
        TeamReveal(
          team: 1,
          byUserId: 'u4',
          auto: true,
          payload: {'optionId': 'a'},
          isCorrect: true,
          points: 650,
        ),
      ],
      perPlayer: [
        PlayerReveal(userId: 'u1', payload: {'optionId': 'b'}),
        PlayerReveal(userId: 'u2', payload: {'optionId': 'a'}, isCorrect: true),
        PlayerReveal(userId: 'u4', payload: {'optionId': 'a'}, isCorrect: true),
      ],
    );
    final (match, _, sfx) = await open(tester, _state('LOCKED', TeamPlay(rows: _rows())));
    match.set(
      _state(
        'REVEAL',
        TeamPlay(rows: _rows(blue: 650, redRank: 2)),
        reveal: reveal,
      ).copyWith(revealFresh: true),
    );
    await settle(tester);
    expect(find.text('On the Nile.'), findsOneWidget);
    expect(find.text('+650'), findsOneWidget);
    expect(find.text('+0'), findsOneWidget);
    expect(find.textContaining('Nobody locked'), findsOneWidget);
    // Omar had it, though the side sent something else.
    expect(find.text('Omar'), findsOneWidget);
    expect(sfx.played, isNot(contains(Sfx.correct)), reason: 'my side was wrong');
    expectNoEmojiText(tester);
  });

  group('the end', () {
    testWidgets('names the side that won, its score and the awards', (tester) async {
      await open(
        tester,
        _state(
          'PODIUM',
          TeamPlay(rows: _rows(red: 2100, blue: 1500, blueRank: 2)),
          host: 'u1',
          podium: const MatchPodium(
            awards: [
              MatchAward(key: 'team_brain', userId: 'u2', name: 'Omar', value: 4),
              MatchAward(key: 'unheard', userId: 'u4', value: 2),
            ],
            xp: {'u1': 45},
          ),
        ),
      );
      expect(find.text('Eagles wins!'), findsOneWidget);
      expect(find.text('2100'), findsWidgets);
      expect(find.text('Team brain'), findsOneWidget);
      expect(find.text('Should have listened'), findsOneWidget);
      // The server left the name out: the standings have it.
      expect(find.text('Ali'), findsNothing);
      expect(find.text('Play again'), findsOneWidget);
      expect(find.text('Back to the room'), findsOneWidget);
      expectNoEmojiText(tester);
    });

    testWidgets('a level match is a draw', (tester) async {
      await open(
        tester,
        _state('PODIUM', TeamPlay(rows: _rows(red: 800, blue: 800)), podium: const MatchPodium()),
      );
      expect(find.text("It's a draw!"), findsOneWidget);
      expect(find.text('Play again'), findsNothing, reason: 'the host starts the next game');
    });
  });

  group('on a small phone with large text', () {
    const longName = 'The very long team name of ours';
    final rows = [
      for (final r in _rows(red: 12400, blue: 9800, blueRank: 2)) r.copyWith(name: longName),
    ];
    const suggestions = {
      'u1': {'optionId': 'b'},
      'u2': {'optionId': 'a'},
    };
    const reveal = MatchReveal(
      correct: Reveal(optionId: 'a'),
      explanation: 'On the Nile, and the largest city of the Arab world.',
      perTeam: [
        TeamReveal(team: 0, byUserId: 'u1', payload: {'optionId': 'b'}),
        TeamReveal(
          team: 1,
          byUserId: 'u3',
          payload: {'optionId': 'a'},
          isCorrect: true,
          points: 1650,
        ),
      ],
      perPlayer: [
        PlayerReveal(userId: 'u1', payload: {'optionId': 'b'}),
        PlayerReveal(userId: 'u4', payload: {'optionId': 'a'}, isCorrect: true),
      ],
    );
    final play = TeamPlay(rows: rows, suggestions: suggestions);
    for (final (name, state) in [
      ('the start', _state('STARTING', play)),
      ('a choice', _state('QUESTION', play)),
      ('a typed answer', _state('QUESTION', play, item: _typed)),
      ('a locked side', _state('QUESTION', play.copyWith(locked: const {0, 1}))),
      ('the reveal', _state('REVEAL', play, reveal: reveal)),
      ('the table', _state('LEADERBOARD', play)),
      (
        'the end',
        _state(
          'PODIUM',
          play,
          host: 'u1',
          podium: const MatchPodium(
            awards: [MatchAward(key: 'team_brain', userId: 'u2', name: 'Omar', value: 4)],
            xp: {'u1': 45},
          ),
        ),
      ),
    ]) {
      for (final locale in [en, arEG]) {
        testWidgets('$name fits (${locale.languageCode})', (tester) async {
          tester.platformDispatcher.textScaleFactorTestValue = 1.3;
          addTearDown(tester.platformDispatcher.clearAllTestValues);
          await open(tester, state, locale: locale);
          tester.view
            ..physicalSize = const Size(360 * 3, 640 * 3)
            ..devicePixelRatio = 3;
          await settle(tester);
          expect(tester.takeException(), isNull);
        });
      }
    }
  });

  testWidgets('in Arabic the screens read as Arabic', (tester) async {
    await open(tester, _state('QUESTION', TeamPlay(rows: _rows())), locale: arEG);
    expect(find.text('ثبّت إجابة الفريق'), findsOneWidget);
    expect(find.text('اقتراحات الفريق'), findsOneWidget);
    expect(find.text('الأزرق'), findsOneWidget);
    expect(find.bySemanticsLabel(RegExp('الفريق الأزرق')), findsOneWidget);
  });
}
