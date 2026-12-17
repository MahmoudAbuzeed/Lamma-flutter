import 'error_codes.dart';
import 'error_envelope.dart';

/// The only exception type the networking layer throws.
sealed class ApiException implements Exception {
  const ApiException();

  String get code;
}

/// Any non-2xx answer with a parsed envelope.
class ApiHttpError extends ApiException {
  const ApiHttpError(this.envelope);

  final ErrorEnvelope envelope;

  @override
  String get code => envelope.code;
  int get statusCode => envelope.statusCode;
  String get message => envelope.message;
  Map<String, dynamic>? get params => envelope.params;

  bool get isFlagOff => ErrorCodes.flagOff.contains(code);
  bool get isProviderOff => ErrorCodes.providerOff.contains(code);
  bool get isUpgrade => ErrorCodes.upgrade.contains(code);
  bool get isUnauthorized => statusCode == 401;

  /// The account is banned: sign out on the device and show the blocked screen.
  bool get isSuspended => ErrorCodes.suspended.contains(code);

  /// The moderator's reason for a ban, when the server gave one.
  String? get banReason => params?['reason'] as String?;
  bool get isRateLimited => code == ErrorCodes.rateLimited || statusCode == 429;

  @override
  String toString() => 'ApiHttpError($statusCode $code: $message)';
}

class ApiNetworkError extends ApiException {
  const ApiNetworkError([this.cause]);

  final Object? cause;

  @override
  String get code => 'NETWORK';

  @override
  String toString() => 'ApiNetworkError($cause)';
}

class ApiTimeout extends ApiException {
  const ApiTimeout();

  @override
  String get code => 'TIMEOUT';
}

class ApiCancelled extends ApiException {
  const ApiCancelled();

  @override
  String get code => 'CANCELLED';
}

class ApiParseError extends ApiException {
  const ApiParseError(this.path, this.cause);

  final String path;
  final Object cause;

  @override
  String get code => 'PARSE';

  @override
  String toString() => 'ApiParseError($path: $cause)';
}
