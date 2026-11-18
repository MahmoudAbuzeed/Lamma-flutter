import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../../../core/network/api_client.dart';
import '../../../core/network/paged.dart';
import '../../../core/providers/core_providers.dart';
import '../../../core/utils/cache_for.dart';
import '../../quiz/domain/quiz_card.dart';
import '../domain/discover.dart';

part 'discover_repository.g.dart';

class DiscoverRepository {
  DiscoverRepository(this._api);

  final ApiClient _api;

  Future<DiscoverFeed> feed({String? lang, String? country}) => _api.get(
    '/discover',
    query: {'lang': lang, 'country': country},
    parse: (j) => DiscoverFeed.fromJson(asJson(j)),
  );

  Future<List<QuizCard>> search({
    required String q,
    String? lang,
    String? format,
    String? categoryId,
    int limit = 30,
  }) => _api.get(
    '/search',
    query: {'q': q, 'lang': lang, 'format': format, 'categoryId': categoryId, 'limit': limit},
    parse: (j) {
      final list = j is List ? j : (asJson(j)['items'] as List<dynamic>? ?? const []);
      return list.map((e) => QuizCard.fromJson(e as Map<String, dynamic>)).toList();
    },
  );

  Future<QuizCard?> random({String? lang, String? format, String? difficulty}) => _api.get(
    '/discover/random',
    query: {'lang': lang, 'format': format, 'difficulty': ?difficulty},
    parse: (j) => j == null || (j is Map && j.isEmpty) ? null : QuizCard.fromJson(asJson(j)),
  );

  Future<List<Category>> categories() => _api.get(
    '/categories',
    auth: false,
    parse: (j) => (j is List ? j : (asJson(j)['items'] as List<dynamic>))
        .map((e) => Category.fromJson(e as Map<String, dynamic>))
        .toList(),
  );

  Future<List<MapAsset>> maps() => _api.get(
    '/maps',
    auth: false,
    parse: (j) => (j is List ? j : (asJson(j)['items'] as List<dynamic>))
        .map((e) => MapAsset.fromJson(e as Map<String, dynamic>))
        .toList(),
  );

  Future<MapAsset> map(String ref) =>
      _api.get('/maps/$ref', auth: false, parse: (j) => MapAsset.fromJson(asJson(j)));

  Future<CreatorPage> creator(String username) =>
      _api.get('/creators/$username', parse: (j) => CreatorPage.fromJson(asJson(j)));

  Future<Paged<QuizCard>> byCategory({
    required String categoryId,
    String? subcategoryId,
    String? sort,
    String? cursor,
  }) => _api.get(
    '/quizzes',
    query: {
      'categoryId': categoryId,
      'subcategoryId': subcategoryId,
      'sort': sort ?? 'popular',
      'cursor': cursor,
      'limit': 20,
    },
    parse: (j) => Paged.fromJson(asJson(j), QuizCard.fromJson),
  );
}

@Riverpod(keepAlive: true)
DiscoverRepository discoverRepository(Ref ref) => DiscoverRepository(ref.watch(apiClientProvider));

@riverpod
Future<DiscoverFeed> discoverFeed(Ref ref) {
  ref.cacheFor(const Duration(minutes: 2));
  final locale = ref.watch(localeControllerProvider);
  final country = ref.watch(authControllerProvider.select((s) => s.user?.country));
  return ref.watch(discoverRepositoryProvider).feed(lang: locale.wire, country: country);
}

@Riverpod(keepAlive: true)
Future<List<Category>> categories(Ref ref) => ref.watch(discoverRepositoryProvider).categories();

@Riverpod(keepAlive: true)
Future<List<MapAsset>> maps(Ref ref) => ref.watch(discoverRepositoryProvider).maps();

@riverpod
Future<MapAsset> mapAsset(Ref ref, String mapRef) {
  ref.cacheFor(const Duration(minutes: 30));
  return ref.watch(discoverRepositoryProvider).map(mapRef);
}

@riverpod
Future<List<QuizCard>> searchQuizzes(Ref ref, String query, {String? format, String? categoryId}) {
  if (query.trim().isEmpty) return Future.value(const []);
  ref.cacheFor(const Duration(seconds: 30));
  return ref
      .watch(discoverRepositoryProvider)
      .search(q: query.trim(), format: format, categoryId: categoryId);
}

@riverpod
Future<Paged<QuizCard>> categoryQuizzes(Ref ref, String categoryId, {String? subcategoryId}) {
  ref.cacheFor(const Duration(minutes: 2));
  return ref
      .watch(discoverRepositoryProvider)
      .byCategory(categoryId: categoryId, subcategoryId: subcategoryId);
}

@riverpod
Future<CreatorPage> creatorPage(Ref ref, String username) {
  ref.cacheFor(const Duration(minutes: 1));
  return ref.watch(discoverRepositoryProvider).creator(username);
}
