import 'package:flutter_test/flutter_test.dart';
import 'package:lamma/features/match/domain/match_models.dart';
import 'package:lamma/features/play/domain/answer_payload.dart';

/// The `room:join` / `match:resync` snapshot as the server sends it: bare item
/// and reveal, extras at the top level (a rejoin used to crash on this).
void main() {
  test('a mid-match snapshot wraps the bare item and reveal', () {
    final snap = MatchSnapshot.fromWire({
      'matchId': 'm1',
      'phase': 'REVEAL',
      'phaseSeq': 7,
      'itemIdx': 2,
      'itemCount': 5,
      'itemTimeMs': 12000,
      'item': {
        'id': 'q3',
        'prompt': {'kind': 'text', 'text': 'Which?'},
        'input': {'kind': 'tap_region'},
      },
      'reveal': {'regionId': 'EG'},
      'regions': [
        {'id': 'EG', 'svgId': 'EG'},
      ],
      'mapAssetId': 'map-arab-world',
      'difficulty': 'HARD',
      'myAnswer': {
        'answerId': 'a',
        'payload': {'regionId': 'EG'},
        'serverMs': 900,
        'isCorrect': true,
      },
      'standings': <dynamic>[],
      'players': <dynamic>[],
    });
    expect(snap.item?.itemIdx, 2);
    expect(snap.item?.item.id, 'q3');
    expect(snap.item?.timeLimitMs, 12000);
    expect(snap.item?.mapAssetId, 'map-arab-world');
    expect(snap.difficulty, 'HARD');
    expect(snap.item?.regions?.single.id, 'EG');
    expect(snap.reveal?.itemIdx, 2);
    expect(snap.reveal?.correct?.regionId, 'EG');
  });

  test('a snapshot between items has no item and parses', () {
    final snap = MatchSnapshot.fromWire({
      'matchId': 'm1',
      'phase': 'LEADERBOARD',
      'item': null,
      'reveal': null,
    });
    expect(snap.item, isNull);
    expect(snap.reveal, isNull);
  });

  test('answer payloads read back by shape', () {
    expect(AnswerPayload.fromJson({'text': 'x'}), isA<TextAnswer>());
    expect(AnswerPayload.fromJson({'optionId': 'o'}), isA<OptionAnswer>());
    expect(AnswerPayload.fromJson({'value': true}), isA<TrueFalseAnswer>());
    expect((AnswerPayload.fromJson({'value': 3}) as SliderAnswer?)?.value, 3);
    expect(AnswerPayload.fromJson({'regionId': 'r'}), isA<RegionAnswer>());
    expect(AnswerPayload.fromJson({'lat': 1, 'lng': 2}), isA<PointAnswer>());
    expect(AnswerPayload.fromJson({'emoji': '🎹'}), isA<EmojiAnswer>());
    expect(
      AnswerPayload.fromJson({
        'order': ['a', 'b'],
      }),
      isA<OrderAnswer>(),
    );
    expect(
      AnswerPayload.fromJson({
        'assignments': {'a': 'b0'},
      }),
      isA<BucketsAnswer>(),
    );
    expect(AnswerPayload.fromJson({'unknown': 1}), isNull);
  });
}
