/// The backend's error body for every non-2xx response.
class ErrorEnvelope {
  const ErrorEnvelope({
    required this.statusCode,
    required this.code,
    required this.message,
    this.path,
    this.method,
    this.locale,
    this.params,
    this.details,
    this.errors,
  });

  factory ErrorEnvelope.fromJson(Map<String, dynamic> json, {int? fallbackStatus}) {
    return ErrorEnvelope(
      statusCode: (json['statusCode'] as num?)?.toInt() ?? fallbackStatus ?? 0,
      code: json['code'] as String? ?? _fallbackCode(fallbackStatus),
      message: json['message'] is String
          ? json['message'] as String
          : (json['error'] as String? ?? ''),
      path: json['path'] as String?,
      method: json['method'] as String?,
      locale: json['locale'] as String?,
      params: json['params'] as Map<String, dynamic>?,
      details: (json['details'] as List<dynamic>?)?.map((e) => e.toString()).toList(),
      errors: json['errors'] as List<dynamic>?,
    );
  }

  final int statusCode;

  /// Stable machine code: switch on this.
  final String code;

  /// Already localized by the server; safe to display.
  final String message;
  final String? path;
  final String? method;
  final String? locale;
  final Map<String, dynamic>? params;

  /// Validation lines (`code == VALIDATION`).
  final List<String>? details;

  /// Structured problems for documents, modes and room settings.
  final List<dynamic>? errors;

  static String _fallbackCode(int? status) => switch (status) {
    400 => 'BAD_REQUEST',
    401 => 'UNAUTHORIZED',
    403 => 'FORBIDDEN',
    404 => 'NOT_FOUND',
    409 => 'CONFLICT',
    413 => 'PAYLOAD_TOO_LARGE',
    429 => 'RATE_LIMITED',
    503 => 'SERVICE_UNAVAILABLE',
    _ => 'INTERNAL',
  };
}
