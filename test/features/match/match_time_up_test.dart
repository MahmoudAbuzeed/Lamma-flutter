import 'package:flutter_test/flutter_test.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:lamma/core/providers/core_providers.dart';
import 'package:lamma/features/match/data/match_controller.dart';
import 'package:lamma/features/match/domain/match_models.dart';
import 'package:lamma/features/play/domain/answer_payload.dart';

import '../../helpers/fake_socket.dart';
import '../../helpers/pump_screen.dart';

const _classicRules = {
  'timer': {'kind': 'perItem', 'seconds': 10},
};

const _partyRules = {
  'timer': {'kind': 'perItem', 'seconds': 10},
  'party': {'enabled': true, 'hostPlays': true, 'flow': 'table'},
};

Map<String, dynamic> _started({Map<String, dynamic> rules = _classicRules, String host = 'u2'}) => {
  'matchId': 'm1',
  'seq': 1,
  'quiz': {'id': 'q1', 'title': 'Capitals', 'format': 'CLASSIC', 'itemCount': 3},
  'mode': {'id': 'classic', 'slug': 'classic', 'name': 'Classic'},
  'rules': rules,
  'players': [
    {'userId': 'u1', 'name': 'U1', 'score': 0},
    {'userId': 'u2', 'name': 'U2', 'score': 0},
  ],
  'itemTimeMs': 10000,
  'hostUserId': host,
  'finale': false,
};

/// A phase whose deadline is [endsInMs] from now (by the server's clock, which the
/// fake socket keeps equal to this one).
Map<String, dynamic> _phase(
  String phase,
  int itemIdx,
  int seq, {
  int endsInMs = 10000,
  String? endedBy,
}) {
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
    'endedBy': ?endedBy,
  };
}

/// Past the moment the unsent answer goes out for a phase ending in 250 ms.
Future<void> _pastDeadline() => Future<void>.delayed(const Duration(milliseconds: 400));

void main() {
  late FakeGameSocket socket;
  late ProviderContainer container;

  LiveMatchState read() => container.read(matchControllerProvider('m1'));
  MatchController ctl() => container.read(matchControllerProvider('m1').notifier);
  List<Map<String, dynamic>> answers() => socket.payloadsOf('match:answer').toList();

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

  group('time runs out before the player sends', () {
    test('the typed text goes out as the answer just before the deadline', () async {
      socket
        ..push('match:started', _started())
        ..push('match:phase', _phase('QUESTION', 0, 2, endsInMs: 250));
      await flush();
      ctl().setPending(const TextAnswer('cairo'));
      expect(answers(), isEmpty, reason: 'nothing goes out while the player is typing');
      await _pastDeadline();
      expect(answers(), hasLength(1));
      expect(answers().single['payload'], const TextAnswer('cairo').toJson());
      expect(answers().single['itemIdx'], 0);
      expect(answers().single['seq'], 2);
      expect(answers().single.containsKey('wager'), isFalse);
      expect(read().myAnswer?.toJson(), const TextAnswer('cairo').toJson());
    });

    test('an empty box sends nothing', () async {
      socket
        ..push('match:started', _started())
        ..push('match:phase', _phase('QUESTION', 0, 2, endsInMs: 250));
      await flush();
      ctl()
        ..setPending(const TextAnswer('cai'))
        ..setPending(null);
      await _pastDeadline();
      expect(answers(), isEmpty);
    });

    test('an answer already sent is not sent again', () async {
      socket
        ..push('match:started', _started())
        ..push('match:phase', _phase('QUESTION', 0, 2, endsInMs: 250));
      await flush();
      ctl().setPending(const TextAnswer('giza'));
      await ctl().answer(const TextAnswer('cairo'));
      await _pastDeadline();
      expect(answers(), hasLength(1));
      expect(answers().single['payload'], const TextAnswer('cairo').toJson());
    });

    test('what was typed on the last question does not ride on the next', () async {
      socket
        ..push('match:started', _started())
        ..push('match:phase', _phase('QUESTION', 0, 2));
      await flush();
      ctl().setPending(const TextAnswer('cairo'));
      socket.push('match:phase', _phase('QUESTION', 1, 3, endsInMs: 250));
      await flush();
      await _pastDeadline();
      expect(answers(), isEmpty);
    });

    test('a question closed early by the server takes nothing after it', () async {
      socket
        ..push('match:started', _started())
        ..push('match:phase', _phase('QUESTION', 0, 2, endsInMs: 250));
      await flush();
      ctl().setPending(const TextAnswer('cairo'));
      socket.push('match:phase', _phase('LOCKED', 0, 3));
      await flush();
      await _pastDeadline();
      expect(answers(), isEmpty);
    });

    test('a party sends the chosen choice with the chosen value', () async {
      socket
        ..push('match:started', _started(rules: _partyRules))
        ..push('match:phase', _phase('QUESTION', 0, 2, endsInMs: 250));
      await flush();
      ctl()
        ..choosePick(2)
        ..setPending(const OptionAnswer('o3'));
      await _pastDeadline();
      expect(answers().single['payload'], const OptionAnswer('o3').toJson());
      expect(answers().single['wager'], 2);
    });

    test('a party with no value chosen plays the lowest one still free', () async {
      socket
        ..push('match:started', _started(rules: _partyRules))
        ..push('match:phase', _phase('QUESTION', 0, 2, endsInMs: 250));
      await flush();
      ctl().setPending(const TextAnswer('cairo'));
      await _pastDeadline();
      expect(answers().single['wager'], 1);
    });
  });

  group('the host ends the game', () {
    test('only the host may, and only while the match runs', () async {
      socket
        ..push('match:started', _started(host: 'u1'))
        ..push('match:phase', _phase('QUESTION', 0, 2));
      await flush();
      expect(read().canEndGame, isTrue);
      socket.push('match:phase', _phase('PODIUM', 2, 3));
      await flush();
      expect(read().canEndGame, isFalse);
    });

    test('a player who is not the host may not', () async {
      socket
        ..push('match:started', _started())
        ..push('match:phase', _phase('QUESTION', 0, 2));
      await flush();
      expect(read().canEndGame, isFalse);
    });

    test('sends match:end and reads the ABORTED that follows as the host ending it', () async {
      socket
        ..push('match:started', _started(host: 'u1'))
        ..push('match:phase', _phase('QUESTION', 0, 2));
      await flush();
      expect(await ctl().endGame(), isNull);
      expect(socket.payloadsOf('match:end').single, {'matchId': 'm1'});
      socket.push('match:phase', _phase('ABORTED', 0, 3, endsInMs: 0, endedBy: 'u1'));
      await flush();
      expect(read().phaseKind, MatchPhase.aborted);
      expect(read().endedByHost, isTrue);
    });

    test('an ABORTED from the pause timer is not the host ending it', () async {
      socket
        ..push('match:started', _started(host: 'u1'))
        ..push('match:phase', _phase('ABORTED', 0, 3, endsInMs: 0));
      await flush();
      expect(read().endedByHost, isFalse);
    });
  });
}
