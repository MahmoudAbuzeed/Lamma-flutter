import 'dart:async';
import 'dart:math' as math;

import '../domain/ink.dart';

/// Sends a drawing as it is made. What the finger adds while one piece is on its way goes in
/// the next, so a slow network draws in longer steps and nothing is lost or out of order.
class InkSender {
  InkSender(this.send, {this.every = const Duration(milliseconds: 110)});

  /// Sends one op and says what came of it: true once the server has it, false to send it
  /// again, null when this drawing takes no more.
  final Future<bool?> Function(Map<String, dynamic> op) send;
  final Duration every;

  /// The server's limits for one op.
  static const int _linesAtOnce = 8;
  static const int _numbersAtOnce = 600;
  static const int _tries = 6;

  final _queue = <Object>[];
  Timer? _timer;
  bool _sending = false;
  bool _closed = false;
  int _failed = 0;

  void add(InkLine piece) {
    final last = _queue.lastOrNull;
    if (last is InkLine && last.id == piece.id) {
      _queue.last = last.longer(piece.points);
    } else {
      _queue.add(piece);
    }
    _arm();
  }

  void undo() => _command('undo');
  void clear() => _command('clear');

  void _command(String name) {
    _queue.add(name);
    _arm();
  }

  void _arm() {
    if (_closed || _sending || _timer != null) return;
    _timer = Timer(every, () {
      _timer = null;
      unawaited(_flush());
    });
  }

  /// The next op: as many lines as one may hold, up to an undo or a wipe.
  Map<String, dynamic> _take() {
    final first = _queue.first;
    if (first is String) {
      _queue.removeAt(0);
      return {first: true};
    }
    final lines = <InkLine>[];
    var room = _numbersAtOnce;
    while (_queue.isNotEmpty && lines.length < _linesAtOnce && room >= 2) {
      final line = _queue.first;
      if (line is! InkLine) break;
      final n = math.min(line.points.length, room);
      lines.add(
        n == line.points.length
            ? line
            : InkLine(
                id: line.id,
                color: line.color,
                width: line.width,
                points: line.points.sublist(0, n),
              ),
      );
      room -= n;
      if (n == line.points.length) {
        _queue.removeAt(0);
      } else {
        _queue.first = InkLine(
          id: line.id,
          color: line.color,
          width: line.width,
          points: line.points.sublist(n),
        );
      }
    }
    return {
      'lines': [for (final l in lines) l.toJson()],
    };
  }

  Future<void> _flush() async {
    if (_closed || _sending || _queue.isEmpty) return;
    _sending = true;
    final op = _take();
    bool? sent = false;
    while (!_closed && sent == false && _failed < _tries) {
      try {
        sent = await send(op);
      } catch (_) {
        sent = false;
      }
      if (sent == false) {
        _failed++;
        await Future<void>.delayed(every * (_failed + 1));
      }
    }
    _failed = 0;
    _sending = false;
    // A piece that could not be sent leaves a gap; the rest of the drawing still goes.
    if (sent == null) {
      close();
    } else if (_queue.isNotEmpty) {
      _arm();
    }
  }

  void close() {
    _closed = true;
    _timer?.cancel();
    _timer = null;
    _queue.clear();
  }
}
