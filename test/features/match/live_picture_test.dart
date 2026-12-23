import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:lamma/core/media/picture_cache.dart';
import 'package:lamma/core/providers/core_providers.dart';
import 'package:lamma/features/match/data/match_controller.dart';
import 'package:lamma/features/match/domain/match_models.dart';
import 'package:lamma/features/match/presentation/live_answer_input.dart';
import 'package:lamma/features/play/domain/answer_payload.dart';
import 'package:lamma/features/play/renderers/picture_click_board.dart';
import 'package:lamma/shared/widgets/widgets.dart';

import '../../helpers/fake_socket.dart';
import '../../helpers/pump_screen.dart';

/// Pictures arrive when the test says so.
class _Pictures extends PictureCache {
  final asked = <List<String>>[];
  final arrived = Completer<void>();

  @override
  Future<void> warm(Iterable<String> links) {
    asked.add([...links]);
    return arrived.future;
  }
}

Map<String, dynamic> _entry(String id) => {
  'id': id,
  'assetId': 'cat-$id',
  'kind': 'image',
  'status': 'READY',
  'url': 'https://cdn.test/$id/800.webp',
  'variants': {'800': 'https://cdn.test/$id/800.webp'},
};

Map<String, dynamic> _heart({bool withPicture = true}) => {
  'matchId': 'm1',
  'itemIdx': 0,
  'timeLimitMs': 15000,
  'item': {
    'id': 'q0',
    'prompt': {'kind': 'text', 'text': 'Where is the heart?'},
    'input': {'kind': 'tap_region'},
  },
  'image': {'mediaId': 'body', 'width': 400, 'height': 200},
  'regions': [
    {
      'id': 'heart',
      'label': 'Heart',
      'shape': {'type': 'rect', 'x': 100, 'y': 50, 'w': 80, 'h': 80},
    },
    {
      'id': 'liver',
      'label': 'Liver',
      'shape': {'type': 'rect', 'x': 300, 'y': 50, 'w': 80, 'h': 80},
    },
  ],
  'preload': [if (withPicture) _entry('body')],
};

void main() {
  group('match:media_ready', () {
    late FakeGameSocket socket;
    late _Pictures pictures;
    late ProviderContainer container;

    setUp(() {
      socket = FakeGameSocket();
      pictures = _Pictures();
      container = ProviderContainer(
        overrides: [
          gameSocketProvider.overrideWithValue(socket),
          authControllerProvider.overrideWith(() => FixedAuth(memberAuth())),
          pictureCacheProvider.overrideWithValue(pictures),
        ],
      )..listen(matchControllerProvider('m1'), (_, _) {});
      addTearDown(container.dispose);
      addTearDown(socket.closeEvents);
    });

    test('waits for the pictures the question is asked with', () async {
      socket.push('match:item', _heart());
      await flush();
      expect(pictures.asked, [
        ['https://cdn.test/body/800.webp#cat-body'],
      ]);
      expect(socket.payloadsOf('match:media_ready'), isEmpty);
      pictures.arrived.complete();
      await flush();
      expect(socket.payloadsOf('match:media_ready').single, {'matchId': 'm1', 'itemIdx': 0});
    });

    test('is sent at once for a question of words', () async {
      socket.push('match:item', _heart(withPicture: false));
      await flush();
      expect(pictures.asked, isEmpty);
      expect(socket.payloadsOf('match:media_ready'), hasLength(1));
    });

    test('a picture box waits for none: its pictures are rewards', () {
      final item = MatchItem.fromJson({
        ..._heart(withPicture: false),
        'image': null,
        'item': {
          'id': 'q0',
          'prompt': {'kind': 'text', 'text': 'A clue'},
          'input': {'kind': 'typed'},
        },
        'preload': [_entry('a'), _entry('b')],
      });
      expect(item.questionPictures, isEmpty);
    });
  });

  testWidgets('a "tap the picture" question shows its picture, and a tap answers', (tester) async {
    final sent = <AnswerPayload>[];
    await pumpScreen(
      tester,
      Scaffold(
        body: ListView(
          children: [
            LiveAnswerInput(
              item: MatchItem.fromJson(_heart()),
              answered: false,
              onAnswer: (p) async => sent.add(p),
            ),
          ],
        ),
      ),
    );
    expect(find.byType(NetPicture), findsOneWidget);
    expect(find.byType(ChoiceChip), findsNothing);
    final box = tester.renderObject<RenderBox>(find.byType(PictureTapArea));
    final scale = box.size.width / 400;
    // Off every part first: nothing is sent.
    await tester.tapAt(box.localToGlobal(const Offset(20, 20) * scale));
    await tester.tapAt(box.localToGlobal(const Offset(140, 90) * scale));
    await tester.pump();
    expect(sent.map((p) => p.toJson()), [const RegionAnswer('heart').toJson()]);
  });

  testWidgets('without a link to the picture the names of its parts are offered', (tester) async {
    await pumpScreen(
      tester,
      Scaffold(
        body: LiveAnswerInput(
          item: MatchItem.fromJson(_heart(withPicture: false)),
          answered: false,
          onAnswer: (_) async {},
        ),
      ),
    );
    expect(find.byType(ChoiceChip), findsNWidgets(2));
  });
}
