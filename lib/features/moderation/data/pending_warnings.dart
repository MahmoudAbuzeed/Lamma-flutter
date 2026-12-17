import 'dart:async';

import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../../../core/network/api_exception.dart';
import '../../../core/providers/core_providers.dart';
import '../../../core/socket/game_event.dart';
import '../domain/moderation_models.dart';
import 'moderation_repository.dart';

part 'pending_warnings.g.dart';

/// Warnings the player has to read before going on, oldest first. Read at sign-in and
/// on resume (`GET /me/warnings`), and added live by `moderation:warning`.
@Riverpod(keepAlive: true)
class PendingWarnings extends _$PendingWarnings {
  StreamSubscription<ModerationWarningEvent>? _sub;

  @override
  List<MyWarning> build() {
    final userId = ref.watch(authControllerProvider.select((s) => s.user?.id));
    final socket = ref.watch(gameSocketProvider);
    _sub = socket?.on<ModerationWarningEvent>().listen((e) {
      final raw = e.warning;
      if (raw['id'] is String) _add(MyWarning.fromJson(raw));
    });
    ref.onDispose(() => _sub?.cancel());
    if (userId != null) unawaited(refresh());
    return const [];
  }

  void _add(MyWarning w) {
    if (state.any((x) => x.id == w.id)) return;
    state = [...state, w];
  }

  Future<void> refresh() async {
    if (!ref.read(authControllerProvider).isSignedIn) return;
    try {
      final list = await ref.read(moderationRepositoryProvider).myWarnings();
      if (!ref.mounted) return;
      // One that arrived live while this read was out stays.
      final known = {for (final w in list) w.id};
      state = [
        ...list,
        for (final w in state)
          if (!known.contains(w.id)) w,
      ];
    } on ApiException {
      // Offline or signed out meanwhile: the next resume reads them again.
    }
  }

  /// "I understand": the warning goes once the server has it; a failed call keeps it shown.
  Future<void> acknowledge(String warningId) async {
    try {
      await ref.read(moderationRepositoryProvider).acknowledge(warningId);
    } on ApiHttpError catch (e) {
      if (e.code != 'WARNING_NOT_FOUND') rethrow;
    }
    if (!ref.mounted) return;
    state = [
      for (final w in state)
        if (w.id != warningId) w,
    ];
  }
}
