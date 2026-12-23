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
    String? formats,
    String? categoryId,
    int limit = 30,
  }) => _api.get(
    '/search',
    query: {
      'q': q,
      'lang': lang,
      'format': format,
      'formats': ?formats,
      'categoryId': categoryId,
      'limit': limit,
    },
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
    String? formats,
    String? sort,
    String? cursor,
  }) => _api.get(
    '/quizzes',
    query: {
      'categoryId': categoryId,
      'subcategoryId': subcategoryId,
      'formats': ?formats,
      'sort': sort ?? 'popular',
      'cursor': cursor,
      'limit': 20,
    },
    parse: (j) => Paged.fromJson(asJson(j), QuizCard.fromJson),
  );

  /// Packs players made and made public, never Lamma's own; most played first
  /// unless [sort] is `new`.
  Future<Paged<QuizCard>> community({
    String sort = 'popular',
    String? formats,
    String? cursor,
    int limit = 20,
  }) => _api.get(
    '/quizzes',
    query: {
      'source': 'community',
      'sort': sort,
      'formats': ?formats,
      'cursor': ?cursor,
      'limit': limit,
    },
    parse: (j) => Paged.fromJson(asJson(j), QuizCard.fromJson),
  );

  /// Quizzes carrying [tag] in [lang]; `party` is the starter packs for parties.
  /// [bank] `false` leaves the topics out, `true` keeps only them (contracts 0.37.0);
  /// [premium] does the same with premium packs.
  Future<List<QuizCard>> tagged(
    String tag, {
    String? lang,
    int limit = 20,
    bool? bank,
    bool? premium,
  }) => _api.get(
    '/quizzes',
    query: {
      'tag': tag,
      'lang': lang,
      'sort': 'popular',
      'limit': limit,
      'bank': ?bank,
      'premium': ?premium,
    },
    parse: (j) => Paged.fromJson(asJson(j), QuizCard.fromJson).items,
  );

  /// Premium packs, in every language: there are few, an admin picks each one, and a card is
  /// drawn in its own language anyway. Most played first, or [newest] first where a new pack
  /// has to be seen before anybody has played it.
  Future<Paged<QuizCard>> premium({
    String? formats,
    String? cursor,
    int limit = 20,
    bool newest = false,
  }) => _api.get(
    '/quizzes',
    query: {
      'premium': 'true',
      'sort': newest ? 'new' : 'popular',
      'formats': ?formats,
      'cursor': ?cursor,
      'limit': limit,
    },
    parse: (j) => Paged.fromJson(asJson(j), QuizCard.fromJson),
  );

  /// The tag every topic carries (a quiz played a round at a time from a pool of questions).
  static const topicTag = 'topic';

  /// Topics in [lang], most played first. A premium pack is played in rounds too; it stays
  /// in its own section.
  Future<Paged<QuizCard>> topics({String? lang, String? cursor, int limit = 30}) => _api.get(
    '/quizzes',
    query: {
      'tag': topicTag,
      'lang': lang,
      'premium': 'false',
      'sort': 'popular',
      'cursor': ?cursor,
      'limit': limit,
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
Future<List<QuizCard>> searchQuizzes(
  Ref ref,
  String query, {
  String? format,
  String? formats,
  String? categoryId,
}) {
  if (query.trim().isEmpty) return Future.value(const []);
  ref.cacheFor(const Duration(seconds: 30));
  return ref
      .watch(discoverRepositoryProvider)
      .search(q: query.trim(), format: format, formats: formats, categoryId: categoryId);
}

@riverpod
Future<Paged<QuizCard>> categoryQuizzes(
  Ref ref,
  String categoryId, {
  String? subcategoryId,
  String? formats,
}) {
  ref.cacheFor(const Duration(minutes: 2));
  return ref
      .watch(discoverRepositoryProvider)
      .byCategory(categoryId: categoryId, subcategoryId: subcategoryId, formats: formats);
}

/// Lamma's quizzes for parties, in the app's language: every starter pack first, however
/// little played (a new pack would never reach the most played 20 beside the topics), then
/// the most played topics. Premium packs have a section of their own ([premiumPicksProvider]).
@riverpod
Future<List<QuizCard>> partyPacks(Ref ref) async {
  ref.cacheFor(const Duration(minutes: 5));
  final lang = ref.watch(localeControllerProvider).wire;
  final repo = ref.watch(discoverRepositoryProvider);
  final (packs, topics) = await (
    repo.tagged('party', lang: lang, bank: false, premium: false, limit: 50),
    repo.tagged('party', lang: lang, bank: true, premium: false),
  ).wait;
  return [...packs, ...topics];
}

/// The first topics in the app's language: Home shows its entry only when there are some.
@riverpod
Future<List<QuizCard>> topicsPreview(Ref ref) async {
  ref.cacheFor(const Duration(minutes: 5));
  final lang = ref.watch(localeControllerProvider).wire;
  final page = await ref.watch(discoverRepositoryProvider).topics(lang: lang, limit: 6);
  return page.items;
}

/// The premium packs of Home and Discover, new ones first: the section shows only when there
/// are some, and holds all of them while they are few.
@riverpod
Future<List<QuizCard>> premiumPreview(Ref ref) async {
  ref.cacheFor(const Duration(minutes: 5));
  final page = await ref.watch(discoverRepositoryProvider).premium(limit: 30, newest: true);
  return page.items;
}

/// The premium packs a quiz picker opens with, only those in [formats] when it is given.
@riverpod
Future<List<QuizCard>> premiumPicks(Ref ref, {String? formats}) async {
  ref.cacheFor(const Duration(minutes: 5));
  final page = await ref
      .watch(discoverRepositoryProvider)
      .premium(formats: formats, limit: 50, newest: true);
  return page.items;
}

@riverpod
Future<CreatorPage> creatorPage(Ref ref, String username) {
  ref.cacheFor(const Duration(minutes: 1));
  return ref.watch(discoverRepositoryProvider).creator(username);
}

/// The most played players' packs, for the picker's section.
@riverpod
Future<List<QuizCard>> topPlayersPacks(Ref ref, {String? formats}) async {
  ref.cacheFor(const Duration(minutes: 2));
  final page = await ref.watch(discoverRepositoryProvider).community(formats: formats, limit: 5);
  return page.items;
}
