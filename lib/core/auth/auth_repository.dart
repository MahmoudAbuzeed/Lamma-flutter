import '../network/api_client.dart';
import 'user.dart';

/// `/auth/*` routes. Shapes from the handoff §3.
class AuthRepository {
  AuthRepository(this._api);

  final ApiClient _api;

  Future<Object> register({
    required String name,
    required String email,
    required String password,
    required bool ageConfirmed,
    String? locale,
    String? country,
    String? powSolution,
    String? turnstileToken,
  }) => _api.post(
    '/auth/register',
    auth: false,
    data: {
      'name': name,
      'email': email,
      'password': password,
      'ageConfirmed': ageConfirmed,
      'locale': ?locale,
      'country': ?country,
      'powSolution': ?powSolution,
      'turnstileToken': ?turnstileToken,
      'signupSource': 'mobile',
    },
    parse: _sessionOrVerification,
  );

  Future<Session> verifyOtp({required String email, required String otp}) => _api.post(
    '/auth/verify-otp',
    auth: false,
    data: {'email': email, 'otp': otp},
    parse: (j) => Session.fromJson(asJson(j)),
  );

  Future<void> resendOtp(String email) =>
      _api.post('/auth/resend-otp', auth: false, data: {'email': email}, parse: (_) {});

  Future<Object> login({required String email, required String password}) => _api.post(
    '/auth/login',
    auth: false,
    data: {'email': email, 'password': password},
    parse: _sessionOrVerification,
  );

  Future<Session> guest({String? name, String? locale, String? country}) => _api.post(
    '/auth/guest',
    auth: false,
    data: {'name': ?name, 'locale': ?locale, 'country': ?country},
    parse: (j) => Session.fromJson(asJson(j)),
  );

  /// A guest signs up with email. The server mails a code and changes nothing
  /// until [confirmGuestUpgrade]; the guest's bearer goes with all three calls.
  Future<RequiresVerificationResult> upgradeGuest({
    required String name,
    required String email,
    required String password,
    required bool ageConfirmed,
    String? locale,
  }) => _api.post(
    '/auth/guest/upgrade',
    data: {
      'name': name,
      'email': email,
      'password': password,
      'ageConfirmed': ageConfirmed,
      'locale': ?locale,
      'signupSource': 'mobile',
    },
    parse: (j) => RequiresVerificationResult(asJson(j)['email'] as String? ?? email),
  );

  /// The same user id comes back as an account, with its progress.
  Future<Session> confirmGuestUpgrade(String otp) => _api.post(
    '/auth/guest/upgrade/verify',
    data: {'otp': otp},
    parse: (j) => Session.fromJson(asJson(j)),
  );

  Future<void> resendGuestUpgrade() => _api.post('/auth/guest/upgrade/resend', parse: (_) {});

  /// The server takes over [guestUserId] only when the call carries that
  /// guest's bearer, so it is authorised exactly when a guest is named.
  Future<SocialSignInResult> google({
    required String idToken,
    String? guestUserId,
    bool? ageConfirmed,
  }) => _api.post(
    '/auth/google/mobile',
    auth: guestUserId != null,
    data: {'idToken': idToken, 'guestUserId': ?guestUserId, 'ageConfirmed': ?ageConfirmed},
    parse: SocialSignInResult.parse,
  );

  Future<SocialSignInResult> apple({
    required String identityToken,
    String? fullName,
    String? guestUserId,
    bool? ageConfirmed,
  }) => _api.post(
    '/auth/apple/mobile',
    auth: guestUserId != null,
    data: {
      'identityToken': identityToken,
      if (fullName != null && fullName.isNotEmpty) 'fullName': fullName,
      'guestUserId': ?guestUserId,
      'ageConfirmed': ?ageConfirmed,
    },
    parse: SocialSignInResult.parse,
  );

  Future<void> forgotPassword(String email) =>
      _api.post('/auth/forgot-password', auth: false, data: {'email': email}, parse: (_) {});

  Future<void> resetPassword({
    required String email,
    required String code,
    required String password,
  }) => _api.post(
    '/auth/reset-password',
    auth: false,
    data: {'email': email, 'code': code, 'password': password},
    parse: (_) {},
  );

  Future<void> logout({String? refreshToken, bool everywhere = false}) => _api.post(
    '/auth/logout',
    data: {'refreshToken': ?refreshToken, if (everywhere) 'everywhere': true},
    parse: (_) {},
  );

  Future<User> me() => _api.get('/auth/me', parse: (j) => User.fromJson(asJson(j)));

  Future<User> patchMe(Map<String, dynamic> patch) =>
      _api.patch('/auth/me', data: patch, parse: (j) => User.fromJson(asJson(j)));

  Future<void> deleteAccount() =>
      _api.delete('/auth/account', data: {'confirmation': 'DELETE MY ACCOUNT'}, parse: (_) {});

  Future<Map<String, dynamic>> powChallenge() =>
      _api.get('/auth/pow/challenge', auth: false, parse: asJson);

  static Object _sessionOrVerification(dynamic json) {
    final j = asJson(json);
    if (j['requiresVerification'] == true) {
      return RequiresVerificationResult(j['email'] as String? ?? '');
    }
    return Session.fromJson(j);
  }
}

class RequiresVerificationResult {
  const RequiresVerificationResult(this.email);

  final String email;
}

class SocialSignInResult {
  const SocialSignInResult({required this.session, required this.isNewUser});

  factory SocialSignInResult.parse(dynamic json) {
    final j = asJson(json);
    return SocialSignInResult(session: Session.fromJson(j), isNewUser: j['isNewUser'] == true);
  }

  final Session session;
  final bool isNewUser;
}
