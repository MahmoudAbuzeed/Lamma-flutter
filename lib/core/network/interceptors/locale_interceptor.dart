import 'package:dio/dio.dart';

/// Sends the UI locale so the server localizes messages, host lines and names.
class LocaleInterceptor extends Interceptor {
  LocaleInterceptor(this.wireLocale);

  final String Function() wireLocale;

  @override
  void onRequest(RequestOptions options, RequestInterceptorHandler handler) {
    options.headers['Accept-Language'] = wireLocale();
    handler.next(options);
  }
}
