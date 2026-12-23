import 'package:flutter_test/flutter_test.dart';
import 'package:lamma/core/network/api_client.dart';
import 'package:lamma/core/network/paged.dart';
import 'package:lamma/core/router/deep_links.dart';
import 'package:lamma/core/router/routes.dart';
import 'package:lamma/features/community/data/community_repository.dart';
import 'package:lamma/features/curation/data/curation_repository.dart';
import 'package:lamma/features/monetization/data/subscription_repository.dart';
import 'package:lamma/features/packs/data/packs_repository.dart';
import 'package:lamma/features/push/notify_banner.dart';
import 'package:lamma/features/quiz/domain/quiz_card.dart';
import 'package:mocktail/mocktail.dart';

class _MockApi extends Mock implements ApiClient;

void main() {
  group('community payloads', () {
    test('a comment reads its author from `user`', () {
      final c = Comment.fromJson({
        'id': 'c1',
        'body': 'حلو',
        'parentId': null,
        'createdAt': '2026-11-06T00:00:00.000Z',
        'user': {'id': 'u1', 'name': 'Tester One', 'username': 'tester1', 'avatarUrl': null},
      });
      expect(c.author?.name, 'Tester One');
      expect(c.author?.id, 'u1');
    });

    test('favorites unwrap the card under `quiz`', () async {
      final api = _MockApi();
      when(
        () => api.get<Paged<QuizCard>>(
          '/me/favorites',
          query: any(named: 'query'),
          parse: any(named: 'parse'),
        ),
      ).thenAnswer((inv) async {
        final parse = inv.namedArguments[#parse] as Paged<QuizCard> Function(dynamic);
        return parse({
          'items': [
            {
              'id': 'fav-1',
              'createdAt': '2026-11-06T00:02:57.577Z',
              'quiz': {
                'id': 'q1',
                'title': 'Landmarks',
                'format': 'SLIDESHOW',
                'lang': 'en',
                'itemCount': 2,
                'plays': 3,
                'ratingSum': 0,
                'ratingCount': 0,
                'coverMediaId': null,
                'author': {'id': 'a1', 'name': 'Admin', 'username': null},
              },
            },
          ],
          'nextCursor': null,
        });
      });
      final page = await CommunityRepository(api).favorites();
      expect(page.items.single.id, 'q1');
      expect(page.items.single.title, 'Landmarks');
      expect(page.hasMore, isFalse);
    });
  });

  group('routes', () {
    test('play and results carry the pack id and context', () {
      final play = Uri.parse(Routes.play('q1', 'classic', context: 'PACK', packId: 'p1'));
      expect(play.path, '/quiz/q1/play');
      expect(play.queryParameters, {'mode': 'classic', 'context': 'PACK', 'pack': 'p1'});
      final results = Uri.parse(Routes.results('q1', 'classic'));
      expect(results.queryParameters, {'mode': 'classic', 'context': 'SOLO'});
    });

    test('the daily dose opens the quiz with the DAILY context and its mode', () {
      final u = Uri.parse(Routes.quiz('q1', context: 'DAILY', modeId: 'm1'));
      expect(u.path, '/quiz/q1');
      expect(u.queryParameters, {'context': 'DAILY', 'mode': 'm1'});
      expect(Routes.quiz('q1'), '/quiz/q1');
    });

    test('a shared quiz link maps back onto the quiz route', () {
      expect(DeepLinks.pathFor(Uri.parse('lamma://quiz/q1')), '/quiz/q1');
    });
  });

  group('notify', () {
    test('invites and friend events deep-link; generic ones only inform', () {
      expect(
        notifyPath('invite', {'roomCode': 'ABCD', 'inviteCode': 'xyz'}),
        Routes.roomByCode('ABCD', invite: 'xyz'),
      );
      expect(notifyPath('room_opened_by_friend', {'roomCode': 'ABCD'}), '/r/ABCD');
      expect(notifyPath('room_call', {'roomId': 'r1', 'roomCode': '123456'}), '/r/123456');
      expect(notifyPath('friend_request', const {}), Routes.friends);
      expect(notifyPath('pack_ready', {'packId': 'p1'}), Routes.pack('p1'));
      expect(notifyPath('quiz_approved', {'quizId': 'q1'}), Routes.myPacks);
      expect(notifyPath('quiz_declined', {'quizId': 'q1', 'reason': 'x'}), Routes.myPacks);
      expect(notifyPath('invite', const {}), isNull);
      expect(notifyPath('generic', {'roomCode': 'ABCD'}), isNull);
    });

    test('a request to join and its approval open the room; a warning only informs', () {
      expect(notifyPath('join_request', {'roomId': 'r1', 'requestId': 'q1'}), Routes.room('r1'));
      expect(notifyPath('join_request_approved', {'roomId': 'r1'}), Routes.room('r1'));
      expect(notifyPath('join_request', const {}), isNull);
      expect(notifyPath('moderation_warning', {'warningId': 'w1'}), isNull);
    });
  });

  group('packs', () {
    test('a ready pack parses items in order with AI authorship', () {
      final p = AiPack.fromJson({
        'id': 'p1',
        'status': 'READY',
        'generator': 'RULES',
        'title': 'Cinema night',
        'description': '',
        'theme': {
          'category': {'nameAr': 'سينما', 'nameEn': 'Cinema'},
          'subcategory': null,
        },
        'items': [
          {
            'order': 2,
            'source': 'GENERATED',
            'played': false,
            'reaction': null,
            'quiz': {'id': 'q2', 'title': 'B', 'isAiGenerated': true},
          },
          {
            'order': 1,
            'source': 'CATALOGUE',
            'played': true,
            'reaction': 'up',
            'quiz': {'id': 'q1', 'title': 'A'},
          },
        ],
        'progress': {'played': 1, 'total': 2},
        'expiresAt': '2026-11-13T00:00:00.000Z',
      });
      expect(p.status, PackStatus.ready);
      expect(p.items.map((i) => i.quiz.id), ['q1', 'q2']);
      expect(p.items.first.isAiWritten, isFalse);
      expect(p.items.last.isAiWritten, isTrue);
      expect((p.played, p.total), (1, 2));
    });

    test('unknown statuses wait like PENDING', () {
      expect(AiPack.fromJson({'id': 'p', 'status': 'QUEUED'}).status, PackStatus.pending);
    });
  });

  group('entitlements and curation', () {
    test('entitlements read limits from the server', () {
      final e = Entitlements.fromJson({
        'planSlug': 'free',
        'capabilities': {'videoHd': false, 'creatorAnalytics': true},
        'maxPlayers': 8,
        'aiDraftsPerDay': 3,
        'maxVideoHeight': 360,
        'subscription': null,
      });
      expect(e.maxPlayers, 8);
      expect(e.has('creatorAnalytics'), isTrue);
      expect(e.has('videoHd'), isFalse);
      expect(e.has('earlyEvents'), isFalse);
    });

    test('pick types follow the roles', () {
      expect(const CurationRoles().pickTypes, isEmpty);
      expect(const CurationRoles().hasRole, isFalse);
      expect(
        const CurationRoles(
          curatorOf: [
            {'subcategoryId': 's1'},
          ],
        ).pickTypes,
        ['CURATOR'],
      );
      expect(const CurationRoles(isAdmin: true).pickTypes, ['CURATOR', 'EDITOR', 'FEATURED']);
    });
  });
}
