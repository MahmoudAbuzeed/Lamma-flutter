import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart' show TargetPlatform, compute, defaultTargetPlatform;
import 'package:flutter/material.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../analytics/analytics_service.dart';
import '../auth/auth_repository.dart';
import '../auth/auth_state.dart';
import '../auth/default_names.dart';
import '../auth/session_manager.dart';
import '../auth/signup_pow.dart';
import '../auth/social_sign_in.dart';
import '../auth/user.dart';
import '../config/env.dart';
import '../errors/error_reporter.dart';
import '../flags/feature_flags.dart';
import '../l10n/app_locale.dart';
import '../network/api_client.dart';
import '../network/api_exception.dart';
import '../push/push_notification_service.dart';
import '../socket/game_event.dart';
import '../socket/game_socket.dart';
import '../socket/socket_state.dart';
import '../storage/prefs.dart';
import '../storage/token_store.dart';
import '../theme/lamma_look.dart';

part 'core_providers.g.dart';

/// Overridden at bootstrap with the loaded instances.
@Riverpod(keepAlive: true)
Prefs prefs(Ref ref) => throw UnimplementedError('override prefsProvider in bootstrap');

@Riverpod(keepAlive: true)
TokenStore tokenStore(Ref ref) =>
    throw UnimplementedError('override tokenStoreProvider in bootstrap');

@Riverpod(keepAlive: true)
SessionManager sessionManager(Ref ref) {
  // Reading apiClientProvider here would be circular: it depends on this provider.
  final dio = buildRefreshDio();
  ref.onDispose(dio.close);
  return SessionManager(tokens: ref.watch(tokenStoreProvider), refreshClient: () => dio);
}

@Riverpod(keepAlive: true)
ApiClient apiClient(Ref ref) {
  final session = ref.watch(sessionManagerProvider);
  return ApiClient(
    wireLocale: () => ref.read(localeControllerProvider).wire,
    accessToken: () => session.accessToken,
    refresh: session.refreshAccessToken,
    onSessionExpired: session.notifyExpired,
    onAccountBlocked: session.notifyBlocked,
  );
}

@Riverpod(keepAlive: true)
AuthRepository authRepository(Ref ref) => AuthRepository(ref.watch(apiClientProvider));

// Bootstrap checks the installed Play services version on Android.
final googleServicesAvailableProvider = Provider<bool>((ref) => true);

@Riverpod(keepAlive: true)
SocialSignIn socialSignIn(Ref ref) =>
    SocialSignIn(googleServicesAvailable: ref.watch(googleServicesAvailableProvider));

@Riverpod(keepAlive: true)
AnalyticsService analytics(Ref ref) {
  final service = AnalyticsService(
    api: ref.watch(apiClientProvider),
    prefs: ref.watch(prefsProvider),
    canSend: () => ref.read(authControllerProvider).isSignedIn,
  );
  ref.onDispose(service.dispose);
  return service;
}

@Riverpod(keepAlive: true)
PushNotificationService pushNotificationService(Ref ref) {
  final service = PushNotificationService(available: ref.watch(googleServicesAvailableProvider));
  ref.onDispose(service.dispose);
  return service;
}

/// What the system allows; read again when Settings changes it.
@riverpod
Future<PushPermission> pushPermission(Ref ref) =>
    ref.watch(pushNotificationServiceProvider).permission();

/// Keeps the server's list of this phone's push tokens in step with who is
/// signed in, so an invite or a match start reaches the phone while the app
/// is closed.
@Riverpod(keepAlive: true)
class PushDevices extends _$PushDevices {
  /// `userId|token` of the last registration the server accepted.
  String? _sent;

  @override
  void build() {
    final push = ref.watch(pushNotificationServiceProvider);
    final sub = push.tokenChanges.listen((_) => unawaited(_sync()));
    ref
      ..onDispose(sub.cancel)
      ..listen(authControllerProvider.select((s) => s.user?.id), (_, _) => unawaited(_sync()))
      ..listen(
        featureFlagsControllerProvider.select((f) => f.isOn(FlagKeys.push)),
        (_, _) => unawaited(_sync()),
      );
    Future.microtask(_sync);
  }

  Future<void> _sync() async {
    final token = ref.read(pushNotificationServiceProvider).fcmToken;
    final userId = ref.read(authControllerProvider).user?.id;
    // Nobody is signed in: whoever signs in next is registered, the same account included.
    if (userId == null) _sent = null;
    final pushOn = ref.read(featureFlagsControllerProvider).isOn(FlagKeys.push);
    if (token == null || userId == null || !pushOn) return;
    final key = '$userId|$token';
    if (_sent == key) return;
    try {
      await ref
          .read(apiClientProvider)
          .post<void>(
            '/push/devices',
            data: {
              'token': token,
              'platform': defaultTargetPlatform == TargetPlatform.android ? 'ANDROID' : 'IOS',
              'lang': ref.read(localeControllerProvider).wire,
            },
            parse: (_) {},
          );
      _sent = key;
    } on ApiException {
      // Push off on the server (503) or a bad token: notifications just don't come.
    }
  }

  /// Takes this phone off the account's list. Called before the session goes, while the
  /// request can still be signed, and with the caller's own [ref]: the caller is the auth
  /// controller, which this provider follows, so it cannot read this provider.
  static Future<void> unregister(Ref ref) async {
    final token = ref.read(pushNotificationServiceProvider).fcmToken;
    if (token == null) return;
    try {
      await ref
          .read(apiClientProvider)
          .delete<void>('/push/devices/${Uri.encodeComponent(token)}', parse: (_) {});
    } on ApiException {
      // The server drops tokens that stop working.
    }
  }
}

/// UI locale: device → persisted choice → the signed-in user's `locale`.
@Riverpod(keepAlive: true)
class LocaleController extends _$LocaleController {
  @override
  AppLocale build() {
    final saved = ref.watch(prefsProvider).locale;
    if (saved != null) return AppLocale.fromWire(saved);
    return AppLocale.fromDevice(WidgetsBinding.instance.platformDispatcher.locale);
  }

  Future<void> set(AppLocale locale) async {
    state = locale;
    await ref.read(prefsProvider).setLocale(locale.wire);
  }
}

@Riverpod(keepAlive: true)
class ThemeModeController extends _$ThemeModeController {
  @override
  ThemeMode build() => switch (ref.watch(prefsProvider).themeMode) {
    'light' => ThemeMode.light,
    'dark' => ThemeMode.dark,
    'system' => ThemeMode.system,
    _ => ThemeMode.light,
  };

  Future<void> set(ThemeMode mode) async {
    state = mode;
    await ref.read(prefsProvider).setThemeMode(mode.name);
  }
}

@Riverpod(keepAlive: true)
class ThemeLookController extends _$ThemeLookController {
  @override
  LammaLook build() => LammaLook.fromWire(ref.watch(prefsProvider).themeLook);

  /// [source] is where the player picked it: `intro` or `settings`.
  Future<void> set(LammaLook look, {required String source}) async {
    if (look == state) return;
    state = look;
    ref.read(analyticsProvider).track('look_changed', props: {'look': look.name, 'source': source});
    await ref.read(prefsProvider).setThemeLook(look.name);
  }
}

@Riverpod(keepAlive: true)
class FeatureFlagsController extends _$FeatureFlagsController {
  final Map<String, bool> _overrides = {for (final key in Env.forcedFlags) key: true};

  @override
  FeatureFlags build() =>
      _applyOverrides(FeatureFlags.fromCache(ref.watch(prefsProvider).flagsCache));

  Future<void> refresh() async {
    try {
      final flags = await ref
          .read(apiClientProvider)
          .get('/feature-flags', auth: false, parse: FeatureFlags.fromJson);
      await ref.read(prefsProvider).setFlagsCache(flags.toCache());
      state = _applyOverrides(flags);
    } on ApiException {
      // Keep the cached flags; a missing flag counts as on anyway.
    }
  }

  /// Debug menu: force a flag on/off (null clears the override).
  void setOverride(String key, bool? value) {
    if (value == null) {
      _overrides.remove(key);
    } else {
      _overrides[key] = value;
    }
    state = _applyOverrides(FeatureFlags.fromCache(ref.read(prefsProvider).flagsCache));
  }

  FeatureFlags _applyOverrides(FeatureFlags base) {
    var f = base;
    _overrides.forEach((k, v) => f = f.withOverride(k, v));
    return f;
  }
}

/// The phone sign-in picker's countries in the app's language. The built-in fallback
/// answers when the list cannot be read, so the form always works.
@riverpod
Future<PhoneCountries> phoneCountries(Ref ref) async {
  ref.watch(localeControllerProvider);
  try {
    final list = await ref.read(authRepositoryProvider).phoneCountries();
    return list.countries.isEmpty ? PhoneCountries.fallback : list;
  } on ApiException {
    return PhoneCountries.fallback;
  }
}

/// `ref.watch(flagProvider(FlagKeys.rooms))` rebuilds only for that flag.
@riverpod
bool flag(Ref ref, String key) =>
    ref.watch(featureFlagsControllerProvider.select((f) => f.isOn(key)));

@Riverpod(keepAlive: true)
class AuthController extends _$AuthController {
  @override
  AuthState build() {
    final session = ref.watch(sessionManagerProvider);
    final sub = session.expired.listen((_) => _expire(SignOutReason.sessionExpired));
    final blocked = session.blocked.listen(accountBlocked);
    ref.onDispose(() {
      sub.cancel();
      blocked.cancel();
    });
    return const AuthUnknown();
  }

  AuthRepository get _repo => ref.read(authRepositoryProvider);
  SessionManager get _session => ref.read(sessionManagerProvider);
  Prefs get _prefs => ref.read(prefsProvider);

  /// Called once from the splash screen.
  Future<void> bootstrap() async {
    final tokens = ref.read(tokenStoreProvider);
    unawaited(ref.read(featureFlagsControllerProvider.notifier).refresh());
    if (!tokens.hasSession) {
      state = const SignedOut();
      return;
    }
    try {
      final user = await _repo.me();
      await _adopt(
        Session(user: user, accessToken: tokens.accessToken!, refreshToken: tokens.refreshToken!),
      );
    } on ApiHttpError catch (e) {
      if (e.isSuspended) {
        await accountBlocked(e.banReason);
      } else if (e.isUnauthorized) {
        await _session.clear();
        state = const SignedOut(reason: SignOutReason.sessionExpired);
      } else {
        _offlineFallback(tokens);
      }
    } on ApiException {
      _offlineFallback(tokens);
    }
  }

  void _offlineFallback(TokenStore tokens) {
    final cached = _prefs.userCache;
    if (cached != null) {
      final user = User.fromJson(jsonDecode(cached) as Map<String, dynamic>);
      state = SignedIn(
        Session(
          user: user,
          accessToken: tokens.accessToken ?? '',
          refreshToken: tokens.refreshToken ?? '',
        ),
      );
    } else {
      state = const SignedOut();
    }
  }

  Future<void> _adopt(Session session) async {
    await _session.save(session);
    await _prefs.setUserCache(jsonEncode(session.user.toJson()));
    state = SignedIn(session);
    final locale = AppLocale.fromWire(session.user.locale);
    if (ref.read(localeControllerProvider) != locale) {
      await ref.read(localeControllerProvider.notifier).set(locale);
    }
    unawaited(ref.read(featureFlagsControllerProvider.notifier).refresh());
  }

  Future<void> continueAsGuest({String? name}) async {
    final session = await _repo.guest(name: name, locale: ref.read(localeControllerProvider).wire);
    await _adopt(session);
  }

  /// Returns a [RequiresVerification] when the email still needs its OTP.
  Future<RequiresVerification?> register({
    required String name,
    required String email,
    required String password,
  }) async {
    final result = await _repo.register(
      name: name,
      email: email,
      password: password,
      ageConfirmed: _prefs.ageConfirmed,
      locale: ref.read(localeControllerProvider).wire,
      powSolution: await _signupProof(),
    );
    return await _handleAuthResult(result);
  }

  /// The proof of work `register` must carry while the server's `signup_pow`
  /// is on; null when the server asks for none.
  Future<String?> _signupProof() async {
    final challenge = PowChallenge.parse(await _repo.powChallenge());
    return challenge == null ? null : await compute(solvePow, challenge);
  }

  Future<RequiresVerification?> login({required String email, required String password}) async {
    final result = await _repo.login(email: email, password: password);
    return await _handleAuthResult(result);
  }

  Future<RequiresVerification?> _handleAuthResult(Object result) async {
    if (result is Session) {
      await _adopt(result);
      return null;
    }
    return RequiresVerification((result as RequiresVerificationResult).email);
  }

  Future<void> verifyOtp({required String email, required String otp}) async {
    await _adopt(await _repo.verifyOtp(email: email, otp: otp));
  }

  Future<void> resendOtp(String email) => _repo.resendOtp(email);

  /// Email sign-up for a guest: the account keeps the guest's id and progress
  /// once [confirmGuestUpgrade] gets the mailed code.
  Future<RequiresVerification> upgradeGuest({
    required String name,
    required String email,
    required String password,
  }) async {
    final result = await _repo.upgradeGuest(
      name: name,
      email: email,
      password: password,
      ageConfirmed: _prefs.ageConfirmed,
      locale: ref.read(localeControllerProvider).wire,
    );
    return RequiresVerification(result.email);
  }

  Future<void> confirmGuestUpgrade(String otp) async {
    await _adopt(await _repo.confirmGuestUpgrade(otp));
  }

  Future<void> resendGuestUpgrade() => _repo.resendGuestUpgrade();

  /// The guest a Google or Apple account takes over. The server honours it
  /// only with that guest's live bearer, so a stale one is refreshed first.
  Future<String?> _guestCarryOver() async {
    if (!state.isGuest) return null;
    await _session.refreshIfExpired();
    return state.isGuest ? state.user!.id : null;
  }

  /// Returns false when the provider is not configured or the user cancelled. What Google
  /// itself refuses never reaches the backend's log, so it is reported from here.
  Future<bool> signInWithGoogle() async {
    final String? idToken;
    try {
      idToken = await ref.read(socialSignInProvider).googleIdToken();
    } catch (e, stack) {
      ref.read(errorReporterProvider).record(e, stack, source: 'google_sign_in');
      rethrow;
    }
    if (idToken == null) return false;
    final result = await _repo.google(
      idToken: idToken,
      guestUserId: await _guestCarryOver(),
      ageConfirmed: _prefs.ageConfirmed,
    );
    await _adopt(result.session);
    return true;
  }

  Future<bool> signInWithApple() async {
    final social = ref.read(socialSignInProvider);
    if (!social.appleAvailable) return false;
    final challenge = await _repo.appleChallenge();
    final cred = await social.apple(nonce: challenge.nonce);
    if (cred == null) return false;
    final result = await _repo.apple(
      identityToken: cred.identityToken,
      authorizationCode: cred.authorizationCode,
      challengeId: challenge.challengeId,
      fullName: cred.fullName,
      guestUserId: await _guestCarryOver(),
      ageConfirmed: _prefs.ageConfirmed,
    );
    await _adopt(result.session);
    return true;
  }

  /// Sends a code to the number, by SMS or on WhatsApp; also the resend. [country] reads a
  /// number typed without its code. Each code is a paid message, so every call
  /// carries a fresh proof of work while the server asks for one.
  Future<PhoneCodeSent> startPhone({required String phone, String? country}) async {
    final sent = await _repo.phoneStart(
      phone: phone,
      country: country,
      locale: ref.read(localeControllerProvider).wire,
      powSolution: await _signupProof(),
    );
    if (country != null) await _prefs.setLastPhoneCountry(country);
    return sent;
  }

  /// Signs in with the code, or makes the account for a new number. A new account
  /// still on a name the server made up is asked for one through [askName] first:
  /// once signed in, the router leaves the sign-in screens.
  Future<void> verifyPhone({
    required String phone,
    required String otp,
    Future<String?> Function()? askName,
  }) async {
    final result = await _repo.phoneVerify(
      phone: phone,
      otp: otp,
      guestUserId: await _guestCarryOver(),
    );
    var session = result.session;
    if (result.isNewUser && askName != null && isServerGivenName(session.user.name)) {
      // `PATCH me` needs the new account's bearer before the app is told about it.
      await _session.save(session);
      final name = await askName();
      if (name != null) {
        try {
          session = session.copyWith(user: await _repo.patchMe({'name': name}));
        } on ApiException {
          // The account is made either way; the name can be changed in the profile.
        }
      }
    }
    await _adopt(session);
  }

  Future<void> forgotPassword(String email) => _repo.forgotPassword(email);

  Future<void> resetPassword({
    required String email,
    required String code,
    required String password,
  }) => _repo.resetPassword(email: email, code: code, password: password);

  Future<void> updateProfile(Map<String, dynamic> patch) async {
    final user = await _repo.patchMe(patch);
    final current = state;
    if (current is SignedIn) {
      final session = current.session.copyWith(user: user);
      await _prefs.setUserCache(jsonEncode(user.toJson()));
      state = SignedIn(session);
    }
  }

  Future<void> refreshMe() async {
    final current = state;
    if (current is! SignedIn) return;
    final user = await _repo.me();
    await _prefs.setUserCache(jsonEncode(user.toJson()));
    state = SignedIn(current.session.copyWith(user: user));
  }

  /// Changes the UI locale, tells the server, and reconnects the socket
  /// (the server reads the locale once per connection).
  Future<void> setLocale(AppLocale locale) async {
    await ref.read(localeControllerProvider.notifier).set(locale);
    if (state.isSignedIn) {
      await updateProfile({'locale': locale.wire});
      ref.read(gameSocketProvider)?.reconnect();
    }
  }

  Future<void> signOut({bool everywhere = false}) async {
    final tokens = ref.read(tokenStoreProvider);
    try {
      await ref.read(analyticsProvider).flush();
      await PushDevices.unregister(ref);
      await _repo.logout(refreshToken: tokens.refreshToken, everywhere: everywhere);
    } on ApiException {
      // Local sign-out proceeds regardless.
    }
    await _session.clear();
    await _prefs.setUserCache(null);
    state = const SignedOut(reason: SignOutReason.userAction);
  }

  Future<void> deleteAccount() async {
    await _repo.deleteAccount();
    await _session.clear();
    await _prefs.setUserCache(null);
    state = const SignedOut(reason: SignOutReason.accountDeleted);
  }

  /// The server says the account is banned (a REST call, a refresh, a sign-in or the
  /// socket). Its tokens are already dead: drop them, with the socket and any call that
  /// hang off being signed in, and show the blocked screen. Nothing is sent to the server.
  Future<void> accountBlocked(String? banReason) async {
    final current = state;
    if (current is SignedOut &&
        current.reason == SignOutReason.blocked &&
        current.banReason == banReason) {
      return;
    }
    await _session.clear();
    await _prefs.setUserCache(null);
    state = SignedOut(reason: SignOutReason.blocked, banReason: banReason);
  }

  /// The player read the blocked screen and goes back to the way in.
  void leaveBlocked() {
    if (state case SignedOut(reason: SignOutReason.blocked)) state = const SignedOut();
  }

  Future<void> _expire(SignOutReason reason) async {
    if (state is! SignedIn) return;
    await _session.clear();
    await _prefs.setUserCache(null);
    state = SignedOut(reason: reason);
  }

  /// Debug: corrupt the access token so the next request exercises refresh.
  void debugCorruptAccessToken() => ref.read(tokenStoreProvider).corruptAccessToken();

  /// Debug: replace the refresh token with a used one so refresh fails.
  Future<void> debugBreakRefreshToken() async {
    final tokens = ref.read(tokenStoreProvider);
    await tokens.save(accessToken: 'corrupt', refreshToken: '${tokens.refreshToken}x');
  }
}

/// The socket lives while someone is signed in. Token rotation is picked up
/// on reconnect attempts; a signed-out-everywhere error signs the user out.
///
/// One connection per account: the server reads the token once, when the
/// connection opens, so a guest who signs in to an account of their own would
/// otherwise go on joining rooms and receiving invitations as the guest.
@Riverpod(keepAlive: true)
GameSocket? gameSocket(Ref ref) {
  final account = ref.watch(authControllerProvider.select((s) => s.user?.id));
  if (account == null) return null;
  final socket = GameSocket(tokenProvider: () => ref.read(sessionManagerProvider).accessToken);
  DateTime? lastRetry;
  void onState() {
    final s = socket.state.value;
    if (s is! SocketFailed) return;
    if (s.reason == 'session signed out') {
      ref.read(authControllerProvider.notifier)._expire(SignOutReason.signedOutEverywhere);
      return;
    }
    if (s.reason == 'banned') {
      unawaited(ref.read(authControllerProvider.notifier).accountBlocked(s.banReason));
      return;
    }
    // The server drops a socket whose access token expired or was rotated
    // and socket.io never reconnects after a server-side disconnect: rotate
    // the pair and connect again, at most once a minute. A failed refresh
    // signs the user out through the session manager.
    if (s.code != 'UNAUTHORIZED' ||
        const {'email not verified', 'user unavailable'}.contains(s.reason)) {
      return;
    }
    final now = DateTime.now();
    if (lastRetry != null && now.difference(lastRetry!) < const Duration(minutes: 1)) return;
    lastRetry = now;
    unawaited(
      ref.read(sessionManagerProvider).refreshAccessToken().then((token) {
        if (token != null && ref.mounted) socket.connect();
      }),
    );
  }

  socket.state.addListener(onState);
  final suspended = socket.on<AccountSuspendedEvent>().listen(
    (e) => unawaited(ref.read(authControllerProvider.notifier).accountBlocked(e.reason)),
  );
  socket.connect();
  ref.onDispose(() {
    socket.state.removeListener(onState);
    unawaited(suspended.cancel());
    socket.dispose();
  });
  return socket;
}

@riverpod
Stream<SocketState> socketState(Ref ref) {
  final socket = ref.watch(gameSocketProvider);
  if (socket == null) return Stream.value(const SocketDisconnected());
  final controller = StreamController<SocketState>();
  controller.add(socket.state.value);
  void listener() => controller.add(socket.state.value);
  socket.state.addListener(listener);
  ref.onDispose(() {
    socket.state.removeListener(listener);
    controller.close();
  });
  return controller.stream;
}

/// App name and version for Settings › About.
@Riverpod(keepAlive: true)
Future<PackageInfo> packageInfo(Ref ref) => PackageInfo.fromPlatform();
