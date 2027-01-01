import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../../../core/flags/feature_flags.dart';
import '../../../core/network/api_client.dart';
import '../../../core/providers/core_providers.dart';
import '../domain/occasion.dart';

part 'occasions_repository.g.dart';

class OccasionsRepository {
  OccasionsRepository(this._api);

  final ApiClient _api;

  Future<OccasionKits> mine() =>
      _api.get('/occasions/mine', parse: (j) => OccasionKits.fromJson(asJson(j)));

  /// Dresses one of my packs. The first time uses a kit; changing it after is free.
  /// [photoId] null leaves the picture as it is, unless [dropPhoto] takes it off.
  Future<Occasion> dress(
    String quizId, {
    required OccasionKind kind,
    required String name,
    String? photoId,
    bool dropPhoto = false,
  }) => _api.put(
    '/occasions/$quizId',
    data: {
      'occasion': kind.name,
      'name': name,
      'photoId': ?photoId,
      if (dropPhoto && photoId == null) 'photoId': null,
    },
    parse: (j) => Occasion.fromJson(asJson(j)),
  );
}

@Riverpod(keepAlive: true)
OccasionsRepository occasionsRepository(Ref ref) =>
    OccasionsRepository(ref.watch(apiClientProvider));

/// My kits and dressed packs; none while the switch is off.
@riverpod
Future<OccasionKits> occasionKits(Ref ref) async {
  if (!ref.watch(flagProvider(FlagKeys.occasionKit))) return const OccasionKits();
  return await ref.watch(occasionsRepositoryProvider).mine();
}
