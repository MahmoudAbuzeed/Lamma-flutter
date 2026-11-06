/// Drops match events that arrive out of order or twice. One instance per
/// match; reset from a snapshot after `room:join` or `match:resync`.
class SeqFilter {
  final Map<String, int> _last = {};

  /// Returns true when the event should be applied.
  bool accept(String matchId, int? seq) {
    if (seq == null) return true;
    final last = _last[matchId];
    if (last != null && seq <= last) return false;
    _last[matchId] = seq;
    return true;
  }

  void reset(String matchId, int seq) => _last[matchId] = seq;

  void forget(String matchId) => _last.remove(matchId);

  int? lastSeq(String matchId) => _last[matchId];
}
