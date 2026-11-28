import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:lamma/core/network/api_exception.dart';
import 'package:lamma/features/community/data/community_repository.dart';
import 'package:lamma/features/curation/data/curation_repository.dart';
import 'package:lamma/features/discover/data/discover_repository.dart';
import 'package:lamma/features/media/data/media_repository.dart';
import 'package:lamma/features/monetization/data/subscription_repository.dart';
import 'package:lamma/features/packs/data/packs_repository.dart';
import 'package:lamma/features/play/data/recognition_repository.dart';
import 'package:lamma/features/playlists/data/playlists_repository.dart';
import 'package:lamma/features/progress/data/progress_repository.dart';
import 'package:lamma/features/quiz/data/quiz_repository.dart';
import 'package:lamma/features/rooms/data/rooms_repository.dart';
import 'package:lamma/features/social/data/social_repository.dart';
import 'package:lamma/features/studio/data/studio_repository.dart';
import 'package:lamma/features/studio/domain/grid_layout.dart';
import 'package:lamma_contracts/lamma_contracts.dart';

import 'live.dart';

/// Feature cycles through the app's repositories against the live backend,
/// each checked in Postgres. Every test cleans up what it creates.
void main() {
  allowRealHttp();

  late LiveUser t1;
  late LiveUser t2;
  late Map<String, Map<String, dynamic>> fixtures;

  setUpAll(() async {
    t1 = await LiveUser.signIn('tester1@dev.local');
    t2 = await LiveUser.signIn('tester2@dev.local');
    fixtures = await fixtureCards(t1);
  });

  Future<void> expectApiError(Future<Object?> call, String code) async {
    try {
      await call;
    } on ApiHttpError catch (e) {
      expect(e.code, code);
      return;
    }
    fail('expected $code');
  }

  test('community: comment, rate, favorite, report', () async {
    final quizId = fixtures['mcq-1']!['id'] as String;
    final repo = CommunityRepository(t2.api);

    final comment = await repo.addComment(quizId, 'live test comment');
    expect(comment.author?.id, t2.id, reason: 'author comes back under `user`');
    final page = await repo.comments(quizId);
    expect(page.items.any((c) => c.id == comment.id && c.author?.name.isNotEmpty == true), isTrue);
    expect(await sql('SELECT "userId" FROM "Comment" WHERE id = ${q(comment.id)}'), t2.id);
    await repo.deleteComment(comment.id);
    expect(
      await sql('SELECT "deletedAt" IS NOT NULL FROM "Comment" WHERE id = ${q(comment.id)}'),
      't',
    );

    final rating = await repo.rate(quizId, 4);
    expect(rating.stars, 4);
    expect(
      await sql(
        'SELECT stars FROM "Rating" WHERE "quizId" = ${q(quizId)} AND "userId" = ${q(t2.id)}',
      ),
      '4',
    );

    await repo.favorite(quizId);
    final favs = await repo.favorites();
    expect(favs.items.map((c) => c.id), contains(quizId));
    expect(
      await sql(
        'SELECT count(*) FROM "Favorite" WHERE "quizId" = ${q(quizId)} AND "userId" = ${q(t2.id)}',
      ),
      '1',
    );
    await repo.unfavorite(quizId);
    expect((await repo.favorites()).items.map((c) => c.id), isNot(contains(quizId)));

    await repo.report(
      target: ReportTarget.quiz,
      targetId: quizId,
      reason: 'other',
      details: 'live test',
    );
    final reportId = await sql(
      'SELECT id FROM "Report" WHERE "targetId" = ${q(quizId)} AND details = ${q('live test')} '
      'ORDER BY "createdAt" DESC LIMIT 1',
    );
    expect(reportId, isNotEmpty);
    await sql('DELETE FROM "Report" WHERE id = ${q(reportId)}');
  });

  test('playlists: create, add a quiz, read, delete', () async {
    final repo = PlaylistsRepository(t1.api);
    final a = fixtures['classic-1']!['id'] as String;
    final b = fixtures['map-1']!['id'] as String;
    final created = await repo.create(title: 'live list', quizIds: [a]);
    final id = created['id'] as String;
    await repo.update(id, {
      'quizIds': [a, b],
    });
    final full = await repo.get(id);
    final ids = [
      for (final it in (full['items'] as List<dynamic>).cast<Map<String, dynamic>>())
        (it['quiz'] as Map<String, dynamic>)['id'],
    ];
    expect(ids, [a, b]);
    expect(await sql('SELECT count(*) FROM "PlaylistItem" WHERE "playlistId" = ${q(id)}'), '2');
    expect((await repo.mine()).map((p) => p['id']), contains(id));
    await repo.delete(id);
    expect(await sql('SELECT count(*) FROM "Playlist" WHERE id = ${q(id)}'), '0');
  });

  test('social: request, accept, friends both ways, unfriend', () async {
    final a = SocialRepository(t1.api);
    final b = SocialRepository(t2.api);
    // Start from strangers.
    await a.unfriend(t2.id).catchError((_) {});
    await sql(
      'DELETE FROM "Friendship" WHERE ("requesterId" = ${q(t1.id)} AND "addresseeId" = ${q(t2.id)})'
      ' OR ("requesterId" = ${q(t2.id)} AND "addresseeId" = ${q(t1.id)})',
    );

    await a.sendRequest(username: t2.session.user.username);
    final incoming = (await b.requests()).incoming;
    final req = incoming.where((r) => r.otherId == t1.id).single;
    expect(req.otherName, isNotEmpty);
    await b.accept(req.id);
    expect((await a.friends()).map((f) => f.id), contains(t2.id));
    expect((await b.friends()).map((f) => f.id), contains(t1.id));
    expect(
      await sql(
        'SELECT status FROM "Friendship" WHERE "requesterId" = ${q(t1.id)} '
        'AND "addresseeId" = ${q(t2.id)}',
      ),
      'ACCEPTED',
    );
    final presence = await a.presence([t2.id]);
    expect(presence.keys, contains(t2.id));

    final link = await a.createInviteLink();
    expect(link['link'] as String?, contains('/f/'));

    await a.unfriend(t2.id);
    expect((await a.friends()).map((f) => f.id), isNot(contains(t2.id)));
  });

  test('studio: classic draft → publish, versions, collaborators, analytics, delete', () async {
    final studio = StudioRepository(t1.api);
    final draft = await studio.create(title: 'Live classic', format: 'CLASSIC', lang: 'ar-EG');
    final id = draft.card.id;
    try {
      final doc = fixtureDoc('classic-1');
      final saved = await studio.saveDraft(id, {'doc': doc});
      expect(saved.problems, isEmpty, reason: '${saved.problems}');
      final published = await studio.publish(id);
      expect(['REVIEW', 'LAB'], contains(published['status']));
      expect(await sql('SELECT status FROM "Quiz" WHERE id = ${q(id)}'), published['status']);

      final versions = await studio.versions(id);
      expect(versions.any((v) => v['isLive'] == true), isTrue);

      await studio.addCollaborator(id, username: t2.session.user.username, role: 'EDITOR');
      final people = await studio.collaborators(id);
      expect(people.single['id'], t2.id);
      expect(people.single['role'], 'EDITOR');
      await studio.removeCollaborator(id, t2.id);
      expect(await studio.collaborators(id), isEmpty);

      final analytics = await studio.analytics(id);
      expect(analytics['lifetime'], isA<Map<String, dynamic>>());

      final aliases = await studio.aliasSuggestions(canonical: 'الإسكندرية', lang: 'ar-EG');
      expect(aliases, isA<List<Map<String, dynamic>>>());
    } finally {
      await studio.delete(id);
      // Deleted quizzes still count toward the monthly publish quota.
      await sql('UPDATE "Quiz" SET "publishedAt" = NULL WHERE id = ${q(id)}');
    }
    expect(
      await sql('SELECT count(*) FROM "Quiz" WHERE id = ${q(id)} AND status <> ${q('REMOVED')}'),
      '0',
    );
  });

  test('studio: the crossword editor output publishes', () async {
    final studio = StudioRepository(t1.api);
    final draft = await studio.create(title: 'Live grid', format: 'GRID', lang: 'en');
    final id = draft.card.id;
    try {
      // CAT across, CUP down from the shared C; the rest blocked.
      final layout = GridLayout(rows: 3, cols: 3, blocks: {(1, 1), (1, 2), (2, 1), (2, 2)});
      final slots = layout.slots().slots;
      final across = slots.firstWhere((s) => s.direction == SlotDirection.across);
      final down = slots.firstWhere((s) => s.direction == SlotDirection.down);
      layout
        ..writeWord(across, 'CAT')
        ..writeWord(down, 'CUP')
        ..clues[across.itemId] = 'Says meow'
        ..clues[down.itemId] = 'Holds tea';
      final doc = {
        ...draft.doc,
        'version': 1,
        'format': 'GRID',
        'settings': {
          'defaultInput': 'typed',
          'allowedInputs': ['typed'],
        },
      };
      layout.applyTo(doc);
      final saved = await studio.saveDraft(id, {'doc': doc});
      expect(saved.problems, isEmpty, reason: '${saved.problems}');
      final published = await studio.publish(id);
      expect(['REVIEW', 'LAB'], contains(published['status']));
    } finally {
      await studio.delete(id);
      // Deleted quizzes still count toward the monthly publish quota.
      await sql('UPDATE "Quiz" SET "publishedAt" = NULL WHERE id = ${q(id)}');
    }
  });

  test('studio: the map editor output publishes', () async {
    final studio = StudioRepository(t1.api);
    final draft = await studio.create(title: 'Live map', format: 'MAP', lang: 'en');
    final id = draft.card.id;
    try {
      final doc = {
        'version': 1,
        'format': 'MAP',
        'settings': {
          'defaultInput': 'tap_region',
          'allowedInputs': ['tap_region'],
        },
        'mapAssetId': 'map-arab-world',
        'regions': [
          for (final r in ['EG', 'SA', 'MA']) {'id': r, 'svgId': r, 'label': r},
        ],
        'items': [
          for (final r in ['EG', 'SA', 'MA'])
            {
              'id': 'm$r',
              'prompt': {'kind': 'text', 'text': r},
              'input': {'kind': 'tap_region'},
              'regionId': r,
            },
        ],
      };
      final saved = await studio.saveDraft(id, {'doc': doc});
      expect(saved.problems, isEmpty, reason: '${saved.problems}');
      final published = await studio.publish(id);
      expect(['REVIEW', 'LAB'], contains(published['status']));
    } finally {
      await studio.delete(id);
      // Deleted quizzes still count toward the monthly publish quota.
      await sql('UPDATE "Quiz" SET "publishedAt" = NULL WHERE id = ${q(id)}');
    }
  });

  test('modes: create, read, update, delete', () async {
    final repo = ModesRepository(t1.api);
    // The body the Mode Builder sends: every rule, defaults filled in.
    final mode = await repo.create({
      'name': 'Live mode',
      'rules': ModeRules.fromJson({
        'timer': {'kind': 'perItem', 'seconds': 15},
        'hints': 'never',
      }).toJson(),
      'applicableFormats': ['CLASSIC'],
    });
    try {
      expect(mode.isOfficial, isFalse);
      expect((await repo.mine()).map((m) => m.id), contains(mode.id));
      final updated = await repo.update(mode.id, {'name': 'Live mode 2'});
      expect(updated.name, 'Live mode 2');
      expect(await sql('SELECT name FROM "Mode" WHERE id = ${q(mode.id)}'), 'Live mode 2');
    } finally {
      await repo.delete(mode.id);
    }
  });

  test('rooms: create, find by code, invite, close', () async {
    final repo = RoomsRepository(t1.api);
    final state = await repo.create(lang: 'ar-EG', settings: {'maxPlayers': 6});
    final room = state.room;
    expect(room.code, isNotEmpty);
    expect(state.myRole, 'HOST');
    expect((await RoomsRepository(t2.api).byCode(room.code)).room.id, room.id);
    final invite = await repo.invite(room.id);
    expect(invite.link, contains('/r/${room.code}'));
    expect((await repo.mine()).map((r) => r.id), contains(room.id));
    await repo.close(room.id);
    expect(await sql('SELECT status FROM "Room" WHERE id = ${q(room.id)}'), 'CLOSED');
  });

  test('progress, history and discovery parse', () async {
    final progress = ProgressRepository(t1.api);
    expect((await progress.progress()).xp, greaterThan(0));
    expect((await progress.badges()).length, greaterThanOrEqualTo(100));
    await progress.streak();
    await progress.league();
    final daily = await progress.daily(lang: 'ar-EG');
    expect(daily.missions, isNotEmpty);

    final history = await QuizRepository(t1.api).history();
    expect(history.items, isNotEmpty);

    final discover = DiscoverRepository(t1.api);
    final feed = await discover.feed(lang: 'ar-EG');
    expect(feed.featured, isNotEmpty);
    expect(await discover.categories(), isNotEmpty);
    expect(await discover.search(q: 'مصر'), isNotEmpty);
    final maps = await discover.maps();
    expect(maps.map((m) => m.slug), containsAll(['world', 'arab-world', 'africa']));
  });

  test('flag-off and provider-off states answer with their codes', () async {
    final subs = SubscriptionRepository(t1.api);
    final me = await subs.me();
    expect(me.planSlug, 'free');
    final catalogue = await subs.catalogue();
    expect(catalogue.plans.map((p) => p.slug), contains('free'));
    expect(catalogue.passes.map((p) => p.days), [3, 7, 14]);
    expect(me.offersStore, isFalse, reason: 'nothing is sold while the flags are off');
    // The server has no store key locally: the restore call answers the plan unchanged.
    expect((await subs.sync()).planSlug, 'free');
    await expectApiError(PacksRepository(t1.api).request(lang: 'ar-EG'), 'AI_PACKS_OFF');
    await expectApiError(
      RecognitionRepository(t1.api).voice(audioBase64: base64Encode([0, 1, 2]), mime: 'audio/wav'),
      'SPEECH_UNAVAILABLE',
    );
    final roles = await CurationRepository(t1.api).me();
    expect(roles.trustLevel, greaterThanOrEqualTo(0));
  });

  test('media: presign, upload, complete, ready', () async {
    final repo = MediaRepository(t1.api);
    // A 1x1 PNG.
    final png = Uint8List.fromList(
      base64Decode(
        'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8z8BQDwAEhQGAhKmMIQAAAABJRU5ErkJggg==',
      ),
    );
    final asset = await repo.upload(bytes: png, mime: 'image/png', kind: 'IMAGE');
    final id = asset['id'] as String;
    expect(asset['status'], 'READY');
    expect(await sql('SELECT status FROM "MediaAsset" WHERE id = ${q(id)}'), 'READY');
    await repo.delete(id);
  });

  test('curation: a curator picks a Lab quiz and un-picks it', () async {
    final quizId = await sql(
      'SELECT id FROM "Quiz" WHERE status = ${q('LAB')} AND "subcategoryId" IS NOT NULL '
      'AND "authorId" <> ${q(t2.id)} LIMIT 1',
    );
    final sub = await sql('SELECT "subcategoryId" FROM "Quiz" WHERE id = ${q(quizId)}');
    final assignment = await sql(
      'INSERT INTO "CuratorAssignment" (id, "userId", "subcategoryId", since) '
      'VALUES (gen_random_uuid(), ${q(t2.id)}, ${q(sub)}, now()) RETURNING id',
    );
    final repo = CurationRepository(t2.api);
    try {
      final roles = await repo.me();
      expect(roles.curatorOf.map((c) => c['subcategoryId']), contains(sub));
      expect(roles.pickTypes, contains('CURATOR'));
      final queue = await repo.queue(subcategoryId: sub);
      expect(queue.items.map((i) => i['id']), contains(quizId));
      final picked = await repo.pick(quizId, type: 'CURATOR', note: 'live');
      expect(picked['status'], 'CURATOR_PICK');
      expect(await sql('SELECT status FROM "Quiz" WHERE id = ${q(quizId)}'), 'CURATOR_PICK');
      await repo.unpick(quizId, 'CURATOR');
      expect(await sql('SELECT status FROM "Quiz" WHERE id = ${q(quizId)}'), 'LAB');
    } finally {
      await sql('DELETE FROM "CuratorAssignment" WHERE id = ${q(assignment.split('\n').first)}');
    }
  });
}
