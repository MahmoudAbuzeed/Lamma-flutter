/// Build-time configuration, injected with `--dart-define-from-file=env/<flavor>.json`.
///
/// Nothing here is secret: the client never holds a provider's secret key.
abstract final class Env {
  static const String apiUrl = String.fromEnvironment(
    'API_URL',
    defaultValue: 'http://127.0.0.1:3100/api',
  );

  /// Socket.IO host: the API origin without the `/api` prefix.
  static String get socketUrl =>
      apiUrl.endsWith('/api') ? apiUrl.substring(0, apiUrl.length - 4) : apiUrl;

  static const String appLinkBase = String.fromEnvironment(
    'APP_LINK_BASE',
    defaultValue: 'https://app.example.com',
  );

  static const String flavor = String.fromEnvironment('FLAVOR', defaultValue: 'dev');

  static const String googleClientId = String.fromEnvironment('GOOGLE_CLIENT_ID');
  static const String googleServerClientId = String.fromEnvironment('GOOGLE_SERVER_CLIENT_ID');

  /// Legal pages, opened from Settings; a row hides while its link is unset.
  static const String privacyUrl = String.fromEnvironment('PRIVACY_URL');
  static const String termsUrl = String.fromEnvironment('TERMS_URL');

  /// RevenueCat's public key for the App Store app. It only names the app to
  /// the store SDK; the build sells nothing while it is unset.
  static const String revenueCatIosKey = String.fromEnvironment('REVENUECAT_IOS_KEY');

  static bool get isDev => flavor == 'dev';

  /// Dev builds only: comma-separated flag keys read as on whatever the server
  /// says, to look at an entry point the server still hides.
  static const String _forceFlags = String.fromEnvironment('FORCE_FLAGS');

  static Set<String> get forcedFlags => isDev
      ? {
          for (final key in _forceFlags.split(','))
            if (key.trim().isNotEmpty) key.trim(),
        }
      : const {};

  /// Google sign-in needs an iOS OAuth client id; the button hides without one.
  static bool get googleSignInConfigured => googleClientId.isNotEmpty;
}
