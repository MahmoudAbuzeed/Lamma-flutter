/// `hello { userId, serverNow, recovered }`, the first thing the server sends.
class Hello {
  const Hello({required this.userId, required this.serverNow, required this.recovered});

  factory Hello.fromJson(Map<String, dynamic> json) => Hello(
    userId: json['userId'] as String? ?? '',
    serverNow: (json['serverNow'] as num?)?.toInt() ?? DateTime.now().millisecondsSinceEpoch,
    recovered: json['recovered'] == true,
  );

  final String userId;

  /// Server clock in epoch milliseconds at hello time.
  final int serverNow;
  final bool recovered;
}

sealed class SocketState {
  const SocketState();

  bool get isConnected => this is SocketConnected;
}

class SocketDisconnected extends SocketState {
  const SocketDisconnected();
}

class SocketConnecting extends SocketState {
  const SocketConnecting();
}

class SocketConnected extends SocketState {
  const SocketConnected(this.hello);

  final Hello hello;
}

class SocketFailed extends SocketState {
  const SocketFailed({required this.code, this.reason});

  final String code;

  /// English cause from the server's `error` event (`refresh token`,
  /// `session signed out`, …).
  final String? reason;
}
