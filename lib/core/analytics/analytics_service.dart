import 'dart:async';
import 'dart:convert';

import 'package:uuid/uuid.dart';

import '../network/api_client.dart';
import '../network/api_exception.dart';
import '../storage/prefs.dart';

/// Batches product events to `POST /analytics/events` (max 50 per call).
/// Flushes at 50 queued, every 20 s, on pause and on sign-out; unsent events
/// survive a kill through prefs.
class AnalyticsService {
  AnalyticsService({required this._api, required this._prefs, bool Function()? canSend})
    : _canSend = canSend ?? (() => true) {
    _queue.addAll(_prefs.analyticsQueue.map((e) => jsonDecode(e) as Map<String, dynamic>));
    _timer = Timer.periodic(const Duration(seconds: 20), (_) => flush());
  }

  final ApiClient _api;
  final Prefs _prefs;
  final bool Function() _canSend;
  final List<Map<String, dynamic>> _queue = [];
  final String sessionId = const Uuid().v4();
  Timer? _timer;
  bool _flushing = false;

  static const _batch = 50;

  void track(String name, {Map<String, dynamic>? props}) {
    _queue.add({
      'name': name,
      if (props != null && props.isNotEmpty) 'props': props,
      'ts': DateTime.now().millisecondsSinceEpoch,
      'sessionId': sessionId,
    });
    if (_queue.length >= _batch) unawaited(flush());
  }

  void screenView(String screen) => track('screen_view', props: {'screen': screen});

  Future<void> flush() async {
    if (_flushing || _queue.isEmpty || !_canSend()) return;
    _flushing = true;
    try {
      while (_queue.isNotEmpty) {
        final chunk = _queue.take(_batch).toList();
        try {
          await _api.post('/analytics/events', data: {'events': chunk}, parse: (_) {});
          _queue.removeRange(0, chunk.length);
        } on ApiHttpError catch (e) {
          // A rejected batch is dropped; the server already logged why.
          if (e.statusCode >= 400 && e.statusCode < 500) _queue.removeRange(0, chunk.length);
          break;
        } on ApiException {
          break;
        }
      }
    } finally {
      _flushing = false;
    }
  }

  Future<void> persist() => _prefs.setAnalyticsQueue(_queue.map(jsonEncode).toList());

  void dispose() {
    _timer?.cancel();
  }
}
