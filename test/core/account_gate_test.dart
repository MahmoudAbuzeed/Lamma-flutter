import 'package:flutter_test/flutter_test.dart';
import 'package:lamma/core/auth/account_gate.dart';
import 'package:lamma/core/auth/auth_state.dart';

import '../helpers/pump_screen.dart';

void main() {
  test('a member is never asked, whatever the action', () {
    for (final action in AccountAction.values) {
      expect(needsAccount(memberAuth(), action), isFalse, reason: action.name);
    }
  });

  test('a guest is asked for every listed action', () {
    for (final action in accountRequired) {
      expect(needsAccount(guestAuth(), action), isTrue, reason: action.name);
    }
  });

  test('nobody signed in is not a guest: the router owns that case', () {
    for (final auth in <AuthState>[const SignedOut(), const AuthUnknown()]) {
      expect(needsAccount(auth, AccountAction.comment), isFalse);
    }
  });

  test('everything the server refuses a guest is on the list', () {
    // GUEST_RESTRICTED in lamma-backend: quiz publish, AI draft quota, comments,
    // friend requests, subscription checkout.
    expect(
      accountRequired,
      containsAll([
        AccountAction.publishQuiz,
        AccountAction.aiDraft,
        AccountAction.comment,
        AccountAction.sendFriendRequest,
        AccountAction.subscribe,
      ]),
    );
  });
}
