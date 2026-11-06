import 'package:lamma_contracts/lamma_contracts.dart';

import '../../quiz/domain/quiz_detail.dart';
import '../../quiz/domain/quiz_enums.dart';
import '../domain/answer_payload.dart';

sealed class LocalCheck {
  const LocalCheck();
}

/// The text matched [itemId]'s key set.
class Hit extends LocalCheck {
  const Hit(this.itemId);

  final String itemId;
}

class Miss extends LocalCheck {
  const Miss();
}

/// No local key (slider, point_map, or keys missing): ask the server.
class Unknown extends LocalCheck {
  const Unknown();
}

/// Keystroke-path checker: one normalize, one sha256, one map lookup.
/// Built once per play from the quiz's answer keys and matching options.
class AnswerChecker {
  AnswerChecker(this.detail)
    : _index = detail.answerKeys == null ? null : AnswerKeyIndex.build(detail.answerKeys!),
      _opts = detail.doc?.settings.matchOptions ?? MatchOptions.defaults,
      _format = detail.card.format.wire;

  final QuizDetail detail;
  final AnswerKeyIndex? _index;
  final MatchOptions _opts;
  final String _format;

  bool get available => _index != null;

  /// Typed/handwritten/spoken text against every unanswered candidate; the
  /// first candidate in [candidates] order wins when several share a key.
  LocalCheck checkTyped(String text, Iterable<String> candidates) {
    final index = _index;
    if (index == null) return const Unknown();
    final key = normalize(text, _opts);
    if (key.isEmpty) return const Miss();
    final hash = index.hashOf(key);
    final hits = index.itemsFor(hash);
    if (hits.isEmpty) return const Miss();
    for (final id in candidates) {
      if (hits.contains(id)) return Hit(id);
    }
    return const Miss();
  }

  /// Discrete payloads (option, true/false, region, bucket, order, emoji).
  LocalCheck check(String itemId, InputKind kind, AnswerPayload payload) {
    final index = _index;
    if (index == null || kind.isServerChecked) return const Unknown();
    final key = keyForPayload(
      inputKind: kind.wire,
      format: _format,
      itemId: itemId,
      payload: payload.toJson(),
      opts: _opts,
    );
    if (key == null) return const Unknown();
    return index.matches(itemId, index.hashOf(key)) ? Hit(itemId) : const Miss();
  }

  /// Per-item checks for whole-document payloads (ORDER_UP, SORTABLE).
  Map<String, bool> checkAll(Iterable<String> itemIds, InputKind kind, AnswerPayload payload) => {
    for (final id in itemIds) id: check(id, kind, payload) is Hit,
  };
}
