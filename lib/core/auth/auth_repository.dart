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

  Future<({String challengeId, String nonce})> appleChallenge() => _api.post(
    '/auth/apple/challenge',
    auth: false,
    parse: (json) {
      if (json case {'challengeId': final String id, 'nonce': final String nonce}
          when id.trim().isNotEmpty && nonce.trim().isNotEmpty) {
        return (challengeId: id, nonce: nonce);
      }
      throw const FormatException('Invalid Apple sign-in challenge');
    },
  );

  Future<SocialSignInResult> apple({
    required String identityToken,
    required String challengeId,
    required String authorizationCode,
    String? fullName,
    String? guestUserId,
    bool? ageConfirmed,
  }) => _api.post(
    '/auth/apple/mobile',
    auth: guestUserId != null,
    data: {
      'identityToken': identityToken,
      'challengeId': challengeId,
      'authorizationCode': authorizationCode,
      if (fullName != null && fullName.isNotEmpty) 'fullName': fullName,
      'guestUserId': ?guestUserId,
      'ageConfirmed': ?ageConfirmed,
    },
    parse: SocialSignInResult.parse,
  );

  /// The countries a phone number may be from, named in the request's language.
  Future<PhoneCountries> phoneCountries() =>
      _api.get('/auth/phone/countries', auth: false, parse: PhoneCountries.parse);

  /// Sends a code to the number, by SMS or on WhatsApp as the server chooses
  /// ([PhoneCodeSent.channel]); also the resend. [phone] is what the player
  /// typed, read in [country] when it has no `+`.
  Future<PhoneCodeSent> phoneStart({
    required String phone,
    String? country,
    String? locale,
    String? powSolution,
  }) => _api.post(
    '/auth/phone/start',
    auth: false,
    data: {'phone': phone, 'country': ?country, 'locale': ?locale, 'powSolution': ?powSolution},
    parse: PhoneCodeSent.parse,
  );

  /// Signs in with the code, or makes the account for a new number. As with
  /// Google and Apple, a guest is carried over only with its own bearer.
  Future<SocialSignInResult> phoneVerify({
    required String phone,
    required String otp,
    String? guestUserId,
  }) => _api.post(
    '/auth/phone/verify',
    auth: guestUserId != null,
    data: {
      'phone': phone,
      'otp': otp,
      'ageConfirmed': true,
      'signupSource': 'mobile',
      'guestUserId': ?guestUserId,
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

/// A country in the phone sign-in picker.
class PhoneCountry {
  const PhoneCountry({required this.code, required this.dialCode, required this.name});

  factory PhoneCountry.parse(Map<String, dynamic> j) => PhoneCountry(
    code: j['code'] as String? ?? '',
    dialCode: j['dialCode'] as String? ?? '',
    name: j['name'] as String? ?? '',
  );

  /// ISO 3166-1 alpha-2, sent as `country`.
  final String code;

  /// `+` and the calling code, e.g. `+20`.
  final String dialCode;

  /// In the language the list was asked in.
  final String name;

  static const egypt = PhoneCountry(code: 'EG', dialCode: '+20', name: 'Egypt');
}

/// Where the server sends a sign-in code. It may name one this build does not
/// know: the screens then say a code was sent and name no place.
abstract final class PhoneCodeChannel {
  static const sms = 'sms';
  static const whatsapp = 'whatsapp';
}

class PhoneCountries {
  const PhoneCountries({required this.defaultCountry, required this.countries, this.channel});

  factory PhoneCountries.parse(dynamic json) {
    final j = asJson(json);
    final rows = j['countries'];
    return PhoneCountries(
      defaultCountry: j['defaultCountry'] as String? ?? PhoneCountry.egypt.code,
      // A server from before contracts 0.32 names no channel and sent every code
      // on WhatsApp.
      channel: j['channel'] as String? ?? PhoneCodeChannel.whatsapp,
      countries: [
        if (rows is List)
          for (final row in rows)
            if (row is Map<String, dynamic>) PhoneCountry.parse(row),
      ].where((c) => c.code.isNotEmpty && c.dialCode.isNotEmpty).toList(),
    );
  }

  /// What the picker offers when the list cannot be read: the server still
  /// reads a number typed with its `+`.
  static const fallback = PhoneCountries(defaultCountry: 'EG', countries: [PhoneCountry.egypt]);

  /// Where a number typed without its code is read.
  final String defaultCountry;
  final List<PhoneCountry> countries;

  /// Where a code asked for now would go; null until the server has said.
  final String? channel;

  /// The country the picker opens on: the one used last, else the device's region,
  /// else the server's default.
  PhoneCountry initial({String? last, String? region}) =>
      byCode(last) ?? byCode(region) ?? byCode(defaultCountry) ?? countries.first;

  PhoneCountry? byCode(String? code) {
    if (code == null) return null;
    final upper = code.toUpperCase();
    for (final c in countries) {
      if (c.code == upper) return c;
    }
    return null;
  }

  /// [e164] with its dial code set apart (`+966 501234567`) by a space that does not
  /// break the line, using the longest dial code listed that starts it; unchanged
  /// when none does.
  String spaced(String e164) {
    var dial = '';
    for (final c in countries) {
      if (c.dialCode.length > dial.length &&
          e164.length > c.dialCode.length &&
          e164.startsWith(c.dialCode)) {
        dial = c.dialCode;
      }
    }
    return dial.isEmpty ? e164 : '$dial\u00A0${e164.substring(dial.length)}';
  }
}

/// `phone/start` answered: a code is on its way.
class PhoneCodeSent {
  const PhoneCodeSent({
    required this.phone,
    required this.channel,
    required this.expiresInSeconds,
    required this.resendInSeconds,
  });

  factory PhoneCodeSent.parse(dynamic json) {
    final j = asJson(json);
    return PhoneCodeSent(
      phone: j['phone'] as String? ?? '',
      channel: j['channel'] as String? ?? PhoneCodeChannel.whatsapp,
      expiresInSeconds: (j['expiresInSeconds'] as num?)?.toInt() ?? 600,
      resendInSeconds: (j['resendInSeconds'] as num?)?.toInt() ?? 60,
    );
  }

  /// E.164: `phone/verify` takes it in exactly this form.
  final String phone;
  final String channel;
  final int expiresInSeconds;
  final int resendInSeconds;
}
