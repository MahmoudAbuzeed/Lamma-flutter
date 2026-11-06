import 'dart:convert';

import 'package:lamma_contracts/lamma_contracts.dart';
import 'package:test/test.dart';

import 'helpers.dart';

/// The payload a perfect player would send for an item, built from the full
/// document (mirrors the reference client's `correctPayload`).
Map<String, dynamic>? correctPayload(Map<String, dynamic> doc, Map<String, dynamic> item) {
  final input = item['input'] as Map<String, dynamic>;
  switch (input['kind'] as String) {
    case 'typed':
    case 'handwriting':
    case 'voice':
      return {'text': (item['answer'] as Map<String, dynamic>)['canonical']};
    case 'mcq':
      return {'optionId': input['correctOptionId']};
    case 'true_false':
      return {'value': input['correct']};
    case 'tap_region':
      return {'regionId': item['regionId'] ?? item['poolOptionId']};
    case 'emoji':
      return {'emoji': input['correctEmoji']};
    case 'drag_bucket':
      return {
        'assignments': {
          for (final it in doc['items'] as List<dynamic>) (it as Map)['id']: it['bucketId'],
        },
      };
    case 'drag_order':
      final items = (doc['items'] as List<dynamic>).cast<Map<String, dynamic>>().toList()
        ..sort((a, b) => (a['orderIndex'] as num).compareTo(b['orderIndex'] as num));
      return {'order': items.map((e) => e['id']).toList()};
    default:
      return null;
  }
}

void main() {
  final fixtures = readFixtures();

  test('there are 50 fixtures, five per format', () {
    expect(fixtures, hasLength(50));
    final byFormat = <String, int>{};
    for (final fx in fixtures) {
      final f = (fx['doc'] as Map<String, dynamic>)['format'] as String;
      byFormat[f] = (byFormat[f] ?? 0) + 1;
    }
    expect(byFormat.values.toSet(), {5});
    expect(byFormat.keys.length, 10);
  });

  for (final fx in fixtures) {
    test('answer keys of ${fx['id']} verify the correct payload of every item', () {
      final doc = fx['doc'] as Map<String, dynamic>;
      final format = doc['format'] as String;
      final keys = computeAnswerKeys(doc, 'test-salt');
      final index = AnswerKeyIndex.build(keys);
      final opts = MatchOptions.fromJson(
        (doc['settings'] as Map<String, dynamic>)['typedMatching'] as Map<String, dynamic>?,
      );
      for (final raw in doc['items'] as List<dynamic>) {
        final item = raw as Map<String, dynamic>;
        final kind = (item['input'] as Map<String, dynamic>)['kind'] as String;
        final id = item['id'] as String;
        if (InputKinds.serverOnly.contains(kind)) {
          expect(keys.items.containsKey(id), isFalse, reason: '$kind items have no local key');
          continue;
        }
        expect(keys.items[id], isNotEmpty, reason: 'item $id ($kind) should have keys');
        final payload = correctPayload(doc, item)!;
        final key = keyForPayload(
          inputKind: kind,
          format: format,
          itemId: id,
          payload: payload,
          opts: opts,
        );
        expect(key, isNotNull, reason: 'no key for $id ($kind) payload $payload');
        final hash = index.hashOf(key!);
        expect(index.matches(id, hash), isTrue, reason: 'hash mismatch for $id ($kind) key "$key"');
        expect(index.itemsFor(hash), contains(id));
      }
    });
  }

  test('sanitizeDocumentJson strips every secret field and leaves the source alone', () {
    for (final fx in fixtures) {
      final doc = fx['doc'] as Map<String, dynamic>;
      final before = jsonEncode(doc);
      final clean = sanitizeDocumentJson(doc);
      expect(jsonEncode(doc), before, reason: '${fx['id']} source document was mutated');
      for (final raw in clean['items'] as List<dynamic>) {
        final item = raw as Map<String, dynamic>;
        for (final f in [
          'answer',
          'regionId',
          'orderIndex',
          'bucketId',
          'gridCells',
          'poolOptionId',
          'explanation',
        ]) {
          expect(item.containsKey(f), isFalse, reason: '${fx['id']} leaks item.$f');
        }
        final input = item['input'] as Map<String, dynamic>;
        for (final f in [
          'correctOptionId',
          'correct',
          'correctValue',
          'correctPoint',
          'correctEmoji',
        ]) {
          expect(input.containsKey(f), isFalse, reason: '${fx['id']} leaks input.$f');
        }
        if (doc['format'] == 'PICTURE_BOX') expect(item.containsKey('mediaId'), isFalse);
      }
      final grid = clean['grid'];
      if (grid is Map<String, dynamic>) {
        for (final c in grid['cells'] as List<dynamic>) {
          expect((c as Map).containsKey('answer'), isFalse);
        }
      }
    }
  });

  test('keyForPayload returns null for empty or server-only payloads', () {
    expect(
      keyForPayload(inputKind: 'typed', format: 'CLASSIC', itemId: 'i', payload: {'text': '   '}),
      isNull,
    );
    expect(
      keyForPayload(inputKind: 'slider', format: 'CLASSIC', itemId: 'i', payload: {'value': 3}),
      isNull,
    );
    expect(
      keyForPayload(
        inputKind: 'point_map',
        format: 'MAP',
        itemId: 'i',
        payload: {'lat': 1, 'lng': 2},
      ),
      isNull,
    );
    expect(
      keyForPayload(
        inputKind: 'tap_region',
        format: 'CLICKABLE',
        itemId: 'i',
        payload: {'regionId': 'p1'},
      ),
      'pool:p1',
    );
    expect(
      keyForPayload(
        inputKind: 'tap_region',
        format: 'MAP',
        itemId: 'i',
        payload: {'regionId': 'EG'},
      ),
      'region:EG',
    );
    expect(
      keyForPayload(inputKind: 'emoji', format: 'CLASSIC', itemId: 'i', payload: {'emoji': '🐪'}),
      'emoji:🐪',
    );
  });
}
