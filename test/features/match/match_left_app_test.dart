import 'package:flutter_test/flutter_test.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:lamma/core/providers/core_providers.dart';
import 'package:lamma/core/socket/ack.dart';
import 'package:lamma/features/match/data/match_controller.dart';
import 'package:lamma/features/match/domain/match_models.dart';

import '../../helpers/fake_socket.dart';
import '../../helpers/pump_screen.dart';

const _classic = {
  'timer': {'kind': 'perItem', 'seconds': 15},
};

const _party = {
  'timer': {'kind': 'perItem', 'seconds': 30},
  'party': {'enabled': true, 'hostPlays': true, 'flow': 'table'},
};

Map<String, dynamic> _started(Map<String, dynamic> rules) => {
  'matchId': 'm1',
  'seq': 1,
  'quiz': {'id': 'q1', 'title': 'Capitals', 'format': 'MULTIPLE_CHOICE', 'itemCount': 3},
  'mode': {'id': 'mode', 'slug': 'classic', 'name': 'Classic'},
  'rules': rules,
  'players': [
    for (final p in ['u1', 'u2']) {'userId': p, 'name': p.toUpperCase(), 'score': 0},
  ],
  'itemTimeMs': 15000,
  'hostUserId': 'u2',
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

Map<String, dynamic> _leftApp(String userId, {int itemIdx = 0, int seq = 3}) => {
  'matchId': 'm1',
  'seq': seq,
  'itemIdx': itemIdx,
  'userId': userId,
  'forfeited': true,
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
        // Signed in as u1.
        authControllerProvider.overrideWith(() => FixedAuth(memberAuth())),
      ],
    );
    container.listen(matchControllerProvider('m1'), (_, _) {});
  });

  tearDown(() async {
    container.dispose();
    await socket.closeEvents();
  });

  Future<void> question(Map<String, dynamic> rules) async {
    socket
      ..push('match:started', _started(rules))
      ..push('match:phase', _phase('QUESTION', 0, 2));
    await flush();
  }

  test('leaving reports itself, and a lost question closes the answer', () async {
    socket.acks['match:focus'] = (p) =>
        AckOk({'ok': true, 'leftApp': p['focused'] == false, 'forfeited': true});
    await question(_classic);
    expect(read().canAnswer, isTrue);
    expect(await ctl().appFocus(focused: false), isTrue);
    expect(socket.payloadsOf('match:focus').single, {'matchId': 'm1', 'focused': false});
    final m = read();
    expect(m.leftApp, {'u1'});
    expect(m.lostToLeaving, isTrue);
    expect(m.canAnswer, isFalse);
    await ctl().appFocus(focused: true, awayMs: 4200);
    expect(socket.payloadsOf('match:focus').last, {
      'matchId': 'm1',
      'focused': true,
      'awayMs': 4200,
    });
  });

  test('the room hears who left; the next question starts clean', () async {
    await question(_classic);
    socket.push('match:left_app', _leftApp('u2'));
    await flush();
    expect(read().leftApp, {'u2'});
    expect(read().canAnswer, isTrue);
    // A report for another item is old news.
    socket.push('match:left_app', _leftApp('u1', itemIdx: 1, seq: 4));
    await flush();
    expect(read().leftApp, {'u2'});
    socket.push('match:phase', _phase('ROUND_INTRO', 1, 5));
    await flush();
    expect(read().leftApp, isEmpty);
  });

  test('in a party nothing is taken: everyone sees the mark and the host judges', () async {
    await question(_party);
    socket.push('match:left_app', {..._leftApp('u1'), 'forfeited': false});
    await flush();
    final m = read();
    expect(m.leftApp, {'u1'});
    expect(m.lostToLeaving, isFalse);
    expect(m.canAnswer, isTrue);
  });

  test('a snapshot brings back who left during the open question', () async {
    await question(_classic);
    ctl().applySnapshot(
      MatchSnapshot.fromWire({
        'matchId': 'm1',
        'phase': 'QUESTION',
        'phaseSeq': 2,
        'itemIdx': 0,
        'itemCount': 3,
        'rules': _classic,
        'leftApp': ['u1'],
        'standings': [
          {'userId': 'u1', 'name': 'U1'},
          {'userId': 'u2', 'name': 'U2'},
        ],
      }),
    );
    expect(read().lostToLeaving, isTrue);
    expect(read().canAnswer, isFalse);
  });

  test('a released buzz frees the buzzer only for the player named', () async {
    await question(_classic);
    socket.push('match:buzz_winner', {'matchId': 'm1', 'seq': 3, 'itemIdx': 0, 'userId': 'u2'});
    await flush();
    socket.push('match:buzz_released', {
      'matchId': 'm1',
      'seq': 4,
      'itemIdx': 0,
      'lockedOutUserId': 'u3',
    });
    await flush();
    expect(read().buzzWinnerId, 'u2');
    socket.push('match:buzz_released', {
      'matchId': 'm1',
      'seq': 5,
      'itemIdx': 0,
      'lockedOutUserId': 'u2',
    });
    await flush();
    expect(read().buzzWinnerId, isNull);
  });

  test('nothing is reported once the match is over, or by a spectator', () async {
    await question(_classic);
    socket.push('match:phase', _phase('ENDED', 0, 9));
    await flush();
    expect(await ctl().appFocus(focused: false), isFalse);
    expect(socket.payloadsOf('match:focus'), isEmpty);
  });
}
