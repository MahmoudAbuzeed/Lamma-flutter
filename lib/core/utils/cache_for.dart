import 'dart:async';

import 'package:hooks_riverpod/hooks_riverpod.dart';

extension CacheFor on Ref {
  /// Keeps an autoDispose provider alive for [duration] after its last
  /// listener leaves, so quick back-and-forth navigation reuses the data.
  void cacheFor(Duration duration) {
    final link = keepAlive();
    Timer? timer;
    onCancel(() => timer = Timer(duration, link.close));
    onResume(() => timer?.cancel());
    onDispose(() => timer?.cancel());
  }
}
