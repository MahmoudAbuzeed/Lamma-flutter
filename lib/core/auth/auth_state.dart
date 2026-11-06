import 'user.dart';

enum SignOutReason { userAction, sessionExpired, signedOutEverywhere, accountDeleted }

/// Who is using the app right now.
sealed class AuthState {
  const AuthState();

  User? get user => switch (this) {
    SignedIn(:final session) => session.user,
    _ => null,
  };

  bool get isSignedIn => this is SignedIn;
  bool get isGuest => user?.isGuest ?? false;
}

class AuthUnknown extends AuthState {
  const AuthUnknown();
}

class SignedOut extends AuthState {
  const SignedOut({this.reason});

  final SignOutReason? reason;
}

class SignedIn extends AuthState {
  const SignedIn(this.session);

  final Session session;
}

/// Result of `register` / `login` when the email still needs its OTP.
class RequiresVerification {
  const RequiresVerification(this.email);

  final String email;
}
