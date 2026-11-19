import 'dart:io';

import 'package:google_sign_in/google_sign_in.dart';
import 'package:sign_in_with_apple/sign_in_with_apple.dart';

import '../config/env.dart';

/// Native Google / Apple credentials; the backend verifies the tokens. Both
/// answer null when the player closes the system sheet: that is a change of
/// mind, not an error to show.
class SocialSignIn {
  bool _googleReady = false;

  bool get googleAvailable => Env.googleSignInConfigured;
  bool get appleAvailable => Platform.isIOS;

  Future<String?> googleIdToken() async {
    if (!googleAvailable) return null;
    if (!_googleReady) {
      await GoogleSignIn.instance.initialize(
        clientId: Env.googleClientId,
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

  Future<({String identityToken, String? fullName})?> apple() async {
    if (!appleAvailable) return null;
    final AuthorizationCredentialAppleID credential;
    try {
      credential = await SignInWithApple.getAppleIDCredential(
        scopes: [AppleIDAuthorizationScopes.email, AppleIDAuthorizationScopes.fullName],
      );
    } on SignInWithAppleAuthorizationException catch (e) {
      if (e.code == AuthorizationErrorCode.canceled) return null;
      rethrow;
    }
    final token = credential.identityToken;
    if (token == null) return null;
    final name = [credential.givenName, credential.familyName].whereType<String>().join(' ').trim();
    return (identityToken: token, fullName: name.isEmpty ? null : name);
  }
}
