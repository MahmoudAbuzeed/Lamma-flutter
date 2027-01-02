import 'package:lamma/core/auth/auth_repository.dart';
import 'package:lamma/core/auth/auth_state.dart';
import 'package:lamma/core/auth/social_sign_in.dart';

import 'pump_screen.dart';

/// What the fake server does next, set by a test.
class AuthScript {
  /// Thrown by the next call that reaches the server, then cleared.
  Exception? fail;

  /// False is the player closing the Google or Apple sheet.
  bool socialSucceeds = true;

  /// Whether `phone/verify` makes a new account, still on a name the server made up.
  bool phoneIsNew = false;

  /// The name the last `askName` answered.
  String? askedName;
}

/// An auth controller that never touches the network: it records what the
/// screen asked for and moves the state the way the server would.
class RecordingAuth extends FixedAuth {
  RecordingAuth(super.initial);

  final List<String> calls = [];
  final List<Map<String, dynamic>> patches = [];
  final script = AuthScript();

  void _reach() {
    final f = script.fail;
    if (f == null) return;
    script.fail = null;
    throw f;
  }

  @override
  Future<void> continueAsGuest({String? name}) async {
    calls.add(name == null ? 'guest' : 'guest $name');
    _reach();
    state = guestAuth();
  }

  @override
  Future<RequiresVerification?> login({required String email, required String password}) async {
    calls.add('login $email');
    _reach();
    state = memberAuth();
    return null;
  }

  @override
  Future<RequiresVerification?> register({
    required String name,
    required String email,
    required String password,
  }) async {
    calls.add('register $name $email');
    _reach();
    return RequiresVerification(email);
  }

  @override
  Future<RequiresVerification> upgradeGuest({
    required String name,
    required String email,
    required String password,
  }) async {
    calls.add('upgrade $name $email');
    _reach();
    return RequiresVerification(email);
  }

  @override
  Future<void> confirmGuestUpgrade(String otp) async {
    calls.add('confirm $otp');
    _reach();
    state = memberAuth();
  }

  @override
  Future<void> resendGuestUpgrade() async {
    calls.add('resendUpgrade');
    _reach();
  }

  @override
  Future<void> verifyOtp({required String email, required String otp}) async {
    calls.add('verify $email $otp');
    _reach();
    state = memberAuth();
  }

  @override
  Future<void> resendOtp(String email) async {
    calls.add('resend $email');
    _reach();
  }

  @override
  Future<void> forgotPassword(String email) async {
    calls.add('forgot $email');
    _reach();
  }

  @override
  Future<void> resetPassword({
    required String email,
    required String code,
    required String password,
  }) async {
    calls.add('reset $email $code');
    _reach();
  }

  @override
  Future<PhoneCodeSent> startPhone({required String phone, String? country}) async {
    calls.add(country == null ? 'phoneStart $phone' : 'phoneStart $phone $country');
    _reach();
    return PhoneCodeSent(
      phone: phone.startsWith('+') ? phone : '+20${phone.replaceFirst(RegExp('^0'), '')}',
      channel: 'sms',
      expiresInSeconds: 600,
      resendInSeconds: 60,
    );
  }

  @override
  Future<void> verifyPhone({
    required String phone,
    required String otp,
    Future<String?> Function()? askName,
  }) async {
    calls.add('phoneVerify $phone $otp');
    _reach();
    if (script.phoneIsNew && askName != null) script.askedName = await askName();
    state = memberAuth();
  }

  @override
  Future<bool> signInWithGoogle() => _social('google');

  @override
  Future<bool> signInWithApple() => _social('apple');

  Future<bool> _social(String provider) async {
    calls.add(provider);
    _reach();
    if (!script.socialSucceeds) return false;
    state = memberAuth();
    return true;
  }

  @override
  Future<void> updateProfile(Map<String, dynamic> patch) async {
    calls.add('patch');
    patches.add(patch);
    _reach();
    final current = state;
    if (current is! SignedIn || !patch.containsKey('avatarMediaId')) return;
    final id = patch['avatarMediaId'] as String?;
    state = SignedIn(
      current.session.copyWith(
        user: current.session.user.copyWith(
          avatarUrl: id == null ? null : 'http://api.test/api/media/$id/avatar',
        ),
      ),
    );
  }

  @override
  Future<void> signOut({bool everywhere = false}) async {
    calls.add(everywhere ? 'signOutEverywhere' : 'signOut');
    state = const SignedOut(reason: SignOutReason.userAction);
  }
}

/// Which sign-in buttons a screen offers; the real one asks the platform.
class FakeSocial extends SocialSignIn {
  FakeSocial({this.google = false, bool apple = false}) : appleOn = apple;

  final bool google;
  final bool appleOn;

  @override
  bool get googleAvailable => google;

  @override
  bool get appleAvailable => appleOn;
}
