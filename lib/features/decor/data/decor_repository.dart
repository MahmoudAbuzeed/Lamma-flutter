import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../../../core/network/api_client.dart';
import '../../../core/providers/core_providers.dart';
import '../domain/decor.dart';

part 'decor_repository.g.dart';

class DecorRepository {
  DecorRepository(this._api);

  final ApiClient _api;

  Future<DecorShop> shop() => _api.get('/decor', parse: (j) => DecorShop.fromJson(asJson(j)));

  /// Takes the coins and puts the decor on. Asked twice, it is bought once.
  Future<DecorShop> buy(String key) =>
      _api.post('/decor/$key/buy', retryable: true, parse: (j) => DecorShop.fromJson(asJson(j)));

  /// Puts [decor] on, or takes it off.
  Future<DecorShop> wear(Decor decor, {required bool on}) => _api.put(
    '/decor/wearing',
    data: {decor.kind.name: on ? decor.key : null},
    parse: (j) => DecorShop.fromJson(asJson(j)),
  );
}

@Riverpod(keepAlive: true)
DecorRepository decorRepository(Ref ref) => DecorRepository(ref.watch(apiClientProvider));

/// The shop as the server last said: every purchase and change answers with
/// the whole of it.
@riverpod
class DecorController extends _$DecorController {
  @override
  Future<DecorShop> build() => ref.watch(decorRepositoryProvider).shop();

  Future<void> buy(Decor decor) => _ask(() => ref.read(decorRepositoryProvider).buy(decor.key));

  Future<void> wear(Decor decor, {required bool on}) =>
      _ask(() => ref.read(decorRepositoryProvider).wear(decor, on: on));

  /// The shop on screen stays as it was when the server refuses: the caller
  /// says why.
  Future<void> _ask(Future<DecorShop> Function() ask) async {
    final next = await ask();
    if (ref.mounted) state = AsyncData(next);
  }
}
