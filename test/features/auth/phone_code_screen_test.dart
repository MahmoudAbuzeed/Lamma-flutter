import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lamma/core/auth/auth_repository.dart';
import 'package:lamma/core/auth/auth_state.dart';
import 'package:lamma/core/network/api_exception.dart';
import 'package:lamma/core/network/error_envelope.dart';
import 'package:lamma/core/providers/core_providers.dart';
import 'package:lamma/features/auth/presentation/phone_code_screen.dart';
import 'package:lamma/shared/widgets/widgets.dart';

import '../../helpers/pump_screen.dart';
import '../../helpers/recording_auth.dart';

const _phone = '+201001234567';
const _shown = '\u2066+20\u00A01001234567\u2069';

Future<(NavLog, RecordingAuth)> _pump(
  WidgetTester tester, {
  int wait = 60,
  String? channel,
  String? serverChannel = 'sms',
  AuthState state = const SignedOut(reason: SignOutReason.userAction),
  Locale locale = en,
  String phone = _phone,
}) async {
  final auth = RecordingAuth(state);
  final nav = await pumpScreen(
    tester,
    PhoneCodeScreen(phone: phone, wait: wait, channel: channel),
    authController: () => auth,
    locale: locale,
    overrides: [
      phoneCountriesProvider.overrideWith(
        (ref) async => PhoneCountries(
          defaultCountry: 'EG',
          channel: serverChannel,
          countries: const [
            PhoneCountry.egypt,
            PhoneCountry(code: 'SA', dialCode: '+966', name: 'Saudi Arabia'),
          ],
        ),
      ),
    ],
  );
  return (nav, auth);
}

Future<void> _enter(WidgetTester tester, String code) async {
  await tester.enterText(find.byType(EditableText), code);
  await settle(tester);
}

void main() {
  testWidgets('says where the code went and signs in with it', (tester) async {
    final (_, auth) = await _pump(tester, channel: 'sms');
    expect(find.text('We texted a 6-digit code to $_shown.'), findsOne);
    expect(find.text('Texts can take a minute. Nothing yet? Check the number.'), findsOne);
    expect(
      find.textContaining('Check your messages, your code is waiting', findRichText: true),
      findsOne,
    );
    expect(find.textContaining('WhatsApp', findRichText: true), findsNothing);
    await _enter(tester, '١٢٣٤٥٦');
    expect(auth.calls, ['phoneVerify $_phone 123456']);
    expect(auth.state.isGuest, isFalse);
  });

  testWidgets('the number shows with its dial code apart', (tester) async {
    await _pump(tester, phone: '+966501234567');
    expect(find.text('We texted a 6-digit code to \u2066+966\u00A0501234567\u2069.'), findsOne);
  });

  testWidgets('a code that went on WhatsApp says so', (tester) async {
    await _pump(tester, channel: 'whatsapp');
    expect(find.text('We sent a 6-digit code on WhatsApp to $_shown.'), findsOne);
    expect(
      find.text('WhatsApp messages can take a minute. Nothing yet? Check the number.'),
      findsOne,
    );
    expect(
      find.textContaining('Check WhatsApp, your code is waiting', findRichText: true),
      findsOne,
    );
  });

  testWidgets('opened with no channel, it says where the server sends codes now', (tester) async {
    await _pump(tester, serverChannel: 'whatsapp');
    expect(find.text('We sent a 6-digit code on WhatsApp to $_shown.'), findsOne);
  });

  testWidgets('the channel a code went on wins over where codes go now', (tester) async {
    await _pump(tester, channel: 'sms', serverChannel: 'whatsapp');
    expect(find.text('We texted a 6-digit code to $_shown.'), findsOne);
  });

  for (final unknown in ['pigeon', null]) {
    testWidgets('a channel this build does not know ($unknown) names no place', (tester) async {
      await _pump(tester, channel: unknown, serverChannel: unknown);
      expect(find.text('We sent a 6-digit code to $_shown.'), findsOne);
      expect(find.text('The code can take a minute. Nothing yet? Check the number.'), findsOne);
      expect(find.textContaining('Your code is on its way', findRichText: true), findsOne);
    });
  }

  testWidgets('a new account is asked for a name before the app moves on', (tester) async {
    final (_, auth) = await _pump(tester);
    auth.script.phoneIsNew = true;
    await tester.enterText(find.byType(EditableText), '123456');
    await settle(tester);
    expect(find.text("What's your name?"), findsOne);
    await tester.enterText(find.byType(TextFormField), '  Mona  ');
    await tester.tap(find.widgetWithText(LammaButton, 'OK'));
    await settle(tester);
    expect(auth.script.askedName, 'Mona');
    expect(auth.state, isA<SignedIn>());
  });

  testWidgets('a wrong code is said, the cells empty, and the next try goes out', (tester) async {
    final (_, auth) = await _pump(tester);
    auth.script.fail = const ApiHttpError(
      ErrorEnvelope(statusCode: 400, code: 'OTP_INVALID', message: 'That code is not right.'),
    );
    await _enter(tester, '111111');
    expect(find.text('That code is not right.'), findsOne);
    expect(tester.widget<EditableText>(find.byType(EditableText)).controller.text, isEmpty);
    await _enter(tester, '222222');
    expect(auth.calls, ['phoneVerify $_phone 111111', 'phoneVerify $_phone 222222']);
  });

  testWidgets('the resend waits as long as the server said, then asks again', (tester) async {
    final (_, auth) = await _pump(tester, wait: 3);
    // Pumping the screen took a second of it.
    expect(find.text('Resend code (2)'), findsOne);
    await tester.pump(const Duration(seconds: 2));
    await tester.tap(find.text('Resend code'));
    await settle(tester);
    expect(auth.calls, ['phoneStart $_phone']);
    // A fresh minute, a second of it already gone by the time the screen settles.
    expect(find.textContaining(RegExp(r'^Resend code \((60|59)\)$')), findsOne);
  });

  testWidgets('a refused resend counts down from the seconds the server named', (tester) async {
    final (_, auth) = await _pump(tester, wait: 0);
    auth.script.fail = const ApiHttpError(
      ErrorEnvelope(
        statusCode: 429,
        code: 'PHONE_CODE_COOLDOWN',
        message: 'Wait 37 second(s) before asking for another code.',
        params: {'seconds': 37, 'phone': _phone},
      ),
    );
    await tester.tap(find.text('Resend code'));
    await settle(tester);
    expect(find.textContaining(RegExp(r'^Resend code \((37|36)\)$')), findsOne);
  });

  testWidgets('"Change number" goes back to the number', (tester) async {
    await _pump(tester);
    expect(find.text('Change number'), findsOne);
  });

  for (final locale in [arEG, en]) {
    testWidgets('fits a short phone at a large text size (${locale.languageCode})', (tester) async {
      await _pump(tester, locale: locale);
      tester.view.physicalSize = const Size(360 * 3, 640 * 3);
      tester.platformDispatcher.textScaleFactorTestValue = 1.3;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await settle(tester);
      expect(tester.takeException(), isNull);
      expectNoEmojiText(tester);
    });
  }
}
