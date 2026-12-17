import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lamma/core/auth/auth_state.dart';
import 'package:lamma/core/auth/user.dart';
import 'package:lamma/features/moderation/data/moderation_repository.dart';
import 'package:lamma/features/moderation/domain/moderation_models.dart';
import 'package:lamma/features/moderation/presentation/moderate_sheet.dart';
import 'package:lamma/features/profile/presentation/me_tab.dart';
import 'package:lamma/features/progress/data/progress_repository.dart';
import 'package:lamma/features/social/data/social_repository.dart';
import 'package:mocktail/mocktail.dart';

import '../../helpers/pump_screen.dart';
import '../../helpers/ui_fixtures.dart';

class _Moderation extends Mock implements ModerationRepository;

void main() {
  late _Moderation repo;

  setUp(() {
    repo = _Moderation();
    when(() => repo.warn(any(), any(), roomId: any(named: 'roomId'))).thenAnswer((_) async => 2);
    when(() => repo.ban(any(), any(), roomId: any(named: 'roomId'))).thenAnswer((_) async {});
    when(() => repo.unban(any())).thenAnswer((_) async {});
  });

  Future<void> openSheet(WidgetTester tester, ModerationCard card) async {
    when(() => repo.card('u5')).thenAnswer((_) async => card);
    await pumpScreen(
      tester,
      Builder(
        builder: (context) => TextButton(
          onPressed: () => showModerateSheet(context, userId: 'u5', name: 'Omar', roomId: 'r1'),
          child: const Text('open'),
        ),
      ),
      overrides: [moderationRepositoryProvider.overrideWithValue(repo)],
    );
    await tester.tap(find.text('open'));
    await settle(tester);
  }

  testWidgets('a warning carries its reason and the room it happened in', (tester) async {
    await openSheet(tester, const ModerationCard(id: 'u5', name: 'Omar'));
    expect(find.text('No warnings'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('mod-warn')));
    await settle(tester);
    expect(find.textContaining('First warning'), findsOneWidget);
    expect(find.text('Block instead'), findsNothing);

    await tester.tap(find.text('Spam or ads'));
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('mod-reason-send')));
    await settle(tester);
    verify(() => repo.warn('u5', 'Spam or ads', roomId: 'r1')).called(1);
    expect(find.text('Warning sent (2 in all)'), findsOneWidget);
  });

  testWidgets('a player warned before is offered a block instead', (tester) async {
    await openSheet(
      tester,
      ModerationCard(
        id: 'u5',
        name: 'Omar',
        warningCount: 1,
        warnings: [ModWarning(id: 'w1', reason: 'Language', createdAt: DateTime(2026, 12, 1))],
      ),
    );
    expect(find.text('1 warning'), findsOneWidget);
    expect(find.text('Language'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('mod-warn')));
    await settle(tester);
    expect(find.text('Warned once before. Warn again, or block?'), findsOneWidget);

    await tester.tap(find.text('Block instead'));
    await settle(tester);
    expect(find.text('Block Omar'), findsOneWidget);
    await tester.enterText(find.byKey(const ValueKey('mod-reason')), 'Kept on swearing');
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('mod-reason-send')));
    await settle(tester);
    verify(() => repo.ban('u5', 'Kept on swearing', roomId: 'r1')).called(1);
    verifyNever(() => repo.warn(any(), any(), roomId: any(named: 'roomId')));
  });

  testWidgets('a reason of one letter cannot be sent', (tester) async {
    await openSheet(tester, const ModerationCard(id: 'u5', name: 'Omar'));
    await tester.tap(find.byKey(const ValueKey('mod-block')));
    await settle(tester);
    await tester.enterText(find.byKey(const ValueKey('mod-reason')), 'x');
    await tester.pump();
    final send = tester.widget<TextButton>(find.byKey(const ValueKey('mod-reason-send')));
    expect(send.onPressed, isNull);
  });

  testWidgets('a blocked player can be unblocked after a confirmation', (tester) async {
    await openSheet(
      tester,
      ModerationCard(id: 'u5', name: 'Omar', isBanned: true, bannedAt: DateTime(2026, 12, 2)),
    );
    expect(find.byKey(const ValueKey('mod-warn')), findsNothing);
    await tester.tap(find.byKey(const ValueKey('mod-unblock')));
    await settle(tester);
    await tester.tap(find.widgetWithText(TextButton, 'Unblock'));
    await settle(tester);
    verify(() => repo.unban('u5')).called(1);
  });

  testWidgets('an admin cannot be moderated from the app', (tester) async {
    await openSheet(tester, const ModerationCard(id: 'u5', name: 'Omar', isSuperAdmin: true));
    expect(find.text("Admins can't be warned or blocked from the app."), findsOneWidget);
    expect(find.byKey(const ValueKey('mod-warn')), findsNothing);
    expect(find.byKey(const ValueKey('mod-block')), findsNothing);
  });

  group('the Profile entry', () {
    final profileData = [
      progressProvider.overrideWith((ref) async => progressFixture),
      friendRequestsProvider.overrideWith((ref) async => requestsFixture),
    ];

    SignedIn auth({required bool superAdmin}) => SignedIn(
      Session(
        user: User(id: 'u1', name: 'Mona', isSuperAdmin: superAdmin),
        accessToken: 'a',
        refreshToken: 'r',
      ),
    );

    testWidgets('shows only for a super admin', (tester) async {
      final nav = await pumpScreen(
        tester,
        const MeTab(),
        auth: auth(superAdmin: true),
        overrides: profileData,
      );
      await scrollTo(tester, find.byKey(const ValueKey('moderation-entry')));
      await tester.tap(find.byKey(const ValueKey('moderation-entry')));
      await settle(tester);
      expect(nav, ['/moderation']);
    });

    testWidgets('is absent for everyone else', (tester) async {
      await pumpScreen(
        tester,
        const MeTab(),
        auth: auth(superAdmin: false),
        overrides: profileData,
      );
      expect(find.byKey(const ValueKey('moderation-entry')), findsNothing);
    });
  });
}
