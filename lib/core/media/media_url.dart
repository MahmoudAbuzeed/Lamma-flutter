import '../config/env.dart';

/// Media URLs are absolute in production and `/api/files/...` locally.
String? resolveMediaUrl(String? url) {
  if (url == null || url.isEmpty) return null;
  if (url.startsWith('http://') || url.startsWith('https://')) return url;
  final origin = Env.socketUrl;
  return url.startsWith('/') ? '$origin$url' : '$origin/$url';
}
