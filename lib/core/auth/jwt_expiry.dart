import 'dart:convert';

/// When [jwt] stops being valid, read from its `exp` claim without checking
/// the signature (the server does that). Null when the token cannot be read.
DateTime? jwtExpiry(String jwt) {
  final parts = jwt.split('.');
  if (parts.length != 3) return null;
  try {
    final claims = jsonDecode(utf8.decode(base64Url.decode(base64Url.normalize(parts[1]))));
    final exp = claims is Map<String, dynamic> ? claims['exp'] : null;
    return exp is num
        ? DateTime.fromMillisecondsSinceEpoch((exp * 1000).round(), isUtc: true)
        : null;
  } on FormatException {
    return null;
  }
}
