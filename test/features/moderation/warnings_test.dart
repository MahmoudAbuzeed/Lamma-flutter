import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:lamma/core/auth/auth_state.dart';
import 'package:lamma/core/network/api_exception.dart';
import 'package:lamma/core/network/error_envelope.dart';
import 'package:lamma/core/providers/core_providers.dart';
import 'package:lamma/features/moderation/data/moderation_repository.dart';
import 'package:lamma/features/moderation/data/pending_warnings.dart';
import 'package:lamma/features/moderation/domain/moderation_models.dart';
import 'package:lamma/features/moderation/presentation/warning_gate.dart';
import 'package:mocktail/mocktail.dart';

import '../../helpers/fake_socket.dart';
import '../../helpers/pump_screen.dart';

class _Moderation extends Mock implements ModerationRepository;

void main() {
  late _Moderation repo;

  setUp(() {
    repo = _Moderation();
    when(() => repo.acknowledge(any())).thenAnswer((_) async {});
  });

  group('PendingWarnings', () {
    late FakeGameSocket socket;
    late ProviderContainer container;

    ProviderContainer make({bool signedIn = true}) {
      socket = FakeGameSocket();
      final c = ProviderContainer(
        overrides: [
          gameSocketProvider.overrideWithValue(socket),
          moderationRepositoryProvider.overrideWithValue(repo),
          authControllerProvider.overrideWith(
            () => FixedAuth(signedIn ? memberAuth() : const SignedOut()),
          ),
        ],
      )..listen(pendingWarningsProvider, (_, _) {});
      addTearDown(() async {
        c.dispose();
        await socket.closeEvents();
      });
      return c;
    }

    test('reads the warnings not acknowledged yet when someone is signed in', () async {
      when(() => repo.myWarnings())
          .thenAnswer((_) async => const [MyWarning(id: 'w1', reason: 'Language')]);
      container = make();
      await flush();
      expect(container.read(pendingWarningsProvider).map((w) => w.id), ['w1']);
    });

    test('nobody signed in reads nothing', () async {
      container = make(signedIn: false);
      await flush();
      verifyNever(() => repo.myWarnings());
      expect(container.read(pendingWarningsProvider), isEmpty);
    });

    test('a live warning is added once, and acknowledging it takes it away', () async {
      when(() => repo.myWarnings()).thenAnswer((_) async => const []);
      container = make();
      await flush();
      final event = {
        'warning': {'id': 'w2', 'reason': 'Spam', 'createdAt': '2026-12-17T10:00:00.000Z'},
        'warningCount': 2,
      };
      socket
        ..push('moderation:warning', event)
        ..push('moderation:warning', event);
      await flush();
      expect(container.read(pendingWarningsProvider).single.reason, 'Spam');

      await container.read(pendingWarningsProvider.notifier).acknowledge('w2');
      verify(() => repo.acknowledge('w2')).called(1);
      expect(container.read(pendingWarningsProvider), isEmpty);
    });

    test('a warning the server no longer has goes; a failed call keeps it', () async {
      when(() => repo.myWarnings())
          .thenAnswer((_) async => const [MyWarning(id: 'gone'), MyWarning(id: 'kept')]);
      when(() => repo.acknowledge('gone')).thenThrow(
        ApiHttpError(ErrorEnvelope.fromJson({'code': 'WARNING_NOT_FOUND'}, fallbackStatus: 404)),
      );
      when(
        () => repo.acknowledge('kept'),
      ).thenThrow(ApiHttpError(ErrorEnvelope.fromJson({'code': 'INTERNAL'}, fallbackStatus: 500)));
      container = make();
      await flush();
      final pending = container.read(pendingWarningsProvider.notifier);
      await pending.acknowledge('gone');
      await expectLater(pending.acknowledge('kept'), throwsA(isA<ApiHttpError>()));
      expect(container.read(pendingWarningsProvider).map((w) => w.id), ['kept']);
    });
  });

  group('WarningGate', () {
    testWidgets('covers the screen with the reason until the player understands', (tester) async {
      when(() => repo.myWarnings()).thenAnswer(
        (_) async => const [MyWarning(id: 'w1', reason: 'Please keep the camera decent')],
      );
      await pumpScreen(
        tester,
        const SizedBox.expand(child: Stack(children: [Text('underneath'), WarningGate()])),
        overrides: [moderationRepositoryProvider.overrideWithValue(repo)],
      );
      expect(find.byKey(const ValueKey('warning-gate')), findsOneWidget);
      expect(find.text('A warning from the Lamma team'), findsOneWidget);
      expect(find.text('Please keep the camera decent'), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('warning-ack')));
      await settle(tester);
      verify(() => repo.acknowledge('w1')).called(1);
      expect(find.byKey(const ValueKey('warning-gate')), findsNothing);
    });

    testWidgets('shows nothing without a warning', (tester) async {
      when(() => repo.myWarnings()).thenAnswer((_) async => const []);
      await pumpScreen(
        tester,
        const SizedBox.expand(child: Stack(children: [Text('underneath'), WarningGate()])),
        overrides: [moderationRepositoryProvider.overrideWithValue(repo)],
      );
      expect(find.byKey(const ValueKey('warning-gate')), findsNothing);
    });
  });
}
