import 'dart:async';

import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../../../core/network/api_client.dart';
import '../../../core/providers/core_providers.dart';
import '../../../core/socket/game_event.dart';
import '../../../core/utils/cache_for.dart';
import '../domain/progress.dart';

part 'progress_repository.g.dart';

class ProgressRepository {
  ProgressRepository(this._api);

  final ApiClient _api;

  Future<Progress> progress() =>
      _api.get('/me/progress', parse: (j) => Progress.fromJson(asJson(j)));

  Future<Streak> streak() => _api.get('/me/streak', parse: (j) => Streak.fromJson(asJson(j)));

  Future<List<Badge>> badges() => _api.get(
    '/me/badges',
    parse: (j) => (j is List ? j : (asJson(j)['items'] as List<dynamic>))
        .map((e) => Badge.fromJson(e as Map<String, dynamic>))
        .toList(),
  );

  Future<LeagueStatus> league() =>
      _api.get('/leagues/me', parse: (j) => LeagueStatus.fromJson(asJson(j)));

  Future<void> setLeaguePreference({required bool enabled}) =>
      _api.post('/leagues/preference', data: {'enabled': enabled}, parse: (_) {});

  Future<Daily> daily({String? lang}) =>
      _api.get('/daily', query: {'lang': lang}, parse: (j) => Daily.fromJson(asJson(j)));
}

@Riverpod(keepAlive: true)
ProgressRepository progressRepository(Ref ref) => ProgressRepository(ref.watch(apiClientProvider));

@riverpod
Future<Progress> progress(Ref ref) {
  ref
    ..cacheFor(const Duration(minutes: 2))
    ..watch(progressVersionProvider);
  return ref.watch(progressRepositoryProvider).progress();
}

@riverpod
Future<List<Badge>> badges(Ref ref) {
  ref
    ..cacheFor(const Duration(minutes: 5))
    ..watch(progressVersionProvider);
  return ref.watch(progressRepositoryProvider).badges();
}

@riverpod
Future<LeagueStatus> league(Ref ref) {
  ref
    ..cacheFor(const Duration(minutes: 2))
    ..watch(progressVersionProvider);
  return ref.watch(progressRepositoryProvider).league();
}

@riverpod
Future<Daily> daily(Ref ref) {
  ref
    ..cacheFor(const Duration(minutes: 2))
    ..watch(progressVersionProvider);
  return ref
      .watch(progressRepositoryProvider)
      .daily(lang: ref.watch(localeControllerProvider).wire);
}

/// Bumped after every play and on `progress` / `badge:unlocked` socket
/// events; every progress provider watches it and refetches.
@Riverpod(keepAlive: true)
class ProgressVersion extends _$ProgressVersion {
  @override
  int build() {
    final socket = ref.watch(gameSocketProvider);
    if (socket != null) {
      final sub = socket.events.listen((e) {
        if (e is ProgressEvent || e is BadgeUnlockedEvent) bump();
      });
      ref.onDispose(sub.cancel);
    }
    return 0;
  }

  void bump() => state++;
}

/// Badges unlocked since the last time the overlay drained the queue.
@Riverpod(keepAlive: true)
class BadgeUnlockQueue extends _$BadgeUnlockQueue {
  @override
  List<Map<String, dynamic>> build() {
    final socket = ref.watch(gameSocketProvider);
    if (socket != null) {
      final sub = socket.on<BadgeUnlockedEvent>().listen((e) => state = [...state, ...e.badges]);
      ref.onDispose(sub.cancel);
    }
    return const [];
  }

  List<Map<String, dynamic>> drain() {
    final out = state;
    state = const [];
    return out;
  }
}
