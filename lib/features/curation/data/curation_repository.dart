import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../../../core/network/api_client.dart';
import '../../../core/network/paged.dart';
import '../../../core/providers/core_providers.dart';

part 'curation_repository.g.dart';

/// `GET /curation/me`.
class CurationRoles {
  const CurationRoles({
    this.isAdmin = false,
    this.trustLevel = 0,
    this.curatorOf = const [],
    this.editorOf = const [],
  });

  factory CurationRoles.fromJson(Map<String, dynamic> json) => CurationRoles(
    isAdmin: json['isAdmin'] == true,
    trustLevel: (json['trustLevel'] as num?)?.toInt() ?? 0,
    curatorOf: (json['curatorOf'] as List<dynamic>? ?? const []).cast<Map<String, dynamic>>(),
    editorOf: (json['editorOf'] as List<dynamic>? ?? const []).cast<Map<String, dynamic>>(),
  );

  final bool isAdmin;
  final int trustLevel;

  /// `[{ subcategoryId, since, subcategory: { slug, nameAr, nameEn, categoryId } }]`.
  final List<Map<String, dynamic>> curatorOf;

  /// `[{ categoryId, since, category: { slug, nameAr, nameEn } }]`.
  final List<Map<String, dynamic>> editorOf;

  bool get hasRole => isAdmin || curatorOf.isNotEmpty || editorOf.isNotEmpty;

  /// Pick types this user may apply: curators pick, editors pick, admins feature.
  List<String> get pickTypes => [
    if (curatorOf.isNotEmpty || isAdmin) 'CURATOR',
    if (editorOf.isNotEmpty || isAdmin) 'EDITOR',
    if (isAdmin) 'FEATURED',
  ];
}

class CurationRepository {
  CurationRepository(this._api);

  final ApiClient _api;

  Future<CurationRoles> me() =>
      _api.get('/curation/me', parse: (j) => CurationRoles.fromJson(asJson(j)));

  /// Quizzes in the Lab (and curator picks) the user can act on.
  Future<Paged<Map<String, dynamic>>> queue({String? subcategoryId, String? cursor}) => _api.get(
    '/curation/queue',
    query: {'subcategoryId': subcategoryId, 'cursor': cursor},
    parse: (j) => Paged.fromJson(asJson(j), (m) => m),
  );

  Future<Map<String, dynamic>> pick(String quizId, {required String type, String? note}) =>
      _api.post(
        '/curation/quizzes/$quizId/pick',
        data: {'type': type, if (note != null && note.isNotEmpty) 'note': note},
        parse: asJson,
      );

  Future<void> unpick(String quizId, String type) =>
      _api.delete('/curation/quizzes/$quizId/pick/$type', parse: (_) {});

  Future<Map<String, dynamic>> apply({required String subcategoryId, required String note}) => _api
      .post('/curation/apply', data: {'subcategoryId': subcategoryId, 'note': note}, parse: asJson);
}

@Riverpod(keepAlive: true)
CurationRepository curationRepository(Ref ref) => CurationRepository(ref.watch(apiClientProvider));

@riverpod
Future<CurationRoles> curationRoles(Ref ref) {
  final userId = ref.watch(authControllerProvider.select((s) => s.user?.id));
  if (userId == null) return Future.value(const CurationRoles());
  return ref.watch(curationRepositoryProvider).me();
}

@riverpod
Future<Paged<Map<String, dynamic>>> curationQueue(Ref ref) =>
    ref.watch(curationRepositoryProvider).queue();
