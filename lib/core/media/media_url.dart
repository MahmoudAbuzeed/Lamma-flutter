import '../config/env.dart';

/// Media URLs are absolute in production and `/api/files/...` locally.
String? resolveMediaUrl(String? url) {
  if (url == null || url.isEmpty) return null;
  if (url.startsWith('http://') || url.startsWith('https://')) return url;
  final origin = Env.socketUrl;
  return url.startsWith('/') ? '$origin$url' : '$origin/$url';
}

/// A picture of the media manifest as one string: its link, with the id of its asset in the
/// fragment, which no request carries. The server signs its links, so the same picture comes
/// with a new link every time and a link dies after a while; the id is what stays.
/// `NetPicture` reads both.
String? pictureLink(String? url, {String? assetId}) {
  final link = resolveMediaUrl(url);
  return link == null || assetId == null || link.contains('#') ? link : '$link#$assetId';
}

/// The address to download [link] from.
String pictureUrl(String link) => link.split('#').first;

/// What a picture is kept under on this device: its address without the signature, which is
/// the same for every link to it.
String pictureCacheKey(String link) => pictureUrl(link).split('?').first;

/// A link that never dies (the server sends it on to a fresh one), for a picture whose own
/// link failed. Null when the asset is not known.
String? lastingPictureUrl(String link) {
  final at = link.indexOf('#');
  if (at < 0 || at == link.length - 1) return null;
  return resolveMediaUrl('/api/media/${link.substring(at + 1)}/cover');
}
