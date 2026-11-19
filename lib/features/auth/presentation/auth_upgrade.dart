import 'package:flutter/widgets.dart';
import 'package:go_router/go_router.dart';

import '../../../core/router/auth_redirect.dart';
import '../../../core/router/routes.dart';

/// True on the auth screens when a signed-in guest opened them to sign in.
bool inAuthUpgrade(BuildContext context) => isUpgrade(GoRouterState.of(context).uri);

/// Carries the upgrade flag to the next auth screen so the redirect keeps
/// letting the guest through.
String keepAuthUpgrade(BuildContext context, String location) {
  if (!inAuthUpgrade(context)) return location;
  final uri = Uri.parse(location);
  return uri.replace(queryParameters: {...uri.queryParameters, 'upgrade': '1'}).toString();
}

/// The next auth screen, with the email already typed so nobody types it twice.
String authLocation(BuildContext context, String location, {String? email}) {
  final typed = email?.trim() ?? '';
  if (typed.isEmpty) return keepAuthUpgrade(context, location);
  final uri = Uri.parse(location);
  return keepAuthUpgrade(
    context,
    uri.replace(queryParameters: {...uri.queryParameters, 'email': typed}).toString(),
  );
}

/// After a guest signs in: drop the auth screens and land back where they
/// were. Falls back to Home when the auth screens were all there was.
void finishAuthUpgrade(GoRouter router) {
  for (var i = 0; i < 8; i++) {
    if (!router.state.matchedLocation.startsWith(Routes.auth)) return;
    if (!router.canPop()) break;
    router.pop();
  }
  if (router.state.matchedLocation.startsWith(Routes.auth)) router.go(Routes.home);
}
