import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:lamma/core/analytics/analytics_service.dart';
import 'package:lamma/core/auth/auth_state.dart';
import 'package:lamma/core/auth/user.dart';
import 'package:lamma/core/l10n/l10n.dart';
import 'package:lamma/core/providers/core_providers.dart';
import 'package:lamma/core/socket/game_socket.dart';
import 'package:lamma/core/storage/prefs.dart';
import 'package:lamma/core/theme/theme.dart';
import 'package:lamma/shared/motion/motion.dart';
import 'package:lamma/shared/widgets/widgets.dart';
import 'package:mocktail/mocktail.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Swallows analytics events; the real service needs storage from bootstrap.
class SilentAnalytics extends Mock implements AnalyticsService;

/// Pins the auth state for a widget test.
class FixedAuth extends AuthController {
  FixedAuth(this.initial);

  final AuthState initial;

  @override
  AuthState build() => initial;
}

SignedIn memberAuth({String name = 'Mona Adel', String? username = 'mona'}) => SignedIn(
  Session(
    user: User(id: 'u1', name: name, username: username, xp: 120, coins: 30),
    accessToken: 'a',
    refreshToken: 'r',
  ),
);

SignedIn guestAuth() => const SignedIn(
  Session(
    user: User(id: 'g1', name: '', isGuest: true),
    accessToken: 'a',
    refreshToken: 'r',
  ),
);

const arEG = Locale('ar', 'EG');
const en = Locale('en');

/// Every location a test screen navigates to, in order.
typedef NavLog = List<String>;

/// Pumps [screen] as the only route of a real router, inside the app's theme,
/// localizations and motion scope. Taps that navigate land on a stub page and
/// are recorded in the returned log. Network-backed providers must be
/// overridden by the caller; the socket is off unless a [socket] is given. [location] is where
/// the screen believes it is: `/?upgrade=1` for a guest's sign-in screens.
/// [authController] replaces the pinned [auth] with a controller the test
/// keeps hold of (a `RecordingAuth`). With [followLocale] the app speaks the
/// language the player chose (the prefs' `locale`, else the test device's)
/// in place of [locale], so a switch on screen takes effect.
Future<NavLog> pumpScreen(
  WidgetTester tester,
  Widget screen, {
  AuthState? auth,
  AuthController Function()? authController,
  List<dynamic> overrides = const [],
  Locale locale = en,
  Map<String, Object> prefs = const {},
  MotionScale motion = MotionScale.off,
  String location = '/',
  LammaLook look = LammaLook.classic,
  bool followLocale = false,
  GameSocket? socket,
}) async {
  // Phone width, and tall enough that every section of a tab is built, so
  // "not on this screen" assertions mean what they say.
  tester.view
    ..physicalSize = const Size(390 * 3, 2800 * 3)
    ..devicePixelRatio = 3;
  addTearDown(tester.view.reset);
  SharedPreferences.setMockInitialValues(prefs);
  final store = await Prefs.load();
  final log = <String>[];
  final router = GoRouter(
    initialLocation: location,
    routes: [
      // Tab roots live inside the shell's Scaffold in the app.
      GoRoute(
        path: '/',
        builder: (_, _) => Scaffold(backgroundColor: Colors.transparent, body: screen),
      ),
    ],
    redirect: (_, state) {
      if (state.uri.path != '/') log.add(state.uri.toString());
      return null;
    },
    errorBuilder: (_, state) => Scaffold(body: Text('stub:${state.uri}')),
  );
  addTearDown(router.dispose);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        prefsProvider.overrideWithValue(store),
        authControllerProvider.overrideWith(
          authController ?? () => FixedAuth(auth ?? memberAuth()),
        ),
        gameSocketProvider.overrideWithValue(socket),
        analyticsProvider.overrideWithValue(SilentAnalytics()),
        ...overrides.cast(),
      ],
      child: Consumer(
        builder: (context, ref, _) => MaterialApp.router(
          routerConfig: router,
          theme: buildLammaTheme(Brightness.light, look),
          locale: followLocale ? ref.watch(localeControllerProvider).locale : locale,
          supportedLocales: L10n.supportedLocales,
          localizationsDelegates: L10n.localizationsDelegates,
          builder: (context, child) => MotionScope(
            scale: motion,
            child: LammaBackground(child: child!),
          ),
        ),
      ),
    ),
  );
  await settle(tester);
  return log;
}

/// Scrolls the page (not a nested rail) until [finder] is on screen.
Future<void> scrollTo(WidgetTester tester, Finder finder) =>
    tester.scrollUntilVisible(finder, 300, scrollable: find.byType(Scrollable).first);

/// Taps [finder] after bringing it on screen, sideways too (a mode in a rail).
Future<void> pick(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await settle(tester);
  await tester.tap(finder);
  await settle(tester);
}

/// Lets overridden futures resolve and one-shot animations finish. Never
/// `pumpAndSettle`: the mascot and skeleton shimmer can loop.
Future<void> settle(WidgetTester tester) async {
  for (var i = 0; i < 6; i++) {
    await tester.pump(const Duration(milliseconds: 200));
  }
}

/// Fails if any text on screen carries an emoji that has bundled art: those are drawn with
/// LammaEmoji, StatChip or EmojiText, never as a glyph.
void expectNoEmojiText(WidgetTester tester) {
  final offenders = <String>[
    for (final text in tester.widgetList<Text>(find.byType(Text)))
      if (EmojiText.hasArtIn(
        text.data ?? text.textSpan?.toPlainText(includePlaceholders: false) ?? '',
      ))
        text.data ?? text.textSpan!.toPlainText(includePlaceholders: false),
  ];
  expect(offenders, isEmpty, reason: 'emoji drawn as text');
}
