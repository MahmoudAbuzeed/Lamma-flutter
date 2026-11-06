import 'package:dio/dio.dart';

/// Retries idempotent calls once or twice after a 429, honouring
/// `Retry-After` up to [maxWait]. Only GETs and the play submission opt in.
class RetryAfterInterceptor extends Interceptor {
  RetryAfterInterceptor({
    required this.retryClient,
    this.maxRetries = 2,
    this.maxWait = const Duration(seconds: 3),
  });

  final Dio retryClient;
  final int maxRetries;
  final Duration maxWait;

  static const extraRetryable = 'lamma.retryable';
  static const _extraAttempt = 'lamma.retryAttempt';

  @override
  Future<void> onError(DioException err, ErrorInterceptorHandler handler) async {
    final options = err.requestOptions;
    final retryable = options.method == 'GET' || options.extra[extraRetryable] == true;
    final attempt = (options.extra[_extraAttempt] as int?) ?? 0;
    if (err.response?.statusCode != 429 || !retryable || attempt >= maxRetries) {
      handler.next(err);
      return;
    }
    final header = err.response?.headers.value('retry-after');
    final seconds = int.tryParse(header ?? '') ?? 1;
    final wait = Duration(seconds: seconds.clamp(0, maxWait.inSeconds));
    await Future<void>.delayed(wait);
    options.extra[_extraAttempt] = attempt + 1;
    try {
      handler.resolve(await retryClient.fetch<dynamic>(options));
    } on DioException catch (e) {
      handler.next(e);
    }
  }
}
