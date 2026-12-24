import 'package:flutter_test/flutter_test.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:lamma/core/providers/core_providers.dart';
import 'package:lamma/core/socket/ack.dart';
import 'package:lamma/features/match/data/match_controller.dart';
import 'package:lamma/features/match/domain/match_models.dart';
import 'package:lamma/features/match/domain/team_play.dart';
import 'package:lamma/features/match/presentation/teams/team_format.dart';
import 'package:lamma/features/play/domain/answer_payload.dart';

import '../../helpers/fake_socket.dart';
import '../../helpers/pump_screen.dart';

const _rules = {
  'timer': {'kind': 'perItem', 'seconds': 30},
  'team': {'enabled': true, 'size': 2, 'answer': 'captain'},
};

/// u1 (this player, captain) and u2 are red; u3 (captain) and u4 are blue.
List<Map<String, dynamic>> _rows({
  int red = 0,
  int blue = 0,
  String redCaptain = 'u1',
  int redRank = 1,
  int blueRank = 1,
}) => [
  {
    'team': 0,
    'name': 'Eagles',
    'color': 'red',
    'captainId': redCaptain,
    'score': red,
    'rank': redRank,
    'streak': 0,
    'members': ['u1', 'u2'],
  },
  {
    'team': 1,
    'name': null,
    'color': 'blue',
    'captainId': 'u3',
    'score': blue,
    'rank': blueRank,
    'streak': 0,
    'members': ['u3', 'u4'],
  },
];

Map<String, dynamic> _started({Map<String, dynamic> rules = _rules}) => {
  'matchId': 'm1',
  'seq': 1,
  'quiz': {'id': 'q1', 'title': 'Capitals', 'format': 'CLASSIC', 'itemCount': 3},
  'mode': {'id': 'teams', 'slug': 'teams', 'name': 'Teams'},
  'rules': rules,
  'players': [
    for (final (i, id) in const ['u1', 'u2', 'u3', 'u4'].indexed)
      {'userId': id, 'name': id.toUpperCase(), 'score': 0, 'team': i ~/ 2},
  ],
  'teams': _rows(),
  'itemTimeMs': 30000,
  'hostUserId': 'u3',
  'finale': false,
};

Map<String, dynamic> _phase(String phase, int itemIdx, int seq, {int endsInMs = 30000}) {
  final now = DateTime.now().millisecondsSinceEpoch;
  return {
    'matchId': 'm1',
    'seq': seq,
    'phase': phase,
    'phaseSeq': seq,
    'startedAt': now,
    'endsAt': now + endsInMs,
    'itemIdx': itemIdx,
    'roundIdx': 0,
    'itemCount': 3,
  };
}

Map<String, dynamic> _side(int team, {int points = 0, bool auto = false, String? by}) => {
  'team': team,
  'byUserId': by,
  'auto': auto,
  'payload': by == null ? null : {'optionId': points > 0 ? 'a' : 'b'},
  'isCorrect': points > 0,
  'ms': 1200,
  'points': points,
  'streak': points > 0 ? 1 : 0,
};

Map<String, dynamic> _reveal(int itemIdx, {int red = 0, int blue = 0}) => {
  'matchId': 'm1',
  'itemIdx': itemIdx,
  'correct': {'optionId': 'a'},
  'perTeam': [_side(0, points: red, by: 'u1'), _side(1, points: blue, by: 'u3')],
  'perPlayer': [
    {
      'userId': 'u2',
      'payload': {'optionId': 'a'},
      'isCorrect': true,
      'ms': 900,
      'points': 0,
      'streak': 0,
    },
  ],
};

void main() {
  late FakeGameSocket socket;
  late ProviderContainer container;

  LiveMatchState read() => container.read(matchControllerProvider('m1'));
  MatchController ctl() => container.read(matchControllerProvider('m1').notifier);

  Future<void> push(String name, Map<String, dynamic> data) async {
    socket.push(name, {'matchId': 'm1', ...data});
    await flush();
  }

  /// The match with its first question open.
  Future<void> open({int seq = 2, int itemIdx = 0}) async {
    await push('match:started', _started());
    await push('match:phase', _phase('QUESTION', itemIdx, seq));
  }

  setUp(() {
    socket = FakeGameSocket();
    container = ProviderContainer(
      overrides: [
        gameSocketProvider.overrideWithValue(socket),
        authControllerProvider.overrideWith(() => FixedAuth(memberAuth())),
      ],
    );
    container.listen(matchControllerProvider('m1'), (_, _) {});
  });

  tearDown(() async {
    container.dispose();
    await socket.closeEvents();
  });

  test('a mode where each player answers alone is no Teams match', () async {
    await push('match:started', {
      ..._started(
        rules: {
          'timer': {'kind': 'perItem', 'seconds': 30},
          'team': {'enabled': true, 'size': 2},
        },
      ),
      'teams': [
        {'team': 0, 'score': 0, 'members': <String>[]},
      ],
    });
    expect(read().isTeams, isFalse);
  });

  test('the sides come with the start: who is on each and who its captain is', () async {
    await open();
    final play = read().teamPlay!;
    expect(play.row(0)!.name, 'Eagles');
    expect(play.row(1)!.name, isNull);
    expect(read().myTeam, 0);
    expect(read().isCaptain, isTrue);
    expect(read().canSuggest, isTrue);
  });

  group('suggesting', () {
    test('goes to the server once, and replaces what I had suggested', () async {
      await open();
      await ctl().suggest(const OptionAnswer('b'));
      await ctl().suggest(const OptionAnswer('b'));
      await ctl().suggest(const OptionAnswer('a'));
      final sent = socket.payloadsOf('match:suggest').toList();
      expect(sent, hasLength(2), reason: 'the same answer twice is one suggestion');
      expect(sent.first, {
        'matchId': 'm1',
        'itemIdx': 0,
        'seq': 2,
        'payload': {'optionId': 'b'},
      });
      expect(read().teamPlay!.suggestions, {
        'u1': {'optionId': 'a'},
      });
      expect(socket.payloadsOf('match:answer'), isEmpty);
    });

    test('a refused one is taken back', () async {
      await open();
      await ctl().suggest(const OptionAnswer('b'));
      socket.acks['match:suggest'] = (_) => const AckOk({'ok': true, 'status': 'team_locked'});
      expect(await ctl().suggest(const OptionAnswer('a')), 'team_locked');
      expect(read().mySuggestion?.toJson(), {'optionId': 'b'});
    });

    test("teammates' come and go, and a new question starts with none", () async {
      await open();
      await push('match:team_suggestion', {
        'itemIdx': 0,
        'team': 0,
        'userId': 'u2',
        'payload': {'text': 'Cairo'},
      });
      expect(read().teamPlay!.suggestions['u2'], {'text': 'Cairo'});
      await push('match:team_suggestion', {
        'itemIdx': 0,
        'team': 0,
        'userId': 'u2',
        'payload': null,
      });
      expect(read().teamPlay!.suggestions, isEmpty);
      await ctl().suggest(const OptionAnswer('b'));
      await push('match:phase', _phase('ROUND_INTRO', 1, 3));
      expect(read().teamPlay!.suggestions, isEmpty);
    });

    test('text still in the box when time runs out goes out as a suggestion', () async {
      await push('match:started', _started());
      await push('match:phase', _phase('QUESTION', 0, 2, endsInMs: 250));
      ctl().setPending(const TextAnswer('cairo'));
      await Future<void>.delayed(const Duration(milliseconds: 400));
      expect(socket.payloadsOf('match:suggest').single['payload'], {'text': 'cairo'});
      expect(socket.payloadsOf('match:answer'), isEmpty);
    });

    test('leaving the app takes my suggestion back and closes the question to me', () async {
      await open();
      await ctl().suggest(const OptionAnswer('b'));
      await push('match:left_app', {'itemIdx': 0, 'userId': 'u1', 'forfeited': true});
      expect(read().teamPlay!.suggestions, isEmpty);
      expect(read().canSuggest, isFalse);
    });
  });

  group('locking', () {
    test("the captain's lock is final and is the captain's suggestion too", () async {
      await open();
      socket.acks['match:answer'] = (_) => const AckOk({'ok': true, 'status': 'accepted'});
      expect(await ctl().lockTeam(const OptionAnswer('a')), 'accepted');
      final sent = socket.payloadsOf('match:answer').single;
      expect(sent['payload'], {'optionId': 'a'});
      expect(sent['answerId'], isNotEmpty);
      expect(sent.containsKey('wager'), isFalse);
      final play = read().teamPlay!;
      expect(play.answer?.payload, {'optionId': 'a'});
      expect(play.locked, {0});
      expect(play.suggestions['u1'], {'optionId': 'a'});
      expect(read().canSuggest, isFalse);
      expect(await ctl().lockTeam(const OptionAnswer('b')), isNull);
      expect(socket.payloadsOf('match:answer'), hasLength(1));
    });

    test('only the captain locks', () async {
      await push('match:started', {..._started(), 'teams': _rows(redCaptain: 'u2')});
      await push('match:phase', _phase('QUESTION', 0, 2));
      expect(read().isCaptain, isFalse);
      expect(await ctl().lockTeam(const OptionAnswer('a')), isNull);
      expect(socket.payloadsOf('match:answer'), isEmpty);
    });

    test('an armband that moved leaves the question open and reads the match again', () async {
      await open();
      socket.acks['match:answer'] = (_) => const AckOk({'ok': true, 'status': 'not_captain'});
      expect(await ctl().lockTeam(const OptionAnswer('a')), 'not_captain');
      expect(read().teamPlay!.locking, isFalse);
      expect(read().teamPlay!.locked, isEmpty);
      expect(socket.payloadsOf('match:resync'), isNotEmpty);
    });

    test("a teammate's lock closes the question to me; the other side's does not", () async {
      await push('match:started', {..._started(), 'teams': _rows(redCaptain: 'u2')});
      await push('match:phase', _phase('QUESTION', 0, 2));
      await push('match:team_locked', {'itemIdx': 0, 'team': 1, 'byUserId': 'u3'});
      expect(read().teamPlay!.locked, {1});
      expect(read().canSuggest, isTrue);
      await push('match:team_locked', {'itemIdx': 0, 'team': 0, 'byUserId': 'u2'});
      await push('match:team_answer', {
        'itemIdx': 0,
        'team': 0,
        'byUserId': 'u2',
        'payload': {'optionId': 'a'},
      });
      expect(read().canSuggest, isFalse);
      expect(read().teamPlay!.answer?.byUserId, 'u2');
      expect(read().teamPlay!.suggestions['u2'], {'optionId': 'a'});
    });
  });

  group('scores', () {
    test("a reveal adds each side's points to it and to all its players", () async {
      await open();
      await push('match:phase', _phase('REVEAL', 0, 3));
      await push('match:reveal', _reveal(0, red: 900));
      final s = read();
      expect(s.teamPlay!.scoreOf(0), 900);
      expect(s.teamPlay!.scoreOf(1), 0);
      expect(s.teamPlay!.leader, 0);
      expect(s.standingOf('u1')!.score, 900);
      expect(s.standingOf('u2')!.score, 900);
      expect(s.standingOf('u3')!.score, 0);
      expect(s.reveal!.perTeam, hasLength(2));
      expect(s.reveal!.perPlayer.single.isCorrect, isTrue);
    });

    test('a table that comes mid-question changes the captain, not the shown scores', () async {
      await open();
      await push('match:team_locked', {'itemIdx': 0, 'team': 1, 'byUserId': 'u3'});
      // Blue is already scored on the server for the answer it locked.
      await push('match:teams', {'teams': _rows(blue: 700, redCaptain: 'u2', redRank: 2)});
      var s = read();
      expect(s.isCaptain, isFalse);
      expect(s.teamPlay!.scoreOf(1), 0, reason: 'the score would give the answer away');
      await push('match:phase', _phase('REVEAL', 0, 3));
      await push('match:reveal', _reveal(0, blue: 700));
      s = read();
      expect(s.teamPlay!.scoreOf(1), 700);
      expect(s.teamPlay!.leader, 1);
    });

    test('a snapshot read after a lock is not counted twice at the reveal', () async {
      await open();
      ctl().applySnapshot(
        MatchSnapshot.fromWire({
          'matchId': 'm1',
          'phase': 'QUESTION',
          'phaseSeq': 5,
          'seq': 5,
          'itemIdx': 1,
          'itemCount': 3,
          'rules': _rules,
          'hostUserId': 'u3',
          'standings': [
            for (final (i, id) in const ['u1', 'u2', 'u3', 'u4'].indexed)
              {'userId': id, 'name': id, 'score': i < 2 ? 400 : 1000, 'team': i ~/ 2},
          ],
          'teams': _rows(red: 400, blue: 1000, redRank: 2),
          'myTeam': 0,
          'teamsLocked': [1],
          'teamSuggestions': [
            {
              'userId': 'u1',
              'payload': {'optionId': 'b'},
            },
            {
              'userId': 'u2',
              'payload': {'optionId': 'a'},
            },
          ],
          'teamAnswer': null,
          'teamReveal': null,
          'myAnswer': null,
        }),
      );
      expect(read().mySuggestion?.toJson(), {'optionId': 'b'});
      expect(read().teamPlay!.locked, {1});
      await push('match:phase', _phase('REVEAL', 1, 6));
      await push('match:reveal', _reveal(1, red: 500, blue: 600));
      expect(read().teamPlay!.scoreOf(0), 900);
      expect(read().teamPlay!.scoreOf(1), 1000);
    });

    test('a snapshot of a reveal brings both answers and what was suggested', () async {
      await open();
      final shown = _reveal(0, red: 500);
      ctl().applySnapshot(
        MatchSnapshot.fromWire({
          'matchId': 'm1',
          'phase': 'REVEAL',
          'phaseSeq': 7,
          'seq': 7,
          'itemIdx': 0,
          'itemCount': 3,
          'rules': _rules,
          'reveal': {'optionId': 'a'},
          'teams': _rows(red: 500, blueRank: 2),
          'teamsLocked': [0, 1],
          'teamReveal': {'perTeam': shown['perTeam'], 'perPlayer': shown['perPlayer']},
        }),
      );
      final s = read();
      expect(s.reveal!.correct!.optionId, 'a');
      expect(s.reveal!.perTeam.first.points, 500);
      expect(s.reveal!.perPlayer.single.userId, 'u2');
      expect(s.teamPlay!.scoreOf(0), 500);
    });

    test('a level match has no side ahead', () async {
      await open();
      await push('match:podium', {
        'standings': <Map<String, dynamic>>[],
        'teams': _rows(red: 800, blue: 800),
        'awards': <Map<String, dynamic>>[],
        'xp': {'u1': 20},
      });
      expect(read().teamPlay!.leader, isNull);
      await push('match:podium', {
        'standings': <Map<String, dynamic>>[],
        // Level on points, and blue ahead on its streak.
        'teams': _rows(red: 800, blue: 800, redRank: 2),
        'awards': <Map<String, dynamic>>[],
        'xp': {'u1': 20},
      });
      expect(read().teamPlay!.leader, 1);
    });
  });

  group('equal suggestions are one', () {
    test('typed text is folded as the server folds it, the most suggested first', () {
      final groups = groupSuggestions({
        'u1': {'text': 'أسوان'},
        'u2': {'text': 'القاهرة'},
        'u3': {'text': 'القاهره '},
      });
      expect(groups, hasLength(2));
      expect(groups.first.userIds, ['u2', 'u3']);
    });

    test('a payload is the same whatever the order of its keys', () {
      expect(sameAnswer({'lat': 1, 'lng': 2}, {'lng': 2, 'lat': 1}), isTrue);
      expect(sameAnswer({'optionId': 'a'}, {'optionId': 'b'}), isFalse);
      expect(sameAnswer(null, {'optionId': 'b'}), isFalse);
    });
  });

  test('sides are always read in order, and what is not a side is left out', () {
    expect(TeamPlay.rowsOf(null), isEmpty);
    expect(TeamPlay.rowsOf(_rows().reversed.toList()).map((r) => r.team), [0, 1]);
  });
}
