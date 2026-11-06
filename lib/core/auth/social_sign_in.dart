import 'dart:io';

import 'package:google_sign_in/google_sign_in.dart';
import 'package:sign_in_with_apple/sign_in_with_apple.dart';

import '../config/env.dart';

/// Native Google / Apple credentials; the backend verifies the tokens.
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
    final account = await GoogleSignIn.instance.authenticate();
    return account.authentication.idToken;
  }

  Future<({String identityToken, String? fullName})?> apple() async {
    if (!appleAvailable) return null;
    final credential = await SignInWithApple.getAppleIDCredential(
      scopes: [AppleIDAuthorizationScopes.email, AppleIDAuthorizationScopes.fullName],
    );
    final token = credential.identityToken;
    if (token == null) return null;
    final name = [credential.givenName, credential.familyName].whereType<String>().join(' ').trim();
    return (identityToken: token, fullName: name.isEmpty ? null : name);
  }
}
