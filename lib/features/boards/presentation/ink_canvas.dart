import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../core/theme/theme.dart';
import '../domain/ink.dart';

/// The colours of the pens, by number, and the rubber last. They are ink on white paper in
/// every theme, so a drawing looks the same on every phone.
Color inkColor(int i) => LammaInk.pens[i.clamp(0, inkColors - 1)];

/// How wide each pen draws, in steps of the sheet.
const List<double> inkWidthOf = [8, 18, 42];

/// A line never changes once made, so its path is worked out once.
final Expando<Path> _paths = Expando<Path>();

Path _pathOf(InkLine line) => _paths[line] ??= _smooth(line.points);

/// Through the middle of each step, so a fast finger leaves a curve and not corners.
Path _smooth(List<int> p) {
  final path = Path()..moveTo(p[0].toDouble(), p[1].toDouble());
  if (p.length == 2) return path..lineTo(p[0] + 0.1, p[1].toDouble());
  for (var i = 2; i + 3 < p.length; i += 2) {
    path.quadraticBezierTo(
      p[i].toDouble(),
      p[i + 1].toDouble(),
      (p[i] + p[i + 2]) / 2,
      (p[i + 1] + p[i + 3]) / 2,
    );
  }
  return path..lineTo(p[p.length - 2].toDouble(), p[p.length - 1].toDouble());
}

/// The sheet of paper with a drawing on it.
class InkPaper extends StatelessWidget {
  const InkPaper({required this.sheet, super.key, this.semanticLabel});

  final InkSheet sheet;
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) => Semantics(
    label: semanticLabel,
    image: semanticLabel != null,
    child: _Paper(
      child: CustomPaint(painter: _InkPainter(sheet), size: Size.infinite),
    ),
  );
}

class _Paper extends StatelessWidget {
  const _Paper({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => AspectRatio(
    aspectRatio: 1,
    child: DecoratedBox(
      decoration: BoxDecoration(
        color: inkColor(inkRubber),
        borderRadius: BorderRadius.circular(LammaRadius.lg),
        border: Border.all(color: context.colors.hairline, width: 1.5),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(LammaRadius.lg),
        child: RepaintBoundary(child: child),
      ),
    ),
  );
}

class _InkPainter extends CustomPainter {
  const _InkPainter(this.sheet);

  final InkSheet sheet;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / inkSide, size.height / inkSide);
    final pen = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    for (final line in sheet.lines) {
      pen
        ..color = inkColor(line.color)
        ..strokeWidth = inkWidthOf[line.width];
      canvas.drawPath(_pathOf(line), pen);
    }
  }

  @override
  bool shouldRepaint(_InkPainter old) => !identical(old.sheet, sheet);
}

/// The sheet the player draws on. [onPiece] gets each new piece of a line as it is drawn.
class InkPad extends StatefulWidget {
  const InkPad({
    required this.sheet,
    required this.color,
    required this.width,
    required this.nextId,
    required this.onPiece,
    super.key,
    this.semanticLabel,
  });

  final InkSheet sheet;
  final int color;
  final int width;

  /// The number of the line about to begin.
  final int Function() nextId;
  final ValueChanged<InkLine> onPiece;
  final String? semanticLabel;

  @override
  State<InkPad> createState() => _InkPadState();
}

class _InkPadState extends State<InkPad> {
  /// Two points nearer than this are one.
  static const double _step = 6;

  int? _pointer;
  int _line = 0;
  Offset _last = Offset.zero;

  Offset _onSheet(Offset at, Size size) => Offset(
    (at.dx / size.width * inkSide).clamp(0, inkSide).roundToDouble(),
    (at.dy / size.height * inkSide).clamp(0, inkSide).roundToDouble(),
  );

  void _add(Offset at) {
    _last = at;
    widget.onPiece(
      InkLine(
        id: _line,
        color: widget.color,
        width: widget.width,
        points: [at.dx.toInt(), at.dy.toInt()],
      ),
    );
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final side = math.min(box.maxWidth, box.maxHeight);
      final size = Size.square(side);
      return GestureDetector(
        // The page under the sheet never scrolls or goes back while a line is drawn.
        onHorizontalDragStart: (_) {},
        onVerticalDragStart: (_) {},
        child: Listener(
          behavior: HitTestBehavior.opaque,
          onPointerDown: (e) {
            if (_pointer != null) return;
            _pointer = e.pointer;
            _line = widget.nextId();
            _add(_onSheet(e.localPosition, size));
          },
          onPointerMove: (e) {
            if (e.pointer != _pointer) return;
            final at = _onSheet(e.localPosition, size);
            if ((at - _last).distance >= _step) _add(at);
          },
          onPointerUp: (e) {
            if (e.pointer == _pointer) _pointer = null;
          },
          onPointerCancel: (e) {
            if (e.pointer == _pointer) _pointer = null;
          },
          child: InkPaper(sheet: widget.sheet, semanticLabel: widget.semanticLabel),
        ),
      );
    },
  );
}

/// A doodle that draws itself, line after line, at one speed.
class DoodlePaper extends StatelessWidget {
  const DoodlePaper({
    required this.lines,
    required this.side,
    required this.shown,
    super.key,
    this.stroke = 4.2,
  });

  /// x, y, x, y… of each line, on a square of [side].
  final List<List<int>> lines;
  final int side;

  /// How much of it is there, 0 to 1.
  final Animation<double> shown;

  /// How wide the pen is, in steps of [side].
  final double stroke;

  @override
  Widget build(BuildContext context) => _Paper(
    child: CustomPaint(painter: _DoodlePainter(lines, side, stroke, shown), size: Size.infinite),
  );
}

class _DoodlePainter extends CustomPainter {
  _DoodlePainter(this.lines, this.side, this.stroke, this.shown) : super(repaint: shown);

  final List<List<int>> lines;
  final int side;
  final double stroke;
  final Animation<double> shown;

  late final List<Path> _all = [
    for (final l in lines)
      if (l.length >= 2) _smooth(l),
  ];
  late final List<double> _lengths = [
    for (final p in _all) p.computeMetrics().fold(0, (a, m) => a + m.length),
  ];
  late final double _total = _lengths.fold(0, (a, b) => a + b);

  @override
  void paint(Canvas canvas, Size size) {
    const margin = 0.08;
    final k = size.width * (1 - margin * 2) / side;
    canvas
      ..translate(size.width * margin, size.height * margin)
      ..scale(k);
    final pen = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..color = inkColor(0)
      ..strokeWidth = stroke;
    var left = _total * shown.value;
    for (final (i, path) in _all.indexed) {
      if (left <= 0) return;
      if (left >= _lengths[i]) {
        canvas.drawPath(path, pen);
      } else {
        var of = left;
        for (final m in path.computeMetrics()) {
          if (of <= 0) break;
          canvas.drawPath(m.extractPath(0, math.min(of, m.length)), pen);
          of -= m.length;
        }
      }
      left -= _lengths[i];
    }
  }

  @override
  bool shouldRepaint(_DoodlePainter old) => !identical(old.lines, lines) || old.shown != shown;
}
