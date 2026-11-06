import 'package:dio/dio.dart';
import 'package:uuid/uuid.dart';

/// One `X-Request-Id` per request so support can match a client log line to
/// the server's.
class RequestIdInterceptor extends Interceptor {
  static const _uuid = Uuid();

  @override
  void onRequest(RequestOptions options, RequestInterceptorHandler handler) {
    options.headers.putIfAbsent('X-Request-Id', _uuid.v4);
    handler.next(options);
  }
}
