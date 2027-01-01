import 'package:flutter_test/flutter_test.dart';
import 'package:lamma/core/flags/feature_flags.dart';
import 'package:lamma/core/network/error_envelope.dart';
import 'package:lamma/core/router/deep_links.dart';
import 'package:lamma/core/socket/ack.dart';
import 'package:lamma/core/socket/game_event.dart';
import 'package:lamma/core/socket/seq_filter.dart';
import 'package:lamma/features/match/domain/match_models.dart';

void main() {
  group('FeatureFlags', () {
    test('a missing flag is on, except the fail-closed ones', () {
      const f = FeatureFlags.empty;
      expect(f.isOn(FlagKeys.rooms), isTrue);
      expect(f.isOn(FlagKeys.badges), isTrue);
      for (final k in FeatureFlags.defaultOff) {
        expect(f.isOn(k), isFalse, reason: k);
      }
    });

    test('parses the server array and explicit values win', () {
      final f = FeatureFlags.fromJson([
        {'key': 'rooms', 'enabled': false},
        {'key': 'ai_packs', 'enabled': true},
      ]);
      expect(f.isOn('rooms'), isFalse);
      expect(f.isOn('ai_packs'), isTrue);
      expect(FeatureFlags.fromCache(f.toCache()).isOn('rooms'), isFalse);
      expect(f.withOverride('rooms', true).isOn('rooms'), isTrue);
      expect(f.withOverride('rooms', null).isOn('rooms'), isTrue);
    });
  });

  group('ErrorEnvelope', () {
    test('falls back to a generic code by status', () {
      expect(ErrorEnvelope.fromJson({'message': 'x'}, fallbackStatus: 429).code, 'RATE_LIMITED');
      final e = ErrorEnvelope.fromJson({
        'statusCode': 403,
        'code': 'OTP_LOCKED',
        'message': 'm',
        'params': {'mins': 15},
      });
      expect(e.code, 'OTP_LOCKED');
      expect(e.params?['mins'], 15);
    });
  });

  group('SeqFilter', () {
    test('drops stale and duplicate seqs per match', () {
      final f = SeqFilter();
      expect(f.accept('m', 1), isTrue);
      expect(f.accept('m', 1), isFalse);
      expect(f.accept('m', 3), isTrue);
      expect(f.accept('m', 2), isFalse);
      expect(f.accept('other', 1), isTrue);
      f.reset('m', 10);
      expect(f.accept('m', 10), isFalse);
      expect(f.accept('m', 11), isTrue);
      expect(f.accept('m', null), isTrue);
    });
  });

  group('GameEvent parser', () {
    test('party events are match events with their own types', () {
      final corrected = parseGameEvent('match:answer_corrected', {
        'matchId': 'm1',
        'seq': 7,
        'itemIdx': 2,
        'userId': 'u2',
        'isCorrect': true,
        'points': 4,
        'score': 9,
      });
      expect(corrected, isA<AnswerCorrectedEvent>());
      expect(corrected, isA<MatchEvent>());
      expect((corrected as AnswerCorrectedEvent).seq, 7);
      expect(corrected.score, 9);
      final vote = parseGameEvent('match:finale_vote', {
        'matchId': 'm1',
        'tally': {'EASY': 1, 'HARD': 2},
        'voted': 3,
        'total': 4,
      });
      expect((vote as FinaleVoteEvent).tally['HARD'], 2);
      final finale = parseGameEvent('match:finale', {'matchId': 'm1', 'difficulty': 'HARD'});
      expect((finale as FinaleEvent).difficulty, 'HARD');
      expect(MatchPhase.fromWire('FINALE_VOTE'), MatchPhase.finaleVote);
      expect(MatchPhase.fromWire('FINALE_WAGER'), MatchPhase.finaleWager);
    });

    test('maps names to typed events', () {
      expect(parseGameEvent('hello', {'userId': 'u'}), isA<HelloEvent>());
      expect(parseGameEvent('room:player_joined', {'roomId': 'r'}), isA<RoomEvent>());
      final m = parseGameEvent('match:phase', {'matchId': 'm1', 'seq': 4});
      expect(m, isA<MatchEvent>());
      expect((m as MatchEvent).seq, 4);
      expect(
        parseGameEvent('badge:unlocked', {
          'badges': [
            {'slug': 'x'},
          ],
          'xpGain': 10,
        }),
        isA<BadgeUnlockedEvent>(),
      );
      expect(
        parseGameEvent('showdown:matched', {'roomId': 'r', 'isBot': true}),
        isA<ShowdownMatchedEvent>(),
      );
      expect(parseGameEvent('whatever', <String, dynamic>{}), isA<UnknownEvent>());
      final err = parseGameEvent('error', {
        'code': 'UNAUTHORIZED',
        'message': '',
        'reason': 'session signed out',
      }) as SocketErrorEvent;
      expect(err.reason, 'session signed out');
    });

    test('ack errors parse the envelope', () {
      final e = AckErr<Map<String, dynamic>>.fromJson({
        'ok': false,
        'error': {'code': 'NOT_HOST', 'message': 'x'},
      });
      expect(e.code, 'NOT_HOST');
      expect(e.ok, isFalse);
      expect(const AckOk<int>(1).ok, isTrue);
    });
  });

  group('DeepLinks', () {
    test('maps lamma:// and app links to router paths', () {
      expect(DeepLinks.pathFor(Uri.parse('lamma://quiz/abc')), '/quiz/abc');
      expect(DeepLinks.pathFor(Uri.parse('lamma://r/ABC123?i=INV')), '/r/ABC123?i=INV');
      expect(DeepLinks.pathFor(Uri.parse('https://app.example.com/f/CODE')), '/f/CODE');
      expect(DeepLinks.pathFor(Uri.parse('https://app.example.com/d/ABCD2345')), '/d/ABCD2345');
      expect(DeepLinks.pathFor(Uri.parse('lamma://d/ABCD2345')), '/d/ABCD2345');
      expect(DeepLinks.pathFor(Uri.parse('https://app.example.com/')), '/home');
      expect(DeepLinks.pathFor(Uri.parse('https://elsewhere.com/x')), isNull);
    });

    test('a link opens above the current screen, except tab roots and before sign-in', () {
      bool over(String current, String target) =>
          DeepLinks.opensOverCurrent(current: current, target: target);
      expect(over('/home', '/quiz/abc'), isTrue);
      expect(over('/quiz/abc', '/r/ABC123?i=INV'), isTrue);
      expect(over('/me/history', '/friends?invite=CODE'), isTrue);
      expect(over('/quiz/abc', '/discover'), isFalse);
      expect(over('/quiz/abc', '/home'), isFalse);
      // The old Together path redirects to Home, so it replaces the stack as well.
      expect(over('/quiz/abc', '/live'), isFalse);
      expect(over('/start', '/r/ABC123'), isTrue);
      expect(over('/splash', '/quiz/abc'), isFalse);
      expect(over('/onboarding', '/quiz/abc'), isFalse);
      expect(over('/auth/login', '/r/ABC123'), isFalse);
      expect(over('/auth?upgrade=1', '/quiz/abc'), isFalse);
    });
  });
}
