import 'package:flutter/material.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

import '../../../../core/errors/error_presenter.dart';
import '../../../../core/l10n/l10n.dart';
import '../../../../core/network/api_exception.dart';
import '../../../../core/theme/theme.dart';
import '../../../../shared/audio/haptics_service.dart';
import '../../../../shared/widgets/widgets.dart';
import '../../data/studio_repository.dart';
import '../../domain/grid_layout.dart';

/// Crossword builder: tap cells to block them, type each word's answer and
/// clue. Numbering and the word list follow the layout; every change is
/// written back into [doc] and reported through [onChanged].
class GridEditor extends ConsumerStatefulWidget {
  const GridEditor({required this.doc, required this.lang, required this.onChanged, super.key});

  final Map<String, dynamic> doc;

  /// The quiz's content language (`ar-EG`, `ar`, `en`).
  final String lang;
  final VoidCallback onChanged;

  @override
  ConsumerState<GridEditor> createState() => _GridEditorState();
}

class _GridEditorState extends ConsumerState<GridEditor> {
  late final GridLayout _layout = GridLayout.fromDoc(widget.doc);
  final _answers = <String, TextEditingController>{};
  final _clues = <String, TextEditingController>{};
  bool _suggesting = false;

  bool get _arabic => widget.lang.startsWith('ar');

  @override
  void dispose() {
    for (final c in [..._answers.values, ..._clues.values]) {
      c.dispose();
    }
    super.dispose();
  }

  void _commit() {
    _layout.applyTo(widget.doc);
    widget.onChanged();
    setState(() {});
  }

  TextEditingController _answerFor(GridSlot s) {
    final word = _layout.wordOf(s).trimRight();
    final ctrl = _answers.putIfAbsent(s.itemId, () => TextEditingController(text: word));
    // Crossing words change this one's letters; keep the field in step.
    if (ctrl.text != word) ctrl.text = word;
    return ctrl;
  }

  TextEditingController _clueFor(GridSlot s) =>
      _clues.putIfAbsent(s.itemId, () => TextEditingController(text: _layout.clues[s.itemId]));

  Future<void> _suggestClues(List<GridSlot> slots) async {
    final l10n = context.l10n;
    final words = [
      for (final s in slots)
        if (!_layout.wordOf(s).contains(' ') && (_layout.clues[s.itemId] ?? '').isEmpty)
          {'id': s.itemId, 'answer': _layout.wordOf(s), 'direction': s.direction.name},
    ];
    if (words.isEmpty) return;
    setState(() => _suggesting = true);
    try {
      final clues = await ref
          .read(studioRepositoryProvider)
          .gridClues(words: words, lang: widget.lang);
      clues.forEach((id, text) {
        if (text.isEmpty) return;
        _layout.clues[id] = text;
        _clues[id]?.text = text;
      });
      _commit();
    } on ApiHttpError catch (e) {
      if (mounted) showToast(context, e.isProviderOff ? l10n.featureOff : e.message);
    } catch (e) {
      if (mounted) showError(context, e);
    } finally {
      if (mounted) setState(() => _suggesting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final l10n = context.l10n;
    final layout = _layout.slots();
    final dir = _arabic ? TextDirection.rtl : TextDirection.ltr;
    return ListView(
      padding: const EdgeInsets.fromLTRB(
        LammaSpace.gutter,
        LammaSpace.sm,
        LammaSpace.gutter,
        LammaSpace.xl,
      ),
      children: [
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: LammaSpace.md,
          runSpacing: LammaSpace.sm,
          children: [
            Text(l10n.gridSize, style: LammaType.labelLg.copyWith(color: c.textSecondary)),
            _Stepper(
              axis: Axis.vertical,
              value: _layout.rows,
              onChanged: (v) {
                _layout.resize(v, _layout.cols);
                _commit();
              },
            ),
            _Stepper(
              axis: Axis.horizontal,
              value: _layout.cols,
              onChanged: (v) {
                _layout.resize(_layout.rows, v);
                _commit();
              },
            ),
          ],
        ),
        const SizedBox(height: LammaSpace.sm),
        Text(l10n.gridHint, style: LammaType.bodySm.copyWith(color: c.textMuted)),
        const SizedBox(height: LammaSpace.md),
        Directionality(
          textDirection: dir,
          child: AspectRatio(
            aspectRatio: _layout.cols / _layout.rows,
            child: Column(
              children: [
                for (var r = 0; r < _layout.rows; r++)
                  Expanded(
                    child: Row(
                      children: [
                        for (var col = 0; col < _layout.cols; col++)
                          Expanded(
                            child: _CellView(
                              blocked: _layout.blocks.contains((r, col)),
                              letter: _layout.letters[(r, col)],
                              number: layout.numbers[(r, col)],
                              onTap: () {
                                ref.read(hapticsProvider).tap();
                                _layout.toggleBlock((r, col));
                                _commit();
                              },
                            ),
                          ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        ),
        const SizedBox(height: LammaSpace.lg),
        Row(
          children: [
            const LammaEmoji('🔡', size: LammaIconSize.lg),
            const SizedBox(width: LammaSpace.sm),
            Text(
              '${layout.slots.length}',
              style: LammaType.statLg.copyWith(color: c.textPrimary),
              textDirection: TextDirection.ltr,
            ),
            const SizedBox(width: LammaSpace.sm),
            Expanded(
              child: Align(
                alignment: AlignmentDirectional.centerEnd,
                child: TextButton.icon(
                  onPressed: _suggesting ? null : () => _suggestClues(layout.slots),
                  icon: _suggesting
                      ? const SizedBox(
                          width: 14,
                          height: 14,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(LammaIcons.sparkle, size: LammaIconSize.sm),
                  label: Text(l10n.suggestClues, maxLines: 1, overflow: TextOverflow.ellipsis),
                ),
              ),
            ),
          ],
        ),
        for (final s in layout.slots)
          Padding(
            padding: const EdgeInsets.only(bottom: LammaSpace.sm),
            child: GlowCard(
              padding: const EdgeInsets.all(LammaSpace.md),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '${s.number} · ${s.direction == SlotDirection.across ? l10n.across : l10n.down}'
                    ' (${s.length})',
                    style: LammaType.labelLg.copyWith(color: c.saffronText),
                  ),
                  const SizedBox(height: LammaSpace.sm),
                  TextField(
                    controller: _answerFor(s),
                    maxLength: s.length,
                    textDirection: dir,
                    autocorrect: false,
                    enableSuggestions: false,
                    decoration: const InputDecoration(
                      isDense: true,
                      counterText: '',
                      prefixIcon: Padding(
                        padding: EdgeInsets.all(LammaSpace.md),
                        child: LammaEmoji('✅', size: LammaIconSize.md),
                      ),
                      prefixIconConstraints: BoxConstraints(),
                    ),
                    onChanged: (v) {
                      _layout.writeWord(s, v);
                      _commit();
                    },
                  ),
                  const SizedBox(height: LammaSpace.sm),
                  TextField(
                    controller: _clueFor(s),
                    maxLength: 300,
                    decoration: InputDecoration(
                      isDense: true,
                      counterText: '',
                      hintText: l10n.clue,
                    ),
                    onChanged: (v) {
                      _layout.clues[s.itemId] = v;
                      _layout.applyTo(widget.doc);
                      widget.onChanged();
                    },
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }
}

class _CellView extends StatelessWidget {
  const _CellView({
    required this.blocked,
    required this.letter,
    required this.number,
    required this.onTap,
  });

  final bool blocked;
  final String? letter;
  final int? number;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return GestureDetector(
      onTap: onTap,
      child: Container(
        margin: const EdgeInsets.all(1.5),
        decoration: BoxDecoration(
          color: blocked ? c.canvas : c.surfaceRaised,
          borderRadius: BorderRadius.circular(4),
          border: Border.all(color: blocked ? c.outline : c.outlineStrong),
        ),
        child: blocked
            ? null
            : Stack(
                children: [
                  if (number != null)
                    PositionedDirectional(
                      top: 1,
                      start: 3,
                      child: Text(
                        '$number',
                        style: LammaType.labelSm.copyWith(color: c.textMuted, fontSize: 9),
                      ),
                    ),
                  if (letter != null)
                    Center(
                      child: FittedBox(
                        child: Padding(
                          padding: const EdgeInsets.all(4),
                          child: Text(
                            letter!,
                            style: LammaType.titleLg.copyWith(color: c.textPrimary),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
      ),
    );
  }
}

class _Stepper extends StatelessWidget {
  const _Stepper({required this.axis, required this.value, required this.onChanged});

  /// The dimension being sized: vertical counts rows, horizontal columns.
  final Axis axis;
  final int value;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        IconButton(
          visualDensity: VisualDensity.compact,
          onPressed: value > GridLayout.minSize ? () => onChanged(value - 1) : null,
          icon: const Icon(LammaIcons.remove),
        ),
        RotatedBox(
          quarterTurns: axis == Axis.vertical ? 1 : 0,
          child: Icon(LammaIcons.swap, size: LammaIconSize.sm, color: c.textSecondary),
        ),
        const SizedBox(width: LammaSpace.xs),
        Text(
          '$value',
          style: LammaType.statMd.copyWith(color: c.textPrimary),
          textDirection: TextDirection.ltr,
        ),
        IconButton(
          visualDensity: VisualDensity.compact,
          onPressed: value < GridLayout.maxSize ? () => onChanged(value + 1) : null,
          icon: const Icon(LammaIcons.add),
        ),
      ],
    );
  }
}
