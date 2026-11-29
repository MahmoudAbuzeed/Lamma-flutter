import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:lamma/core/auth/auth_state.dart';
import 'package:lamma/core/auth/user.dart';
import 'package:lamma/shared/widgets/widgets.dart';

import '../helpers/pump_screen.dart';
import '../helpers/recording_auth.dart';

SignedIn _guest(String name) => SignedIn(
  Session(
    user: User(id: 'g1', name: name, isGuest: true),
    accessToken: 'a',
    refreshToken: 'r',
  ),
);

/// A button that asks [ensureGuestName] and records whether to go on.
Future<(RecordingAuth, List<bool>)> _pump(WidgetTester tester, SignedIn state) async {
  final auth = RecordingAuth(state);
  final answers = <bool>[];
  await pumpScreen(
    tester,
    Consumer(
      builder: (context, ref, _) => TextButton(
        onPressed: () async => answers.add(await ensureGuestName(context, ref)),
        child: const Text('Join'),
      ),
    ),
    authController: () => auth,
  );
  return (auth, answers);
}

void main() {
  test('the server default names are recognised, a chosen name is not', () {
    for (final n in ['', 'Guest', 'Guest 4821', 'ضيف 1234', '  ضيف  ']) {
      expect(isDefaultGuestName(n), isTrue, reason: n);
    }
    for (final n in ['Mona', 'Guest star', 'ضيف الشرف', 'Guest 12']) {
      expect(isDefaultGuestName(n), isFalse, reason: n);
    }
  });

  testWidgets('a guest still called Guest is asked a name before joining', (tester) async {
    final (auth, answers) = await _pump(tester, _guest('Guest 4821'));
    await tester.tap(find.text('Join'));
    await settle(tester);
    expect(find.text("What's your name?"), findsOneWidget);
    await tester.enterText(find.byType(TextFormField), ' Karim ');
    await tester.tap(find.widgetWithText(LammaButton, 'OK'));
    await settle(tester);
    expect(auth.patches, [
      {'name': 'Karim'},
    ]);
    expect(answers, [true]);
  });

  testWidgets('closing the sheet does not join', (tester) async {
    final (auth, answers) = await _pump(tester, _guest(''));
    await tester.tap(find.text('Join'));
    await settle(tester);
    await tester.tapAt(const Offset(20, 20));
    await settle(tester);
    expect(auth.patches, isEmpty);
    expect(answers, [false]);
  });

  testWidgets('a named guest and a member go straight in', (tester) async {
    for (final state in [_guest('Mona'), memberAuth()]) {
      final (auth, answers) = await _pump(tester, state);
      await tester.tap(find.text('Join'));
      await settle(tester);
      expect(find.text("What's your name?"), findsNothing);
      expect(auth.patches, isEmpty);
      expect(answers, [true]);
    }
  });
}
