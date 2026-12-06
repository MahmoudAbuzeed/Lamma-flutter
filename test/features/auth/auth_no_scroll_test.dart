import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lamma/core/auth/auth_repository.dart';
import 'package:lamma/core/auth/auth_state.dart';
import 'package:lamma/core/flags/feature_flags.dart';
import 'package:lamma/core/providers/core_providers.dart';
import 'package:lamma/features/auth/presentation/auth_screen.dart';
import 'package:lamma/features/auth/presentation/email_auth_screens.dart';
import 'package:lamma/shared/audio/sfx_service.dart';

import '../../helpers/pump_screen.dart';
import '../../helpers/recording_auth.dart';

class _SoundOff extends SoundEnabled {
  @override
  bool build() => false;
}

/// Common phones: size, then the status bar and home indicator.
const _phones = <(String, Size, double, double)>[
  ('iPhone 14', Size(390, 844), 47, 34),
  ('Android 360', Size(360, 800), 24, 16),
];

void main() {
  // The real faces: the default test font draws every glyph a full em wide, so its pages
  // run far longer than on a phone.
  setUpAll(() async {
    for (final (family, file) in [
      ('Baloo', 'BalooBhaijaan2-Variable.ttf'),
      ('Readex', 'ReadexPro-Variable.ttf'),
      ('Cairo', 'Cairo-Variable.ttf'),
    ]) {
      final bytes = File('assets/fonts/$file').readAsBytesSync();
      await (FontLoader(family)..addFont(Future.value(ByteData.sublistView(bytes)))).load();
    }
  });

  for (final locale in [en, arEG]) {
    for (final (name, screen, state, location) in <(String, Widget, AuthState, String)>[
      ('welcome', const AuthScreen(), const SignedOut(), '/'),
      ('welcome, a guest signing in', const AuthScreen(), guestAuth(), '/?upgrade=1'),
      ('log in', const EmailAuthScreen(), const SignedOut(), '/'),
      ('sign up', const EmailAuthScreen(initialTab: AuthTab.register), const SignedOut(), '/'),
      (
        'sign up, a guest',
        const EmailAuthScreen(initialTab: AuthTab.register),
        guestAuth(),
        '/?upgrade=1',
      ),
    ]) {
      testWidgets('$name fits without scrolling (${locale.languageCode})', (tester) async {
        await pumpScreen(
          tester,
          screen,
          authController: () => RecordingAuth(state),
          locale: locale,
          location: location,
          overrides: [
            soundEnabledProvider.overrideWith(_SoundOff.new),
            socialSignInProvider.overrideWithValue(FakeSocial(google: true, apple: true)),
            flagProvider(FlagKeys.guestPlay).overrideWithValue(true),
            flagProvider(FlagKeys.phoneAuth).overrideWithValue(true),
            phoneCountriesProvider.overrideWith((ref) async => PhoneCountries.fallback),
          ],
        );
        for (final (phone, size, top, bottom) in _phones) {
          tester.view
            ..physicalSize = size * 3
            ..devicePixelRatio = 3
            ..padding = FakeViewPadding(top: top * 3, bottom: bottom * 3);
          await settle(tester);
          var pages = 0;
          for (final s in tester.stateList<ScrollableState>(find.byType(Scrollable))) {
            final p = s.position;
            if (p.axis != Axis.vertical || !p.hasContentDimensions) continue;
            pages++;
            expect(p.maxScrollExtent, 0, reason: '$phone scrolls ${p.maxScrollExtent} pt');
          }
          expect(pages, greaterThan(0), reason: 'no page scroller found');
        }
        tester.view.resetPadding();
      });
    }
  }
}
