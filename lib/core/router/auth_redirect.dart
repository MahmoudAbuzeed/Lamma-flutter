import '../auth/auth_state.dart';
import 'routes.dart';

/// What the global redirect decided: where to go (null = stay), whether to remember or
/// consume the deep link the app could not open yet, and whether the player asked for the
/// party side of Home.
class RedirectDecision {
  const RedirectDecision(
    this.location, {
    this.rememberPending,
    this.consumePending = false,
    this.enterParty = false,
  });

  final String? location;
  final String? rememberPending;
  final bool consumePending;
  final bool enterParty;
}

/// The router's gate, kept free of Riverpod and GoRouter so it can be tested on its own.
///
/// [chooseAppMode] is true while the player still owes the entry a choice between solo and
/// party; Home then waits behind the two doors.
RedirectDecision authRedirect({
  required AuthState auth,
  required Uri uri,
  required String matchedLocation,
  required bool splashOpen,
  required bool onboarded,
  required String? pending,
  required bool chooseAppMode,
}) {
  final loc = matchedLocation;
  final isAuthArea = loc.startsWith(Routes.auth) || loc == Routes.onboarding;
  if (auth is AuthUnknown) {
    if (loc == Routes.splash) return const RedirectDecision(null);
    // A link that launched the app arrives before the session is known.
    return RedirectDecision(Routes.splash, rememberPending: uri.toString());
  }
  if (loc == Routes.splash && !splashOpen) return const RedirectDecision(null);
  if (auth is SignedOut) {
    // A banned account sees why before anything else, and no link it held is kept.
    if (auth.reason == SignOutReason.blocked) {
      return RedirectDecision(loc == Routes.blocked ? null : Routes.blocked);
    }
    if (isAuthArea) return const RedirectDecision(null);
    // Where a lapsed session was is worth going back to; where someone chose to sign out
    // from is not, since the next person to sign in may not be them.
    final chose =
        auth.reason == SignOutReason.userAction || auth.reason == SignOutReason.accountDeleted;
    return RedirectDecision(
      onboarded ? Routes.auth : Routes.onboarding,
      // The full URI: room and friend invites carry their code in the query.
      rememberPending: loc == Routes.splash || chose ? null : uri.toString(),
    );
  }
  // Signed in, guests included. A guest who asked to sign in stays on the auth
  // screens, and so does the member they become until those screens pop.
  if (isAuthArea && isUpgrade(uri)) return const RedirectDecision(null);
  if (loc == Routes.splash || isAuthArea) {
    // An invite reaches its room first; the doors wait for the first visit to Home.
    if (pending != null) return RedirectDecision(pending, consumePending: true);
    return RedirectDecision(chooseAppMode ? Routes.chooseAppMode : Routes.home);
  }
  if (loc == Routes.live) return const RedirectDecision(Routes.home, enterParty: true);
  if (loc == Routes.home && chooseAppMode) return const RedirectDecision(Routes.chooseAppMode);
  if (loc == Routes.chooseAppMode && !chooseAppMode) return const RedirectDecision(Routes.home);
  return const RedirectDecision(null);
}

bool isUpgrade(Uri uri) => uri.queryParameters['upgrade'] == '1';
