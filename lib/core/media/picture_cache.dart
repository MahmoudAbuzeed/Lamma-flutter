import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/painting.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

import 'media_url.dart';

part 'picture_cache.g.dart';

/// The picture of a [link] (`pictureLink`), kept under its own name whatever its signature.
ImageProvider pictureProvider(String link) =>
    CachedNetworkImageProvider(pictureUrl(link), cacheKey: pictureCacheKey(link));

/// Brings pictures onto the device before the screen that shows them.
class PictureCache {
  const PictureCache();

  /// Completes when every one of [links] is here or has failed; it never throws.
  ///
  /// It is awaited here, not returned: callers put a limit on it, and `timeout` throws on a
  /// `Future<List<void>>` that is only called a `Future<void>`.
  Future<void> warm(Iterable<String> links) async {
    await Future.wait([
      for (final link in links)
        CachedNetworkImageProvider.defaultCacheManager
            .getSingleFile(pictureUrl(link), key: pictureCacheKey(link))
            .then<void>((_) {}, onError: (_) {}),
    ]);
  }
}

@Riverpod(keepAlive: true)
PictureCache pictureCache(Ref ref) => const PictureCache();
