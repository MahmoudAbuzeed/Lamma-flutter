import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:lamma/core/auth/auth_state.dart';
import 'package:lamma/core/network/api_exception.dart';
import 'package:lamma/core/providers/core_providers.dart';
import 'package:lamma/shared/widgets/widgets.dart';

import '../helpers/pump_screen.dart';
import '../helpers/recording_auth.dart';

/// A screen with one action behind the gate; [results] gets every answer.
class _Page extends ConsumerWidget {
  const _Page(this.action, this.results);

  final AccountAction action;
  final List<bool> results;

  @override
  Widget build(BuildContext context, WidgetRef ref) => Center(
    child: TextButton(
      onPressed: () async => results.add(await ensureAccount(context, ref, action)),
      child: const Text('do it'),
    ),
  );
}

Future<(NavLog, RecordingAuth, List<bool>)> _pump(
  WidgetTester tester, {
  AuthState? state,
  AccountAction action = AccountAction.comment,
  bool social = true,
  Locale locale = en,
}) async {
  final auth = RecordingAuth(state ?? guestAuth());
  final results = <bool>[];
  final nav = await pumpScreen(
    tester,
    _Page(action, results),
    authController: () => auth,
    locale: locale,
    overrides: [socialSignInProvider.overrideWithValue(FakeSocial(google: social, apple: social))],
  );
  return (nav, auth, results);
}

Future<void> _open(WidgetTester tester) async {
  await tester.tap(find.text('do it'));
  await settle(tester);
}

Finder _button(String label) => find.widgetWithText(LammaButton, label);

void main() {
  testWidgets('a member goes straight through', (tester) async {
    final (_, _, results) = await _pump(tester, state: memberAuth());
    await _open(tester);
    expect(results, [true]);
    expect(find.byType(AccountGateSheet), findsNothing);
  });

  for (final (action, reason) in [
    (AccountAction.publishQuiz, 'Create an account to publish your quiz.'),
    (AccountAction.aiDraft, 'Create an account to draft with AI.'),
    (AccountAction.comment, 'Create an account to join the conversation.'),
    (AccountAction.sendFriendRequest, 'Create an account to add friends.'),
    (AccountAction.subscribe, 'Create an account to subscribe.'),
    (AccountAction.editProfile, 'Create an account to set up your profile.'),
  ]) {
    testWidgets('a guest is told why ${action.name} needs an account', (tester) async {
      final (_, _, results) = await _pump(tester, action: action);
      await _open(tester);
      expect(find.text('You need an account for this'), findsOneWidget);
      expect(find.text(reason), findsOneWidget);
      expect(
        find.text("It takes a minute, and everything you've earned comes with you."),
        findsOneWidget,
      );
      expect(results, isEmpty, reason: 'the action waits for the answer');
      expectNoEmojiText(tester);
    });
  }

  testWidgets('"Not now" leaves the action undone and the player a guest', (tester) async {
    final (nav, auth, results) = await _pump(tester);
    await _open(tester);
    await tester.tap(_button('Not now'));
    await settle(tester);
    expect(results, [false]);
    expect(auth.calls, isEmpty);
    expect(nav, isEmpty);
    expect(find.byType(AccountGateSheet), findsNothing);
  });

  testWidgets('dismissing the sheet is the same as "Not now"', (tester) async {
    final (_, _, results) = await _pump(tester);
    await _open(tester);
    await tester.tapAt(const Offset(20, 20));
    await settle(tester);
    expect(results, [false]);
  });

  testWidgets('Google finishes in the sheet and the action carries on', (tester) async {
    final (nav, auth, results) = await _pump(tester);
    await _open(tester);
    await tester.tap(_button('Continue with Google'));
    await settle(tester);
    expect(auth.calls, ['google']);
    expect(results, [true]);
    expect(nav, isEmpty);
    expect(find.byType(AccountGateSheet), findsNothing);
    // A member now: the next time there is nothing to ask.
    await _open(tester);
    expect(results, [true, true]);
    expect(find.byType(AccountGateSheet), findsNothing);
  });

  testWidgets('closing the Google sheet keeps the question open, with no error', (tester) async {
    final (_, auth, results) = await _pump(tester);
    auth.socialSucceeds = false;
    await _open(tester);
    await tester.tap(_button('Continue with Google'));
    await settle(tester);
    expect(find.byType(AccountGateSheet), findsOneWidget);
    expect(results, isEmpty);
    expect(find.textContaining('wrong'), findsNothing);
  });

  testWidgets('a failed sign-in is said inside the sheet, where it can be read', (tester) async {
    final (_, auth, results) = await _pump(tester);
    auth.fail = const ApiNetworkError();
    await _open(tester);
    await tester.tap(_button('Continue with Apple'));
    await settle(tester);
    expect(
      find.descendant(
        of: find.byType(AccountGateSheet),
        matching: find.text("You're offline. Check your connection and try again."),
      ),
      findsOneWidget,
    );
    expect(find.byType(SnackBar), findsNothing);
    expect(results, isEmpty);
    // The next try works and clears the message.
    await tester.tap(_button('Continue with Apple'));
    await settle(tester);
    expect(results, [true]);
  });

  testWidgets('email closes the sheet and opens sign-up; the action is not run for them', (
    tester,
  ) async {
    final (nav, auth, results) = await _pump(tester);
    await _open(tester);
    await tester.tap(_button('Continue with email'));
    await settle(tester);
    expect(results, [false]);
    expect(nav, ['/auth/register?upgrade=1']);
    expect(auth.calls, isEmpty);
    expect(find.byType(AccountGateSheet), findsNothing);
  });

  testWidgets('with neither Google nor Apple, email is the one way offered', (tester) async {
    await _pump(tester, social: false);
    await _open(tester);
    expect(_button('Continue with Google'), findsNothing);
    expect(_button('Continue with Apple'), findsNothing);
    expect(
      tester.widget<LammaButton>(_button('Continue with email')).kind,
      LammaButtonKind.primary,
    );
  });

  for (final locale in [arEG, en]) {
    testWidgets('fits a short phone at a large text size (${locale.languageCode})', (tester) async {
      await _pump(tester, locale: locale);
      tester.view.physicalSize = const Size(360 * 3, 640 * 3);
      tester.platformDispatcher.textScaleFactorTestValue = 1.3;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await settle(tester);
      await _open(tester);
      expect(tester.takeException(), isNull);
      expect(find.byType(AccountGateSheet), findsOneWidget);
    });
  }
}
