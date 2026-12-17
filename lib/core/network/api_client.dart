import 'dart:io';

import 'package:dio/dio.dart';

import '../config/env.dart';
import 'api_exception.dart';
import 'error_envelope.dart';
import 'interceptors/auth_interceptor.dart';
import 'interceptors/locale_interceptor.dart';
import 'interceptors/logging_interceptor.dart';
import 'interceptors/request_id_interceptor.dart';
import 'interceptors/retry_after_interceptor.dart';

typedef JsonMap = Map<String, dynamic>;

BaseOptions _baseOptions(String? baseUrl) => BaseOptions(
  baseUrl: baseUrl ?? Env.apiUrl,
  connectTimeout: const Duration(seconds: 10),
  receiveTimeout: const Duration(seconds: 20),
  sendTimeout: const Duration(seconds: 20),
  contentType: Headers.jsonContentType,
  responseType: ResponseType.json,
  headers: {'Accept': 'application/json'},
);

/// Dio for `POST /auth/refresh`. It is built apart from [ApiClient] because
/// the client's auth interceptor itself waits on the refresh.
Dio buildRefreshDio({String? baseUrl}) =>
    Dio(_baseOptions(baseUrl))..interceptors.addAll([RequestIdInterceptor(), LoggingInterceptor()]);

/// Thin wrapper around Dio that only ever throws [ApiException].
class ApiClient {
  ApiClient({
    required String Function() wireLocale,
    required String? Function() accessToken,
    required Future<String?> Function() refresh,
    required void Function() onSessionExpired,
    void Function(String? banReason)? onAccountBlocked,
    String? baseUrl,
  }) {
    final base = _baseOptions(baseUrl);
    _bare = Dio(base)
      ..interceptors.addAll([
        RequestIdInterceptor(),
        LocaleInterceptor(wireLocale),
        LoggingInterceptor(),
      ]);
    _dio = Dio(base)
      ..interceptors.addAll([
        RequestIdInterceptor(),
        LocaleInterceptor(wireLocale),
        AuthInterceptor(
          accessToken: accessToken,
          refresh: refresh,
          onSessionExpired: onSessionExpired,
          onAccountBlocked: onAccountBlocked,
          retryClient: _bare,
        ),
        RetryAfterInterceptor(retryClient: _bare),
        LoggingInterceptor(),
      ]);
  }

  late final Dio _dio;
  late final Dio _bare;

  /// Dio without auth handling, for auth retries and raw uploads.
  Dio get bare => _bare;

  Future<T> get<T>(
    String path, {
    required T Function(dynamic json) parse,
    Map<String, dynamic>? query,
    CancelToken? cancel,
    bool auth = true,
  }) => _run(
    path,
    () => _dio.get<dynamic>(
      path,
      queryParameters: _clean(query),
      cancelToken: cancel,
      options: _opts(auth),
    ),
    parse,
  );

  Future<T> post<T>(
    String path, {
    required T Function(dynamic json) parse,
    Object? data,
    Map<String, dynamic>? query,
    CancelToken? cancel,
    bool auth = true,
    bool retryable = false,
  }) => _run(
    path,
    () => _dio.post<dynamic>(
      path,
      data: data,
      queryParameters: _clean(query),
      cancelToken: cancel,
      options: _opts(auth, retryable: retryable),
    ),
    parse,
  );

  Future<T> put<T>(
    String path, {
    required T Function(dynamic json) parse,
    Object? data,
    bool auth = true,
  }) => _run(path, () => _dio.put<dynamic>(path, data: data, options: _opts(auth)), parse);

  Future<T> patch<T>(
    String path, {
    required T Function(dynamic json) parse,
    Object? data,
    bool auth = true,
  }) => _run(path, () => _dio.patch<dynamic>(path, data: data, options: _opts(auth)), parse);

  Future<T> delete<T>(
    String path, {
    required T Function(dynamic json) parse,
    Object? data,
    bool auth = true,
  }) => _run(path, () => _dio.delete<dynamic>(path, data: data, options: _opts(auth)), parse);

  Options _opts(bool auth, {bool retryable = false}) => Options(
    extra: {
      if (!auth) AuthInterceptor.extraNoAuth: true,
      if (retryable) RetryAfterInterceptor.extraRetryable: true,
    },
  );

  Map<String, dynamic>? _clean(Map<String, dynamic>? query) {
    if (query == null) return null;
    final out = <String, dynamic>{};
    query.forEach((k, v) {
      if (v != null) out[k] = v;
    });
    return out;
  }

  Future<T> _run<T>(
    String path,
    Future<Response<dynamic>> Function() call,
    T Function(dynamic json) parse,
  ) async {
    Response<dynamic> response;
    try {
      response = await call();
    } on DioException catch (e) {
      throw mapDioError(e);
    }
    try {
      return parse(response.data);
    } on ApiException {
      rethrow;
    } catch (e) {
      throw ApiParseError(path, e);
    }
  }

  /// Maps any Dio failure to an [ApiException].
  static ApiException mapDioError(DioException e) {
    switch (e.type) {
      case DioExceptionType.connectionTimeout:
      case DioExceptionType.sendTimeout:
      case DioExceptionType.receiveTimeout:
      case DioExceptionType.transformTimeout:
        return const ApiTimeout();
      case DioExceptionType.cancel:
        return const ApiCancelled();
      case DioExceptionType.connectionError:
        return ApiNetworkError(e.error);
      case DioExceptionType.badResponse:
        final data = e.response?.data;
        final status = e.response?.statusCode;
        if (data is Map<String, dynamic>) {
          return ApiHttpError(ErrorEnvelope.fromJson(data, fallbackStatus: status));
        }
        return ApiHttpError(
          ErrorEnvelope.fromJson({'message': data?.toString() ?? ''}, fallbackStatus: status),
        );
      case DioExceptionType.badCertificate:
      case DioExceptionType.unknown:
        if (e.error is SocketException || e.error is HandshakeException) {
          return ApiNetworkError(e.error);
        }
        return ApiNetworkError(e.error ?? e);
    }
  }
}

JsonMap asJson(dynamic json) => json as JsonMap;

List<JsonMap> asJsonList(dynamic json) =>
    (json as List<dynamic>).map((e) => e as JsonMap).toList(growable: false);
