import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

import '../../../core/l10n/l10n.dart';
import '../../../core/network/error_codes.dart';
import '../../../core/theme/theme.dart';
import '../../../shared/audio/haptics_service.dart';
import '../../../shared/motion/motion.dart';
import '../../../shared/widgets/widgets.dart';
import '../../match/presentation/match_widgets.dart' show showToastShort;
import '../data/ink_sender.dart';
import '../data/solo_board_controller.dart' show BoardTap, SoloBoard;
import '../domain/board_models.dart';
import '../domain/ink.dart';
import 'ink_canvas.dart';

/// Less height than this, and the paper stands beside its word instead of over it: the
/// keyboard is up on a small phone.
const double _shortUnder = 330;

/// Draw and guess in a room: the sheet with its pens for the player who draws, the sheet and
/// a field for the others, and the word for all when the turn is over.
class DrawBoard extends StatelessWidget {
  const DrawBoard({
    required this.board,
    required this.myId,
    required this.plays,
    required this.nameOf,
    required this.onGuess,
    required this.onInk,
    required this.onTurn,
    super.key,
    this.isHost = false,
    this.onReport,
  });

  final BoardView board;
  final String myId;

  /// The turn is on and this player is in it.
  final bool plays;
  final bool isHost;
  final String Function(String? userId) nameOf;

  /// Sends a guess; the answer is the server's word for it.
  final Future<String> Function(String text) onGuess;
  final Future<bool?> Function(Map<String, dynamic> op) onInk;

  /// `change` or `skip`.
  final ValueChanged<String> onTurn;
  final VoidCallback? onReport;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final mine = board.drawer == myId;
    if (mine && plays) {
      return DrawerDesk(
        // A turn has its own sheet.
        key: ValueKey('desk-${board.round}'),
        board: board,
        nameOf: nameOf,
        onInk: onInk,
        onTurn: onTurn,
      );
    }
    final guessing = plays && !mine && !board.guessed.containsKey(myId);
    final paper = Stack(
      children: [
        InkPaper(sheet: board.ink, semanticLabel: l10n.drawPaper),
        if (onReport != null && !mine && !board.ink.isEmpty)
          PositionedDirectional(
            top: 0,
            end: 0,
            child: IconButton(
              tooltip: l10n.drawReport,
              onPressed: onReport,
              icon: Icon(
                LammaIcons.flag,
                size: 18,
                color: LammaInk.pens.first.withValues(alpha: 0.5),
              ),
            ),
          ),
      ],
    );
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: LammaSpace.gutter),
      child: LayoutBuilder(
        builder: (context, box) {
          final short = box.maxHeight < _shortUnder;
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                child: PaperBeside(
                  short: short,
                  paper: paper,
                  beside: [
                    WordBoxes(letters: board.letters, known: board.word != null),
                    GuessChips(board: board, nameOf: nameOf, column: short),
                  ],
                ),
              ),
              if (guessing) ...[
                const SizedBox(height: LammaSpace.sm),
                GuessField(key: const ValueKey('draw-guess'), round: board.round, onSend: onGuess),
              ],
              if (guessing && isHost && !short)
                TextButton(onPressed: () => onTurn('skip'), child: Text(l10n.drawSkip)),
            ],
          );
        },
      ),
    );
  }
}

/// A square of paper with what goes with it: under it, or beside it when there is little
/// height.
class PaperBeside extends StatelessWidget {
  const PaperBeside({required this.short, required this.paper, required this.beside, super.key});

  final bool short;
  final Widget paper;
  final List<Widget> beside;

  @override
  Widget build(BuildContext context) => short
      ? Row(
          children: [
            Flexible(child: Center(child: paper)),
            const SizedBox(width: LammaSpace.md),
            Expanded(
              child: ClipRect(
                child: SingleChildScrollView(
                  physics: const NeverScrollableScrollPhysics(),
                  child: Column(mainAxisSize: MainAxisSize.min, children: beside),
                ),
              ),
            ),
          ],
        )
      : Column(
          children: [
            Expanded(child: Center(child: paper)),
            for (final w in beside) ...[const SizedBox(height: LammaSpace.sm), w],
          ],
        );
}

/// How long the word is, a box a letter, with a gap between its parts. Arabic letters join, so
/// the word is never spelled out in them: once [known], the line over the board says it.
class WordBoxes extends StatelessWidget {
  const WordBoxes({required this.letters, super.key, this.known = false});

  final List<int> letters;
  final bool known;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final all = letters.fold(0, (a, b) => a + b);
    if (known || all == 0) return const SizedBox(height: 24);
    return Semantics(
      label: context.l10n.drawLetters(all),
      child: Wrap(
        alignment: WrapAlignment.center,
        spacing: LammaSpace.md,
        runSpacing: LammaSpace.xs,
        children: [
          for (final n in letters)
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (var i = 0; i < n; i++)
                  Container(
                    width: 18,
                    height: 24,
                    margin: const EdgeInsets.symmetric(horizontal: 1.5),
                    decoration: BoxDecoration(
                      color: c.surface,
                      borderRadius: BorderRadius.circular(5),
                      border: Border.all(color: c.hairline, width: 1.5),
                    ),
                  ),
              ],
            ),
        ],
      ),
    );
  }
}

/// Who has it and for how much, then what was guessed, the newest first.
class GuessChips extends StatelessWidget {
  const GuessChips({required this.board, required this.nameOf, super.key, this.column = false});

  final BoardView board;
  final String Function(String? userId) nameOf;

  /// One under the other, the last few alone.
  final bool column;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final chips = [
      for (final e in board.guessed.entries)
        _Chip(
          key: ValueKey('got-${e.key}'),
          name: nameOf(e.key),
          text: '\u2066+${e.value}\u2069',
          color: c.correct,
          icon: LammaIcons.check,
        ),
      for (final g in board.guesses.reversed) _Chip(name: nameOf(g.userId), text: g.text),
    ];
    if (column) {
      return Padding(
        padding: const EdgeInsets.only(top: LammaSpace.sm),
        child: Column(
          children: [
            for (final chip in chips.take(3))
              Padding(
                padding: const EdgeInsets.only(bottom: LammaSpace.xs),
                child: chip,
              ),
          ],
        ),
      );
    }
    return SizedBox(
      height: 32,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: chips.length,
        separatorBuilder: (_, _) => const SizedBox(width: LammaSpace.xs),
        itemBuilder: (_, i) => chips[i],
      ),
    );
  }
}

class _Chip extends StatelessWidget {
  const _Chip({required this.name, required this.text, super.key, this.color, this.icon});

  final String name;
  final String text;
  final Color? color;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Container(
      height: 32,
      padding: const EdgeInsets.symmetric(horizontal: LammaSpace.sm),
      decoration: ShapeDecoration(
        color: c.surface,
        shape: StadiumBorder(side: BorderSide(color: color ?? c.hairline)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 14, color: color),
            const SizedBox(width: LammaSpace.xs),
          ],
          Flexible(
            child: Text.rich(
              TextSpan(
                children: [
                  TextSpan(
                    text: '$name ',
                    style: TextStyle(color: c.textSecondary),
                  ),
                  TextSpan(
                    text: text,
                    style: TextStyle(color: color ?? c.textPrimary),
                  ),
                ],
              ),
              style: LammaType.labelLg,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ],
      ),
    );
  }
}

/// The field a guess is typed in. It keeps the keyboard up after a wrong one.
class GuessField extends ConsumerStatefulWidget {
  const GuessField({
    required this.round,
    required this.onSend,
    super.key,
    this.onType,
    this.autofocus = false,
  });

  /// The drawing it is for: another one starts on an empty field.
  final int round;

  /// What came of it: a status of the server, `ignored` when it was not sent (the name is taken
  /// already), `failed` when the reason is on screen, or the code of a call that failed.
  final Future<String> Function(String text) onSend;

  /// Every change of the text, while nothing was sent.
  final ValueChanged<String>? onType;
  final bool autofocus;

  @override
  ConsumerState<GuessField> createState() => _GuessFieldState();
}

class _GuessFieldState extends ConsumerState<GuessField> {
  final _text = TextEditingController();
  final _focus = FocusNode();
  final _shake = ShakeController();
  String _seen = '';
  bool _busy = false;
  bool _close = false;

  /// Send was pressed again while a guess was on its way.
  bool _again = false;

  @override
  void initState() {
    super.initState();
    _text.addListener(_onText);
  }

  @override
  void didUpdateWidget(GuessField old) {
    super.didUpdateWidget(old);
    if (old.round != widget.round) {
      _text.clear();
      _close = false;
      _again = false;
    }
  }

  @override
  void dispose() {
    _text.dispose();
    _focus.dispose();
    _shake.dispose();
    super.dispose();
  }

  void _onText() {
    // The cursor moves the controller too.
    if (_text.text == _seen) return;
    _seen = _text.text;
    if (_close) setState(() => _close = false);
    if (!_busy) widget.onType?.call(_seen);
  }

  Future<void> _send() async {
    final guess = _text.text.trim();
    if (guess.isEmpty) return;
    if (_busy) {
      _again = true;
      return;
    }
    _busy = true;
    final round = widget.round;
    final status = await widget.onSend(guess);
    _busy = false;
    if (!mounted || round != widget.round) return;
    // What was typed meanwhile is the next guess, and stays.
    final next = _text.text.trim() != guess;
    switch (status) {
      case 'wrong':
        if (!next) _text.clear();
        _shake.shake();
      case 'close' when !next:
        // It stays there: a letter or two is all it needs.
        setState(() => _close = true);
        ref.read(hapticsProvider).light();
      case 'refused':
        showToastShort(context, context.l10n.aflamGuessRefused);
      // It counted, or there is nothing left to guess: the board on screen says which.
      case 'right' || 'late' || 'not_allowed' || 'not_player' || 'not_your_turn':
        if (!next) _text.clear();
      case 'close' || 'ignored' || 'failed':
        break;
      case 'NOT_CONNECTED' || 'NOT_READY' || 'TIMEOUT':
        showToastShort(context, context.l10n.errorNetwork);
      case ErrorCodes.rateLimited:
        showToastShort(context, context.l10n.rateLimited);
      default:
        showToastShort(context, context.l10n.errorGeneric);
    }
    _focus.requestFocus();
    final again = _again;
    _again = false;
    if (!next) return;
    if (again) {
      await _send();
    } else {
      widget.onType?.call(_text.text);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Shake(
      controller: _shake,
      child: LammaTextField(
        label: _close ? l10n.drawClose : l10n.drawGuessHint,
        controller: _text,
        focusNode: _focus,
        autofocus: widget.autofocus,
        maxLength: 40,
        textInputAction: TextInputAction.send,
        onSubmitted: (_) => _send(),
        // The keyboard stays up: a guess is rarely the last one.
        onEditingComplete: _text.clearComposing,
        suffix: IconButton(
          tooltip: l10n.aflamGuessSend,
          onPressed: _send,
          icon: const Icon(LammaIcons.send),
        ),
      ),
    );
  }
}

/// The desk of the player who draws: the paper, the pens, and what the others are guessing.
class DrawerDesk extends ConsumerStatefulWidget {
  const DrawerDesk({
    required this.board,
    required this.nameOf,
    required this.onInk,
    required this.onTurn,
    super.key,
  });

  final BoardView board;
  final String Function(String? userId) nameOf;
  final Future<bool?> Function(Map<String, dynamic> op) onInk;
  final ValueChanged<String> onTurn;

  @override
  ConsumerState<DrawerDesk> createState() => _DrawerDeskState();
}

class _DrawerDeskState extends ConsumerState<DrawerDesk> {
  /// What was drawn before this screen opened, and everything since, before the server has it.
  late InkSheet _sheet = widget.board.ink;
  late int _line = _sheet.lines.fold(0, (a, l) => math.max(a, l.id));
  late final _sender = InkSender((op) => widget.onInk(op));
  int _color = 0;
  int _width = 1;

  @override
  void dispose() {
    _sender.close();
    super.dispose();
  }

  void _onPiece(InkLine piece) {
    setState(() => _sheet = _sheet.plus(piece));
    _sender.add(piece);
  }

  void _undo() {
    ref.read(hapticsProvider).tap();
    setState(() => _sheet = _sheet.undone());
    _sender.undo();
  }

  void _clear() {
    ref.read(hapticsProvider).tap();
    setState(() => _sheet = const InkSheet());
    _sender.clear();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final c = context.colors;
    final drawn = !_sheet.isEmpty;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: LammaSpace.gutter),
      child: Column(
        children: [
          Expanded(
            child: Center(
              child: Stack(
                alignment: Alignment.bottomCenter,
                children: [
                  InkPad(
                    sheet: _sheet,
                    color: _color,
                    // A thin rubber is no use to anyone.
                    width: _color == inkRubber ? inkWidths - 1 : _width,
                    nextId: () => ++_line,
                    onPiece: _onPiece,
                    semanticLabel: l10n.drawPaper,
                  ),
                  if (widget.board.canChange && !drawn)
                    Padding(
                      padding: const EdgeInsets.all(LammaSpace.md),
                      child: LammaButton(
                        key: const ValueKey('draw-change'),
                        label: l10n.drawAnotherWord,
                        icon: const Icon(LammaIcons.swap),
                        kind: LammaButtonKind.secondary,
                        size: LammaButtonSize.md,
                        expand: false,
                        onPressed: () => widget.onTurn('change'),
                      ),
                    ),
                ],
              ),
            ),
          ),
          const SizedBox(height: LammaSpace.sm),
          GuessChips(board: widget.board, nameOf: widget.nameOf),
          Row(
            children: [
              for (var i = 0; i < inkColors; i++)
                Expanded(
                  child: _Pen(
                    color: i,
                    selected: _color == i,
                    onTap: () => setState(() => _color = i),
                  ),
                ),
            ],
          ),
          Row(
            children: [
              for (var i = 0; i < inkWidths; i++)
                _Width(
                  width: i,
                  selected: _color != inkRubber && _width == i,
                  onTap: () => setState(() {
                    _width = i;
                    if (_color == inkRubber) _color = 0;
                  }),
                ),
              IconButton(
                tooltip: l10n.drawUndo,
                onPressed: drawn ? _undo : null,
                icon: const Icon(LammaIcons.undo),
              ),
              IconButton(
                tooltip: l10n.drawClear,
                onPressed: drawn ? _clear : null,
                icon: const Icon(LammaIcons.delete),
              ),
              Expanded(
                child: Align(
                  alignment: AlignmentDirectional.centerEnd,
                  child: FittedBox(
                    child: TextButton(
                      onPressed: () => widget.onTurn('skip'),
                      child: Text(
                        l10n.drawSkip,
                        style: LammaType.labelLg.copyWith(color: c.textSecondary),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _Pen extends StatelessWidget {
  const _Pen({required this.color, required this.selected, required this.onTap});

  final int color;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final l10n = context.l10n;
    final rubber = color == inkRubber;
    return Semantics(
      button: true,
      selected: selected,
      label: rubber ? l10n.drawRubber : l10n.drawPen(color + 1),
      excludeSemantics: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: SizedBox(
          height: 44,
          child: Center(
            child: AnimatedContainer(
              duration: context.motion.structure ? Motion.snappy : Duration.zero,
              width: selected ? 36 : 28,
              height: selected ? 36 : 28,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: inkColor(color),
                border: Border.all(
                  color: selected ? c.saffron : c.hairline,
                  width: selected ? 3 : 1.5,
                ),
              ),
              child: rubber
                  ? Icon(LammaIcons.eraser, size: 16, color: inkColor(0).withValues(alpha: 0.7))
                  : null,
            ),
          ),
        ),
      ),
    );
  }
}

class _Width extends StatelessWidget {
  const _Width({required this.width, required this.selected, required this.onTap});

  final int width;
  final bool selected;
  final VoidCallback onTap;

  static const _dots = [6.0, 11.0, 18.0];

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Semantics(
      button: true,
      selected: selected,
      label: context.l10n.drawWidth(width + 1),
      excludeSemantics: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: SizedBox.square(
          dimension: 44,
          child: Center(
            child: Container(
              width: 34,
              height: 34,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: selected ? c.saffron.withValues(alpha: 0.16) : null,
                border: selected ? Border.all(color: c.saffron, width: 2) : null,
              ),
              child: Container(
                width: _dots[width],
                height: _dots[width],
                decoration: BoxDecoration(shape: BoxShape.circle, color: c.textPrimary),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Draw and guess alone: a doodle that draws itself, and a field for its name.
class DoodleStage extends ConsumerStatefulWidget {
  const DoodleStage({
    required this.s,
    required this.onType,
    required this.onSend,
    required this.onPass,
    super.key,
  });

  final SoloBoard s;
  final ValueChanged<String> onType;
  final Future<BoardTap?> Function(String text) onSend;
  final VoidCallback onPass;

  @override
  ConsumerState<DoodleStage> createState() => _DoodleStageState();
}

class _DoodleStageState extends ConsumerState<DoodleStage> with SingleTickerProviderStateMixin {
  /// A doodle is whole well before its time is up, and the last of it is the last clue.
  static const _drawing = Duration(seconds: 7);

  late final _shown = AnimationController(vsync: this, duration: _drawing);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _draw());
  }

  @override
  void didUpdateWidget(DoodleStage old) {
    super.didUpdateWidget(old);
    if (old.s.board.round != widget.s.board.round) {
      _draw();
    } else if (!old.s.named && widget.s.named) {
      // All of it, beside its name.
      _shown.value = 1;
    }
  }

  void _draw() {
    if (!mounted) return;
    if (context.motion.structure) {
      _shown.forward(from: 0);
    } else {
      _shown.value = 1;
    }
  }

  @override
  void dispose() {
    _shown.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final s = widget.s;
    final doodle = s.doodle;
    if (doodle == null) return const SizedBox.shrink();
    final english = Localizations.localeOf(context).languageCode == 'en';
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: LammaSpace.gutter),
      child: LayoutBuilder(
        builder: (context, box) {
          final short = box.maxHeight < _shortUnder;
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                child: PaperBeside(
                  short: short,
                  paper: Stack(
                    children: [
                      Semantics(
                        image: true,
                        label: l10n.drawPaper,
                        child: DoodlePaper(lines: doodle.lines, side: s.doodleSide, shown: _shown),
                      ),
                      PositionedDirectional(
                        bottom: LammaSpace.xs,
                        start: LammaSpace.xs,
                        end: LammaSpace.xs,
                        child: Align(
                          alignment: AlignmentDirectional.centerStart,
                          child: MediaCredit(credit: s.credit),
                        ),
                      ),
                    ],
                  ),
                  beside: [
                    WordBoxes(
                      letters: doodle.letters[english ? 'en' : 'ar'] ?? const [],
                      known: s.named,
                    ),
                  ],
                ),
              ),
              const SizedBox(height: LammaSpace.sm),
              Row(
                children: [
                  Expanded(
                    child: GuessField(
                      round: s.board.round,
                      autofocus: true,
                      onType: widget.onType,
                      onSend: (text) async => (await widget.onSend(text))?.name ?? 'failed',
                    ),
                  ),
                  const SizedBox(width: LammaSpace.sm),
                  TextButton(
                    key: const ValueKey('draw-pass'),
                    onPressed: s.named ? null : widget.onPass,
                    child: Text(l10n.drawPass),
                  ),
                ],
              ),
            ],
          );
        },
      ),
    );
  }
}
