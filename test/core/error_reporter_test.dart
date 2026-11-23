import 'package:flutter_test/flutter_test.dart';
import 'package:lamma/core/errors/error_reporter.dart';

void main() {
  late List<({String name, Map<String, dynamic>? props})> sent;
  late ErrorReporter reporter;

  setUp(() {
    sent = [];
    reporter = ErrorReporter(
      (name, {props}) => sent.add((name: name, props: props)),
      maxPerSession: 3,
    );
  });

  StackTrace stackAt(String frame) => StackTrace.fromString('$frame\n#1 main (test.dart:1)');

  test('reports the type, message, source and leading frames', () {
    reporter.record(
      StateError('no element'),
      StackTrace.fromString(List.generate(20, (i) => '#$i frame$i').join('\n')),
      source: 'zone',
    );
    final event = sent.single;
    expect(event.name, 'app_error');
    expect(event.props, {
      'type': 'StateError',
      'message': 'Bad state: no element',
      'source': 'zone',
      'stack': List.generate(8, (i) => '#$i frame$i'),
    });
  });

  test('the same error at the same place is reported once', () {
    for (var i = 0; i < 5; i++) {
      reporter.record(StateError('x'), stackAt('#0 a (a.dart:1)'), source: 'flutter');
    }
    expect(sent, hasLength(1));
  });

  test('the same type at another place is a different error', () {
    reporter
      ..record(StateError('x'), stackAt('#0 a (a.dart:1)'), source: 'flutter')
      ..record(StateError('x'), stackAt('#0 b (b.dart:9)'), source: 'flutter');
    expect(sent, hasLength(2));
  });

  test('stops at the session cap', () {
    for (var i = 0; i < 10; i++) {
      reporter.record(StateError('x'), stackAt('#0 f$i (f.dart:$i)'), source: 'platform');
    }
    expect(sent, hasLength(3));
  });

  test('a long message is cut and a missing stack is left out', () {
    reporter.record(Exception('y' * 1000), null, source: 'zone');
    final props = sent.single.props!;
    expect((props['message'] as String).length, 300);
    expect(props.containsKey('stack'), isFalse);
  });
}
