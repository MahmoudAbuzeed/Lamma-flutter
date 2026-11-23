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

  final xcconfig = File('ios/Flutter/AppLinks.xcconfig');
  final host = xcconfig.existsSync()
      ? RegExp(
          r'^\s*APP_LINK_HOST\s*=\s*(\S+)',
          multiLine: true,
        ).firstMatch(xcconfig.readAsStringSync())?.group(1)
      : null;
  if (host == null) problems.add('ios/Flutter/AppLinks.xcconfig does not set APP_LINK_HOST');

  problems.addAll(releaseProblems(env, iosAppLinkHost: host));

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
      'GOOGLE_CLIENT_ID is empty: the Google sign-in button stays hidden',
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
