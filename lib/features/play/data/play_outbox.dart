import 'dart:async';
import 'dart:convert';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../../../core/network/api_exception.dart';
import '../../../core/providers/core_providers.dart';
import '../../progress/data/progress_repository.dart';
import '../../quiz/data/quiz_repository.dart';

part 'play_outbox.g.dart';

/// A finished play that could not reach the server.
class PendingPlay {
  const PendingPlay({
    required this.id,
    required this.userId,
    required this.quizId,
    required this.body,
    required this.savedAt,
  });

  factory PendingPlay.fromJson(Map<String, dynamic> json) => PendingPlay(
    id: json['id'] as String,
    userId: json['userId'] as String,
    quizId: json['quizId'] as String,
    body: json['body'] as Map<String, dynamic>,
    savedAt: DateTime.parse(json['savedAt'] as String),
  );

  final String id;
  final String userId;
  final String quizId;

  /// The `POST /quizzes/:id/plays` body.
  final Map<String, dynamic> body;
  final DateTime savedAt;

  Map<String, dynamic> toJson() => {
    'id': id,
    'userId': userId,
    'quizId': quizId,
    'body': body,
    'savedAt': savedAt.toIso8601String(),
  };
}

/// Keeps plays that failed to connect and sends them again when the app comes
/// back online, starts, or resumes. Only connection failures are queued: the
/// play endpoint has no idempotency key, so a play that may have reached the
/// server (a timeout) is never sent twice automatically.
@Riverpod(keepAlive: true)
class PlayOutbox extends _$PlayOutbox {
  /// Plays older than this are dropped: the server would treat them as stale.
  static const maxAge = Duration(days: 7);

  bool _flushing = false;

  @override
  List<PendingPlay> build() {
    final userId = ref.watch(authControllerProvider.select((s) => s.user?.id));
    final sub = Connectivity().onConnectivityChanged.listen(
      (results) {
        if (!results.contains(ConnectivityResult.none)) unawaited(flush());
      },
      // No connectivity plugin (tests, unsupported platforms): resume and
      // launch still flush.
      onError: (Object _) {},
    );
    ref.onDispose(sub.cancel);
    final pending = _read();
    if (userId != null && pending.any((p) => p.userId == userId)) {
      Future.microtask(flush);
    }
    return pending;
  }

  List<PendingPlay> _read() {
    final cutoff = DateTime.now().subtract(maxAge);
    final out = <PendingPlay>[];
    for (final raw in ref.read(prefsProvider).pendingPlays) {
      try {
        final p = PendingPlay.fromJson(jsonDecode(raw) as Map<String, dynamic>);
        if (p.savedAt.isAfter(cutoff)) out.add(p);
      } catch (_) {
        // A corrupt entry is dropped.
      }
    }
    return out;
  }

  Future<void> _write(List<PendingPlay> list) async {
    state = list;
    await ref.read(prefsProvider).setPendingPlays([for (final p in list) jsonEncode(p.toJson())]);
  }

  /// Queues a play and returns its outbox id.
  Future<String> add({
    required String userId,
    required String quizId,
    required Map<String, dynamic> body,
  }) async {
    final now = DateTime.now();
    final p = PendingPlay(
      id: '${now.microsecondsSinceEpoch}',
      userId: userId,
      quizId: quizId,
      body: body,
      savedAt: now,
    );
    await _write([...state, p]);
    return p.id;
  }

  /// Sends the signed-in user's queued plays in order. Stops at the first
  /// connection failure; drops plays the server refuses outright.
  Future<int> flush() async {
    if (_flushing) return 0;
    final userId = ref.read(authControllerProvider).user?.id;
    if (userId == null) return 0;
    _flushing = true;
    var sent = 0;
    try {
      for (final p in [...state]) {
        if (p.userId != userId) continue;
        try {
          await ref.read(quizRepositoryProvider).submitPlayJson(p.quizId, p.body);
          sent++;
          // A topic deals its next round only once this play has landed.
          ref.invalidate(quizDetailProvider(p.quizId));
          await _write(state.where((x) => x.id != p.id).toList());
        } on ApiHttpError catch (e) {
          if (e.isRateLimited || e.isUnauthorized || e.statusCode >= 500) break;
          await _write(state.where((x) => x.id != p.id).toList());
        } on ApiException {
          break;
        }
      }
    } finally {
      _flushing = false;
    }
    if (sent > 0) {
      ref.read(progressVersionProvider.notifier).bump();
      ref.invalidate(playHistoryProvider);
    }
    return sent;
  }
}
