import '../auth/auth_state.dart';
import 'routes.dart';

/// What the global redirect decided: where to go (null = stay), and whether to
/// remember or consume the deep link a signed-out user was heading to.
class RedirectDecision {
  const RedirectDecision(this.location, {this.rememberPending, this.consumePending = false});

  final String? location;
  final String? rememberPending;
  final bool consumePending;
}

/// The router's auth gate, kept free of Riverpod and GoRouter so it can be
/// tested on its own.
RedirectDecision authRedirect({
  required AuthState auth,
  required Uri uri,
  required String matchedLocation,
  required bool splashOpen,
  required bool onboarded,
  required String? pending,
}) {
  final loc = matchedLocation;
  final isAuthArea = loc.startsWith(Routes.auth) || loc == Routes.onboarding;
  if (auth is AuthUnknown) return RedirectDecision(loc == Routes.splash ? null : Routes.splash);
  if (loc == Routes.splash && !splashOpen) return const RedirectDecision(null);
  if (auth is SignedOut) {
    if (isAuthArea) return const RedirectDecision(null);
    return RedirectDecision(
      onboarded ? Routes.auth : Routes.onboarding,
      // The full URI: room and friend invites carry their code in the query.
      rememberPending: loc == Routes.splash ? null : uri.toString(),
    );
  }
  // Signed in, guests included. A guest who asked to sign in stays on the auth
  // screens, and so does the member they become until those screens pop.
  if (isAuthArea && isUpgrade(uri)) return const RedirectDecision(null);
  if (loc == Routes.splash || isAuthArea) {
    if (pending != null) return RedirectDecision(pending, consumePending: true);
    return const RedirectDecision(Routes.home);
  }
  return const RedirectDecision(null);
}

bool isUpgrade(Uri uri) => uri.queryParameters['upgrade'] == '1';
