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

/// Every reason [env] (a decoded `env/prod.json`) cannot go live; empty when it can.
///
/// [iosAppLinkHost] is `APP_LINK_HOST` from `ios/Flutter/AppLinks.xcconfig`: iOS only
/// opens invite links for the host its entitlement names.
List<String> releaseProblems(Map<String, Object?> env, {String? iosAppLinkHost}) {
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
  final storeKey = env['REVENUECAT_IOS_KEY'];
  if (storeKey is String && storeKey.startsWith('sk_')) {
    problems.add('REVENUECAT_IOS_KEY is a secret key: the app takes the public App Store key');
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
  return problems;
}
