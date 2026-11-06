import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:lamma/features/studio/domain/grid_layout.dart';

Map<String, dynamic> _fixtureDoc(String name) =>
    (jsonDecode(File('packages/lamma_contracts/contracts/fixtures/$name.json').readAsStringSync())
            as Map<String, dynamic>)['doc']
        as Map<String, dynamic>;

void main() {
  // Mirrors the backend's gridSlots spec (src/studio/grid.spec.ts).
  test('numbers a 3x3 with a centre block like a crossword', () {
    final r = GridLayout(rows: 3, cols: 3, blocks: {(1, 1)}).slots();
    expect(r.numbers, {(0, 0): 1, (0, 2): 2, (2, 0): 3});
    expect(
      [for (final s in r.slots) '${s.number}${s.direction.name[0]}:${s.length}'],
      ['1a:3', '1d:3', '2d:3', '3a:3'],
    );
  });

  test('ignores single-cell runs', () {
    // The backend allows 1x3; the editor clamps to 3x3, so block the rest.
    final r = GridLayout(
      rows: 3,
      cols: 3,
      blocks: {(0, 1), (1, 0), (1, 1), (1, 2), (2, 0), (2, 1), (2, 2)},
    ).slots();
    expect(r.slots, isEmpty);
  });

  // The fixtures' per-cell `number`s are hand-written and not standard, so
  // only the words are compared: each one must be a slot spelling its answer.
  // grid-5 is left out: its last word covers three of four adjacent open
  // cells, which a run-based crossword cannot express.
  for (final name in ['grid-1', 'grid-2', 'grid-3', 'grid-4']) {
    test('$name: every word is a slot that spells its answer', () {
      final doc = _fixtureDoc(name);
      final layout = GridLayout.fromDoc(doc);
      final slots = layout.slots().slots;
      for (final item in (doc['items'] as List<dynamic>).cast<Map<String, dynamic>>()) {
        final cells = [
          for (final p in (item['gridCells'] as List<dynamic>).cast<List<dynamic>>())
            ((p[0] as num).toInt(), (p[1] as num).toInt()),
        ];
        final slot = slots.where((s) => _sameCells(s.cells, cells)).single;
        expect(layout.wordOf(slot), (item['answer'] as Map)['canonical']);
      }
    });
  }

  test('round trip: the document written back reads the same', () {
    final layout = GridLayout(rows: 3, cols: 4, blocks: {(1, 3)});
    final slots = layout.slots().slots;
    final across = slots.firstWhere((s) => s.direction == SlotDirection.across);
    layout
      ..writeWord(across, 'ROME')
      ..clues[across.itemId] = 'Capital of Italy';
    final doc = <String, dynamic>{};
    layout.applyTo(doc);
    final again = GridLayout.fromDoc(doc);
    expect(again.blocks, {(1, 3)});
    expect(again.wordOf(across), 'ROME');
    expect(again.clues[across.itemId], 'Capital of Italy');
    final item = (doc['items'] as List<dynamic>).cast<Map<String, dynamic>>().firstWhere(
      (i) => i['id'] == across.itemId,
    );
    expect((item['answer'] as Map)['canonical'], 'ROME');
    expect(item['gridCells'], [
      [0, 0],
      [0, 1],
      [0, 2],
      [0, 3],
    ]);
    final clues = (doc['grid'] as Map)['clues'] as Map;
    expect((clues['across'] as List).first, {
      'number': 1,
      'text': 'Capital of Italy',
      'itemId': across.itemId,
    });
  });

  test('words without letters get no item (the draft schema needs an answer)', () {
    final layout = GridLayout(rows: 3, cols: 3);
    final first = layout.slots().slots.first;
    layout.writeWord(first, 'ab');
    final doc = <String, dynamic>{};
    layout.applyTo(doc);
    final items = (doc['items'] as List<dynamic>).cast<Map<String, dynamic>>();
    expect(items.map((i) => i['id']), contains(first.itemId));
    for (final i in items) {
      expect(((i['answer'] as Map)['canonical'] as String).isNotEmpty, isTrue);
    }
    final clues = (doc['grid'] as Map)['clues'] as Map;
    expect((clues['across'] as List).length + (clues['down'] as List).length, 6);
  });

  test('blocking a cell drops its letter; shrinking drops what falls outside', () {
    final layout = GridLayout(rows: 4, cols: 4, letters: {(0, 0): 'A', (3, 3): 'Z'})
      ..toggleBlock((0, 0));
    expect(layout.letters.containsKey((0, 0)), isFalse);
    layout.resize(3, 3);
    expect(layout.letters, isEmpty);
    expect(layout.blocks, {(0, 0)});
    layout.resize(1, 99);
    expect((layout.rows, layout.cols), (GridLayout.minSize, GridLayout.maxSize));
  });
}

bool _sameCells(List<Cell> a, List<Cell> b) {
  if (a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    if (a[i] != b[i]) return false;
  }
  return true;
}
