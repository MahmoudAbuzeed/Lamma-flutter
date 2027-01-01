import 'package:freezed_annotation/freezed_annotation.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../../../core/network/api_client.dart';
import '../../../core/network/paged.dart';
import '../../../core/providers/core_providers.dart';
import '../../../core/utils/cache_for.dart';
import '../../quiz/domain/quiz_card.dart';

part 'community_repository.freezed.dart';
part 'community_repository.g.dart';

@freezed
abstract class Comment with _$Comment {
  const factory Comment({
    required String id,
    @Default('') String body,
    String? parentId,
    DateTime? createdAt,
    // The server names the commenter `user`, not `author`.
    @JsonKey(name: 'user') Author? author,
  }) = _Comment;

  factory Comment.fromJson(Map<String, dynamic> json) => _$CommentFromJson(json);
}

/// `PUT /quizzes/:id/rating` answer.
typedef RatingResult = ({int stars, double? average, int count});

/// What a report is about (`POST /reports { targetType }`).
enum ReportTarget { quiz, comment, user, room, mode }

/// A drawing made in a room: the match, and the turn it was drawn in.
typedef ReportedDrawing = ({String matchId, int round});

/// Reasons the server accepts for a report.
const reportReasons = [
  'wrong_answer',
  'offensive',
  'copyright',
  'spam',
  'cheating',
  'harassment',
  'other',
];

class CommunityRepository {
  CommunityRepository(this._api);

  final ApiClient _api;

  Future<Paged<Comment>> comments(String quizId, {String? cursor}) => _api.get(
    '/quizzes/$quizId/comments',
    query: {'cursor': cursor},
    parse: (j) => Paged.fromJson(asJson(j), Comment.fromJson),
  );

  Future<Comment> addComment(String quizId, String body) => _api.post(
    '/quizzes/$quizId/comments',
    data: {'body': body},
    parse: (j) => Comment.fromJson(asJson(j)),
  );

  Future<void> deleteComment(String id) => _api.delete('/comments/$id', parse: (_) {});

  Future<RatingResult> rate(String quizId, int stars) => _api.put(
    '/quizzes/$quizId/rating',
    data: {'stars': stars},
    parse: (j) {
      final m = asJson(j);
      return (
        stars: (m['stars'] as num?)?.toInt() ?? stars,
        average: (m['average'] as num?)?.toDouble(),
        count: (m['count'] as num?)?.toInt() ?? 0,
      );
    },
  );

  Future<void> favorite(String quizId) => _api.post('/quizzes/$quizId/favorite', parse: (_) {});

  Future<void> unfavorite(String quizId) => _api.delete('/quizzes/$quizId/favorite', parse: (_) {});

  /// Items arrive as `{ id, createdAt, quiz }`; the card is under `quiz`.
  Future<Paged<QuizCard>> favorites({String? cursor, String? q}) => _api.get(
    '/me/favorites',
    query: {'cursor': cursor, 'q': q},
    parse: (j) => Paged.fromJson(
      asJson(j),
      (m) => QuizCard.fromJson((m['quiz'] as Map<String, dynamic>?) ?? m),
    ),
  );

  Future<void> report({
    required ReportTarget target,
    required String targetId,
    required String reason,
    String? details,

    /// The drawing of theirs the report is about: the server keeps it with the report.
    ReportedDrawing? drawing,
  }) => _api.post(
    '/reports',
    data: {
      'targetType': target.name.toUpperCase(),
      'targetId': targetId,
      'reason': reason,
      if (details != null && details.isNotEmpty) 'details': details,
      if (drawing != null) 'drawing': {'matchId': drawing.matchId, 'round': drawing.round},
    },
    parse: (_) {},
  );
}

@Riverpod(keepAlive: true)
CommunityRepository communityRepository(Ref ref) =>
    CommunityRepository(ref.watch(apiClientProvider));

@riverpod
Future<Paged<Comment>> quizComments(Ref ref, String quizId) {
  ref.cacheFor(const Duration(seconds: 30));
  return ref.watch(communityRepositoryProvider).comments(quizId);
}

@riverpod
Future<Paged<QuizCard>> favorites(Ref ref) {
  ref
    ..cacheFor(const Duration(seconds: 30))
    ..watch(favoriteIdsProvider);
  return ref.watch(communityRepositoryProvider).favorites();
}

/// Favorites filtered by quiz title on the server (`GET /me/favorites?q=`).
@riverpod
Future<Paged<QuizCard>> favoritesSearch(Ref ref, String q) {
  ref
    ..cacheFor(const Duration(seconds: 30))
    ..watch(favoriteIdsProvider);
  return ref.watch(communityRepositoryProvider).favorites(q: q);
}

/// Ids of the quizzes the signed-in user favorited. The quiz read carries no
/// "is favorite" flag, so the heart on a quiz reads this set.
@Riverpod(keepAlive: true)
class FavoriteIds extends _$FavoriteIds {
  static const _maxPages = 10;

  @override
  Future<Set<String>> build() async {
    final userId = ref.watch(authControllerProvider.select((s) => s.user?.id));
    if (userId == null) return const {};
    final repo = ref.watch(communityRepositoryProvider);
    final ids = <String>{};
    String? cursor;
    for (var i = 0; i < _maxPages; i++) {
      final page = await repo.favorites(cursor: cursor);
      ids.addAll(page.items.map((q) => q.id));
      if (!page.hasMore) break;
      cursor = page.nextCursor;
    }
    return ids;
  }

  /// Flips the heart optimistically and rolls back if the server refuses.
  /// Returns whether the quiz is now a favorite.
  Future<bool> toggle(String quizId) async {
    final before = state.value ?? const <String>{};
    final adding = !before.contains(quizId);
    state = AsyncData(adding ? {...before, quizId} : ({...before}..remove(quizId)));
    try {
      final repo = ref.read(communityRepositoryProvider);
      await (adding ? repo.favorite(quizId) : repo.unfavorite(quizId));
      return adding;
    } catch (_) {
      state = AsyncData(before);
      rethrow;
    }
  }
}
