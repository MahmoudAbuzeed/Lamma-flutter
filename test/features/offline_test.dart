import 'package:flutter_test/flutter_test.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:lamma/core/auth/auth_state.dart';
import 'package:lamma/core/auth/user.dart';
import 'package:lamma/core/network/api_exception.dart';
import 'package:lamma/core/network/error_envelope.dart';
import 'package:lamma/core/providers/core_providers.dart';
import 'package:lamma/core/storage/prefs.dart';
import 'package:lamma/features/play/data/play_outbox.dart';
import 'package:lamma/features/play/domain/play_models.dart';
import 'package:lamma/features/quiz/data/quiz_repository.dart';
import 'package:lamma/features/quiz/domain/quiz_card.dart';
import 'package:lamma/features/quiz/domain/quiz_detail.dart';
import 'package:lamma/features/studio/data/draft_cache.dart';
import 'package:mocktail/mocktail.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Repo extends Mock implements QuizRepository;

class _SignedInAs extends AuthController {
  _SignedInAs(this.id);

  final String id;

  @override
  AuthState build() => SignedIn(
    Session(
      user: User(id: id, name: 'Tester'),
      accessToken: 'a',
      refreshToken: 'r',
    ),
  );
}

const _result = PlayResult(playId: 'p', score: 10, maxScore: 10, correct: 1, total: 1);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Prefs prefs;
  late _Repo repo;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    prefs = await Prefs.load();
    repo = _Repo();
  });

  ProviderContainer container({String userId = 'u1'}) {
    final c = ProviderContainer(
      overrides: [
        prefsProvider.overrideWithValue(prefs),
        authControllerProvider.overrideWith(() => _SignedInAs(userId)),
        quizRepositoryProvider.overrideWithValue(repo),
        gameSocketProvider.overrideWithValue(null),
      ],
    );
    addTearDown(c.dispose);
    return c;
  }

  group('play outbox', () {
    test('a queued play survives a restart and is sent on flush', () async {
      when(() => repo.submitPlayJson(any(), any())).thenThrow(const ApiNetworkError());
      final first = container();
      await first
          .read(playOutboxProvider.notifier)
          .add(userId: 'u1', quizId: 'q1', body: {'modeId': 'm', 'answers': <dynamic>[]});
      expect(await first.read(playOutboxProvider.notifier).flush(), 0);
      expect(prefs.pendingPlays, hasLength(1));

      when(() => repo.submitPlayJson(any(), any())).thenAnswer((_) async => _result);
      final second = container();
      expect(second.read(playOutboxProvider), hasLength(1));
      expect(await second.read(playOutboxProvider.notifier).flush(), 1);
      expect(second.read(playOutboxProvider), isEmpty);
      expect(prefs.pendingPlays, isEmpty);
      verify(() => repo.submitPlayJson('q1', any())).called(greaterThanOrEqualTo(1));
    });

    test('a play the server refuses is dropped; a 5xx keeps it', () async {
      final c = container();
      final outbox = c.read(playOutboxProvider.notifier);
      await outbox.add(userId: 'u1', quizId: 'q1', body: const {});
      when(() => repo.submitPlayJson(any(), any())).thenThrow(
        ApiHttpError(ErrorEnvelope.fromJson(const {'code': 'INTERNAL'}, fallbackStatus: 503)),
      );
      await outbox.flush();
      expect(c.read(playOutboxProvider), hasLength(1));
      when(() => repo.submitPlayJson(any(), any())).thenThrow(
        ApiHttpError(ErrorEnvelope.fromJson(const {'code': 'VALIDATION'}, fallbackStatus: 400)),
      );
      await outbox.flush();
      expect(c.read(playOutboxProvider), isEmpty);
    });

    test('a play that lands refreshes its quiz, so a topic deals the next round', () async {
      var fetched = 0;
      when(() => repo.detail('q1')).thenAnswer((_) async {
        fetched++;
        return const QuizDetail(
          card: QuizCard(id: 'q1', title: 'Topic', drawCount: 10),
        );
      });
      when(() => repo.submitPlayJson(any(), any())).thenAnswer((_) async => _result);
      final c = container();
      final sub = c.listen(quizDetailProvider('q1'), (_, _) {});
      addTearDown(sub.close);
      await c.read(quizDetailProvider('q1').future);
      expect(fetched, 1);

      await c.read(playOutboxProvider.notifier).add(userId: 'u1', quizId: 'q1', body: const {});
      expect(await c.read(playOutboxProvider.notifier).flush(), 1);
      await c.read(quizDetailProvider('q1').future);
      expect(fetched, 2);
    });

    test("another user's plays wait for that user", () async {
      final c = container(userId: 'u2');
      await c.read(playOutboxProvider.notifier).add(userId: 'u1', quizId: 'q1', body: const {});
      expect(await c.read(playOutboxProvider.notifier).flush(), 0);
      verifyNever(() => repo.submitPlayJson(any(), any()));
      expect(c.read(playOutboxProvider), hasLength(1));
    });
  });

  group('draft cache', () {
    test('keeps unsaved edits per quiz and user until removed', () async {
      final cache = DraftCache(prefs);
      await cache.write('q1', userId: 'u1', doc: {'items': <dynamic>[]}, title: 'T');
      expect(cache.read('q1', userId: 'u1')?.title, 'T');
      expect(cache.read('q1', userId: 'u2'), isNull);
      expect(cache.read('q2', userId: 'u1'), isNull);
      await cache.remove('q1');
      expect(cache.read('q1', userId: 'u1'), isNull);
    });
  });
}
