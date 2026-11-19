import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lamma/core/errors/error_presenter.dart';
import 'package:lamma/core/media/media_upload_exception.dart';
import 'package:lamma/core/network/api_exception.dart';
import 'package:lamma/core/network/error_envelope.dart';

import '../helpers/pump_screen.dart';

ApiHttpError _http(int status, String code, [String message = 'server words']) => ApiHttpError(
  ErrorEnvelope.fromJson({'code': code, 'message': message}, fallbackStatus: status),
);

/// A page with one button that reports [error] the way a screen would.
Widget _page(Object error) => Builder(
  builder: (context) => Center(
    child: TextButton(onPressed: () => showError(context, error), child: const Text('go')),
  ),
);

Future<NavLog> _raise(WidgetTester tester, Object error) async {
  final nav = await pumpScreen(tester, _page(error), auth: guestAuth());
  await tester.tap(find.text('go'));
  await settle(tester);
  return nav;
}

void main() {
  testWidgets('an action kept for accounts says so and offers the way to sign in', (tester) async {
    final nav = await _raise(tester, _http(403, 'GUEST_RESTRICTED', 'Sign in with an account.'));
    expect(find.text('You need an account for this'), findsOneWidget);
    expect(find.text('Sign in with an account.'), findsNothing);
    await tester.tap(find.widgetWithText(SnackBarAction, 'Sign in'));
    await settle(tester);
    expect(nav, ['/auth?upgrade=1']);
  });

  testWidgets('guests switched off is a hidden entry point, never an error', (tester) async {
    await _raise(tester, _http(403, 'GUEST_PLAY_OFF'));
    expect(find.byType(SnackBar), findsNothing);
  });

  testWidgets('other server errors show the server words, with nothing to tap', (tester) async {
    await _raise(tester, _http(409, 'USERNAME_TAKEN', 'That username is taken.'));
    expect(find.text('That username is taken.'), findsOneWidget);
    expect(find.byType(SnackBarAction), findsNothing);
  });

  for (final (failure, text) in [
    (MediaUploadFailure.rejected, "This picture can't be used. Try another one."),
    (MediaUploadFailure.failed, "The upload didn't go through. Try again."),
    (MediaUploadFailure.timeout, 'The upload is taking too long. Try again.'),
  ]) {
    testWidgets('an upload that ends ${failure.name} is put in plain words', (tester) async {
      await _raise(tester, MediaUploadException(failure, 'Rejected by moderation: gore'));
      expect(find.text(text), findsOneWidget);
      expect(find.textContaining('moderation'), findsNothing);
    });
  }

  testWidgets('no connection reads as being offline', (tester) async {
    await _raise(tester, const ApiNetworkError());
    expect(find.text("You're offline. Check your connection and try again."), findsOneWidget);
  });
}
