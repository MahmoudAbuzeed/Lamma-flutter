import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../../../core/network/api_client.dart';
import '../../../core/providers/core_providers.dart';
import '../../../core/utils/cache_for.dart';
import '../../quiz/domain/quiz_card.dart';

part 'studio_repository.g.dart';

/// A draft as `GET /studio/quizzes/:id` returns it: the card, the full
/// document (answers included) and the validation problems.
class StudioDraft {
  const StudioDraft({
    required this.card,
    required this.doc,
    this.problems = const [],
    this.reviewNotes,
    this.draftVersion,
  });

  factory StudioDraft.fromJson(Map<String, dynamic> json) => StudioDraft(
    card: QuizCard.fromJson(json),
    doc: (json['doc'] as Map<String, dynamic>?) ?? <String, dynamic>{},
    problems: (json['problems'] as List<dynamic>? ?? const [])
        .map((e) => e is Map ? (e['message'] ?? e['path'] ?? e).toString() : e.toString())
        .toList(),
    reviewNotes: json['reviewNotes']?.toString(),
    draftVersion: (json['draftVersion'] as num?)?.toInt(),
  );

  final QuizCard card;
  final Map<String, dynamic> doc;
  final List<String> problems;
  final String? reviewNotes;
  final int? draftVersion;
}

class StudioRepository {
  StudioRepository(this._api);

  final ApiClient _api;

  Future<List<QuizCard>> mine({String? q}) => _api.get(
    '/studio/quizzes',
    query: {'q': q},
    parse: (j) => (j is List ? j : (asJson(j)['items'] as List<dynamic>))
        .map((e) => QuizCard.fromJson(e as Map<String, dynamic>))
        .toList(),
  );

  Future<StudioDraft> create({
    required String title,
    required String format,
    String? lang,
    String? description,
    String? categoryId,
    String? subcategoryId,
    String? difficulty,
    Map<String, dynamic>? doc,
  }) => _api.post(
    '/studio/quizzes',
    data: {
      'title': title,
      'format': format,
      'lang': ?lang,
      if (description != null && description.isNotEmpty) 'description': description,
      'categoryId': ?categoryId,
      'subcategoryId': ?subcategoryId,
      'difficulty': ?difficulty,
      'doc': ?doc,
    },
    parse: (j) => StudioDraft.fromJson(asJson(j)),
  );

  Future<StudioDraft> get(String id) =>
      _api.get('/studio/quizzes/$id', parse: (j) => StudioDraft.fromJson(asJson(j)));

  Future<StudioDraft> saveDraft(String id, Map<String, dynamic> patch) => _api.put(
    '/studio/quizzes/$id/draft',
    data: patch,
    parse: (j) => StudioDraft.fromJson(asJson(j)),
  );

  /// `visibility: 'private'` publishes a draft as a pack for the author's own rooms.
  Future<Map<String, dynamic>> publish(String id, {String? visibility}) =>
      _api.post('/studio/quizzes/$id/publish', data: {'visibility': ?visibility}, parse: asJson);

  /// `private` (the author's rooms only) or `public` (listed after review).
  Future<Map<String, dynamic>> setVisibility(String id, String visibility) =>
      _api.post('/studio/quizzes/$id/visibility', data: {'visibility': visibility}, parse: asJson);

  Future<void> delete(String id) => _api.delete('/studio/quizzes/$id', parse: (_) {});

  Future<Map<String, dynamic>> aiDraft(
    String id, {
    required String topic,
    int? count,
    String? lang,
    String? difficulty,
    String? instructions,
  }) => _api.post(
    '/studio/quizzes/$id/ai-draft',
    data: {
      'topic': topic,
      'count': ?count,
      'lang': ?lang,
      'difficulty': ?difficulty,
      if (instructions != null && instructions.isNotEmpty) 'instructions': instructions,
    },
    parse: asJson,
  );

  Future<Map<String, dynamic>> parseImport(String text, {String kind = 'paste'}) =>
      _api.post('/studio/imports/parse', data: {'text': text, 'kind': kind}, parse: asJson);

  Future<Map<String, dynamic>> importDocument(List<dynamic> items, {String? format}) => _api.post(
    '/studio/imports/document',
    data: {'items': items, 'format': ?format},
    parse: asJson,
  );

  Future<List<Map<String, dynamic>>> aliasSuggestions({
    required String canonical,
    List<String> aliases = const [],
    String? lang,
  }) => _api.post(
    '/studio/aliases',
    data: {
      'lang': ?lang,
      'items': [
        {'canonical': canonical, 'aliases': aliases},
      ],
    },
    parse: (j) {
      final root = asJson(j);
      final items = root['items'] as List<dynamic>? ?? const [];
      final first = items.isEmpty ? root : items.first as Map<String, dynamic>;
      return (first['suggestions'] as List<dynamic>? ?? const []).cast<Map<String, dynamic>>();
    },
  );

  Future<Map<String, dynamic>> gridSlots({
    required int rows,
    required int cols,
    required List<Map<String, dynamic>> cells,
  }) => _api.post(
    '/studio/grid/slots',
    data: {'rows': rows, 'cols': cols, 'cells': cells},
    parse: asJson,
  );

  Future<List<Map<String, dynamic>>> voices() =>
      _api.get('/studio/voices', parse: (j) => asJsonList(j));

  Future<Map<String, dynamic>> tts({required String text, String? voice, String? lang}) =>
      _api.post('/studio/tts', data: {'text': text, 'voice': ?voice, 'lang': ?lang}, parse: asJson);

  Future<Map<String, dynamic>> imageSuggest(String mediaId, {String? lang}) =>
      _api.post('/studio/images/$mediaId/suggest', data: {'lang': ?lang}, parse: asJson);

  Future<List<Map<String, dynamic>>> collaborators(String id) =>
      _api.get('/studio/quizzes/$id/collaborators', parse: asJsonList);

  Future<void> addCollaborator(
    String id, {
    String? username,
    String? userId,
    String role = 'EDITOR',
  }) => _api.post(
    '/studio/quizzes/$id/collaborators',
    data: {'username': ?username, 'userId': ?userId, 'role': role},
    parse: (_) {},
  );

  Future<void> removeCollaborator(String id, String userId) =>
      _api.delete('/studio/quizzes/$id/collaborators/$userId', parse: (_) {});

  Future<List<Map<String, dynamic>>> versions(String id) =>
      _api.get('/studio/quizzes/$id/versions', parse: asJsonList);

  Future<void> restoreVersion(String id, int n) =>
      _api.post('/studio/quizzes/$id/versions/$n/restore', parse: (_) {});

  Future<Map<String, dynamic>> analytics(String id, {int days = 30}) =>
      _api.get('/studio/quizzes/$id/analytics', query: {'days': days}, parse: asJson);

  /// AI vision over a photo of a printed quiz; returns parse-style items.
  Future<List<dynamic>> importPhoto({
    required String imageBase64,
    required String mime,
    String? lang,
  }) => _api.post(
    '/studio/imports/photo',
    data: {'imageBase64': imageBase64, 'mime': mime, 'lang': ?lang},
    parse: (j) => asJson(j)['items'] as List<dynamic>? ?? const [],
  );

  /// Speech to text over a dictated list; returns parse-style items.
  Future<List<dynamic>> importVoice({
    required String audioBase64,
    required String mime,
    String? lang,
  }) => _api.post(
    '/studio/imports/voice',
    data: {'audioBase64': audioBase64, 'mime': mime, 'lang': ?lang},
    parse: (j) => asJson(j)['items'] as List<dynamic>? ?? const [],
  );

  /// AI clue suggestions per crossword word (`[{ id, clue }]`); 503 when AI is off.
  Future<Map<String, String>> gridClues({
    required List<Map<String, dynamic>> words,
    String? lang,
    String? theme,
  }) => _api.post(
    '/studio/grid/clues',
    data: {'words': words, 'lang': ?lang, 'theme': ?theme},
    parse: (j) => {
      for (final c in (asJson(j)['clues'] as List<dynamic>? ?? const []))
        (c as Map<String, dynamic>)['id'] as String: c['clue']?.toString() ?? '',
    },
  );
}

@Riverpod(keepAlive: true)
StudioRepository studioRepository(Ref ref) => StudioRepository(ref.watch(apiClientProvider));

@riverpod
Future<List<QuizCard>> myDrafts(Ref ref) {
  ref.cacheFor(const Duration(seconds: 20));
  return ref.watch(studioRepositoryProvider).mine();
}

/// My quizzes filtered by title on the server (`GET /studio/quizzes?q=`).
/// Follows [myDrafts] so the invalidations after a save or publish reach it.
@riverpod
Future<List<QuizCard>> myDraftsSearch(Ref ref, String q) {
  ref
    ..cacheFor(const Duration(seconds: 20))
    ..watch(myDraftsProvider);
  return ref.watch(studioRepositoryProvider).mine(q: q);
}

@riverpod
Future<StudioDraft> studioDraft(Ref ref, String id) => ref.watch(studioRepositoryProvider).get(id);

@riverpod
Future<List<Map<String, dynamic>>> quizVersions(Ref ref, String id) =>
    ref.watch(studioRepositoryProvider).versions(id);

@riverpod
Future<List<Map<String, dynamic>>> quizCollaborators(Ref ref, String id) =>
    ref.watch(studioRepositoryProvider).collaborators(id);

@riverpod
Future<Map<String, dynamic>> quizAnalytics(Ref ref, String id, {int days = 30}) =>
    ref.watch(studioRepositoryProvider).analytics(id, days: days);
