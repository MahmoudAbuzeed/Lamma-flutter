import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:integration_test/integration_test.dart';
import 'package:lamma/app/bootstrap.dart' as app;
import 'package:lamma/core/app_mode/app_mode.dart';
import 'package:lamma/core/config/env.dart';
import 'package:lamma/core/router/routes.dart';
import 'package:lamma/core/storage/prefs.dart';
import 'package:lamma/core/storage/token_store.dart';
import 'package:lamma/features/home/presentation/main_shell.dart';
import 'package:lamma/features/play/inputs/typed_answer_field.dart';

/// Frame timings on the CLASSIC play screen while typing, character by
/// character. Run in profile mode on a real device (the simulator has no
/// profile mode), with API_URL pointing at a backend the phone can reach:
///
///   flutter drive --profile -d DEVICE_ID --driver=test_driver/perf_driver.dart \
///     --target=integration_test/play_perf_test.dart --dart-define-from-file=ENV_JSON
///
/// The summary lands in build/typing_frames.timeline_summary.json.
void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  const answers = ['القاهرة', 'الرياض', 'أبوظبي', 'الرباط', 'بيروت', 'نواكشوط'];
  final api = Dio(BaseOptions(baseUrl: Env.apiUrl));

  Future<void> pumpUntil(WidgetTester tester, Finder finder) async {
    final end = DateTime.now().add(const Duration(seconds: 30));
    while (DateTime.now().isBefore(end)) {
      await tester.pump(const Duration(milliseconds: 200));
      if (finder.evaluate().isNotEmpty) return;
    }
    throw TestFailure('Timed out waiting for $finder');
  }

  testWidgets('typing on the classic play screen stays within the frame budget', (tester) async {
    final login = await api.post<Map<String, dynamic>>(
      '/auth/login',
      data: {'email': 'tester1@dev.local', 'password': 'Passw0rd!'},
    );
    final token = login.data!['accessToken'] as String;
    await TokenStore().save(
      accessToken: token,
      refreshToken: login.data!['refreshToken'] as String,
    );
    final list = await api.get<Map<String, dynamic>>(
      '/quizzes',
      queryParameters: {'limit': 50, 'lang': 'ar-EG', 'format': 'CLASSIC'},
      options: Options(headers: {'Authorization': 'Bearer $token'}),
    );
    final quizId =
        (list.data!['items'] as List<dynamic>).cast<Map<String, dynamic>>().firstWhere(
              (q) => (q['tags'] as List<dynamic>).contains('fixture:classic-1'),
            )['id']
            as String;

    // A device with no stored choice opens on the two doors, not on Home.
    await (await Prefs.load()).setAppMode(AppMode.solo.name);
    await app.bootstrap();
    await pumpUntil(tester, find.byType(MainShell));
    unawaited(
      GoRouter.of(tester.element(find.byType(MainShell))).push(Routes.play(quizId, 'classic')),
    );
    await pumpUntil(tester, find.byType(TypedAnswerField));
    await tester.pump(const Duration(seconds: 2));

    final field = find.descendant(
      of: find.byType(TypedAnswerField),
      matching: find.byType(EditableText),
    );
    await binding.watchPerformance(() async {
      for (final answer in answers) {
        final chars = answer.runes.map(String.fromCharCode).toList();
        for (var i = 1; i <= chars.length; i++) {
          await tester.enterText(field, chars.take(i).join());
          await tester.pump(const Duration(milliseconds: 90));
        }
        await tester.pump(const Duration(milliseconds: 400));
      }
    }, reportKey: 'typing_frames');
  });
}
