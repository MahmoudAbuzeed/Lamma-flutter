import 'package:flutter_test/flutter_test.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:lamma/core/providers/core_providers.dart';
import 'package:lamma/core/socket/ack.dart';
import 'package:lamma/features/match/data/match_controller.dart';
import 'package:lamma/features/match/domain/match_models.dart';
import 'package:lamma/features/play/domain/answer_payload.dart';

import '../../helpers/fake_socket.dart';
import '../../helpers/pump_screen.dart';

const _partyRules = {
  'timer': {'kind': 'perItem', 'seconds': 30},
  'party': {'enabled': true},
};

const _tableRules = {
  'timer': {'kind': 'perItem', 'seconds': 30},
  'party': {'enabled': true, 'hostPlays': true, 'flow': 'table'},
};

Map<String, dynamic> _started({
  required String host,
  List<String> players = const ['u1', 'u2'],
  Map<String, dynamic> rules = _partyRules,
}) => {
  'matchId': 'm1',
  'seq': 1,
  'quiz': {'id': 'q1', 'title': 'Capitals', 'format': 'MULTIPLE_CHOICE', 'itemCount': 3},
  'mode': {'id': 'party', 'slug': 'party', 'name': 'Party'},
  'rules': rules,
  'players': [
    for (final p in players) {'userId': p, 'name': p.toUpperCase(), 'score': 0},
  ],
  'itemTimeMs': 30000,
  'hostUserId': host,
  'finale': true,
};

Map<String, dynamic> _phase(String phase, int itemIdx, int seq) => {
  'matchId': 'm1',
  'seq': seq,
  'phase': phase,
  'phaseSeq': seq,
  'itemIdx': itemIdx,
  'roundIdx': 0,
  'itemCount': 3,
};

void main() {
  late FakeGameSocket socket;
  late ProviderContainer container;

  LiveMatchState read() => container.read(matchControllerProvider('m1'));
  MatchController ctl() => container.read(matchControllerProvider('m1').notifier);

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

  test('the referee host is not a spectator and cannot answer', () async {
    socket
      ..push('match:started', _started(host: 'u1', players: ['u2', 'u3']))
      ..push('match:phase', _phase('QUESTION', 0, 2));
    await flush();
    final m = read();
    expect(m.isParty, isTrue);
    expect(m.isHost, isTrue);
    expect(m.isReferee, isTrue);
    expect(m.spectating, isFalse);
    expect(m.canAnswer, isFalse);
  });

  test('a player who inherits the host role keeps answering', () async {
    socket
      ..push('match:started', _started(host: 'h1'))
      ..push('match:phase', _phase('QUESTION', 0, 2));
    await flush();
    container
        .read(matchControllerProvider('m1').notifier)
        .applySnapshot(
          MatchSnapshot.fromWire({
            'matchId': 'm1',
            'phase': 'QUESTION',
            'phaseSeq': 2,
            'itemIdx': 0,
            'itemCount': 3,
            'hostUserId': 'u1',
            'rules': _partyRules,
            'standings': [
              {'userId': 'u1', 'name': 'U1'},
              {'userId': 'u2', 'name': 'U2'},
            ],
          }),
        );
    expect(read().isHost, isTrue);
    expect(read().isReferee, isFalse);
    expect(read().canAnswer, isTrue);
  });

  test('a player sees the party and the host', () async {
    socket
      ..push('match:started', _started(host: 'h1'))
      ..push('match:phase', _phase('QUESTION', 0, 2));
    await flush();
    final m = read();
    expect(m.isParty, isTrue);
    expect(m.hostUserId, 'h1');
    expect(m.isHost, isFalse);
    expect(m.canAnswer, isTrue);
    expect(m.remaining, [1, 2, 3]);
  });

  test('a value that rode on an item stays spent on the next one', () async {
    socket.acks['match:answer'] = (_) => const AckOk({
      'ok': true,
      'status': 'accepted',
      'wager': 3,
      'remaining': [1, 2],
    });
    socket
      ..push('match:started', _started(host: 'h1'))
      ..push('match:phase', _phase('QUESTION', 0, 2));
    await flush();
    ctl().choosePick(3);
    await ctl().answer(const TextAnswer('x'), wager: 3);
    expect(read().pick, 3);
    expect(read().remaining, [1, 2]);

    socket.push('match:phase', _phase('ROUND_INTRO', 1, 3));
    await flush();
    expect(read().pick, isNull);
    expect(read().picksUsed, [3]);
    expect(read().remaining, [1, 2]);
  });

  test('a host correction flips the verdict and sets the absolute score', () async {
    socket
      ..push('match:started', _started(host: 'h1'))
      ..push('match:phase', _phase('REVEAL', 0, 2))
      ..push('match:reveal', {
        'matchId': 'm1',
        'seq': 3,
        'itemIdx': 0,
        'perPlayer': [
          {
            'userId': 'u1',
            'isCorrect': false,
            'points': -3,
            'wager': 3,
            'payload': {'text': 'x'},
          },
        ],
      });
    await flush();
    expect(read().standingOf('u1')!.score, -3);
    expect(read().picksUsed, [3]);

    socket.push('match:answer_corrected', {
      'matchId': 'm1',
      'seq': 4,
      'itemIdx': 0,
      'userId': 'u1',
      'isCorrect': true,
      'points': 3,
      'score': 3,
      'byUserId': 'h1',
    });
    await flush();
    final m = read();
    expect(m.standingOf('u1')!.score, 3);
    expect(m.reveal!.forUser('u1')!.isCorrect, isTrue);
    expect(m.reveal!.forUser('u1')!.points, 3);
    expect(m.correctionSeq, 1);
    expect(m.lastCorrectedUserId, 'u1');
  });

  test('the host overrides and moves on', () async {
    socket
      ..acks['match:override'] = ((_) => const AckOk({'ok': true, 'points': 2, 'score': 2}))
      ..acks['match:next'] = ((_) => const AckOk({'ok': true, 'phase': 'ROUND_INTRO'}))
      ..push('match:started', _started(host: 'u1', players: ['u2']))
      ..push('match:phase', _phase('REVEAL', 0, 2))
      ..push('match:reveal', {
        'matchId': 'm1',
        'seq': 3,
        'itemIdx': 0,
        'perPlayer': [
          {'userId': 'u2', 'isCorrect': false, 'points': -2, 'wager': 2},
        ],
      });
    await flush();
    expect(await ctl().overrideVerdict('u2', true), isNull);
    expect(socket.payloadsOf('match:override').single, {
      'matchId': 'm1',
      'itemIdx': 0,
      'userId': 'u2',
      'isCorrect': true,
    });
    expect(read().standingOf('u2')!.score, 2);
    expect(read().reveal!.forUser('u2')!.isCorrect, isTrue);

    expect(await ctl().next(), isNull);
    expect(socket.payloadsOf('match:next').single, {'matchId': 'm1', 'phaseSeq': 2});
  });

  test('a refused next comes back as an error', () async {
    socket
      ..acks['match:next'] = ((_) => const AckErr(code: 'NOT_HOST', message: 'host only'))
      ..push('match:started', _started(host: 'h1'));
    await flush();
    expect((await ctl().next())?.code, 'NOT_HOST');
  });

  test('the finale vote, difficulty and bet carry into the finale question', () async {
    socket
      ..acks['match:wager'] = ((p) => AckOk({'ok': true, 'accepted': true, 'wager': p['points']}))
      ..push('match:started', _started(host: 'h1'))
      ..push('match:phase', _phase('FINALE_VOTE', 2, 10));
    await flush();
    expect(read().phaseKind, MatchPhase.finaleVote);
    expect(await ctl().vote('HARD'), isTrue);
    expect(socket.payloadsOf('match:vote').single, {'matchId': 'm1', 'difficulty': 'HARD'});
    expect(read().myVote, 'HARD');

    socket.push('match:finale_vote', {
      'matchId': 'm1',
      'seq': 11,
      'tally': {'EASY': 0, 'MEDIUM': 1, 'HARD': 2},
      'voted': 3,
      'total': 3,
    });
    await flush();
    expect(read().finale!.count('HARD'), 2);
    expect(read().finale!.voted, 3);

    socket
      ..push('match:phase', _phase('FINALE_WAGER', 2, 12))
      ..push('match:finale', {
        'matchId': 'm1',
        'seq': 13,
        'difficulty': 'HARD',
        'tally': {'EASY': 0, 'MEDIUM': 1, 'HARD': 2},
      });
    await flush();
    expect(read().finale!.difficulty, 'HARD');
    expect(read().finaleStakes, [0, 10, 20]);
    expect(read().finaleMax, 20);
    expect(await ctl().finaleWager(10), isTrue);
    expect(read().finaleBet, 10);

    socket.push('match:phase', _phase('QUESTION', 3, 14));
    await flush();
    expect(read().isFinaleItem, isTrue);
    expect(read().finaleBet, 10);
    expect(read().canAnswer, isTrue);
  });

  test('a snapshot restores the party state', () async {
    ctl().applySnapshot(
      MatchSnapshot.fromWire({
        'matchId': 'm1',
        'phase': 'FINALE_VOTE',
        'phaseSeq': 9,
        'itemIdx': 2,
        'itemCount': 3,
        'hostUserId': 'h1',
        'rules': _partyRules,
        'picksUsed': [1, 3],
        'finale': {
          'tally': {'EASY': 1, 'MEDIUM': 0, 'HARD': 0},
          'voted': 1,
          'total': 2,
          'difficulty': null,
        },
        'myVote': 'EASY',
        'players': [
          {'userId': 'u1', 'name': 'U1'},
          {'userId': 'u2', 'name': 'U2'},
        ],
      }),
    );
    final m = read();
    expect(m.hostUserId, 'h1');
    expect(m.isParty, isTrue);
    expect(m.picksUsed, [1, 3]);
    expect(m.remaining, [2]);
    expect(m.finale!.count('EASY'), 1);
    expect(m.myVote, 'EASY');
  });

  test("a snapshot restores this item's pick or the finale bet", () async {
    Map<String, dynamic> snap(String phase, int itemIdx) => {
      'matchId': 'm1',
      'phase': phase,
      'phaseSeq': 5,
      'itemIdx': itemIdx,
      'itemCount': 3,
      'hostUserId': 'h1',
      'rules': _partyRules,
      'picksUsed': [1],
      'myWager': 2,
      'players': [
        {'userId': 'u1', 'name': 'U1'},
      ],
    };
    ctl().applySnapshot(MatchSnapshot.fromWire(snap('QUESTION', 1)));
    expect(read().pick, 2);
    expect(read().remaining, [3]);
    ctl().applySnapshot(MatchSnapshot.fromWire(snap('FINALE_WAGER', 2)));
    expect(read().finaleBet, 2);
  });

  group('table flow', () {
    Map<String, dynamic> table({String host = 'u1'}) =>
        _started(host: host, players: ['u1', 'u2', 'u3'], rules: _tableRules);

    Future<void> open({String host = 'u1'}) async {
      socket
        ..push('match:started', table(host: host))
        ..push('match:phase', _phase('QUESTION', 0, 2));
      await flush();
    }

    test('a host who plays is the host, not a referee, and answers', () async {
      await open();
      final m = read();
      expect(m.isTable, isTrue);
      expect(m.isHost, isTrue);
      expect(m.isReferee, isFalse);
      expect(m.canAnswer, isTrue);
      expect(m.finaleStakes, [0, 10, 20]);
    });

    test('the value goes out with the answer in one emit', () async {
      socket.acks['match:answer'] = (_) => const AckOk({
        'ok': true,
        'status': 'accepted',
        'serverMs': 900,
        'wager': 3,
        'remaining': [1, 2],
        'peers': [
          {
            'userId': 'u2',
            'payload': {'text': 'cairo'},
            'wager': 1,
          },
        ],
      });
      await open();
      ctl().choosePick(3);
      expect(read().draftPick, 3);
      // Choosing spends nothing: no emit until the answer goes.
      expect(socket.payloadsOf('match:wager'), isEmpty);
      expect(socket.payloadsOf('match:answer'), isEmpty);
      ctl().choosePick(2);
      expect(read().draftPick, 2);
      ctl().choosePick(3);
      expect(await ctl().answer(const TextAnswer('giza'), wager: read().draftPick), 'accepted');
      expect(socket.payloadsOf('match:wager'), isEmpty);
      final sent = socket.payloadsOf('match:answer').single;
      expect(sent['wager'], 3);
      expect(sent['payload'], {'text': 'giza'});
      final m = read();
      expect(m.pick, 3);
      expect(m.draftPick, isNull);
      expect(m.picksUsed, isEmpty);
      expect(m.remaining, [1, 2]);
      expect(m.peerAnswers['u2']!.payload, {'text': 'cairo'});
      expect(m.peerAnswers['u2']!.wager, 1);
      expect(m.answeredIds, contains('u1'));
      expect(m.canAnswer, isFalse);
      // A value cannot be changed once the answer is in.
      ctl().choosePick(1);
      expect(read().draftPick, isNull);
    });

    test('after Send the value can be swapped until the question closes', () async {
      socket.acks['match:answer'] = (_) => const AckOk({
        'ok': true,
        'status': 'accepted',
        'wager': 3,
        'remaining': [1, 2],
      });
      socket.acks['match:wager'] = (p) => AckOk({
        'ok': true,
        'accepted': p['points'] != 2,
        'wager': p['points'] == 2 ? null : p['points'],
        if (p['points'] != 2) 'remaining': [2, 3],
      });
      await open();
      expect(read().canChangePick, isFalse);
      ctl().choosePick(3);
      await ctl().answer(const TextAnswer('giza'), wager: 3);
      expect(read().canChangePick, isTrue);
      expect(await ctl().changePick(1), isTrue);
      expect(socket.payloadsOf('match:wager').single, {'matchId': 'm1', 'itemIdx': 0, 'points': 1});
      expect(read().pick, 1);
      expect(read().remaining, [2, 3]);
      // A value the server refuses puts the old one back.
      expect(await ctl().changePick(2), isFalse);
      expect(read().pick, 1);
      socket.push('match:phase', _phase('LOCKED', 0, 3));
      await flush();
      expect(read().canChangePick, isFalse);
      expect(await ctl().changePick(3), isFalse);
      expect(socket.payloadsOf('match:wager'), hasLength(2));
    });

    test('a value that is spent or out of range is never chosen', () async {
      await open();
      ctl().applySnapshot(
        MatchSnapshot.fromWire({
          'matchId': 'm1',
          'phase': 'QUESTION',
          'phaseSeq': 2,
          'itemIdx': 1,
          'itemCount': 3,
          'rules': _tableRules,
          'myPicks': [
            {'itemIdx': 0, 'pick': 2, 'isCorrect': true},
          ],
        }),
      );
      for (final v in [0, 4, 2]) {
        ctl().choosePick(v);
        expect(read().draftPick, isNull, reason: '$v');
      }
      ctl().choosePick(1);
      expect(read().draftPick, 1);
    });

    test('a refused value unlocks the input and the grid follows the server', () async {
      socket.acks['match:answer'] = (_) => const AckOk({
        'ok': true,
        'status': 'bad_wager',
        'remaining': [1, 3],
      });
      await open();
      ctl().choosePick(2);
      expect(await ctl().answer(const TextAnswer('giza'), wager: 2), 'bad_wager');
      final m = read();
      expect(m.myAnswer, isNull);
      expect(m.canAnswer, isTrue);
      expect(m.draftPick, isNull);
      expect(m.picksUsed, [2]);
      expect(m.answerStatus, 'bad_wager');
    });

    test("an answer that was fed before the ack is kept beside the ack's own", () async {
      socket.acks['match:answer'] = (_) => const AckOk({
        'ok': true,
        'status': 'accepted',
        'wager': 1,
        'remaining': [2, 3],
        'peers': [
          {
            'userId': 'u2',
            'payload': {'text': 'cairo'},
            'wager': 2,
          },
        ],
      });
      await open();
      socket.push('match:peer_answer', {
        'matchId': 'm1',
        'seq': 3,
        'itemIdx': 0,
        'userId': 'u3',
        'payload': {'text': 'luxor'},
        'wager': 3,
      });
      await flush();
      await ctl().answer(const TextAnswer('giza'), wager: 1);
      expect(read().peerAnswers.keys, unorderedEquals(['u2', 'u3']));
      expect(read().answeredIds, unorderedEquals(['u1', 'u3']));
    });

    test('who answered comes with the count; an answer for another item is ignored', () async {
      await open();
      socket
        ..push('match:answer_count', {
          'matchId': 'm1',
          'seq': 3,
          'itemIdx': 0,
          'answered': 1,
          'total': 3,
          'userId': 'u2',
        })
        ..push('match:peer_answer', {
          'matchId': 'm1',
          'seq': 4,
          'itemIdx': 7,
          'userId': 'u3',
          'payload': {'text': 'late'},
          'wager': 1,
        });
      await flush();
      expect(read().answeredIds, {'u2'});
      expect(read().answered, 1);
      expect(read().peerAnswers, isEmpty);
    });

    test('when answers close the full list replaces what was fed', () async {
      await open();
      socket
        ..push('match:peer_answer', {
          'matchId': 'm1',
          'seq': 3,
          'itemIdx': 0,
          'userId': 'u2',
          'payload': {'text': 'old'},
          'wager': 1,
        })
        ..push('match:phase', _phase('LOCKED', 0, 4))
        ..push('match:answers', {
          'matchId': 'm1',
          'seq': 5,
          'itemIdx': 0,
          'answered': 2,
          'total': 3,
          'answers': [
            {
              'userId': 'u1',
              'payload': {'text': 'giza'},
              'wager': 3,
            },
            {
              'userId': 'u2',
              'payload': {'text': 'cairo'},
              'wager': 1,
            },
            {'userId': 'u3', 'payload': null, 'wager': null},
          ],
        });
      await flush();
      final m = read();
      expect(m.answersClosed, isTrue);
      expect(m.peerAnswers.length, 3);
      expect(m.peerAnswers['u2']!.payload, {'text': 'cairo'});
      expect(m.peerAnswers['u3']!.payload, isNull);
      expect(m.answeredIds, {'u1', 'u2'});
      expect(m.answered, 2);
      // The next item starts clean.
      socket.push('match:phase', _phase('ROUND_INTRO', 1, 6));
      await flush();
      expect(read().peerAnswers, isEmpty);
      expect(read().answeredIds, isEmpty);
    });

    test('totals come from the scores, not from adding the reveal', () async {
      await open();
      socket
        ..push('match:phase', _phase('REVEAL', 0, 3))
        ..push('match:reveal', {
          'matchId': 'm1',
          'seq': 4,
          'itemIdx': 0,
          'perPlayer': [
            {
              'userId': 'u1',
              'isCorrect': false,
              'points': -3,
              'wager': 3,
              'payload': {'text': 'x'},
            },
            {'userId': 'u2', 'isCorrect': false, 'points': 0, 'wager': 1, 'payload': null},
          ],
        });
      await flush();
      expect(read().standingOf('u1')!.score, 0);
      expect(read().reveal!.forUser('u1')!.points, -3);
      expect(read().picksUsed, [3]);
      expect(read().pickOutcomes, {3: false});

      socket.push('match:answer_corrected', {
        'matchId': 'm1',
        'seq': 5,
        'itemIdx': 0,
        'userId': 'u1',
        'isCorrect': true,
        'points': 3,
        'score': 3,
        'byUserId': 'u1',
      });
      await flush();
      expect(read().pickOutcomes, {3: true});
      expect(read().standingOf('u1')!.score, 3);

      socket
        ..push('match:phase', _phase('LEADERBOARD', 0, 6))
        ..push('match:leaderboard', {
          'matchId': 'm1',
          'seq': 7,
          'standings': [
            {'userId': 'u1', 'name': 'U1', 'score': 3, 'rank': 1},
            {'userId': 'u2', 'name': 'U2', 'score': 0, 'rank': 2},
            {'userId': 'u3', 'name': 'U3', 'score': -2, 'rank': 3},
          ],
        });
      await flush();
      expect(read().standings.map((s) => s.score), [3, 0, -2]);
      // The reveal stays for the deltas of the scores screen.
      expect(read().reveal!.forUser('u1')!.points, 3);
    });

    test('a value spent in silence has no outcome', () async {
      await open();
      socket.push('match:reveal', {
        'matchId': 'm1',
        'seq': 3,
        'itemIdx': 0,
        'perPlayer': [
          {'userId': 'u1', 'isCorrect': false, 'points': 0, 'wager': 1, 'payload': null},
        ],
      });
      await flush();
      expect(read().picksUsed, [1]);
      expect(read().pickOutcomes, isEmpty);
    });

    test('a host line belongs to its phase; the podium’s stays to the end', () async {
      await open();
      socket
        ..push('match:phase', _phase('LEADERBOARD', 0, 3))
        ..push('match:host_line', {'matchId': 'm1', 'seq': 4, 'text': 'Look at the board.'});
      await flush();
      expect(read().hostLinePhaseSeq, read().phase.phaseSeq);
      socket.push('match:phase', _phase('QUESTION', 1, 5));
      await flush();
      expect(read().hostLinePhaseSeq, isNot(read().phase.phaseSeq));
      socket
        ..push('match:phase', _phase('PODIUM', 1, 6))
        ..push('match:host_line', {'matchId': 'm1', 'seq': 7, 'text': 'Next time.'})
        ..push('match:phase', _phase('ENDED', 1, 8));
      await flush();
      expect(read().phaseKind, MatchPhase.ended);
      expect(read().hostLinePhaseSeq, read().phase.phaseSeq);
    });

    test('a player who leaves or drops is away until they are back', () async {
      await open();
      socket
        ..push('room:player_left', {'userId': 'u2'})
        ..push('room:presence', {'userId': 'u3', 'connected': false});
      await flush();
      expect(read().away, {'u2', 'u3'});
      socket.push('room:player_joined', {
        'player': {'userId': 'u3', 'name': 'Salma'},
      });
      await flush();
      expect(read().away, {'u2'});
    });

    test('the host follows the room', () async {
      await open(host: 'u2');
      expect(read().isHost, isFalse);
      socket.push('room:host_changed', {'hostUserId': 'u1'});
      await flush();
      expect(read().hostUserId, 'u1');
      expect(read().isHost, isTrue);
      expect(read().isReferee, isFalse);
    });

    test('a snapshot rebuilds the open question for a player who has sent', () async {
      ctl().applySnapshot(
        MatchSnapshot.fromWire({
          'matchId': 'm1',
          'seq': 41,
          'phase': 'QUESTION',
          'phaseSeq': 6,
          'itemIdx': 1,
          'itemCount': 3,
          'hostUserId': 'u2',
          'rules': _tableRules,
          'myAnswer': {
            'answerId': 'a1',
            'payload': {'text': 'giza'},
            'serverMs': 1200,
            'wager': 2,
          },
          'picksUsed': [3, 2],
          'myPicks': [
            {'itemIdx': 0, 'pick': 3, 'isCorrect': false},
            {'itemIdx': 1, 'pick': 2, 'isCorrect': null},
          ],
          'answeredIds': ['u1', 'u3'],
          'total': 2,
          'peerAnswers': [
            {
              'userId': 'u1',
              'payload': {'text': 'giza'},
              'wager': 2,
            },
            {
              'userId': 'u3',
              'payload': {'text': 'luxor'},
              'wager': 1,
            },
          ],
          'players': [
            {'userId': 'u1', 'name': 'U1'},
            {'userId': 'u2', 'name': 'U2'},
            {'userId': 'u3', 'name': 'U3'},
          ],
        }),
      );
      final m = read();
      expect(socket.seq.lastSeq('m1'), 41);
      expect(m.isTable, isTrue);
      expect(m.pick, 2);
      expect(m.picksUsed, [3]);
      expect(m.pickOutcomes, {3: false});
      expect(m.remaining, [1]);
      expect(m.answeredIds, {'u1', 'u3'});
      // Three played, one has left: the item waits for two answers.
      expect(m.total, 2);
      expect(m.peerAnswers['u3']!.wager, 1);
      expect(m.canAnswer, isFalse);
    });

    test('a snapshot rebuilds the judge view and the scores with every row', () async {
      ctl().applySnapshot(
        MatchSnapshot.fromWire({
          'matchId': 'm1',
          'seq': 60,
          'phase': 'LEADERBOARD',
          'phaseSeq': 9,
          'itemIdx': 0,
          'itemCount': 3,
          'hostUserId': 'u1',
          'rules': _tableRules,
          'reveal': null,
          'lastReveal': {
            'itemIdx': 0,
            'correct': {'text': 'giza'},
            'explanation': 'It is on the west bank.',
            'perPlayer': [
              {
                'userId': 'u1',
                'isCorrect': true,
                'points': 3,
                'wager': 3,
                'payload': {'text': 'giza'},
              },
              {'userId': 'u2', 'isCorrect': false, 'points': 0, 'wager': 1, 'payload': null},
            ],
          },
          'myPicks': [
            {'itemIdx': 0, 'pick': 3, 'isCorrect': true},
          ],
          'standings': [
            {'userId': 'u1', 'name': 'U1', 'score': 3},
            {'userId': 'u2', 'name': 'U2', 'score': 0},
          ],
        }),
      );
      final m = read();
      expect(m.reveal!.itemIdx, 0);
      expect(m.reveal!.explanation, 'It is on the west bank.');
      expect(m.reveal!.perPlayer.length, 2);
      expect(m.reveal!.forUser('u2')!.payload, isNull);
      expect(m.picksUsed, [3]);
      expect(m.pickOutcomes, {3: true});
      expect(m.pick, isNull);
    });

    test('the finale names its voters, counts the bets, then shows and closes them', () async {
      socket.acks['match:wager'] = (p) =>
          AckOk({'ok': true, 'accepted': true, 'wager': p['points']});
      await open();
      socket
        ..push('match:phase', _phase('FINALE_VOTE', 2, 20))
        ..push('match:finale_vote', {
          'matchId': 'm1',
          'seq': 21,
          'tally': {'EASY': 0, 'MEDIUM': 0, 'HARD': 0},
          'voted': 0,
          'total': 3,
        })
        ..push('match:finale_vote', {
          'matchId': 'm1',
          'seq': 22,
          'tally': {'EASY': 0, 'MEDIUM': 0, 'HARD': 1},
          'voted': 1,
          'total': 3,
          'userId': 'u2',
          'difficulty': 'HARD',
        })
        ..push('match:finale_vote', {
          'matchId': 'm1',
          'seq': 23,
          'tally': {'EASY': 1, 'MEDIUM': 0, 'HARD': 0},
          'voted': 1,
          'total': 3,
          'userId': 'u2',
          'difficulty': 'EASY',
        });
      await flush();
      expect(read().finale!.votes, {'u2': 'EASY'});

      socket
        ..push('match:phase', _phase('FINALE_WAGER', 2, 24))
        ..push('match:finale', {
          'matchId': 'm1',
          'seq': 25,
          'difficulty': 'EASY',
          'tally': {'EASY': 1, 'MEDIUM': 0, 'HARD': 0},
        })
        ..push('match:finale_wagers', {
          'matchId': 'm1',
          'seq': 26,
          'wagered': 1,
          'total': 3,
          'userId': 'u2',
        });
      await flush();
      expect(read().finale!.wagered, 1);
      expect(read().finale!.wagers, isNull);
      expect(await ctl().finaleWager(2), isTrue);
      expect(read().finaleBet, 2);

      socket
        ..push('match:phase', _phase('FINALE_WAGER', 2, 27))
        ..push('match:finale_wagers', {
          'matchId': 'm1',
          'seq': 28,
          'wagered': 3,
          'total': 3,
          'wagers': [
            {'userId': 'u2', 'wager': 3, 'score': 5},
            {'userId': 'u1', 'wager': 2, 'score': 2},
            {'userId': 'u3', 'wager': 0, 'score': -1},
          ],
        });
      await flush();
      final f = read().finale!;
      expect(f.wagers!.map((w) => (w.userId, w.wager, w.score)), [
        ('u2', 3, 5),
        ('u1', 2, 2),
        ('u3', 0, -1),
      ]);
      expect(f.difficulty, 'EASY');
      expect(read().finaleBet, 2);
      final before = socket.payloadsOf('match:wager').length;
      expect(await ctl().finaleWager(3), isFalse);
      expect(socket.payloadsOf('match:wager').length, before);
    });

    test('a vote round that opens again voids the earlier votes and bets', () async {
      await open();
      socket
        ..push('match:phase', _phase('FINALE_WAGER', 2, 20))
        ..push('match:finale_wagers', {
          'matchId': 'm1',
          'seq': 21,
          'wagered': 3,
          'total': 3,
          'wagers': [
            {'userId': 'u1', 'wager': 2, 'score': 2},
          ],
        })
        ..push('match:phase', _phase('FINALE_VOTE', 2, 22))
        ..push('match:finale_vote', {
          'matchId': 'm1',
          'seq': 23,
          'tally': {'EASY': 0, 'MEDIUM': 0, 'HARD': 0},
          'voted': 0,
          'total': 3,
        });
      await flush();
      final f = read().finale!;
      expect(f.wagers, isNull);
      expect(f.wagered, 0);
      expect(f.votes, isEmpty);
      expect(read().myVote, isNull);
      expect(read().finaleBet, isNull);
    });
  });

  test('the referee flow still adds the reveal to the standings and sees no feed', () async {
    socket
      ..push('match:started', _started(host: 'h1'))
      ..push('match:phase', _phase('QUESTION', 0, 2))
      ..push('match:answer_count', {
        'matchId': 'm1',
        'seq': 3,
        'itemIdx': 0,
        'answered': 1,
        'total': 2,
      })
      ..push('match:reveal', {
        'matchId': 'm1',
        'seq': 4,
        'itemIdx': 0,
        'perPlayer': [
          {
            'userId': 'u2',
            'isCorrect': true,
            'points': 2,
            'wager': 2,
            'payload': {'text': 'x'},
          },
        ],
      });
    await flush();
    expect(read().isTable, isFalse);
    expect(read().answeredIds, isEmpty);
    expect(read().standingOf('u2')!.score, 2);
  });

  test('a value can ride on the answer in the referee flow too', () async {
    socket.acks['match:answer'] = (_) => const AckOk({
      'ok': true,
      'status': 'accepted',
      'wager': 2,
      'remaining': [1, 3],
    });
    socket
      ..push('match:started', _started(host: 'h1'))
      ..push('match:phase', _phase('QUESTION', 0, 2));
    await flush();
    ctl().choosePick(2);
    await ctl().answer(const TextAnswer('x'), wager: 2);
    expect(socket.payloadsOf('match:answer').single['wager'], 2);
    expect(read().pick, 2);
    expect(read().remaining, [1, 3]);
    expect(read().answeredIds, isEmpty);
  });
}
