import 'dart:async';

import 'package:lamma/core/socket/ack.dart';
import 'package:lamma/core/socket/game_event.dart';
import 'package:lamma/core/socket/game_socket.dart';

typedef AckFor = Ack<Map<String, dynamic>> Function(Map<String, dynamic> payload);

/// A socket that records what the app emits, answers acks from [acks] and
/// lets a test push server events with [push]. Never connects.
class FakeGameSocket extends GameSocket {
  FakeGameSocket() : super(tokenProvider: () => 't', url: 'ws://test/game');

  final _events = StreamController<GameEvent>.broadcast();
  final sent = <(String, Map<String, dynamic>)>[];
  final acks = <String, AckFor>{};

  /// Answers that take their time, for what happens while one is waited for.
  final slowAcks =
      <String, Future<Ack<Map<String, dynamic>>> Function(Map<String, dynamic> payload)>{};

  @override
  Stream<GameEvent> get events => _events.stream;

  @override
  Future<Ack<Map<String, dynamic>>> emitAck(
    String event,
    Map<String, dynamic> payload, {
    Duration timeout = const Duration(seconds: 8),
  }) async {
    sent.add((event, payload));
    if (slowAcks[event] case final slow?) return await slow(payload);
    final ack = acks[event];
    return ack == null ? const AckOk(<String, dynamic>{'ok': true}) : ack(payload);
  }

  @override
  void emit(String event, Map<String, dynamic> payload) => sent.add((event, payload));

  /// Delivers a server event; await [flush] before reading state.
  void push(String name, Map<String, dynamic> data) => _events.add(parseGameEvent(name, data));

  Iterable<Map<String, dynamic>> payloadsOf(String event) =>
      sent.where((s) => s.$1 == event).map((s) => s.$2);

  Future<void> closeEvents() => _events.close();
}

Future<void> flush() => Future<void>.delayed(Duration.zero);
