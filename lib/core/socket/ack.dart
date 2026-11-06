/// Result of a client → server emit. Never throws.
sealed class Ack<T> {
  const Ack();

  bool get ok => this is AckOk<T>;

  T? get dataOrNull => switch (this) {
    AckOk<T>(:final data) => data,
    _ => null,
  };

  AckErr<T>? get errorOrNull => this is AckErr<T> ? this as AckErr<T> : null;
}

class AckOk<T> extends Ack<T> {
  const AckOk(this.data);

  final T data;
}

class AckErr<T> extends Ack<T> {
  const AckErr({required this.code, required this.message, this.params, this.details, this.errors});

  factory AckErr.fromJson(Map<String, dynamic>? json) {
    final error = json?['error'];
    if (error is Map<String, dynamic>) {
      return AckErr(
        code: error['code'] as String? ?? 'UNKNOWN',
        message: error['message'] as String? ?? '',
        params: error['params'] as Map<String, dynamic>?,
        details: error['details'] as List<dynamic>?,
        errors: error['errors'] as List<dynamic>?,
      );
    }
    return const AckErr(code: 'UNKNOWN', message: '');
  }

  final String code;
  final String message;
  final Map<String, dynamic>? params;
  final List<dynamic>? details;
  final List<dynamic>? errors;

  @override
  String toString() => 'AckErr($code: $message)';
}
