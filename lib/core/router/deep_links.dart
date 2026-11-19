import 'dart:async';

import 'package:app_links/app_links.dart';
import 'package:flutter/foundation.dart';
import 'package:go_router/go_router.dart';

import '../config/env.dart';
import 'routes.dart';

/// Maps `lamma://…` and `<APP_LINK_BASE>/…` links onto router paths.
///
/// `/r/<code>?i=<invite>` and `/f/<code>` are the backend's share links;
/// any other path is opened as-is, which also makes `xcrun simctl openurl`
/// a handy way to jump to a screen during development.
class DeepLinks {
  DeepLinks(this._router);

  final GoRouter _router;
  final AppLinks _links = AppLinks();
  StreamSubscription<Uri>? _sub;

  Future<void> start() async {
    try {
      final initial = await _links.getInitialLink();
      if (initial != null) _handle(initial);
    } catch (_) {
      // No initial link.
    }
    _sub = _links.uriLinkStream.listen(_handle, onError: (_) {});
  }

  void _handle(Uri uri) {
    final path = pathFor(uri);
    if (path == null) return;
    if (kDebugMode) debugPrint('deep link → $path');
    final current = _router.state.uri.toString();
    if (current == path) return;
    if (opensOverCurrent(current: current, target: path)) {
      _router.push(path);
    } else {
      _router.go(path);
    }
  }

  // `/live` is not a tab but redirects to Home, so it replaces the stack like one.
  static const _tabRoots = {Routes.home, Routes.discover, Routes.live, Routes.studio, Routes.me};

  /// Whether a link should open above what the player is doing, so back returns there.
  /// Tab roots replace the stack (pushing one would stack a second shell), and so does
  /// anything that arrives before the app is past the splash, onboarding and sign-in.
  static bool opensOverCurrent({required String current, required String target}) {
    if (_tabRoots.contains(Uri.parse(target).path)) return false;
    final at = Uri.parse(current).path;
    if (at == Routes.splash || at == Routes.onboarding || at.startsWith(Routes.auth)) return false;
    return true;
  }

  /// Router path for a link, or null when it is not ours.
  static String? pathFor(Uri uri) {
    final base = Uri.tryParse(Env.appLinkBase);
    final ours = uri.scheme == 'lamma' || (base != null && uri.host == base.host);
    if (!ours) return null;
    var path = uri.scheme == 'lamma' ? '/${uri.host}${uri.path}' : uri.path;
    if (path.endsWith('/') && path.length > 1) path = path.substring(0, path.length - 1);
    if (path.isEmpty || path == '/') path = '/home';
    final query = uri.query.isEmpty ? '' : '?${uri.query}';
    return '$path$query';
  }

  void dispose() {
    _sub?.cancel();
  }
}
