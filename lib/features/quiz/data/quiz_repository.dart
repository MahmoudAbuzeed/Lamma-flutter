import 'dart:async';
import 'dart:convert';

import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../../../core/flags/feature_flags.dart';
import '../../../core/network/api_client.dart';
import '../../../core/network/api_exception.dart';
import '../../../core/network/paged.dart';
import '../../../core/providers/core_providers.dart';
import '../../../core/utils/cache_for.dart';
import '../../monetization/data/subscription_repository.dart';
import '../../play/domain/answer_payload.dart';
import '../../play/domain/play_models.dart';
import '../../progress/data/progress_repository.dart';
import '../domain/bank.dart';
import '../domain/leaderboard.dart';
import '../domain/mode.dart';
import '../domain/quiz_card.dart';
import '../domain/quiz_detail.dart';

part 'quiz_repository.g.dart';

class QuizRepository {
  QuizRepository(this._api);

  final ApiClient _api;

  Future<Paged<QuizCard>> list({
    String? lang,
    String? format,
    String? categoryId,
    String? subcategoryId,
    String? sort,
    String? cursor,
    int limit = 20,
  }) => _api.get(
    '/quizzes',
    query: {
      'lang': lang,
      'format': format,
      'categoryId': categoryId,
      'subcategoryId': subcategoryId,
      'sort': sort,
      'cursor': cursor,
      'limit': limit,
    },
    parse: (j) => Paged.fromJson(asJson(j), QuizCard.fromJson),
  );

  /// With [difficulty], a topic's round is dealt for that level, and an unplayed round of
  /// another level is swapped for it: only a play about to start names one.
  Future<QuizDetail> detail(String id, {String? difficulty}) => _api.get(
    '/quizzes/$id',
    query: {'difficulty': ?difficulty},
    parse: (j) => QuizDetail.fromJson(asJson(j)),
  );

  Future<BingoCard> bingoCard(String id, String modeId, {String? difficulty}) => _api.get(
    '/quizzes/$id/bingo-card',
    query: {'modeId': modeId, 'difficulty': ?difficulty},
    parse: (j) => BingoCard.fromJson(asJson(j)),
  );

  Future<Leaderboard> leaderboard(
    String id, {
    required String modeId,
    String scope = 'global',
    int limit = 50,
  }) => _api.get(
    '/quizzes/$id/leaderboard',
    query: {'modeId': modeId, 'scope': scope, 'limit': limit},
    parse: (j) => Leaderboard.fromJson(asJson(j)),
  );

  Future<CheckResult> check(
    String id, {
    required int version,
    required String itemId,
    required AnswerPayload payload,
    String? modeId,
  }) => _api.post(
    '/quizzes/$id/check',
    data: {'version': version, 'itemId': itemId, 'payload': payload.toJson(), 'modeId': ?modeId},
    parse: (j) => CheckResult.fromJson(asJson(j)),
  );

  Future<PlayResult> submitPlay(String id, PlayRequest request) => _api.post(
    '/quizzes/$id/plays',
    data: request.toJson(),
    retryable: true,
    parse: (j) => PlayResult.fromJson(asJson(j)),
  );

  Future<Map<String, dynamic>> dispute(
    String id, {
    required String itemId,
    required String typed,
    int? version,
  }) => _api.post(
    '/quizzes/$id/disputes',
    data: {'itemId': itemId, 'typed': typed, 'version': ?version},
    parse: asJson,
  );

  Future<Paged<PlayHistoryEntry>> history({String? cursor, String? q}) =>
      historyRaw(cursor: cursor, q: q).then(parseHistory);

  /// The raw page, so it can be cached for offline viewing.
  Future<Map<String, dynamic>> historyRaw({String? cursor, String? q}) =>
      _api.get('/me/plays', query: {'cursor': cursor, 'q': q}, parse: asJson);

  static Paged<PlayHistoryEntry> parseHistory(Map<String, dynamic> json) =>
      Paged.fromJson(json, PlayHistoryEntry.fromJson);

  /// Where the player stands in every topic they have played a round of.
  Future<List<BankState>> bankProgress() => _api.get(
    '/me/bank-progress',
    parse: (j) => (j is List ? j : (asJson(j)['items'] as List<dynamic>? ?? const []))
        .map((e) => BankState.fromJson(e as Map<String, dynamic>))
        .toList(),
  );

  /// Resends a play saved while offline (the body `PlayRequest.toJson` built).
  Future<PlayResult> submitPlayJson(String id, Map<String, dynamic> body) =>
      _api.post('/quizzes/$id/plays', data: body, parse: (j) => PlayResult.fromJson(asJson(j)));
}

class ModesRepository {
  ModesRepository(this._api);

  final ApiClient _api;

  Future<List<Mode>> list({String? format}) => _api.get(
    '/modes',
    query: {'format': format},
    parse: (j) => (j is List ? j : (asJson(j)['items'] as List<dynamic>))
        .map((e) => Mode.fromJson(e as Map<String, dynamic>))
        .toList(),
  );

  Future<Mode> get(String ref) => _api.get('/modes/$ref', parse: (j) => Mode.fromJson(asJson(j)));

  Future<List<Mode>> mine() =>
      _api.get('/modes/mine', parse: (j) => asJsonList(j).map(Mode.fromJson).toList());

  Future<Mode> create(Map<String, dynamic> body) =>
      _api.post('/modes', data: body, parse: (j) => Mode.fromJson(asJson(j)));

  Future<Mode> update(String id, Map<String, dynamic> patch) =>
      _api.patch('/modes/$id', data: patch, parse: (j) => Mode.fromJson(asJson(j)));

  Future<void> delete(String id) => _api.delete('/modes/$id', parse: (_) {});

  Future<Mode> publish(String id) =>
      _api.post('/modes/$id/publish', parse: (j) => Mode.fromJson(asJson(j)));
}

@Riverpod(keepAlive: true)
QuizRepository quizRepository(Ref ref) => QuizRepository(ref.watch(apiClientProvider));

@Riverpod(keepAlive: true)
ModesRepository modesRepository(Ref ref) => ModesRepository(ref.watch(apiClientProvider));

/// The server words mode names and rules in the request's language, so these
/// are fetched again when the player switches it.
@riverpod
Future<QuizDetail> quizDetail(Ref ref, String id) {
  ref
    ..cacheFor(const Duration(minutes: 5))
    ..watch(localeControllerProvider);
  return ref.watch(quizRepositoryProvider).detail(id);
}

/// Reads the cached packs again when the plan starts or stops opening premium packs: the
/// server answers one locked or whole by the plan, and a page kept from before would go on
/// showing the other.
@Riverpod(keepAlive: true)
void premiumPacksRefresh(Ref ref) {
  ref.listen(premiumPacksLockedProvider, (was, locked) {
    if (was != locked) ref.invalidate(quizDetailProvider);
  });
}

/// The player's progress through their topics, by quiz id. A topic they never played has no
/// entry. Lists show it as a nicety: a server without the route, or no connection, reads as
/// no progress.
@riverpod
Future<Map<String, BankState>> bankProgress(Ref ref) async {
  ref
    ..cacheFor(const Duration(minutes: 2))
    ..watch(progressVersionProvider);
  final userId = ref.watch(authControllerProvider.select((s) => s.user?.id));
  if (userId == null) return const {};
  try {
    final rows = await ref.watch(quizRepositoryProvider).bankProgress();
    return {
      for (final r in rows)
        if (r.quizId != null) r.quizId!: r,
    };
  } on ApiException {
    return const {};
  }
}

/// Round ids (`bank.drawId`) this app has already played to the end. A quiz page fetched
/// before the play can still hold one of them; the next play asks for a fresh round instead.
@Riverpod(keepAlive: true)
class PlayedDraws extends _$PlayedDraws {
  @override
  Set<String> build() => const {};

  void add(String drawId) => state = {...state, drawId};
}

/// One mode by slug or id (the lobby's preview of the host's pick).
@riverpod
Future<Mode> modeByRef(Ref ref, String modeRef) {
  ref
    ..cacheFor(const Duration(minutes: 30))
    ..watch(localeControllerProvider);
  return ref.watch(modesRepositoryProvider).get(modeRef);
}

@riverpod
Future<List<Mode>> modes(Ref ref, {String? format}) {
  ref
    ..cacheFor(const Duration(minutes: 30))
    ..watch(localeControllerProvider);
  return ref.watch(modesRepositoryProvider).list(format: format);
}

/// The order modes are offered in, wherever there is more than one to pick from.
const _modeOrder = [
  'party',
  'speed-run',
  'classic',
  'teams',
  'sudden-death',
  'buzzer',
  'wager-party',
  'trivia-bingo',
];

/// [modes] in the app's order; one it does not know keeps its place after them.
List<Mode> inModeOrder(Iterable<Mode> modes) {
  int place(Mode m) {
    final at = m.isOfficial ? _modeOrder.indexOf(m.slug ?? '') : -1;
    return at < 0 ? _modeOrder.length : at;
  }

  final indexed = modes.indexed.toList()
    ..sort((a, b) {
      final byPlace = place(a.$2).compareTo(place(b.$2));
      return byPlace != 0 ? byPlace : a.$1.compareTo(b.$1);
    });
  return [for (final e in indexed) e.$2];
}

/// The mode two teams play, or null while the server has it off. `GET /modes` leaves it out,
/// for the app versions with no captain's screen, so it is read by its slug. It is read once:
/// the other modes wait for this one, so a failure leaves it out rather than try again.
@riverpod
Future<Mode?> teamsMode(Ref ref) async {
  if (!ref.watch(flagProvider(FlagKeys.teamPlay))) return null;
  ref.watch(localeControllerProvider);
  try {
    final mode = await ref.watch(modesRepositoryProvider).get('teams');
    if (ref.mounted) ref.cacheFor(const Duration(minutes: 30));
    return mode;
  } on ApiException {
    return null;
  }
}

/// Every mode a room may pick for a quiz of [format].
@riverpod
Future<List<Mode>> roomModes(Ref ref, {required String format}) async {
  final teamsRead = ref.watch(teamsModeProvider.future);
  final listed = await ref.watch(modesProvider(format: format).future);
  final teams = await teamsRead;
  return inModeOrder([
    ...listed,
    if (teams != null &&
        teams.applicableFormats.contains(format) &&
        listed.every((m) => m.id != teams.id))
      teams,
  ]);
}

@riverpod
Future<Leaderboard> leaderboard(
  Ref ref, {
  required String quizId,
  required String modeId,
  String scope = 'global',
}) {
  ref.cacheFor(const Duration(seconds: 30));
  return ref.watch(quizRepositoryProvider).leaderboard(quizId, modeId: modeId, scope: scope);
}

/// Play history; when offline, the last page fetched for this user.
typedef HistoryPage = ({Paged<PlayHistoryEntry> page, bool fromCache});

@riverpod
Future<HistoryPage> playHistory(Ref ref) async {
  ref.cacheFor(const Duration(seconds: 30));
  final userId = ref.watch(authControllerProvider.select((s) => s.user?.id));
  final prefs = ref.read(prefsProvider);
  try {
    final raw = await ref.watch(quizRepositoryProvider).historyRaw();
    if (userId != null) {
      unawaited(prefs.setHistoryCache(jsonEncode({'userId': userId, 'page': raw})));
    }
    return (page: QuizRepository.parseHistory(raw), fromCache: false);
  } on ApiNetworkError {
    final cached = prefs.historyCache;
    final decoded = cached == null ? null : jsonDecode(cached) as Map<String, dynamic>;
    if (decoded == null || decoded['userId'] != userId) rethrow;
    return (
      page: QuizRepository.parseHistory(decoded['page'] as Map<String, dynamic>),
      fromCache: true,
    );
  }
}

/// Play history filtered by quiz title on the server (`GET /me/plays?q=`).
/// Offline, the cached first page is filtered locally instead.
@riverpod
Future<HistoryPage> historySearch(Ref ref, String q) async {
  ref.cacheFor(const Duration(seconds: 30));
  final userId = ref.watch(authControllerProvider.select((s) => s.user?.id));
  try {
    final page = await ref.watch(quizRepositoryProvider).history(q: q);
    return (page: page, fromCache: false);
  } on ApiNetworkError {
    final cached = ref.read(prefsProvider).historyCache;
    final decoded = cached == null ? null : jsonDecode(cached) as Map<String, dynamic>;
    if (decoded == null || decoded['userId'] != userId) rethrow;
    final needle = q.toLowerCase();
    final page = QuizRepository.parseHistory(decoded['page'] as Map<String, dynamic>);
    return (
      page: Paged(
        items: [
          for (final e in page.items)
            if ((e.quiz?.title ?? '').toLowerCase().contains(needle)) e,
        ],
      ),
      fromCache: true,
    );
  }
}
