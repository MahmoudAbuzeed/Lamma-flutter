import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lamma/core/auth/auth_repository.dart';
import 'package:lamma/core/auth/session_manager.dart';
import 'package:lamma/core/auth/user.dart';
import 'package:lamma/core/network/api_client.dart';
import 'package:lamma/core/network/api_exception.dart';
import 'package:lamma/core/providers/core_providers.dart';
import 'package:lamma/core/socket/socket_state.dart';
import 'package:lamma/core/storage/token_store.dart';
import 'package:lamma/features/match/data/match_controller.dart';
import 'package:lamma/features/media/data/media_repository.dart';
import 'package:lamma/features/play/domain/answer_payload.dart';
import 'package:lamma/features/play/domain/play_models.dart';
import 'package:lamma/features/play/engine/play_session.dart';
import 'package:lamma/features/play/engine/play_session_state.dart';
import 'package:lamma/features/progress/data/progress_repository.dart';
import 'package:lamma/features/quiz/data/quiz_repository.dart';
import 'package:lamma/features/quiz/domain/quiz_document.dart';
import 'package:lamma/features/rooms/data/room_controller.dart';
import 'package:lamma/features/showdown/data/showdown_controller.dart';

import 'live.dart';

class _MemoryTokens extends TokenStore {
  String? access;
  String? refresh;

  @override
  String? get accessToken => access;
  @override
  String? get refreshToken => refresh;

  @override
  Future<void> save({required String accessToken, required String refreshToken}) async {
    access = accessToken;
    refresh = refreshToken;
  }

  @override
  Future<void> clear() async => access = refresh = null;
}

Future<Session> _login(String email) async {
  final res = await Dio(BaseOptions(baseUrl: apiUrl))
      .post<Map<String, dynamic>>('/auth/login', data: {'email': email, 'password': 'Passw0rd!'});
  return Session.fromJson(res.data!);
}

ApiClient _client(String token) => ApiClient(
  baseUrl: apiUrl,
  wireLocale: () => 'en',
  accessToken: () => token,
  refresh: () async => null,
  onSessionExpired: () {},
);

/// The code the server mailed for a guest's pending email sign-up. It is held in
/// Redis until confirmed (`auth:guest-upgrade:<id>` in `lamma-redis`).
Future<String> _guestUpgradeCode(String userId) async {
  final r = await Process.run('docker', [
    'exec',
    'lamma-redis',
    'redis-cli',
    'GET',
    'auth:guest-upgrade:$userId',
  ]);
  if (r.exitCode != 0) throw StateError('redis-cli failed: ${r.stderr}');
  final pending = jsonDecode((r.stdout as String).trim()) as Map<String, dynamic>;
  return pending['otp'] as String;
}

Future<String> _errorCode(Future<Object?> call) async {
  try {
    await call;
  } on ApiHttpError catch (e) {
    return e.code;
  }
  return 'none';
}

void main() {
  allowRealHttp();

  test('auth: refresh rotates, a reused refresh token is refused', () async {
    final s = await _login('tester3@dev.local');
    final tokens = _MemoryTokens()
      ..access = s.accessToken
      ..refresh = s.refreshToken;
    final manager = SessionManager(
      tokens: tokens,
      refreshClient: () => buildRefreshDio(baseUrl: apiUrl),
    );
    final rotated = await manager.refresh();
    expect(rotated, isNotNull);
    expect(rotated!.refreshToken, isNot(s.refreshToken));
    expect(tokens.refresh, rotated.refreshToken, reason: 'the new pair is stored');
    expect((await AuthRepository(_client(rotated.accessToken)).me()).id, s.user.id);

    final reuse = await _errorCode(
      buildRefreshDio(baseUrl: apiUrl)
          .post<dynamic>('/auth/refresh', data: {'refreshToken': s.refreshToken})
          .catchError((Object e) => throw ApiClient.mapDioError(e as DioException)),
    );
    expect(reuse, startsWith('REFRESH_'));
  });

  test('auth: sign out everywhere ends the other sessions', () async {
    final a = await _login('tester3@dev.local');
    final b = await _login('tester3@dev.local');
    await AuthRepository(_client(a.accessToken)).logout(everywhere: true);
    final code = await _errorCode(AuthRepository(_client(b.accessToken)).me());
    expect(code, anyOf('SESSION_SIGNED_OUT', 'UNAUTHORIZED'));
  });

  test('auth: a guest session can rename itself and be deleted', () async {
    // Local reset of the 5-per-network daily sign-up limit (MOBILE_HANDOFF §2).
    await sql('DELETE FROM "SignupAttempt"');
    final guest = await AuthRepository(_client('')).guest(locale: 'ar-EG');
    expect(guest.user.isGuest, isTrue);
    final repo = AuthRepository(_client(guest.accessToken));
    final renamed = await repo.patchMe({'name': 'Live Guest'});
    expect(renamed.name, 'Live Guest');
    expect(await sql('SELECT name FROM "User" WHERE id = ${q(guest.user.id)}'), 'Live Guest');
    await repo.deleteAccount();
    expect(await sql('SELECT count(*) FROM "User" WHERE id = ${q(guest.user.id)}'), '0');
  });

  test('auth: a guest signs up by email and stays the same account', () async {
    await sql('DELETE FROM "SignupAttempt"');
    final guest = await AuthRepository(_client('')).guest(locale: 'ar-EG');
    final id = guest.user.id;
    await sql('UPDATE "User" SET xp = 70 WHERE id = ${q(id)}');
    final repo = AuthRepository(_client(guest.accessToken));
    final email = 'live-up-${DateTime.now().microsecondsSinceEpoch}@test.local';

    final asked = await repo.upgradeGuest(
      name: 'Live Upgrade',
      email: email,
      password: 'Passw0rd!',
      ageConfirmed: true,
    );
    expect(asked.email, email);
    // Nothing exists under the email yet, and the guest is still a guest.
    expect(await sql('SELECT count(*) FROM "User" WHERE email = ${q(email)}'), '0');
    expect((await repo.me()).isGuest, isTrue);
    expect(await _errorCode(repo.confirmGuestUpgrade('000000')), 'OTP_INVALID');

    await repo.resendGuestUpgrade();
    final session = await repo.confirmGuestUpgrade(await _guestUpgradeCode(id));
    expect(session.user.id, id);
    expect(session.user.isGuest, isFalse);
    expect(session.user.email, email);
    expect(session.user.name, 'Live Upgrade');
    expect(session.user.xp, 70);
    // The guest's own token still works, now for the account.
    expect((await repo.me()).email, email);
    final login = await Dio(BaseOptions(baseUrl: apiUrl))
        .post<Map<String, dynamic>>('/auth/login', data: {'email': email, 'password': 'Passw0rd!'});
    expect(Session.fromJson(login.data!).user.id, id);
    expect(await _errorCode(repo.confirmGuestUpgrade('000000')), 'NOT_A_GUEST');

    await AuthRepository(_client(session.accessToken)).deleteAccount();
  });

  test('profile photo: uploaded, set by id, served by a public link, removed', () async {
    await sql('DELETE FROM "SignupAttempt"');
    final guest = await AuthRepository(_client('')).guest(locale: 'en');
    final api = _client(guest.accessToken);
    final repo = AuthRepository(api);
    // A 1x1 PNG.
    final png = base64Decode(
      'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8z8BQDwAEhQGAhKmMIQAAAABJRU5ErkJggg==',
    );
    final asset = await MediaRepository(api).upload(bytes: png, mime: 'image/png', kind: 'IMAGE');
    final mediaId = asset['id'] as String;

    expect(
      await _errorCode(repo.patchMe({'avatarUrl': 'https://example.com/a.png'})),
      'VALIDATION',
    );
    final withPhoto = await repo.patchMe({'avatarMediaId': mediaId});
    expect(withPhoto.avatarUrl, endsWith('/api/media/$mediaId/avatar'));

    // No token: this is what an image widget on another player's phone does.
    final open = Dio(
      BaseOptions(followRedirects: false, validateStatus: (s) => s != null && s < 400),
    );
    final link = await open.get<dynamic>('$apiUrl/media/$mediaId/avatar');
    expect(link.statusCode, 302);
    expect(link.headers.value('cache-control'), 'public, max-age=300');
    final target = link.headers.value('location')!.replaceFirst('//localhost:', '//127.0.0.1:');
    final picture = await open.get<List<int>>(
      target,
      options: Options(responseType: ResponseType.bytes),
    );
    expect(picture.statusCode, 200);
    expect(picture.headers.value('content-type'), 'image/webp');
    expect(picture.data, isNotEmpty);

    final cleared = await repo.patchMe({'avatarMediaId': null});
    expect(cleared.avatarUrl, isNull);
    // The asset it replaced is deleted in the background.
    var left = '1';
    for (var i = 0; i < 40 && left != '0'; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 100));
      left = await sql('SELECT count(*) FROM "MediaAsset" WHERE id = ${q(mediaId)}');
    }
    expect(left, '0');
    await repo.deleteAccount();
  });

  test('daily dose: a DAILY play marks today as played', () async {
    final t1 = await LiveUser.signIn('tester1@dev.local');
    final progress = ProgressRepository(t1.api);
    final daily = await progress.daily(lang: 'ar-EG');
    final quiz = daily.quiz;
    expect(quiz, isNotNull, reason: 'a dose is seeded for today');
    final c = await liveContainer(t1);
    final args = PlayArgs(
      quizId: quiz!.id,
      modeRef: daily.modeId ?? 'classic',
      context: PlayContext.daily,
    );
    c.listen(playSessionProvider(args), (_, _) {});
    await _until(() => c.read(playSessionProvider(args)).status != PlayStatus.loading, 'ready');
    c.read(playSessionProvider(args).notifier)
      ..start()
      ..giveUp();
    await _until(() => c.read(playSessionProvider(args)).result != null, 'daily result');
    final playId = c.read(playSessionProvider(args)).result!.playId;
    expect(await sql('SELECT context FROM "QuizPlay" WHERE id = ${q(playId)}'), 'DAILY');
    expect((await progress.daily(lang: 'ar-EG')).isPlayed, isTrue);
  });

  test('dispute: a wrong guess is refused with a reason', () async {
    final t1 = await LiveUser.signIn('tester1@dev.local');
    final quiz = (await fixtureCards(t1))['classic-1']!;
    final res = await QuizRepository(t1.api)
        .dispute(quiz['id'] as String, itemId: 'i1', typed: 'zzzz qqqq');
    expect(res['accepted'], isFalse);
    expect(res['reason'], isA<String>());
  });

  test('showdown: queue alone, a bot steps in, the match reaches the podium', () async {
    final t3 = await LiveUser.signIn('tester3@dev.local');
    final c = await liveContainer(t3, socket: true);
    await _until(() => c.read(gameSocketProvider)!.state.value is SocketConnected, 'socket up');
    c.listen(showdownControllerProvider, (_, _) {});
    await c.read(showdownControllerProvider.notifier).queue(lang: 'ar-EG');
    await _until(
      () => c.read(showdownControllerProvider).status == ShowdownStatus.matched,
      'matched',
      timeout: const Duration(seconds: 30),
    );
    final sd = c.read(showdownControllerProvider);
    expect(sd.isBot, isTrue);
    final room = roomControllerProvider(sd.roomId!);
    c.listen(room, (_, _) {});
    expect(await c.read(room.notifier).join(), isTrue);
    await _until(() => c.read(room).matchId != null || sd.matchId != null, 'match id');
    final matchId = c.read(room).matchId ?? sd.matchId!;

    var answered = -1;
    var readied = -1;
    c.listen(matchControllerProvider(matchId), (_, s) async {
      final item = s.item;
      if (item == null) return;
      final n = c.read(matchControllerProvider(matchId).notifier);
      if (readied != item.itemIdx) {
        readied = item.itemIdx;
        await n.mediaReady(item.itemIdx);
      }
      if (s.canAnswer && answered != item.itemIdx) {
        answered = item.itemIdx;
        await n.answer(_anyAnswer(item.item.input.kind.wire, item.item.input.options));
      }
    });
    await _until(
      () => c.read(matchControllerProvider(matchId)).podium != null,
      'podium',
      timeout: const Duration(minutes: 4),
    );
    final podium = c.read(matchControllerProvider(matchId)).podium!;
    expect(podium.standings.length, 2);
    expect(podium.standings.map((s) => s.userId), contains(t3.id));
  }, timeout: const Timeout(Duration(minutes: 5)));
}

/// Something valid for the input, right or wrong (the Showdown quiz varies).
AnswerPayload _anyAnswer(String kind, List<Option>? options) => switch (kind) {
  'mcq' when options != null && options.isNotEmpty => OptionAnswer(options.first.id),
  'true_false' => const TrueFalseAnswer(true),
  _ => const TextAnswer('x'),
};

Future<void> _until(
  bool Function() check,
  String what, {
  Duration timeout = const Duration(seconds: 20),
}) async {
  final end = DateTime.now().add(timeout);
  while (DateTime.now().isBefore(end)) {
    if (check()) return;
    await Future<void>.delayed(const Duration(milliseconds: 100));
  }
  fail('timed out waiting for $what');
}
