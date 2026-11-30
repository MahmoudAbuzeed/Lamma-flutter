import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

import '../../../core/l10n/l10n.dart';
import '../../../core/theme/theme.dart';
import '../../../shared/audio/haptics_service.dart';
import '../../../shared/audio/sfx_service.dart';
import '../../../shared/motion/sparkle_burst.dart';
import '../../quiz/domain/quiz_document.dart';
import '../engine/play_session.dart';
import '../engine/play_session_state.dart';

/// GRID: a crossword painted by one CustomPainter. Tap a cell to pick its
/// word (tap again to switch across/down), type with the hidden field; a
/// word is checked against its item's hash when all cells are filled.
class GridBoard extends ConsumerStatefulWidget {
  const GridBoard({required this.args, super.key});

  final PlayArgs args;

  @override
  ConsumerState<GridBoard> createState() => _GridBoardState();
}

class _Slot {
  _Slot({required this.clue, required this.across, required this.cells});

  final Clue clue;
  final bool across;
  final List<(int, int)> cells;
}

class _GridBoardState extends ConsumerState<GridBoard> {
  final _focus = FocusNode();
  final _ctrl = TextEditingController();
  final Map<(int, int), String> _letters = {};
  final Set<String> _solved = {};
  List<_Slot> _slots = const [];
  _Slot? _active;
  bool _built = false;

  @override
  void dispose() {
    _focus.dispose();
    _ctrl.dispose();
    super.dispose();
  }

  void _buildSlots(GridSpec grid) {
    final blocks = {
      for (final c in grid.cells)
        if (c.block) (c.row, c.col),
    };
    final numbers = {
      for (final c in grid.cells)
        if (c.number != null) c.number!: (c.row, c.col),
    };
    List<(int, int)> run(int startRow, int startCol, bool across) {
      final out = <(int, int)>[];
      var r = startRow;
      var c = startCol;
      while (r < grid.rows && c < grid.cols && !blocks.contains((r, c))) {
        out.add((r, c));
        if (across) {
          c++;
        } else {
          r++;
        }
      }
      return out;
    }

    final slots = <_Slot>[];
    for (final clue in grid.clues?.across ?? const <Clue>[]) {
      final start = numbers[clue.number];
      if (start != null) {
        slots.add(_Slot(clue: clue, across: true, cells: run(start.$1, start.$2, true)));
      }
    }
    for (final clue in grid.clues?.down ?? const <Clue>[]) {
      final start = numbers[clue.number];
      if (start != null) {
        slots.add(_Slot(clue: clue, across: false, cells: run(start.$1, start.$2, false)));
      }
    }
    _slots = slots;
    _active = slots.isEmpty ? null : slots.first;
    _built = true;
  }

  void _tapCell(int r, int c, Set<(int, int)> blocks) {
    if (blocks.contains((r, c))) return;
    final here = _slots.where((s) => s.cells.contains((r, c))).toList();
    if (here.isEmpty) return;
    setState(() {
      if (_active != null && here.contains(_active) && here.length > 1) {
        _active = here[(here.indexOf(_active!) + 1) % here.length];
      } else {
        _active = here.first;
      }
    });
    _focus.requestFocus();
  }

  /// Every letter that arrived, in order: a keyboard can send several at once
  /// (a paste, a suggestion), not only one per keystroke.
  void _typed(String text) {
    if (_active == null || text.isEmpty) return;
    _ctrl.clear();
    for (final ch in text.characters) {
      if (ch.trim().isEmpty) continue;
      _place(ch);
    }
  }

  void _place(String ch) {
    final slot = _active;
    if (slot == null) return;
    final free = slot.cells.where((cell) => !_lockedCell(cell)).toList();
    final target = free.firstWhere(
      (cell) => (_letters[cell] ?? '').isEmpty,
      orElse: () => free.isEmpty ? slot.cells.first : free.last,
    );
    setState(() => _letters[target] = ch);
    final word = slot.cells.map((cell) => _letters[cell] ?? '').join();
    if (word.characters.length == slot.cells.length) {
      final hit = ref
          .read(playSessionProvider(widget.args).notifier)
          .answerTyped(word, candidates: [slot.clue.itemId]);
      if (hit != null) {
        setState(() => _solved.add(slot.clue.itemId));
        ref.read(hapticsProvider).correct();
        ref.read(sfxServiceProvider).play(Sfx.correct);
        SparkleBurst.fromWidget(context);
        final next = _slots.where((s) => !_solved.contains(s.clue.itemId)).firstOrNull;
        setState(() => _active = next);
      } else {
        ref.read(hapticsProvider).wrong();
        ref.read(sfxServiceProvider).play(Sfx.wrong, volume: 0.6);
      }
    }
  }

  bool _lockedCell((int, int) cell) =>
      _slots.any((s) => _solved.contains(s.clue.itemId) && s.cells.contains(cell));

  void _backspace() {
    final slot = _active;
    if (slot == null) return;
    final filled = slot.cells
        .where((cell) => (_letters[cell] ?? '').isNotEmpty && !_lockedCell(cell))
        .toList();
    if (filled.isEmpty) return;
    setState(() => _letters.remove(filled.last));
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final grid = ref.watch(playSessionProvider(widget.args).select((s) => s.doc?.grid));
    if (grid == null) return const SizedBox.shrink();
    // An Arabic crossword reads from the right: column 0 is the rightmost.
    final rtl =
        AppLocale.directionFor(
          ref.watch(playSessionProvider(widget.args).select((s) => s.detail?.card.lang)) ?? 'en',
        ) ==
        TextDirection.rtl;
    if (!_built) _buildSlots(grid);
    final blocks = {
      for (final cell in grid.cells)
        if (cell.block) (cell.row, cell.col),
    };
    final numbers = {
      for (final cell in grid.cells)
        if (cell.number != null) (cell.row, cell.col): cell.number!,
    };
    final active = _active;
    final activeCells = active?.cells.toSet() ?? const <(int, int)>{};
    final lockedCells = {
      for (final s in _slots)
        if (_solved.contains(s.clue.itemId)) ...s.cells,
    };
    return Column(
      children: [
        Expanded(
          child: Padding(
            padding: const EdgeInsets.all(LammaSpace.gutter),
            child: LayoutBuilder(
              builder: (context, constraints) {
                final cell = (constraints.maxWidth / grid.cols).clamp(
                  0.0,
                  constraints.maxHeight / grid.rows,
                );
                return Center(
                  child: GestureDetector(
                    onTapUp: (d) {
                      final col = (d.localPosition.dx / cell).floor();
                      _tapCell(
                        (d.localPosition.dy / cell).floor(),
                        rtl ? grid.cols - 1 - col : col,
                        blocks,
                      );
                    },
                    child: Directionality(
                      textDirection: TextDirection.ltr,
                      child: CustomPaint(
                        size: Size(cell * grid.cols, cell * grid.rows),
                        painter: _GridPainter(
                          rows: grid.rows,
                          cols: grid.cols,
                          cell: cell,
                          blocks: blocks,
                          numbers: numbers,
                          letters: _letters,
                          active: activeCells,
                          locked: lockedCells,
                          colors: c,
                          rtl: rtl,
                        ),
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
        ),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: LammaSpace.md, vertical: LammaSpace.sm),
          decoration: BoxDecoration(
            color: c.canvas,
            border: Border(top: BorderSide(color: c.outline)),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  IconButton(
                    onPressed: () => _cycle(-1),
                    tooltip: context.l10n.previousClue,
                    icon: const Icon(LammaIcons.chevronStart),
                  ),
                  Expanded(
                    child: Text(
                      active == null
                          ? ''
                          : '${active.clue.number}${active.across ? (rtl ? '←' : '→') : '↓'} ${active.clue.text}',
                      style: LammaType.titleMd.copyWith(color: c.textPrimary),
                      textAlign: TextAlign.center,
                      maxLines: 2,
                    ),
                  ),
                  IconButton(
                    onPressed: () => _cycle(1),
                    tooltip: context.l10n.nextClue,
                    icon: const Icon(LammaIcons.chevronEnd),
                  ),
                ],
              ),
              SizedBox(
                height: 1,
                child: Opacity(
                  opacity: 0,
                  child: KeyboardListener(
                    focusNode: FocusNode(),
                    onKeyEvent: (e) {
                      if (e is KeyDownEvent && e.logicalKey == LogicalKeyboardKey.backspace) {
                        _backspace();
                      }
                    },
                    child: TextField(
                      controller: _ctrl,
                      focusNode: _focus,
                      autofocus: true,
                      autocorrect: false,
                      enableSuggestions: false,
                      onChanged: _typed,
                      showCursor: false,
                    ),
                  ),
                ),
              ),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  TextButton.icon(
                    onPressed: _backspace,
                    icon: const Icon(LammaIcons.backspace),
                    label: const SizedBox.shrink(),
                  ),
                  TextButton.icon(
                    onPressed: _focus.requestFocus,
                    icon: const Icon(LammaIcons.keyboard),
                    label: const SizedBox.shrink(),
                  ),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }

  void _cycle(int dir) {
    if (_slots.isEmpty) return;
    final i = _active == null ? 0 : _slots.indexOf(_active!);
    setState(() => _active = _slots[(i + dir + _slots.length) % _slots.length]);
    _focus.requestFocus();
  }
}

class _GridPainter extends CustomPainter {
  _GridPainter({
    required this.rows,
    required this.cols,
    required this.cell,
    required this.blocks,
    required this.numbers,
    required this.letters,
    required this.active,
    required this.locked,
    required this.colors,
    required this.rtl,
  });

  final int rows;
  final int cols;
  final double cell;
  final Set<(int, int)> blocks;
  final Map<(int, int), int> numbers;
  final Map<(int, int), String> letters;
  final Set<(int, int)> active;
  final Set<(int, int)> locked;
  final LammaColors colors;

  /// Column 0 drawn on the right, for a crossword written right to left.
  final bool rtl;

  @override
  void paint(Canvas canvas, Size size) {
    final border = Paint()
      ..color = colors.outlineStrong
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1;
    for (var r = 0; r < rows; r++) {
      for (var c = 0; c < cols; c++) {
        final x = (rtl ? cols - 1 - c : c) * cell;
        final rect = Rect.fromLTWH(x, r * cell, cell, cell).deflate(1);
        final key = (r, c);
        if (blocks.contains(key)) {
          canvas.drawRRect(
            RRect.fromRectAndRadius(rect, const Radius.circular(3)),
            Paint()..color = colors.canvas,
          );
          continue;
        }
        final fill = locked.contains(key)
            ? colors.correctSoft
            : (active.contains(key) ? colors.saffron.withValues(alpha: 0.2) : colors.surface);
        canvas
          ..drawRRect(
            RRect.fromRectAndRadius(rect, const Radius.circular(3)),
            Paint()..color = fill,
          )
          ..drawRRect(RRect.fromRectAndRadius(rect, const Radius.circular(3)), border);
        final n = numbers[key];
        if (n != null) {
          final corner = rtl
              ? rect.topRight + Offset(-3 - cell * 0.22 * '$n'.length * 0.6, 1)
              : rect.topLeft + const Offset(3, 1);
          _text(canvas, '$n', corner, cell * 0.22, colors.textMuted);
        }
        final letter = letters[key];
        if (letter != null) {
          _text(
            canvas,
            letter,
            rect.center,
            cell * 0.5,
            locked.contains(key) ? colors.correct : colors.textPrimary,
            center: true,
          );
        }
      }
    }
  }

  void _text(Canvas canvas, String s, Offset at, double size, Color color, {bool center = false}) {
    final tp = TextPainter(
      text: TextSpan(
        text: s,
        style: TextStyle(
          fontSize: size,
          color: color,
          fontFamily: LammaFonts.display,
          fontWeight: FontWeight.w700,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    tp.paint(canvas, center ? at - Offset(tp.width / 2, tp.height / 2) : at);
  }

  @override
  bool shouldRepaint(_GridPainter old) => true;
}
