import 'package:flutter/widgets.dart';

/// Reports a `screen_view` for every page the root navigator shows. go_router
/// names pages by their route pattern (`/quiz/:id`), so ids never leak into
/// analytics. Tab switches are not navigator events; the shell reports those.
class ScreenViewObserver extends NavigatorObserver {
  ScreenViewObserver(this._report);

  final void Function(String screen) _report;
  String? _last;

  void _log(Route<dynamic>? route) {
    if (route is! PageRoute) return;
    final name = route.settings.name;
    if (name == null || name == _last) return;
    _last = name;
    _report(name);
  }

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) => _log(route);

  @override
  void didReplace({Route<dynamic>? newRoute, Route<dynamic>? oldRoute}) => _log(newRoute);

  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) => _log(previousRoute);
}
