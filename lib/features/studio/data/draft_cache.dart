import 'dart:convert';

import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../../../core/providers/core_providers.dart';
import '../../../core/storage/prefs.dart';

part 'draft_cache.g.dart';

/// Studio edits the server has not accepted yet (offline, or a failed save).
/// An entry is written before each save and removed when the save succeeds,
/// so whatever is left here is newer than the server's copy.
class DraftCache {
  DraftCache(this._prefs);

  final Prefs _prefs;

  Map<String, dynamic> _all() {
    try {
      return jsonDecode(_prefs.unsyncedDrafts ?? '{}') as Map<String, dynamic>;
    } catch (_) {
      return {};
    }
  }

  ({Map<String, dynamic> doc, String title})? read(String quizId, {required String? userId}) {
    final entry = _all()[quizId] as Map<String, dynamic>?;
    if (entry == null || entry['userId'] != userId) return null;
    return (doc: entry['doc'] as Map<String, dynamic>, title: entry['title'] as String? ?? '');
  }

  Future<void> write(
    String quizId, {
    required String? userId,
    required Map<String, dynamic> doc,
    required String title,
  }) {
    final all = _all()
      ..[quizId] = {
        'userId': userId,
        'doc': doc,
        'title': title,
        'savedAt': DateTime.now().toIso8601String(),
      };
    return _prefs.setUnsyncedDrafts(jsonEncode(all));
  }

  Future<void> remove(String quizId) {
    final all = _all();
    if (all.remove(quizId) == null) return Future.value();
    return _prefs.setUnsyncedDrafts(jsonEncode(all));
  }
}

@Riverpod(keepAlive: true)
DraftCache draftCache(Ref ref) => DraftCache(ref.watch(prefsProvider));
