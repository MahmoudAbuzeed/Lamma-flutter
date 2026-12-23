import 'dart:async';
import 'dart:developer' as developer;
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:socket_io_client/socket_io_client.dart' as io;

import '../config/env.dart';
import 'ack.dart';
import 'game_event.dart';
import 'seq_filter.dart';
import 'socket_state.dart';

/// The one Socket.IO connection to `/game`.
///
/// - websocket transport only, access JWT in `auth.token`;
/// - nothing is emitted before `hello` (the connect ack arrives before auth);
/// - every emit awaits an ack and returns an [Ack], never throws;
/// - match events are filtered by `seq`;
/// - on every (re)connect the current room is re-joined and its snapshot applied.
class GameSocket {
  GameSocket({required this.tokenProvider, String? url}) : _url = url ?? '${Env.socketUrl}/game';

  final String? Function() tokenProvider;
  final String _url;

  io.Socket? _socket;
  Completer<void> _ready = Completer<void>();
  final _state = ValueNotifier<SocketState>(const SocketDisconnected());
  final _events = StreamController<GameEvent>.broadcast();
  final seq = SeqFilter();
  int _clockOffsetMs = 0;
  Timer? _restartTimer;

  /// Room the user is in; re-joined on reconnect.
  String? currentRoomId;

  /// Called after a reconnect with the fresh `room:join` ack so the match
  /// screen can apply the snapshot.
  void Function(Map<String, dynamic> ack)? onRejoined;

  /// Called with the server's code when it refuses that rejoin: the room is
  /// gone, or the user is no longer in it. A join that never reached the
  /// server is not one, and is tried again at the next reconnect.
  void Function(String code)? onRejoinRefused;

  /// The room a moderator watches unseen (`mod:watch`); watched again on reconnect.
  String? watchingRoomId;

  /// Called after a reconnect with the fresh `mod:watch` ack.
  void Function(Map<String, dynamic> ack)? onRewatched;

  ValueListenable<SocketState> get state => _state;
  Stream<GameEvent> get events => _events.stream;
  Stream<T> on<T extends GameEvent>() => events.where((e) => e is T).cast<T>();

  /// `serverNow - localNow` measured at hello; add it to local time to compare
  /// with `endsAt` from the server.
  int get clockOffsetMs => _clockOffsetMs;
  DateTime get serverNow => DateTime.now().add(Duration(milliseconds: _clockOffsetMs));

  bool get isConnected => _state.value.isConnected;

  void connect() {
    final token = tokenProvider();
    if (token == null) return;
    _disposeSocket();
    _ready = Completer<void>();
    _state.value = const SocketConnecting();
    final socket = io.io(
      _url,
      io.OptionBuilder()
          .setTransports(['websocket'])
          .setAuth({'token': token})
          .disableAutoConnect()
          .enableForceNew()
          .enableReconnection()
          .setReconnectionDelay(500)
          .setReconnectionDelayMax(10000)
          .setRandomizationFactor(0.5)
          .build(),
    );
    socket
      ..onConnect((_) => _log('connected'))
      ..onDisconnect((reason) {
        _log('disconnected: $reason');
        if (!_ready.isCompleted) {
          _ready = Completer<void>();
        } else {
          _ready = Completer<void>();
        }
        if (_state.value is! SocketFailed) _state.value = const SocketDisconnected();
      })
      ..onConnectError((e) => _log('connect_error: $e'))
      ..onReconnectAttempt((_) {
        // The token may have rotated while we were away.
        final fresh = tokenProvider();
        if (fresh != null) socket.auth = {'token': fresh};
        _state.value = const SocketConnecting();
      })
      ..onAny((event, data) => _handle(event, data));
    _socket = socket;
    socket.connect();
  }

  void _handle(String name, dynamic data) {
    final event = parseGameEvent(name, data);
    switch (event) {
      case HelloEvent():
        final hello = Hello.fromJson(event.data);
        _clockOffsetMs = hello.serverNow - DateTime.now().millisecondsSinceEpoch;
        _state.value = SocketConnected(hello);
        if (!_ready.isCompleted) _ready.complete();
        _log(
          'hello userId=${hello.userId} recovered=${hello.recovered} offset=${_clockOffsetMs}ms',
        );
        unawaited(rejoin());
      case SocketErrorEvent():
        _log('error ${event.code}: ${event.message} (${event.reason})');
        _state.value = SocketFailed(
          code: event.code,
          reason: event.reason,
          banReason: event.banReason,
        );
      case ServerRestartEvent():
        _scheduleRestart(event.inSeconds);
      case MatchEvent():
        final id = event.matchId;
        if (id != null && !seq.accept(id, event.seq)) return;
      default:
        break;
    }
    _events.add(event);
  }

  /// Joins again what the user was in before the connection dropped.
  @visibleForTesting
  Future<void> rejoin() async {
    final watching = watchingRoomId;
    if (watching != null) {
      final ack = await emitAck('mod:watch', {'roomId': watching});
      if (ack is AckOk<Map<String, dynamic>>) onRewatched?.call(ack.data);
    }
    final roomId = currentRoomId;
    if (roomId == null) return;
    final ack = await emitAck('room:join', {'roomId': roomId});
    switch (ack) {
      case AckOk(:final data):
        final match = data['match'];
        if (match is Map<String, dynamic>) {
          final matchId = match['matchId'] as String? ?? match['id'] as String?;
          // Events are numbered by `seq`; `phaseSeq` only counts phases.
          final last = ((match['seq'] ?? match['phaseSeq']) as num?)?.toInt();
          if (matchId != null && last != null) seq.reset(matchId, last);
        }
        onRejoined?.call(data);
      case AckErr(:final code):
        if (!_unsent.contains(code) && currentRoomId == roomId) onRejoinRefused?.call(code);
    }
  }

  /// What [emitAck] answers itself when the server never did.
  static const _unsent = {'NOT_CONNECTED', 'NOT_READY', 'TIMEOUT'};

  void _scheduleRestart(int inSeconds) {
    _restartTimer?.cancel();
    final jitter = math.Random().nextInt(2000);
    _restartTimer = Timer(Duration(seconds: inSeconds, milliseconds: jitter), () {
      _log('server restart: reconnecting');
      _socket?.disconnect();
      _socket?.connect();
    });
  }

  /// Emits [event] once the connection is authenticated and resolves with the
  /// ack. A missing ack after [timeout] is reported as `TIMEOUT`.
  Future<Ack<Map<String, dynamic>>> emitAck(
    String event,
    Map<String, dynamic> payload, {
    Duration timeout = const Duration(seconds: 8),
  }) async {
    final socket = _socket;
    if (socket == null) return const AckErr(code: 'NOT_CONNECTED', message: '');
    try {
      await _ready.future.timeout(const Duration(seconds: 10));
    } on TimeoutException {
      return const AckErr(code: 'NOT_READY', message: '');
    }
    final completer = Completer<Ack<Map<String, dynamic>>>();
    socket.emitWithAck(
      event,
      payload,
      ack: (dynamic res) {
        if (completer.isCompleted) return;
        final map = res is Map ? Map<String, dynamic>.from(res) : <String, dynamic>{};
        if (map['ok'] == true) {
          completer.complete(AckOk(map));
        } else {
          completer.complete(AckErr.fromJson(map));
        }
      },
    );
    try {
      return await completer.future.timeout(timeout);
    } on TimeoutException {
      return const AckErr(code: 'TIMEOUT', message: '');
    }
  }

  /// Fire-and-forget emit for UI mirrors (`media:state`, `room:ping`).
  void emit(String event, Map<String, dynamic> payload) => _socket?.emit(event, payload);

  /// Measures RTT and tells the server so it credits up to 150 ms on answers.
  Future<int?> ping() async {
    final t = DateTime.now().millisecondsSinceEpoch;
    final ack = await emitAck('room:ping', {'t': t});
    if (ack is! AckOk) return null;
    final rtt = DateTime.now().millisecondsSinceEpoch - t;
    emit('room:ping', {'t': t, 'rtt': rtt});
    return rtt;
  }

  /// Reconnects with the current token (after a locale change, which the
  /// server reads once per connection).
  void reconnect() {
    connect();
  }

  void _disposeSocket() {
    _restartTimer?.cancel();
    final s = _socket;
    _socket = null;
    if (s != null) {
      s.dispose();
    }
  }

  void dispose() {
    _disposeSocket();
    _state.value = const SocketDisconnected();
    _events.close();
    _state.dispose();
  }

  void _log(String msg) {
    if (kDebugMode) developer.log(msg, name: 'socket');
  }
}
