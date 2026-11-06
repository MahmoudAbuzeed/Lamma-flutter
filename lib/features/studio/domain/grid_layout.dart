/// Crossword layout for the Studio grid editor: numbering, word slots, and
/// conversion to and from the quiz document's `grid` + `items`.
///
/// Numbering mirrors the backend's `gridSlots` (`POST /studio/grid/slots`):
/// a cell gets a number when it starts an across or down run of at least two
/// open cells, in reading order.
library;

typedef Cell = (int row, int col);

enum SlotDirection { across, down }

class GridSlot {
  const GridSlot({required this.number, required this.direction, required this.cells});

  final int number;
  final SlotDirection direction;
  final List<Cell> cells;

  int get length => cells.length;

  /// Stable item id for this word, so clues survive re-layouts that keep it.
  String get itemId => 'w$number${direction == SlotDirection.across ? 'a' : 'd'}';
}

class GridLayout {
  GridLayout({
    required this.rows,
    required this.cols,
    Set<Cell>? blocks,
    Map<Cell, String>? letters,
    Map<String, String>? clues,
  }) : blocks = blocks ?? {},
       letters = letters ?? {},
       clues = clues ?? {};

  /// Reads the editor state back from a saved document.
  factory GridLayout.fromDoc(Map<String, dynamic> doc) {
    final grid = doc['grid'] as Map<String, dynamic>?;
    if (grid == null) return GridLayout(rows: 5, cols: 5);
    final layout = GridLayout(
      rows: (grid['rows'] as num?)?.toInt() ?? 5,
      cols: (grid['cols'] as num?)?.toInt() ?? 5,
    );
    for (final c in (grid['cells'] as List<dynamic>? ?? const []).cast<Map<String, dynamic>>()) {
      final cell = ((c['row'] as num).toInt(), (c['col'] as num).toInt());
      if (c['block'] == true) {
        layout.blocks.add(cell);
      } else if ((c['answer'] as String?)?.isNotEmpty ?? false) {
        layout.letters[cell] = c['answer'] as String;
      }
    }
    final clues = (grid['clues'] as Map<String, dynamic>?) ?? const {};
    for (final dir in ['across', 'down']) {
      for (final c in (clues[dir] as List<dynamic>? ?? const []).cast<Map<String, dynamic>>()) {
        layout.clues['w${c['number']}${dir == 'across' ? 'a' : 'd'}'] = c['text']?.toString() ?? '';
      }
    }
    return layout;
  }

  static const minSize = 3;
  static const maxSize = 15;

  int rows;
  int cols;
  final Set<Cell> blocks;
  final Map<Cell, String> letters;

  /// Clue text by [GridSlot.itemId].
  final Map<String, String> clues;

  bool isOpen(int r, int c) => r >= 0 && c >= 0 && r < rows && c < cols && !blocks.contains((r, c));

  void toggleBlock(Cell cell) {
    if (!blocks.remove(cell)) {
      blocks.add(cell);
      letters.remove(cell);
    }
  }

  /// Changes the size and drops whatever falls outside.
  void resize(int newRows, int newCols) {
    rows = newRows.clamp(minSize, maxSize);
    cols = newCols.clamp(minSize, maxSize);
    bool inside(Cell c) => c.$1 < rows && c.$2 < cols;
    blocks.removeWhere((c) => !inside(c));
    letters.removeWhere((c, _) => !inside(c));
  }

  /// Numbers in reading order and every word slot.
  ({Map<Cell, int> numbers, List<GridSlot> slots}) slots() {
    final numbers = <Cell, int>{};
    final slots = <GridSlot>[];
    var next = 1;
    for (var r = 0; r < rows; r++) {
      for (var c = 0; c < cols; c++) {
        if (!isOpen(r, c)) continue;
        final across = !isOpen(r, c - 1) && isOpen(r, c + 1);
        final down = !isOpen(r - 1, c) && isOpen(r + 1, c);
        if (!across && !down) continue;
        final number = next++;
        numbers[(r, c)] = number;
        if (across) {
          slots.add(
            GridSlot(
              number: number,
              direction: SlotDirection.across,
              cells: [for (var cc = c; isOpen(r, cc); cc++) (r, cc)],
            ),
          );
        }
        if (down) {
          slots.add(
            GridSlot(
              number: number,
              direction: SlotDirection.down,
              cells: [for (var rr = r; isOpen(rr, c); rr++) (rr, c)],
            ),
          );
        }
      }
    }
    return (numbers: numbers, slots: slots);
  }

  /// The word currently spelled by [slot]; missing letters are spaces.
  String wordOf(GridSlot slot) => slot.cells.map((c) => letters[c] ?? ' ').join();

  /// Writes [word] into [slot], one character per cell (extra ones dropped).
  void writeWord(GridSlot slot, String word) {
    final chars = word.characters;
    for (final (i, cell) in slot.cells.indexed) {
      final ch = i < chars.length ? chars[i] : '';
      if (ch.trim().isEmpty) {
        letters.remove(cell);
      } else {
        letters[cell] = ch;
      }
    }
  }

  /// Writes `grid`, `items` and the typed-input settings into [doc].
  void applyTo(Map<String, dynamic> doc) {
    final layout = slots();
    doc['grid'] = {
      'rows': rows,
      'cols': cols,
      'cells': [
        for (var r = 0; r < rows; r++)
          for (var c = 0; c < cols; c++)
            if (blocks.contains((r, c)))
              {'row': r, 'col': c, 'block': true}
            else
              {
                'row': r,
                'col': c,
                if (letters[(r, c)] != null) 'answer': letters[(r, c)],
                if (layout.numbers[(r, c)] != null) 'number': layout.numbers[(r, c)],
              },
      ],
      'clues': {
        for (final dir in SlotDirection.values)
          dir.name: [
            for (final s in layout.slots.where((s) => s.direction == dir))
              {'number': s.number, 'text': clues[s.itemId] ?? '', 'itemId': s.itemId},
          ],
      },
    };
    // A typed item needs a non-empty answer, so words with no letters yet
    // have only their clue (kept above) until the creator fills them in.
    doc['items'] = [
      for (final s in layout.slots)
        if (wordOf(s).trim().isNotEmpty)
          {
            'id': s.itemId,
            'prompt': {'kind': 'text', 'text': clues[s.itemId] ?? ''},
            'input': {'kind': 'typed'},
            'answer': {'canonical': wordOf(s).replaceAll(' ', '')},
            'gridCells': [
              for (final c in s.cells) [c.$1, c.$2],
            ],
          },
    ];
  }
}

extension on String {
  /// Grapheme-ish split good enough for letters (Arabic letters are single
  /// code units; combining marks are not used in answers).
  List<String> get characters => runes.map(String.fromCharCode).toList();
}
