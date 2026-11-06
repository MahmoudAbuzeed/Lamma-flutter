import 'dart:developer' as developer;

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';

/// Debug-only request log. Never prints the Authorization header.
class LoggingInterceptor extends Interceptor {
  @override
  void onResponse(Response<dynamic> response, ResponseInterceptorHandler handler) {
    if (kDebugMode) {
      final o = response.requestOptions;
      developer.log(
        '${o.method} ${o.path} → ${response.statusCode} [${o.headers['X-Request-Id']}]',
        name: 'api',
      );
    }
    handler.next(response);
  }

  @override
  void onError(DioException err, ErrorInterceptorHandler handler) {
    if (kDebugMode) {
      final o = err.requestOptions;
      developer.log(
        '${o.method} ${o.path} ✗ ${err.response?.statusCode ?? err.type} ${err.response?.data is Map ? (err.response!.data as Map)['code'] : ''} [${o.headers['X-Request-Id']}]',
        name: 'api',
      );
    }
    handler.next(err);
  }
}
