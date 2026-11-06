import 'dart:convert';

import 'hash.dart';
import 'sha.dart';
import 'match.dart';
import 'normalize.dart';

/// Wire values of `item.input.kind`.
abstract final class InputKinds {
  static const typed = 'typed';
  static const handwriting = 'handwriting';
  static const voice = 'voice';
  static const mcq = 'mcq';
  static const trueFalse = 'true_false';
  static const tapRegion = 'tap_region';
  static const dragOrder = 'drag_order';
  static const dragBucket = 'drag_bucket';
  static const slider = 'slider';
  static const pointMap = 'point_map';
  static const emoji = 'emoji';

  static const text = {typed, handwriting, voice};

  /// Kinds the client can never check locally (the server owns tolerance).
  static const serverOnly = {slider, pointMap};
}

/// `answerKeys` as delivered with a published quiz: salted SHA-256 hex keys
/// per item.
class AnswerKeys {
  const AnswerKeys({required this.salt, required this.items});

  factory AnswerKeys.fromJson(Map<String, dynamic> json) => AnswerKeys(
    salt: json['salt'] as String,
    items: (json['items'] as Map<String, dynamic>? ?? const {}).map(
      (k, v) => MapEntry(k, (v as List<dynamic>).map((e) => e as String).toList(growable: false)),
    ),
  );

  final String salt;
  final Map<String, List<String>> items;

  Map<String, dynamic> toJson() => {'salt': salt, 'items': items};
}

/// Reverse index hash → item ids, built once per play so a keystroke costs
/// one normalize, one hash and one map lookup.
class AnswerKeyIndex {
  AnswerKeyIndex._(this.keys, this._byHash);

  factory AnswerKeyIndex.build(AnswerKeys keys) {
    final byHash = <String, List<String>>{};
    for (final entry in keys.items.entries) {
      for (final h in entry.value) {
        byHash.putIfAbsent(h, () => <String>[]).add(entry.key);
      }
    }
    return AnswerKeyIndex._(keys, byHash);
  }

  final AnswerKeys keys;
  final Map<String, List<String>> _byHash;

  /// Item ids whose key set contains [hash] (several in CLASSIC quizzes
  /// where two rows share an alias).
  List<String> itemsFor(String hash) => _byHash[hash] ?? const [];

  bool matches(String itemId, String hash) => keys.items[itemId]?.contains(hash) ?? false;

  /// Hashes a raw key string with this quiz's salt.
  String hashOf(String key) => hashKey(key, keys.salt);
}

/// The plain key the server hashes for a payload of [inputKind]; null when the
/// kind has no local check (slider, point_map) or the payload is empty.
///
/// [itemId] is needed for the whole-document payloads of ORDER_UP and
/// SORTABLE (`order`, `assignments`).
String? keyForPayload({
  required String inputKind,
  required String format,
  required String itemId,
  required Map<String, dynamic> payload,
  MatchOptions opts = MatchOptions.defaults,
}) {
  switch (inputKind) {
    case InputKinds.typed:
    case InputKinds.handwriting:
    case InputKinds.voice:
      final text = payload['text'];
      if (text is! String) return null;
      final n = normalize(text, opts);
      return n.isEmpty ? null : n;
    case InputKinds.mcq:
      final id = payload['optionId'];
      return id is String ? 'opt:$id' : null;
    case InputKinds.trueFalse:
      final v = payload['value'];
      if (v is! bool) return null;
      return 'tf:${v ? 1 : 0}';
    case InputKinds.tapRegion:
      final id = payload['regionId'];
      if (id is! String) return null;
      return format == 'CLICKABLE' ? 'pool:$id' : 'region:$id';
    case InputKinds.emoji:
      final e = payload['emoji'];
      if (e is! String || e.isEmpty) return null;
      final n = normalize(e, opts);
      return 'emoji:${n.isEmpty ? e : n}';
    case InputKinds.dragBucket:
      final assignments = payload['assignments'];
      if (assignments is! Map) return null;
      final bucket = assignments[itemId];
      return bucket is String ? 'bucket:$bucket' : null;
    case InputKinds.dragOrder:
      final order = payload['order'];
      if (order is! List) return null;
      final idx = order.indexOf(itemId);
      return idx < 0 ? null : 'order:$idx';
    default:
      return null;
  }
}

/// Mirror of the server's `computeAnswerKeys` over a FULL (unsanitized)
/// document, for tests and the studio's local preview of a draft.
AnswerKeys computeAnswerKeys(Map<String, dynamic> doc, String salt) {
  final opts = MatchOptions.fromJson(
    (doc['settings'] as Map<String, dynamic>?)?['typedMatching'] as Map<String, dynamic>?,
  );
  final items = <String, List<String>>{};
  for (final raw in doc['items'] as List<dynamic>) {
    final item = raw as Map<String, dynamic>;
    final keys = _discreteKeys(item, opts);
    if (keys.isNotEmpty) {
      items[item['id'] as String] = keys.map((k) => hashKey(k, salt)).toList(growable: false);
    }
  }
  return AnswerKeys(salt: salt, items: items);
}

List<String> _discreteKeys(Map<String, dynamic> item, MatchOptions opts) {
  final input = item['input'] as Map<String, dynamic>;
  switch (input['kind'] as String?) {
    case InputKinds.typed:
    case InputKinds.handwriting:
    case InputKinds.voice:
      final answer = item['answer'];
      return answer is Map<String, dynamic> ? keysFor(AnswerSpec.fromJson(answer), opts) : const [];
    case InputKinds.mcq:
      final id = input['correctOptionId'];
      return id is String ? ['opt:$id'] : const [];
    case InputKinds.trueFalse:
      return ['tf:${input['correct'] == true ? 1 : 0}'];
    case InputKinds.tapRegion:
      final region = item['regionId'];
      if (region is String) return ['region:$region'];
      final pool = item['poolOptionId'];
      return pool is String ? ['pool:$pool'] : const [];
    case InputKinds.emoji:
      final e = input['correctEmoji'];
      if (e is! String || e.isEmpty) return const [];
      final n = normalize(e, opts);
      return ['emoji:${n.isEmpty ? e : n}'];
    case InputKinds.dragBucket:
      final b = item['bucketId'];
      return b is String ? ['bucket:$b'] : const [];
    case InputKinds.dragOrder:
      final i = item['orderIndex'];
      return i is num ? ['order:${i.toInt()}'] : const [];
    default:
      return const [];
  }
}

const _secretItemFields = [
  'answer',
  'regionId',
  'orderIndex',
  'bucketId',
  'gridCells',
  'poolOptionId',
  'explanation',
];
const _secretInputFields = [
  'correctOptionId',
  'correct',
  'correctValue',
  'correctPoint',
  'correctEmoji',
];

/// Mirror of the server's `sanitizeDocument`: the player copy of a document.
/// Used by widget tests so renderers get production-shaped input from the
/// golden fixtures.
Map<String, dynamic> sanitizeDocumentJson(Map<String, dynamic> doc) {
  final clone = jsonDecode(jsonEncode(doc)) as Map<String, dynamic>;
  final format = clone['format'];
  for (final raw in clone['items'] as List<dynamic>) {
    final item = raw as Map<String, dynamic>;
    for (final f in _secretItemFields) {
      item.remove(f);
    }
    final input = item['input'] as Map<String, dynamic>;
    for (final f in _secretInputFields) {
      input.remove(f);
    }
    if (format == 'PICTURE_BOX') item.remove('mediaId');
  }
  final media = clone['media'];
  if (format == 'PICTURE_BOX' && media is List) {
    final keyed =
        media.map((m) => (m: m as Map<String, dynamic>, k: sha256Hex(m['id'] as String))).toList()
          ..sort((a, b) => a.k.compareTo(b.k));
    clone['media'] = keyed.map((e) => e.m).toList();
  }
  final grid = clone['grid'];
  if (grid is Map<String, dynamic>) {
    for (final raw in grid['cells'] as List<dynamic>? ?? const []) {
      (raw as Map<String, dynamic>).remove('answer');
    }
  }
  return clone;
}
