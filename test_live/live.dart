// Helpers for the live suite: real HTTP against the local backend
// (`../lamma-backend`, `npx nest start`) and checks against its Postgres.
//
//   flutter test test_live --concurrency=1
//
// Uses the seeded dev users (tester1..3@dev.local / Passw0rd!).
import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:lamma/core/auth/auth_state.dart';
import 'package:lamma/core/auth/user.dart';
import 'package:lamma/core/network/api_client.dart';
import 'package:lamma/core/providers/core_providers.dart';
import 'package:lamma/core/socket/game_socket.dart';
import 'package:lamma/core/storage/prefs.dart';
import 'package:lamma/features/play/engine/reveal_hold.dart';
import 'package:lamma/features/progress/data/progress_repository.dart';
import 'package:shared_preferences/shared_preferences.dart';

const apiUrl = String.fromEnvironment('API_URL', defaultValue: 'http://127.0.0.1:3100/api');

/// A signed-in dev user with a client that behaves like the app's.
class LiveUser {
  LiveUser._(this.session, this.api);

  final Session session;
  final ApiClient api;

  String get id => session.user.id;
  String get token => session.accessToken;

  static final _cache = <String, LiveUser>{};

  /// Sessions shared by every test file (each runs in its own isolate), so
  /// the suite stays under the login limit (60 per hour per network).
  static final _store = File('build/test_live_sessions.json');

  static Future<LiveUser> signIn(String email) async {
    final cached = _cache[email];
    if (cached != null) return cached;
    final session = await _session(email);
    final api = ApiClient(
      baseUrl: apiUrl,
      wireLocale: () => 'ar-EG',
      accessToken: () => session.accessToken,
      refresh: () async => null,
      onSessionExpired: () {},
    );
    return _cache[email] = LiveUser._(session, api);
  }

  /// A stored session if its token still works, else a refreshed one, else a
  /// fresh login; whatever comes out is stored for the next file.
  static Future<Session> _session(String email) async {
    final dio = Dio(BaseOptions(baseUrl: apiUrl));
    final all = _store.existsSync()
        ? jsonDecode(_store.readAsStringSync()) as Map<String, dynamic>
        : <String, dynamic>{};
    var session = all[email] == null ? null : Session.fromJson(all[email] as Map<String, dynamic>);
    if (session != null) {
      try {
        await dio.get<dynamic>(
          '/auth/me',
          options: Options(headers: {'Authorization': 'Bearer ${session.accessToken}'}),
        );
      } on DioException {
        try {
          final res = await dio.post<Map<String, dynamic>>(
            '/auth/refresh',
            data: {'refreshToken': session.refreshToken},
          );
          session = Session.fromJson(res.data!);
        } on DioException {
          session = null;
        }
      }
    }
    session ??= Session.fromJson(
      (await dio.post<Map<String, dynamic>>(
        '/auth/login',
        data: {'email': email, 'password': 'Passw0rd!'},
      )).data!,
    );
    all[email] = session.toJson();
    _store
      ..createSync(recursive: true)
      ..writeAsStringSync(jsonEncode(all));
    return session;
  }
}

class _SignedIn extends AuthController {
  _SignedIn(this.session);

  final Session session;

  @override
  AuthState build() => SignedIn(session);
}

class _QuietProgress extends ProgressVersion {
  @override
  int build() => 0;
}

/// A container whose providers talk to the live backend as [user]. With
/// [socket], it also opens the app's real game socket for that user.
Future<ProviderContainer> liveContainer(LiveUser user, {bool socket = false}) async {
  // test_live sits outside test/, so the analyzer does not know it is a test.
  // ignore: invalid_use_of_visible_for_testing_member
  SharedPreferences.setMockInitialValues({});
  final prefs = await Prefs.load();
  final c = ProviderContainer(
    overrides: [
      prefsProvider.overrideWithValue(prefs),
      apiClientProvider.overrideWithValue(user.api),
      authControllerProvider.overrideWith(() => _SignedIn(user.session)),
      if (socket)
        gameSocketProvider.overrideWith((ref) {
          final s = GameSocket(
            tokenProvider: () => user.token,
            url: '${apiUrl.replaceFirst(RegExp(r'/api$'), '')}/game',
          )..connect();
          ref.onDispose(s.dispose);
          return s;
        })
      else
        gameSocketProvider.overrideWithValue(null),
      progressVersionProvider.overrideWith(_QuietProgress.new),
      // These tests answer back-to-back; the reveal hold is a screen beat, not a scoring rule.
      revealHoldPolicyProvider.overrideWithValue(RevealHoldPolicy.none),
    ],
  );
  addTearDown(c.dispose);
  return c;
}

/// One value from the local database (`docker exec lamma-db psql`).
Future<String> sql(String query) async {
  final r = await Process.run('docker', [
    'exec',
    'lamma-db',
    'psql',
    '-U',
    'lamma',
    '-d',
    'lamma',
    '-tAc',
    query,
  ]);
  if (r.exitCode != 0) throw StateError('psql failed: ${r.stderr}');
  return (r.stdout as String).trim();
}

/// SQL string literal.
String q(String s) => "'${s.replaceAll("'", "''")}'";

/// Golden fixtures as published by `npm run db:seed`, keyed by fixture name.
Future<Map<String, Map<String, dynamic>>> fixtureCards(LiveUser user) async {
  final out = <String, Map<String, dynamic>>{};
  String? cursor;
  do {
    final page = await user.api.get(
      '/quizzes',
      query: {'limit': 50, 'cursor': cursor},
      parse: asJson,
    );
    for (final card in (page['items'] as List<dynamic>).cast<Map<String, dynamic>>()) {
      for (final t in (card['tags'] as List<dynamic>? ?? const []).cast<String>()) {
        if (t.startsWith('fixture:')) out[t.substring(8)] = card;
      }
    }
    cursor = page['nextCursor'] as String?;
  } while (cursor != null);
  return out;
}

/// The fixture's full document (answers included), from the contracts folder.
Map<String, dynamic> fixtureDoc(String name) =>
    (jsonDecode(File('packages/lamma_contracts/contracts/fixtures/$name.json').readAsStringSync())
            as Map<String, dynamic>)['doc']
        as Map<String, dynamic>;

/// The app tests initialize a binding that blocks real HTTP; live tests need it.
void allowRealHttp() {
  TestWidgetsFlutterBinding.ensureInitialized();
  HttpOverrides.global = null;
}
