/// What stops an `env/<flavor>.json` from being shipped to players.
///
/// Pure Dart so `tool/release/preflight.dart` and the tests share it.
library;

final _placeholderHost = RegExp(
  r'^(localhost|127\.\d+\.\d+\.\d+|10\.0\.2\.2|0\.0\.0\.0)$'
  r'|(^|\.)example\.(com|net|org)$'
  r'|\.(example|test|invalid|localhost|local)$'
  '|change-?me',
  caseSensitive: false,
);

/// Null when [value] is an https link to a real host, otherwise why it is not.
String? liveUrlProblem(String key, Object? value) {
  if (value is! String || value.isEmpty) return '$key is missing';
  final uri = Uri.tryParse(value);
  if (uri == null || !uri.hasScheme || uri.host.isEmpty) return '$key is not a URL: $value';
  if (uri.scheme != 'https') return '$key must be https: $value';
  if (_placeholderHost.hasMatch(uri.host)) return '$key still points at a placeholder: $value';
  return null;
}

/// What [key] is set to in the text of an `.xcconfig` file (empty when set to
/// nothing); null when the file does not set it.
String? xcconfigSetting(String xcconfig, String key) => RegExp(
  '^[ \\t]*${RegExp.escape(key)}[ \\t]*=[ \\t]*(\\S*)',
  multiLine: true,
).firstMatch(xcconfig)?.group(1);

const _googleClientSuffix = '.apps.googleusercontent.com';

/// The URL scheme Google sign-in returns to the app through: an iOS client id
/// with its two halves swapped. Null when [clientId] is not one.
String? googleReversedClientId(String clientId) {
  if (!clientId.endsWith(_googleClientSuffix) || clientId.length == _googleClientSuffix.length) {
    return null;
  }
  final prefix = clientId.substring(0, clientId.length - _googleClientSuffix.length);
  return 'com.googleusercontent.apps.$prefix';
}

/// Why the Google client id in [env] and the URL scheme iOS registers
/// ([iosGoogleUrlScheme], `GOOGLE_REVERSED_CLIENT_ID` in
/// `ios/Flutter/GoogleSignIn.xcconfig`) disagree; null when they agree or no
/// client id is set (the button is hidden then). Without the scheme the Google
/// SDK throws as the player taps the button.
String? googleClientProblem(Map<String, Object?> env, String iosGoogleUrlScheme) {
  final clientId = env['GOOGLE_CLIENT_ID'];
  if (clientId is! String || clientId.isEmpty) return null;
  final expected = googleReversedClientId(clientId);
  if (expected == null) return 'GOOGLE_CLIENT_ID is not an iOS OAuth client id: $clientId';
  if (iosGoogleUrlScheme == expected) return null;
  return 'GOOGLE_REVERSED_CLIENT_ID in ios/Flutter/GoogleSignIn.xcconfig is '
      '"$iosGoogleUrlScheme", but GOOGLE_CLIENT_ID needs "$expected"';
}

/// Every reason [env] (a decoded `env/prod.json`) cannot go live; empty when it can.
///
/// [iosAppLinkHost] is `APP_LINK_HOST` from `ios/Flutter/AppLinks.xcconfig`: iOS only
/// opens invite links for the host its entitlement names. [iosGoogleUrlScheme] is
/// `GOOGLE_REVERSED_CLIENT_ID` from `ios/Flutter/GoogleSignIn.xcconfig`.
List<String> releaseProblems(
  Map<String, Object?> env, {
  String? iosAppLinkHost,
  String? iosGoogleUrlScheme,
}) {
  final problems = <String>[];
  if (env['FLAVOR'] != 'prod') problems.add('FLAVOR must be "prod", found ${env['FLAVOR']}');
  for (final key in const ['API_URL', 'APP_LINK_BASE', 'PRIVACY_URL', 'TERMS_URL']) {
    final problem = liveUrlProblem(key, env[key]);
    if (problem != null) problems.add(problem);
  }
  final api = env['API_URL'];
  if (api is String && liveUrlProblem('API_URL', api) == null && !api.endsWith('/api')) {
    problems.add('API_URL must end with /api: $api');
  }
  // Optional: the build sells nothing without it. A secret key would let
  // anyone who unpacks the app read every customer.
  for (final (key, store) in const [
    ('REVENUECAT_IOS_KEY', 'App Store'),
    ('REVENUECAT_ANDROID_KEY', 'Google Play'),
  ]) {
    final value = env[key];
    if (value is String && value.startsWith('sk_')) {
      problems.add('$key is a secret key: the app takes the public $store key');
    }
  }
  final linkBase = env['APP_LINK_BASE'];
  if (iosAppLinkHost != null &&
      linkBase is String &&
      liveUrlProblem('APP_LINK_BASE', linkBase) == null &&
      Uri.parse(linkBase).host != iosAppLinkHost) {
    problems.add(
      'APP_LINK_HOST in ios/Flutter/AppLinks.xcconfig is $iosAppLinkHost, '
      'but APP_LINK_BASE is on ${Uri.parse(linkBase).host}',
    );
  }
  if (iosGoogleUrlScheme != null) {
    final problem = googleClientProblem(env, iosGoogleUrlScheme);
    if (problem != null) problems.add(problem);
  }
  return problems;
}
