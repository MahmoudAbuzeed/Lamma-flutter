import 'package:flutter/foundation.dart' show TargetPlatform, defaultTargetPlatform;
import 'package:google_sign_in/google_sign_in.dart';
import 'package:sign_in_with_apple/sign_in_with_apple.dart';

import '../config/env.dart';

/// Native Google / Apple credentials; the backend verifies the tokens. Both
/// answer null when the player closes the system sheet: that is a change of
/// mind, not an error to show.
class SocialSignIn {
  SocialSignIn({this.googleServicesAvailable = true});

  final bool googleServicesAvailable;
  bool _googleReady = false;

  bool get googleAvailable => switch (defaultTargetPlatform) {
    TargetPlatform.android => googleServicesAvailable && Env.googleServerClientId.isNotEmpty,
    TargetPlatform.iOS => Env.googleClientId.isNotEmpty,
    _ => false,
  };
  bool get appleAvailable => defaultTargetPlatform == TargetPlatform.iOS;

  Future<String?> googleIdToken() async {
    if (!googleAvailable) return null;
    if (!_googleReady) {
      await GoogleSignIn.instance.initialize(
        clientId: defaultTargetPlatform == TargetPlatform.iOS ? Env.googleClientId : null,
        serverClientId: Env.googleServerClientId.isEmpty ? null : Env.googleServerClientId,
      );
      _googleReady = true;
    }
    try {
      final account = await GoogleSignIn.instance.authenticate();
      return account.authentication.idToken;
    } on GoogleSignInException catch (e) {
      if (e.code == GoogleSignInExceptionCode.canceled) return null;
      rethrow;
    }
  }

  Future<({String identityToken, String authorizationCode, String? fullName})?> apple({
    required String nonce,
  }) async {
    if (!appleAvailable) return null;
    final AuthorizationCredentialAppleID credential;
    try {
      credential = await SignInWithApple.getAppleIDCredential(
        nonce: nonce,
        scopes: [AppleIDAuthorizationScopes.email, AppleIDAuthorizationScopes.fullName],
      );
    } on SignInWithAppleAuthorizationException catch (e) {
      if (e.code == AuthorizationErrorCode.canceled) return null;
      rethrow;
    }
    final token = credential.identityToken;
    final code = credential.authorizationCode;
    if (token == null || token.isEmpty || code.isEmpty) {
      throw StateError('Incomplete Apple sign-in credentials');
    }
    final name = [credential.givenName, credential.familyName].whereType<String>().join(' ').trim();
    return (identityToken: token, authorizationCode: code, fullName: name.isEmpty ? null : name);
  }
}
