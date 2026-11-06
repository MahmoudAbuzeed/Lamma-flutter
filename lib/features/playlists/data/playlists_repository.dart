import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../../../core/network/api_client.dart';
import '../../../core/network/paged.dart';
import '../../../core/providers/core_providers.dart';
import '../../../core/utils/cache_for.dart';

part 'playlists_repository.g.dart';

class PlaylistsRepository {
  PlaylistsRepository(this._api);

  final ApiClient _api;

  Future<Paged<Map<String, dynamic>>> public({String? authorId, String? cursor}) => _api.get(
    '/playlists',
    query: {'authorId': authorId, 'cursor': cursor},
    parse: (j) => Paged.fromJson(asJson(j), (m) => m),
  );

  Future<List<Map<String, dynamic>>> mine() => _api.get(
    '/playlists/mine',
    parse: (j) => j is List
        ? asJsonList(j)
        : (asJson(j)['items'] as List<dynamic>).cast<Map<String, dynamic>>(),
  );

  Future<Map<String, dynamic>> get(String id) => _api.get('/playlists/$id', parse: asJson);

  Future<Map<String, dynamic>> create({
    required String title,
    String? description,
    bool isPublic = true,
    List<String> quizIds = const [],
  }) => _api.post(
    '/playlists',
    data: {'title': title, 'description': ?description, 'isPublic': isPublic, 'quizIds': quizIds},
    parse: asJson,
  );

  Future<Map<String, dynamic>> update(String id, Map<String, dynamic> patch) =>
      _api.patch('/playlists/$id', data: patch, parse: asJson);

  Future<void> delete(String id) => _api.delete('/playlists/$id', parse: (_) {});
}

@Riverpod(keepAlive: true)
PlaylistsRepository playlistsRepository(Ref ref) =>
    PlaylistsRepository(ref.watch(apiClientProvider));

@riverpod
Future<List<Map<String, dynamic>>> myPlaylists(Ref ref) {
  ref.cacheFor(const Duration(seconds: 30));
  return ref.watch(playlistsRepositoryProvider).mine();
}
