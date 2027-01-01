/// Drawings of «ارسم وخمّن», on a square sheet of [inkSide] steps a side (contracts 0.46.0).
library;

const int inkSide = 1000;

/// The colours and widths a line can have, by number: the screen gives each its own look.
/// The last colour is the rubber, which draws in the paper's own.
const int inkColors = 8;
const int inkRubber = inkColors - 1;
const int inkWidths = 3;

/// One line of a drawing, never changed once made: a longer one is a new one.
class InkLine {
  const InkLine({required this.id, required this.color, required this.width, required this.points});

  factory InkLine.fromJson(Map<String, dynamic> j) => InkLine(
    id: (j['id'] as num?)?.toInt() ?? 0,
    color: ((j['c'] as num?)?.toInt() ?? 0).clamp(0, inkColors - 1),
    width: ((j['w'] as num?)?.toInt() ?? 0).clamp(0, inkWidths - 1),
    points: [for (final v in j['p'] as List<dynamic>? ?? const []) (v as num).toInt()],
  );

  final int id;
  final int color;
  final int width;

  /// x, y, x, y…
  final List<int> points;

  InkLine longer(List<int> more) =>
      InkLine(id: id, color: color, width: width, points: [...points, ...more]);

  Map<String, dynamic> toJson() => {'id': id, 'c': color, 'w': width, 'p': points};
}

/// A drawing as it stands. Two sheets are the same only when they are one object, so a
/// comparison costs nothing however much is on them.
class InkSheet {
  const InkSheet([this.lines = const []]);

  final List<InkLine> lines;

  bool get isEmpty => lines.isEmpty;

  /// The sheet after one op of `match:drawn`: more of the last line or new ones, the last
  /// line taken back, or everything wiped.
  InkSheet after(Map<String, dynamic> op) {
    if (op['clear'] == true) return const InkSheet();
    if (op['undo'] == true) return undone();
    final more = op['lines'];
    if (more is! List<dynamic>) return this;
    var sheet = this;
    for (final l in more) {
      sheet = sheet.plus(InkLine.fromJson(Map<String, dynamic>.from(l as Map)));
    }
    return sheet;
  }

  /// A piece with the last line's id goes on with it.
  InkSheet plus(InkLine piece) {
    if (piece.points.length < 2) return this;
    final last = lines.lastOrNull;
    return last != null && last.id == piece.id
        ? InkSheet([...lines.take(lines.length - 1), last.longer(piece.points)])
        : InkSheet([...lines, piece]);
  }

  InkSheet undone() => lines.isEmpty ? this : InkSheet(lines.sublist(0, lines.length - 1));
}
