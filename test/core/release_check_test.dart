import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:lamma/core/config/release_check.dart';

const _live = <String, Object?>{
  'API_URL': 'https://api.lamma.game/api',
  'APP_LINK_BASE': 'https://lamma.game',
  'FLAVOR': 'prod',
  'GOOGLE_CLIENT_ID': '',
  'GOOGLE_SERVER_CLIENT_ID': '',
  'PRIVACY_URL': 'https://lamma.game/privacy',
  'TERMS_URL': 'https://lamma.game/terms',
  'REVENUECAT_IOS_KEY': '',
  'REVENUECAT_ANDROID_KEY': '',
  'FORCE_FLAGS': '',
};

Map<String, Object?> _with(Map<String, Object?> changes) => {..._live, ...changes};

Map<String, Object?> _envFile(String name) =>
    (jsonDecode(File('env/$name.json').readAsStringSync()) as Map).cast<String, Object?>();

void main() {
  test('a complete live configuration has no problems', () {
    expect(releaseProblems(_live, iosAppLinkHost: 'lamma.game'), isEmpty);
  });

  test('the development and CI files are refused', () {
    expect(releaseProblems(_envFile('dev')), isNotEmpty);
    expect(releaseProblems(_envFile('ci')), isNotEmpty);
  });

  test('the production file carries every key the app reads', () {
    expect(_envFile('prod').keys.toSet(), _live.keys.toSet());
    expect(_envFile('prod')['FLAVOR'], 'prod');
  });

  final refused = <String, Map<String, Object?>>{
    'a dev flavor': {'FLAVOR': 'dev'},
    'an http API': {'API_URL': 'http://api.lamma.game/api'},
    'a loopback API': {'API_URL': 'https://127.0.0.1:3100/api'},
    'the Android emulator host': {'API_URL': 'https://10.0.2.2/api'},
    'an API without the /api prefix': {'API_URL': 'https://api.lamma.game'},
    'the example link base': {'APP_LINK_BASE': 'https://app.example.com'},
    'the template link base': {'APP_LINK_BASE': 'https://CHANGE-ME.example'},
    'no privacy policy': {'PRIVACY_URL': ''},
    'no terms': {'TERMS_URL': null},
    'terms that are not a link': {'TERMS_URL': 'terms'},
    'a secret store key': {'REVENUECAT_IOS_KEY': 'sk_live_abc'},
    'a secret Google Play key': {'REVENUECAT_ANDROID_KEY': 'sk_live_abc'},
  };
  for (final MapEntry(key: label, value: changes) in refused.entries) {
    test('refuses $label', () {
      expect(releaseProblems(_with(changes)), hasLength(1));
    });
  }

  test('the public store key is accepted, and so is selling nothing', () {
    expect(releaseProblems(_with({'REVENUECAT_IOS_KEY': 'appl_AbCdEf'})), isEmpty);
    expect(releaseProblems(_with({'REVENUECAT_IOS_KEY': null})), isEmpty);
  });

  test('lists every problem at once', () {
    expect(releaseProblems(const {}), hasLength(5));
  });

  test('the iOS link host must be the host of APP_LINK_BASE', () {
    final problems = releaseProblems(_live, iosAppLinkHost: 'app.example.com');
    expect(problems.single, contains('APP_LINK_HOST'));
  });

  group('Google sign-in', () {
    const id = '1076695723508-abc123.apps.googleusercontent.com';
    const scheme = 'com.googleusercontent.apps.1076695723508-abc123';

    test('the URL scheme is the client id reversed', () {
      expect(googleReversedClientId(id), scheme);
      for (final notIos in ['', '.apps.googleusercontent.com', '1076695723508-abc123']) {
        expect(googleReversedClientId(notIos), isNull, reason: notIos);
      }
    });

    test('a client id needs its scheme registered on iOS', () {
      expect(releaseProblems(_with({'GOOGLE_CLIENT_ID': id}), iosGoogleUrlScheme: scheme), isEmpty);
      for (final wrong in ['', 'com.googleusercontent.apps.other']) {
        final problems = releaseProblems(
          _with({'GOOGLE_CLIENT_ID': id}),
          iosGoogleUrlScheme: wrong,
        );
        expect(problems.single, contains('GOOGLE_REVERSED_CLIENT_ID'), reason: wrong);
      }
    });

    test('a web client id is refused, and no client id hides the button', () {
      expect(
        releaseProblems(_with({'GOOGLE_CLIENT_ID': 'not-a-client'}), iosGoogleUrlScheme: '').single,
        contains('not an iOS OAuth client id'),
      );
      expect(releaseProblems(_live, iosGoogleUrlScheme: ''), isEmpty);
    });

    test('every env file agrees with ios/Flutter/GoogleSignIn.xcconfig', () {
      final xcconfig = File('ios/Flutter/GoogleSignIn.xcconfig').readAsStringSync();
      final registered = xcconfigSetting(xcconfig, 'GOOGLE_REVERSED_CLIENT_ID');
      expect(registered, isNotNull, reason: 'the xcconfig must set GOOGLE_REVERSED_CLIENT_ID');
      for (final name in ['dev', 'remote', 'prod', 'ci']) {
        expect(googleClientProblem(_envFile(name), registered!), isNull, reason: 'env/$name.json');
      }
    });

    test('reads a setting from xcconfig text', () {
      const text =
          '// GOOGLE_REVERSED_CLIENT_ID = commented\nGOOGLE_REVERSED_CLIENT_ID = $scheme\n';
      expect(xcconfigSetting(text, 'GOOGLE_REVERSED_CLIENT_ID'), scheme);
      expect(xcconfigSetting('GOOGLE_REVERSED_CLIENT_ID =\n', 'GOOGLE_REVERSED_CLIENT_ID'), '');
      expect(xcconfigSetting('APP_LINK_HOST = a.b\n', 'GOOGLE_REVERSED_CLIENT_ID'), isNull);
    });
  });
}
