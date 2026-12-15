import 'package:flutter_test/flutter_test.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:lamma/core/providers/core_providers.dart';
import 'package:lamma/core/socket/ack.dart';
import 'package:lamma/features/aflam/domain/aflam_models.dart';
import 'package:lamma/features/match/data/match_controller.dart';
import 'package:lamma/features/match/domain/match_models.dart';
import 'package:lamma/features/rooms/data/room_controller.dart';

import '../../helpers/fake_socket.dart';
import '../../helpers/pump_screen.dart';

const _rules = {
  'timer': {'kind': 'perItem', 'seconds': 120},
  'team': {'enabled': true},
  'aflam': {'enabled': true, 'targetScore': 3, 'actSeconds': 120},
};

/// u1 and u2 are the red side, u3 and u4 the blue; the test is signed in as u1.
List<Map<String, dynamic>> _players() => [
  for (final (i, id) in ['u1', 'u2', 'u3', 'u4'].indexed)
    {'userId': id, 'name': id.toUpperCase(), 'score': 0, 'team': i < 2 ? 0 : 1, 'role': 'PLAYER'},
];

Map<String, dynamic> _started() => {
  'matchId': 'm1',
  'seq': 1,
  // A match with no quiz.
  'quiz': null,
  'mode': {'id': 'mode', 'slug': 'aflam', 'name': 'Aflam'},
  'rules': _rules,
  'players': _players(),
  'teams': [
    {
      'team': 0,
      'score': 0,
      'members': ['u1', 'u2'],
    },
    {
      'team': 1,
      'score': 0,
      'members': ['u3', 'u4'],
    },
  ],
  'aflam': {
    'firstTeam': 0,
    'targetScore': 3,
    'scores': [0, 0],
  },
  'itemTimeMs': 120000,
  'hostUserId': 'u1',
};

Map<String, dynamic> _phase(
  String phase,
  int seq, {
  Map<String, dynamic>? aflam,
  int itemIdx = 0,
}) => {
  'matchId': 'm1',
  'seq': seq,
  'phase': phase,
  'phaseSeq': seq,
  'itemIdx': itemIdx,
  'roundIdx': 0,
  'itemCount': 0,
  'aflam': ?aflam,
};

Map<String, dynamic> _turn(int idx, {required int team, required String actor}) => {
  'turnIdx': idx,
  'team': team,
  'actorUserId': actor,
  'pickingTeam': 1 - team,
  'scores': [0, 0],
  'targetScore': 3,
};

void main() {
  late FakeGameSocket socket;
  late ProviderContainer container;

  LiveMatchState match() => container.read(matchControllerProvider('m1'));
  MatchController ctl() => container.read(matchControllerProvider('m1').notifier);
  RoomSession room() => container.read(roomControllerProvider('r1'));
  RoomController roomCtl() => container.read(roomControllerProvider('r1').notifier);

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

  group('the match', () {
    test('a start with no quiz opens an Aflam game on the right side', () async {
      socket.push('match:started', _started());
      await flush();
      final m = match();
      expect(m.isAflam, isTrue);
      expect(m.isParty, isFalse);
      expect(m.started?.quiz, isEmpty);
      expect(m.spectating, isFalse);
      expect(m.myTeam, 0);
      expect(m.aflam?.targetScore, 3);
      expect(m.aflamPart, AflamPart.watcher, reason: 'nobody is on stage yet');
    });

    test('a quiz match has no Aflam game', () async {
      socket.push('match:started', {
        ..._started(),
        'quiz': {'id': 'q1', 'title': 'Capitals', 'itemCount': 3},
        'rules': {
          'timer': {'kind': 'perItem', 'seconds': 15},
        },
      });
      await flush();
      expect(match().isAflam, isFalse);
      expect(match().aflam, isNull);
    });

    test('the side that names the title gets six, asks for others and picks one', () async {
      socket
        ..push('match:started', _started())
        // The blue side acts first here, so u1 (red) names the title.
        ..push('match:phase', _phase('AFLAM_PICK', 2, aflam: _turn(0, team: 1, actor: 'u3')))
        ..push('match:aflam_suggestions', {
          'matchId': 'm1',
          'seq': 3,
          'turnIdx': 0,
          'titles': [
            for (var i = 0; i < 6; i++)
              {'id': 't$i', 'title': 'Title $i', 'kind': 'film', 'origin': 'arab'},
          ],
          'reshufflesLeft': 3,
        });
      await flush();
      expect(match().phaseKind, MatchPhase.aflamPick);
      expect(match().aflamPart, AflamPart.picker);
      expect(match().aflam?.suggestions, hasLength(6));

      socket.acks['match:aflam_suggest'] = (_) => const AckOk({
        'ok': true,
        'status': 'ok',
        'titles': [
          {'id': 'n1', 'title': 'Another', 'kind': 'play', 'origin': 'arab'},
        ],
        'reshufflesLeft': 2,
      });
      expect(await ctl().aflamSuggest(), 'ok');
      expect(socket.payloadsOf('match:aflam_suggest').single, {'matchId': 'm1', 'turnIdx': 0});
      expect(match().aflam?.suggestions.single.id, 'n1');
      expect(match().aflam?.reshufflesLeft, 2);

      socket.acks['match:aflam_suggest'] = (_) => const AckOk({'ok': true, 'status': 'limit'});
      expect(await ctl().aflamSuggest(), 'limit');
      expect(match().aflam?.suggestions.single.id, 'n1', reason: 'the titles on screen stay');

      socket.acks['match:aflam_pick'] = (_) => const AckOk({'ok': true, 'status': 'picked'});
      expect((await ctl().aflamPick(titleId: 'n1')).status, 'picked');
      expect(socket.payloadsOf('match:aflam_pick').single, {
        'matchId': 'm1',
        'turnIdx': 0,
        'titleId': 'n1',
      });
    });

    test("a title of the side's own goes with what it is, and a refusal says why", () async {
      socket
        ..push('match:started', _started())
        ..push('match:phase', _phase('AFLAM_PICK', 2, aflam: _turn(0, team: 1, actor: 'u3')));
      await flush();
      socket.acks['match:aflam_pick'] = (_) =>
          const AckOk({'ok': true, 'status': 'refused', 'reason': 'policy'});
      final ack = await ctl().aflamPick(title: 'الكيف', kind: 'film', origin: 'arab');
      expect(ack, (status: 'refused', reason: 'policy'));
      expect(socket.payloadsOf('match:aflam_pick').single, {
        'matchId': 'm1',
        'turnIdx': 0,
        'title': 'الكيف',
        'kind': 'film',
        'origin': 'arab',
      });
    });

    test('the actor is sent the title, marks it said or passes', () async {
      socket
        ..push('match:started', _started())
        ..push('match:phase', _phase('AFLAM_PICK', 2, aflam: _turn(0, team: 0, actor: 'u1')))
        ..push(
          'match:phase',
          _phase(
            'AFLAM_ACT',
            3,
            aflam: {
              ..._turn(0, team: 0, actor: 'u1'),
              'prepMs': 5000,
              'hint': {'kind': 'film', 'origin': 'arab', 'words': 1},
            },
          ),
        )
        ..push('match:aflam_secret', {
          'matchId': 'm1',
          'seq': 4,
          'turnIdx': 0,
          'title': 'الكيف',
          'kind': 'film',
          'origin': 'arab',
          'pickedBy': 'u3',
          'source': 'list',
        });
      await flush();
      expect(match().aflamPart, AflamPart.actor);
      expect(match().aflam?.secret?.title, 'الكيف');
      expect(match().aflam?.prepMs, 5000);

      socket.acks['match:aflam_correct'] = (_) => const AckOk({'ok': true, 'status': 'ok'});
      expect(await ctl().aflamCorrect(), 'ok');
      expect(socket.payloadsOf('match:aflam_correct').single, {'matchId': 'm1', 'turnIdx': 0});
      await ctl().aflamPass();
      expect(socket.payloadsOf('match:aflam_pass').single, {'matchId': 'm1', 'turnIdx': 0});
    });

    test('a guesser never holds the title before the result, and sees the wrong guesses', () async {
      socket
        ..push('match:started', _started())
        // u2 acts, so u1 guesses.
        ..push('match:phase', _phase('AFLAM_PICK', 2, aflam: _turn(0, team: 0, actor: 'u2')))
        ..push(
          'match:phase',
          _phase(
            'AFLAM_ACT',
            3,
            aflam: {
              ..._turn(0, team: 0, actor: 'u2'),
              'prepMs': 5000,
              'hint': {'kind': 'film', 'origin': 'arab', 'words': 1},
            },
          ),
        )
        ..push('match:aflam_guessed', {
          'matchId': 'm1',
          'seq': 4,
          'turnIdx': 0,
          'userId': 'u1',
          'text': 'الكيت كات',
        });
      await flush();
      expect(match().aflamPart, AflamPart.guesser);
      expect(match().aflam?.secret, isNull);
      expect(match().aflam?.hint?.words, 1);
      expect(match().aflam?.guesses.single.text, 'الكيت كات');

      socket.acks['match:aflam_guess'] = (_) => const AckOk({'ok': true, 'status': 'wrong'});
      expect((await ctl().aflamGuess('الكيت كات')).status, 'wrong');
      expect(socket.payloadsOf('match:aflam_guess').single, {
        'matchId': 'm1',
        'turnIdx': 0,
        'text': 'الكيت كات',
      });

      socket.push(
        'match:phase',
        _phase(
          'AFLAM_RESULT',
          5,
          aflam: {
            ..._turn(0, team: 0, actor: 'u2'),
            'scores': [1, 0],
            'title': 'الكيف',
            'kind': 'film',
            'origin': 'arab',
            'source': 'list',
            'pickedBy': 'u3',
            'outcome': 'guessed',
            'guessedBy': 'u1',
            'ms': 30000,
          },
        ),
      );
      await flush();
      expect(match().phaseKind, MatchPhase.aflamResult);
      expect(match().aflam?.result?.title, 'الكيف');
      expect(match().aflam?.scores, [1, 0]);
    });

    test('the host puts a wrongly counted turn right', () async {
      socket
        ..push('match:started', _started())
        ..push(
          'match:phase',
          _phase(
            'AFLAM_RESULT',
            2,
            aflam: {
              ..._turn(0, team: 1, actor: 'u3'),
              'title': 'الكيف',
              'outcome': 'timeout',
            },
          ),
        );
      await flush();
      socket.acks['match:aflam_override'] = (_) => const AckOk({'ok': true, 'status': 'ok'});
      expect(await ctl().aflamOverride(guessed: true), 'ok');
      expect(socket.payloadsOf('match:aflam_override').single, {
        'matchId': 'm1',
        'turnIdx': 0,
        'guessed': true,
      });
    });

    test(
      'nothing is sent before a turn is on stage, and an error comes back as its code',
      () async {
        socket.push('match:started', _started());
        await flush();
        expect((await ctl().aflamGuess('x')).status, 'NOT_CONNECTED');
        expect(socket.payloadsOf('match:aflam_guess'), isEmpty);

        socket.push('match:phase', _phase('AFLAM_ACT', 2, aflam: _turn(0, team: 0, actor: 'u2')));
        await flush();
        socket.acks['match:aflam_guess'] = (_) =>
            const AckErr(code: 'RATE_LIMITED', message: 'slow');
        expect((await ctl().aflamGuess('x')).status, 'RATE_LIMITED');
      },
    );

    test('the podium names the winner and keeps the titles', () async {
      socket
        ..push('match:started', _started())
        ..push('match:phase', _phase('PODIUM', 2))
        ..push('match:podium', {
          'matchId': 'm1',
          'seq': 3,
          'standings': _players(),
          'awards': [
            {'key': 'best_actor', 'userId': 'u3', 'name': 'U3', 'value': 2},
          ],
          'xp': {'u1': 20, 'u3': 60},
          'aflam': {
            'winnerTeam': 1,
            'scores': [1, 3],
            'turns': [
              {
                'turnIdx': 0,
                'team': 0,
                'actorUserId': 'u1',
                'title': 'الكيف',
                'outcome': 'guessed',
              },
            ],
          },
        });
      await flush();
      expect(match().phaseKind, MatchPhase.podium);
      expect(match().aflam?.winnerTeam, 1);
      expect(match().aflam?.scores, [1, 3]);
      expect(match().aflam?.turns.single.title, 'الكيف');
      expect(match().podium?.xp['u1'], 20);
    });

    test('a snapshot opens the game mid-turn for someone who joined late', () async {
      socket.acks['match:resync'] = (_) => AckOk({
        'ok': true,
        'snapshot': {
          'matchId': 'm1',
          'seq': 9,
          'phase': 'AFLAM_ACT',
          'phaseSeq': 7,
          'itemIdx': 2,
          'itemCount': 0,
          'rules': _rules,
          'hostUserId': 'u3',
          'players': [
            ..._players(),
            {'userId': 'u9', 'name': 'Late', 'role': 'SPECTATOR'},
          ],
          'standings': _players(),
          'aflam': {
            'firstTeam': 0,
            'targetScore': 3,
            'scores': [1, 1],
            'winnerTeam': null,
            'myTeam': 0,
            'myPart': 'guesser',
            'turn': {'turnIdx': 2, 'team': 0, 'actorUserId': 'u2', 'pickingTeam': 1},
            'prepMs': 5000,
            'hint': {'kind': 'series', 'origin': 'arab', 'words': 2},
            'secret': null,
            'suggestions': null,
            'result': null,
            'turns': <Object>[],
          },
        },
      });
      await ctl().resync();
      final m = match();
      expect(m.isAflam, isTrue);
      expect(m.phaseKind, MatchPhase.aflamAct);
      expect(m.spectating, isFalse);
      expect(m.aflamPart, AflamPart.guesser);
      expect(m.aflam?.scores, [1, 1]);
      expect(m.aflam?.hint?.kind, 'series');
      expect(m.aflam?.secret, isNull);
    });
  });

  group('the room', () {
    setUp(() async {
      socket.acks['room:join'] = (_) => const AckOk({
        'ok': true,
        'snapshot': {
          'room': {
            'id': 'r1',
            'code': 'ABCD',
            'hostUserId': 'u1',
            'settings': {'videoEnabled': true, 'maxPlayers': 8, 'nextModeId': 'aflam'},
          },
          'players': [
            {'userId': 'u1', 'name': 'Mona', 'role': 'HOST'},
            {'userId': 'u2', 'name': 'Omar'},
            {'userId': 'u3', 'name': 'Sara'},
            {'userId': 'u4', 'name': 'Ali'},
          ],
          'teams': {'u1': 0, 'u3': 1},
          'teamInfo': [
            {'team': 0, 'name': null, 'color': 'red', 'captainId': 'u1'},
            {'team': 1, 'name': 'النسور', 'color': 'blue', 'captainId': 'u3'},
          ],
          'me': {'role': 'HOST'},
        },
        'match': null,
      });
      container.listen(roomControllerProvider('r1'), (_, _) {});
      await roomCtl().join();
    });

    test('the lobby knows who sits on which side', () {
      final s = room().state!;
      expect(s.side(0).map((p) => p.userId), ['u1']);
      expect(s.side(1).map((p) => p.userId), ['u3']);
      expect(s.side(null).map((p) => p.userId), ['u2', 'u4']);
      expect(s.teamName(0), isNull);
      expect(s.teamName(1), 'النسور');
    });

    test('taking a side, moving a player and a shuffle reach the server and the lobby', () async {
      socket.acks['room:team'] = (p) => AckOk({
        'ok': true,
        'teams': {'u1': 0, 'u3': 1, '${p['userId'] ?? 'u1'}': p['team']},
      });
      expect(await roomCtl().setTeam(1), isNull);
      expect(socket.payloadsOf('room:team').last, {'roomId': 'r1', 'team': 1});
      expect(room().state!.teams['u1'], 1);

      await roomCtl().setTeam(0, userId: 'u2');
      expect(socket.payloadsOf('room:team').last, {'roomId': 'r1', 'team': 0, 'userId': 'u2'});
      expect(room().state!.side(0).map((p) => p.userId), contains('u2'));

      await roomCtl().shuffleTeams();
      expect(socket.payloadsOf('room:teams').single, {'roomId': 'r1', 'action': 'shuffle'});

      socket.push('room:teams_changed', {
        'roomId': 'r1',
        'teams': {'u1': 0, 'u2': 0, 'u3': 1, 'u4': 1},
        'teamInfo': [
          {'team': 0, 'name': 'الأبطال', 'color': 'red', 'captainId': 'u1'},
          {'team': 1, 'name': null, 'color': 'blue', 'captainId': 'u3'},
        ],
      });
      await flush();
      expect(room().state!.side(null), isEmpty);
      expect(room().state!.teamName(0), 'الأبطال');
      expect(room().state!.teamName(1), isNull);
    });

    test('a refused side says why and changes nothing', () async {
      socket.acks['room:team'] = (_) => const AckErr(code: 'FORBIDDEN', message: 'host only');
      final err = await roomCtl().setTeam(1, userId: 'u2');
      expect(err?.code, 'FORBIDDEN');
      expect(room().state!.teams, {'u1': 0, 'u3': 1});
    });

    test('Aflam starts with no quiz, and a refusal comes back', () async {
      socket.acks['room:start'] = (_) => const AckOk({'ok': true, 'matchId': 'm7'});
      expect(
        await roomCtl().startAflam(targetScore: 5, actSeconds: 90, difficulty: 'EASY'),
        isNull,
      );
      expect(socket.payloadsOf('room:start').single, {
        'roomId': 'r1',
        'modeId': aflamModeRef,
        'targetScore': 5,
        'actSeconds': 90,
        'difficulty': 'EASY',
      });
      expect(room().matchId, 'm7');

      socket.acks['room:start'] = (_) =>
          const AckErr(code: 'AFLAM_TEAMS', message: 'Each team needs two players');
      final err = await roomCtl().startAflam();
      expect(err?.code, 'AFLAM_TEAMS');
      expect(socket.payloadsOf('room:start').last, {'roomId': 'r1', 'modeId': aflamModeRef});
    });
  });
}
