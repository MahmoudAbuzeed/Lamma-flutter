// Checks that the app is configured for players before a store build.
//
//   dart run tool/release/preflight.dart [env/prod.json]
//
// Exits 1 and lists every problem when something still points at a
// development or placeholder value.
import 'dart:convert';
import 'dart:io';

import 'package:lamma/core/config/release_check.dart';

void main(List<String> args) {
  final envPath = args.isEmpty ? 'env/prod.json' : args.first;
  final problems = <String>[];

  final envFile = File(envPath);
  if (!envFile.existsSync()) {
    stderr.writeln('$envPath does not exist');
    exit(1);
  }
  final env = (jsonDecode(envFile.readAsStringSync()) as Map).cast<String, Object?>();

  final host = _xcconfigValue('ios/Flutter/AppLinks.xcconfig', 'APP_LINK_HOST');
  if (host == null || host.isEmpty) {
    problems.add('ios/Flutter/AppLinks.xcconfig does not set APP_LINK_HOST');
  }

  problems.addAll(
    releaseProblems(
      env,
      iosAppLinkHost: host == null || host.isEmpty ? null : host,
      iosGoogleUrlScheme:
          _xcconfigValue('ios/Flutter/GoogleSignIn.xcconfig', 'GOOGLE_REVERSED_CLIENT_ID') ?? '',
    ),
  );

  final entitlements = File('ios/Runner/Runner.entitlements');
  final granted = entitlements.existsSync() ? entitlements.readAsStringSync() : '';
  for (final key in const [
    'com.apple.developer.applesignin',
    'com.apple.developer.associated-domains',
  ]) {
    if (!granted.contains(key)) problems.add('ios/Runner/Runner.entitlements lacks $key');
  }
  if (!File('ios/Runner/PrivacyInfo.xcprivacy').existsSync()) {
    problems.add('ios/Runner/PrivacyInfo.xcprivacy is missing');
  }

  final notes = <String>[
    if ((env['GOOGLE_CLIENT_ID'] as String? ?? '').isEmpty)
      'GOOGLE_CLIENT_ID is empty: Google sign-in is hidden on iOS',
    if ((env['GOOGLE_SERVER_CLIENT_ID'] as String? ?? '').isEmpty)
      'GOOGLE_SERVER_CLIENT_ID is empty: Google sign-in is hidden on Android',
  ];

  if (problems.isEmpty) {
    stdout.writeln('$envPath is ready for a store build.');
    for (final note in notes) {
      stdout.writeln('note: $note');
    }
    return;
  }
  stderr.writeln('$envPath is not ready for a store build:');
  for (final problem in problems) {
    stderr.writeln('  - $problem');
  }
  for (final note in notes) {
    stderr.writeln('note: $note');
  }
  exit(1);
}

String? _xcconfigValue(String path, String key) {
  final file = File(path);
  return file.existsSync() ? xcconfigSetting(file.readAsStringSync(), key) : null;
}
