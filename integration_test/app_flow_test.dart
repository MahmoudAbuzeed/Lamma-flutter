import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:integration_test/integration_test.dart';
import 'package:lamma/app/bootstrap.dart' as app;
import 'package:lamma/core/app_mode/app_mode.dart';
import 'package:lamma/core/config/env.dart';
import 'package:lamma/core/l10n/l10n.dart';
import 'package:lamma/core/router/routes.dart';
import 'package:lamma/core/storage/prefs.dart';
import 'package:lamma/core/storage/token_store.dart';
import 'package:lamma/features/home/presentation/main_shell.dart';
import 'package:lamma/features/play/inputs/typed_answer_field.dart';
import 'package:lamma/features/play/presentation/results_screen.dart';

/// Runs against the local backend with the seeded dev data:
///
///   flutter test integration_test --dart-define-from-file=env/dev.json -d "iPhone 16"
///
/// Signs in as tester1 through the API, plays the `fixture:classic-1` quiz by
/// typing every answer, then checks the play on the server and the leaderboard.
void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  // Answers of contracts/fixtures/classic-1.json (the device cannot read the
  // host's fixture files).
  const classic1Answers = ['القاهرة', 'الرياض', 'أبوظبي', 'الرباط', 'بيروت', 'نواكشوط'];

  final api = Dio(BaseOptions(baseUrl: Env.apiUrl));

  Future<String> signInTester1() async {
    final res = await api.post<Map<String, dynamic>>(
      '/auth/login',
      data: {'email': 'tester1@dev.local', 'password': 'Passw0rd!'},
    );
    final body = res.data!;
    await TokenStore().save(
      accessToken: body['accessToken'] as String,
      refreshToken: body['refreshToken'] as String,
    );
    return body['accessToken'] as String;
  }

  Future<Map<String, dynamic>> fixtureQuiz(String token, String fixture) async {
    final res = await api.get<Map<String, dynamic>>(
      '/quizzes',
      queryParameters: {'limit': 50, 'lang': 'ar-EG', 'format': 'CLASSIC'},
      options: Options(headers: {'Authorization': 'Bearer $token'}),
    );
    return (res.data!['items'] as List<dynamic>).cast<Map<String, dynamic>>().firstWhere(
      (q) => (q['tags'] as List<dynamic>).contains('fixture:$fixture'),
    );
  }

  /// The lantern mascot animates forever, so frames never settle: pump until
  /// [finder] shows up instead of `pumpAndSettle`.
  Future<void> pumpUntil(
    WidgetTester tester,
    Finder finder, {
    Duration timeout = const Duration(seconds: 20),
  }) async {
    final end = DateTime.now().add(timeout);
    while (DateTime.now().isBefore(end)) {
      await tester.pump(const Duration(milliseconds: 200));
      if (finder.evaluate().isNotEmpty) return;
    }
    throw TestFailure('Timed out waiting for $finder');
  }

  testWidgets('tester1 plays classic-1 by typing and reaches the leaderboard', (tester) async {
    final token = await signInTester1();
    final quiz = await fixtureQuiz(token, 'classic-1');
    final quizId = quiz['id'] as String;
    final startedAt = DateTime.now().toUtc();

    // A device with no stored choice opens on the two doors, not on Home.
    await (await Prefs.load()).setAppMode(AppMode.solo.name);
    await app.bootstrap();
    await pumpUntil(tester, find.byType(MainShell));

    final context = tester.element(find.byType(MainShell));
    // The default official mode, by slug. push() completes only when the page
    // pops, so it is not awaited.
    unawaited(GoRouter.of(context).push(Routes.play(quizId, 'classic')));
    await pumpUntil(tester, find.byType(TypedAnswerField));
    // The preload and the start sound run before the clock starts.
    await tester.pump(const Duration(seconds: 2));

    final field = find.descendant(
      of: find.byType(TypedAnswerField),
      matching: find.byType(EditableText),
    );
    for (final answer in classic1Answers) {
      await tester.enterText(field, answer);
      await tester.pump(const Duration(milliseconds: 400));
    }

    // All six answered: the play finishes, submits and shows the results (a
    // perfect run shows the "perfect" line rather than "6 / 6").
    await pumpUntil(tester, find.byType(ResultsScreen), timeout: const Duration(seconds: 30));
    await tester.pump(const Duration(seconds: 2));
    expect(find.text('6 / 6').evaluate().isNotEmpty || _perfectShown(tester), isTrue);

    final auth = Options(headers: {'Authorization': 'Bearer $token'});
    final plays = await api.get<Map<String, dynamic>>(
      '/me/plays',
      queryParameters: {'limit': 1},
      options: auth,
    );
    final latest = (plays.data!['items'] as List<dynamic>).first as Map<String, dynamic>;
    expect((latest['quiz'] as Map)['id'], quizId);
    expect(DateTime.parse(latest['createdAt'] as String).isAfter(startedAt), isTrue);
    expect((latest['correct'], latest['total']), (6, 6));
    expect(latest['finished'], isTrue);

    final board = await api.get<Map<String, dynamic>>(
      '/quizzes/$quizId/leaderboard',
      queryParameters: {'modeId': latest['modeId']},
      options: auth,
    );
    final me = board.data!['me'] as Map<String, dynamic>?;
    expect(me, isNotNull);
    expect((me!['bestScore'] as num) >= (latest['score'] as num), isTrue);
  });
}

bool _perfectShown(WidgetTester tester) {
  final l10n = tester.element(find.byType(ResultsScreen)).l10n;
  return find.text(l10n.perfect).evaluate().isNotEmpty;
}
