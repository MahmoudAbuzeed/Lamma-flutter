import 'package:flutter_test/flutter_test.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:lamma/core/providers/core_providers.dart';
import 'package:lamma/core/socket/ack.dart';
import 'package:lamma/features/match/data/match_controller.dart';
import 'package:lamma/features/match/domain/match_models.dart';

import '../../helpers/fake_socket.dart';
import '../../helpers/pump_screen.dart';

const _partyRules = {
  'timer': {'kind': 'perItem', 'seconds': 30},
  'party': {'enabled': true},
};

Map<String, dynamic> _started({required String host, List<String> players = const ['u1', 'u2']}) =>
    {
      'matchId': 'm1',
      'seq': 1,
      'quiz': {'id': 'q1', 'title': 'Capitals', 'format': 'MULTIPLE_CHOICE', 'itemCount': 3},
      'mode': {'id': 'party', 'slug': 'party', 'name': 'Party'},
      'rules': _partyRules,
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

  test('a pick sends match:wager and stays spent on the next item', () async {
    socket.acks['match:wager'] = (_) => const AckOk({
      'ok': true,
      'accepted': true,
      'wager': 3,
      'remaining': [1, 2],
    });
    socket
      ..push('match:started', _started(host: 'h1'))
      ..push('match:phase', _phase('QUESTION', 0, 2));
    await flush();
    expect(await ctl().pick(3), isTrue);
    expect(socket.payloadsOf('match:wager').single, {'matchId': 'm1', 'itemIdx': 0, 'points': 3});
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
    expect(socket.payloadsOf('match:next').single, {'matchId': 'm1'});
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
    expect(read().finaleMax, 3);
    expect(await ctl().finaleWager(3), isTrue);
    expect(read().finaleBet, 3);

    socket.push('match:phase', _phase('QUESTION', 3, 14));
    await flush();
    expect(read().isFinaleItem, isTrue);
    expect(read().finaleBet, 3);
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
}
