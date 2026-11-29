import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../providers/core_providers.dart';

part 'error_reporter.g.dart';

/// Turns uncaught errors into `app_error` analytics events, so a build in
/// players' hands still says what broke. Code that catches an error it did
/// not expect reports it here too, with its own [record] source.
///
/// Reports are capped per session and one per distinct error, because a
/// broken frame can throw sixty times a second.
class ErrorReporter {
  ErrorReporter(this._track, {this.maxPerSession = 20});

  final void Function(String name, {Map<String, dynamic>? props}) _track;
  final int maxPerSession;
  final Set<String> _seen = {};

  static const _maxMessage = 300;
  static const _maxFrames = 8;

  /// [source] is where it surfaced: `flutter`, `platform` or `zone` when
  /// uncaught, the feature's name (`voice`) when caught.
  void record(Object error, StackTrace? stack, {required String source}) {
    if (_seen.length >= maxPerSession) return;
    final frames = _frames(stack);
    final type = error.runtimeType.toString();
    if (!_seen.add('$type|${frames.isEmpty ? error : frames.first}')) return;
    final message = error.toString();
    _track(
      'app_error',
      props: {
        'type': type,
        'message': message.length > _maxMessage ? message.substring(0, _maxMessage) : message,
        'source': source,
        if (frames.isNotEmpty) 'stack': frames,
      },
    );
  }

  static List<String> _frames(StackTrace? stack) {
    if (stack == null) return const [];
    return stack
        .toString()
        .split('\n')
        .map((line) => line.trim())
        .where((line) => line.isNotEmpty)
        .take(_maxFrames)
        .toList();
  }
}

/// The one reporter: bootstrap routes uncaught errors to it as well.
@Riverpod(keepAlive: true)
ErrorReporter errorReporter(Ref ref) => ErrorReporter(ref.watch(analyticsProvider).track);
